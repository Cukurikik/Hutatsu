package com.hutatsu.app

import android.os.SystemClock
import android.webkit.CookieManager
import com.hutatsu.app.mihon.WebViewVisits
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.TimeUnit
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.Cookie
import java.io.IOException
import okhttp3.CookieJar
import okhttp3.HttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody

/**
 * In-memory cookie jar keyed by host, so a Cloudflare clearance cookie set on
 * one request is re-sent on the next within this process. Not persisted
 * across app restarts — ponytail: fine for now, a CF cookie is short-lived
 * and the plugin re-issues requests every session anyway.
 */
internal class InMemoryCookieJar : CookieJar {
    private val store = ConcurrentHashMap<String, List<Cookie>>()
    private val storedAtMs = ConcurrentHashMap<String, Long>()

    override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
        if (cookies.isNotEmpty()) {
            store[url.host] = cookies
            // Monotonic, not wall clock: this is only ever compared against
            // the WebView visit stamp, and an NTP correction landing between
            // the two would otherwise order them backwards.
            storedAtMs[url.host] = SystemClock.elapsedRealtime()
        }
    }

    override fun loadForRequest(url: HttpUrl): List<Cookie> {
        // Expiry is an absolute epoch time, so that one comparison stays on
        // the wall clock.
        val now = System.currentTimeMillis()
        val own = store[url.host]?.filter { it.expiresAt > now } ?: emptyList()
        return mergeCookies(
            own = own,
            fromWebView = webViewCookies(url),
            webViewIsNewer = WebViewVisits.isNewerThan(url.host, storedAtMs[url.host] ?: 0L),
        )
    }

    /**
     * Cookies the WebView holds for this host, merged in READ-ONLY.
     *
     * This is what carries a `cf_clearance` earned in the visible solver into
     * the novel client. It only works alongside [NovelHttp.deviceUserAgent]:
     * a clearance is bound to the User-Agent that earned it, so the WebView's
     * cookie is rejected unless our requests present the same UA. Removing
     * either half puts the source straight back to blocked — verified by
     * removing this and watching Novel Updates fail again.
     *
     * Deliberately one-way: nothing received here is written back to the
     * WebView jar, so the novel lane still cannot disturb CloudStream or Mihon
     * cookie state. Which copy wins when both hold a name is [mergeCookies].
     */
    private fun webViewCookies(url: HttpUrl): List<Cookie> {
        val raw = runCatching {
            CookieManager.getInstance().getCookie(url.toString())
        }.getOrNull() ?: return emptyList()
        if (raw.isBlank()) return emptyList()
        return raw.split(';').mapNotNull { pair ->
            val t = pair.trim()
            val eq = t.indexOf('=')
            if (eq <= 0) return@mapNotNull null
            runCatching {
                Cookie.Builder().name(t.substring(0, eq)).value(t.substring(eq + 1))
                    .domain(url.host).build()
            }.getOrNull()
        }
    }
}

/**
 * Merges the jar's own cookies with the WebView's, deciding by AGE which copy
 * of a shared name is sent.
 *
 * Normally the locally-held one wins: it came off a response to one of our own
 * requests, so a fresh response cookie is never shadowed by a stale WebView
 * one. That is what carries a `cf_clearance` correctly and it stays the
 * default.
 *
 * It is backwards the moment the user signs in. A logged-out session cookie is
 * stamped by okhttp with no expiry, so it never ages out and would shadow the
 * logged-in one for the rest of the process. [webViewIsNewer] is the tiebreak:
 * the user has been in the visible WebView on THIS host since this host's
 * cookies were stored, so the WebView's copy is the more recent truth. A
 * response that arrives after that visit stores again and takes precedence
 * straight back.
 *
 * Both halves of that comparison are per host (see WebViewVisits), so a visit
 * to one source can never hand the WebView's copy the win on another.
 */
internal fun mergeCookies(
    own: List<Cookie>,
    fromWebView: List<Cookie>,
    webViewIsNewer: Boolean,
): List<Cookie> {
    if (webViewIsNewer) {
        val shadowed = fromWebView.map { it.name }.toSet()
        return own.filterNot { it.name in shadowed } + fromWebView
    }
    val have = own.map { it.name }.toSet()
    return own + fromWebView.filterNot { it.name in have }
}

/**
 * Dedicated OkHttp fetch used ONLY for the LNReader novel-plugin path.
 * The reason this exists at all: a plain OkHttpClient on Android rides the
 * platform TLS stack (Conscrypt/BoringSSL), which produces a Chrome-like
 * JA3/TLS fingerprint — the same one the real LNReader app (React Native ->
 * OkHttp) presents. dart:io/Dio's fingerprint is what gets 403'd by
 * Cloudflare's bot-fight on sources like webnovel.com, no header block fixes
 * that. So do NOT install a custom SSLSocketFactory/TrustManager here — a
 * bespoke one would throw away the exact stack this file exists to use.
 */
object NovelHttp {
    /**
     * The device's real WebView User-Agent, set once from MainActivity.
     *
     * Dart sends a fixed desktop-Chrome string, and Cloudflare cross-checks the
     * UA against the TLS fingerprint and client hints — a Windows Chrome UA
     * arriving on an Android BoringSSL handshake is an obvious mismatch, and
     * novelupdates.com answers it with `cf-mitigated: challenge`. The real
     * LNReader app sends the device's own UA (its persisted getUserAgent), so
     * its UA and its TLS agree. NetworkHelper already does exactly this for the
     * Mihon lane, for the same reason.
     *
     * Null until set (tests, or before MainActivity runs) — the caller's own
     * header is used then, which is the behaviour that existed before.
     */
    @Volatile
    var deviceUserAgent: String? = null

    /**
     * Application context for reading the WebView UA on first use. Reading it
     * starts the whole Chromium engine (about 1.5 s on an Android TV), so it is
     * no longer done on the main thread at app start; MainActivity only sets
     * this context and [resolvedUserAgent] fills [deviceUserAgent] lazily, on
     * the IO thread of the first novel request.
     */
    @Volatile
    var appContext: android.content.Context? = null

    /** [deviceUserAgent], reading it from WebView the first time it's needed.
     *  Null when it can't be read (WebView updating, tests). */
    private fun resolvedUserAgent(): String? {
        deviceUserAgent?.let { return it }
        val ctx = appContext ?: return null
        return runCatching {
            android.webkit.WebSettings.getDefaultUserAgent(ctx)
                .replace("; wv", "")
                .takeIf { it.isNotBlank() }
        }.getOrNull()?.also { deviceUserAgent = it }
    }
    // Built on first use, not at app boot — stays dormant unless a novel
    // source actually needs it.
    private val client: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .followRedirects(true)
            .followSslRedirects(true)
            // JUNI-SEC2: a network interceptor runs for the
            // initial request AND every redirect hop, before
            // the hop's body is read. The plugin chooses the
            // URL and reads the response, so private/loopback/
            // link-local targets are refused here even when a
            // public source redirects into the LAN.
            .addNetworkInterceptor { chain ->
                val host = chain.request().url.host
                if (isPrivateHostForNovelFetch(host)) {
                    throw IOException("Fetch blocked: non-public host")
                }
                chain.proceed(chain.request())
            }
            .cookieJar(InMemoryCookieJar())
            .connectTimeout(30, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .callTimeout(30, TimeUnit.SECONDS)
            .build()
    }

    /** What a novel fetch answers with. Response headers are carried because
     *  some plugins read a page count / content-type / token off them and
     *  throw without it. */
    data class Response(
        val status: Int,
        val body: String,
        val url: String,
        val headers: Map<String, String>,
        /** Cloudflare wants a human to pass a challenge. Dart surfaces this as
         *  the "Solve Cloudflare" prompt — without it a fresh install can never
         *  mint the cf_clearance that [InMemoryCookieJar.webViewCookies] then
         *  carries, and the source stays blocked forever. */
        val cloudflare: Boolean,
    )

    /** `cf-mitigated: challenge` is Cloudflare saying so outright; 403/503 from
     *  a cloudflare server is the older signal. The cloudflare server header is
     *  required either way, so a plain 403 from the site is never mistaken. */
    private fun looksLikeChallenge(status: Int, headers: okhttp3.Headers): Boolean {
        val server = headers["server"]?.lowercase().orEmpty()
        if (!server.contains("cloudflare")) return false
        if (headers["cf-mitigated"]?.lowercase() == "challenge") return true
        return status == 403 || status == 503
    }


    /** Runs the call off the calling thread. */
    suspend fun request(
        url: String,
        method: String,
        headers: Map<String, String>,
        body: String?,
    ): Response = withContext(Dispatchers.IO) {
        val verb = method.uppercase()
        val reqBody = when {
            body != null -> body.toRequestBody(null)
            // POST/PUT/PATCH require a body per OkHttp; GET/HEAD/DELETE must not.
            verb == "POST" || verb == "PUT" || verb == "PATCH" -> "".toRequestBody(null)
            else -> null
        }
        val requestBuilder = Request.Builder().url(url).method(verb, reqBody)
        headers.forEach { (k, v) -> requestBuilder.header(k, v) }
        // Override the caller's UA with the device's own, so it matches the TLS
        // stack this client rides. A plugin that deliberately sets its own UA is
        // left alone — only the generic default is replaced.
        resolvedUserAgent()?.let { ua ->
            val sent = headers.entries
                .firstOrNull { it.key.equals("User-Agent", ignoreCase = true) }?.value
            if (sent == null || sent.contains("Windows NT")) {
                requestBuilder.header("User-Agent", ua)
            }
        }

        client.newCall(requestBuilder.build()).execute().use { response ->
            val respBody = response.body?.string() ?: ""
            // A header can legitimately repeat (Set-Cookie); join the way HTTP
            // itself does so nothing is silently dropped.
            val respHeaders = response.headers.names().associateWith { name ->
                response.headers.values(name).joinToString(", ")
            }
            Response(
                response.code,
                respBody,
                response.request.url.toString(),
                respHeaders,
                looksLikeChallenge(response.code, response.headers),
            )
        }
    }
}

/**
 * JUNI-SEC2 literal private-host check, mirroring the Dart
 * `isPublicHost` boundary: loopback/LAN/link-local/reserved IP
 * literals (incl. IPv4-mapped IPv6), localhost/mDNS/intranet
 * suffixes and single-label names are private. OkHttp has
 * already canonicalised the host spelling. DNS is not pinned,
 * so rebinding is outside this literal check.
 */
internal fun isPrivateHostForNovelFetch(rawHost: String): Boolean {
    var name = rawHost.lowercase().trim()
    while (name.endsWith(".")) name = name.dropLast(1)
    if (name.isEmpty()) return true
    val suffixes = listOf(
        ".localhost", ".local", ".internal", ".home.arpa",
        ".lan", ".home", ".corp", ".intranet", ".localdomain",
        ".private",
    )
    if (name == "localhost" || suffixes.any { name.endsWith(it) }) return true
    if (!name.contains('.') && !name.contains(':')) return true
    if (name.contains(':')) {
        // IPv6 literal (OkHttp strips brackets). Loopback,
        // unspecified, link/site-local, unique-local, multicast,
        // documentation and IPv4-mapped private forms.
        val body = name.substringBefore('%')
        if (body == "::" || body == "::1") return true
        val mapped = Regex("^::ffff:(\\d+)\\.(\\d+)\\.(\\d+)\\.(\\d+)$")
            .matchEntire(body)
        if (mapped != null) {
            val o = mapped.groupValues.drop(1).map { it.toIntOrNull() ?: return true }
            return isPrivateIpv4ForNovelFetch(o)
        }
        val first = body.split(':').firstOrNull { it.isNotEmpty() }
            ?.toIntOrNull(16) ?: return true
        if (first in 0xfe80..0xfeff) return true
        if (first in 0xfc00..0xfdff) return true
        if (first >= 0xff00) return true
        if (body.startsWith("2001:db8:") || body == "2001:db8::") return true
        if (body.startsWith("64:ff9b:1:")) return true
        return false
    }
    val labels = name.split('.')
    val numericish = labels.all { it.matches(Regex("^(0x[0-9a-f]+|[0-9]+)$")) }
    if (!numericish) return false
    if (labels.size != 4) return true
    val octets = labels.map { part ->
        if (part.length > 1 && part.startsWith("0")) return true
        part.toIntOrNull()?.takeIf { it in 0..255 } ?: return true
    }
    return isPrivateIpv4ForNovelFetch(octets)
}

private fun isPrivateIpv4ForNovelFetch(o: List<Int>): Boolean {
    val a = o[0]
    val b = o[1]
    return a == 0 || a == 10 || a == 127 ||
        (a == 100 && b in 64..127) ||
        (a == 169 && b == 254) ||
        (a == 172 && b in 16..31) ||
        (a == 192 && (b == 0 || b == 168)) ||
        (a == 198 && (b == 18 || b == 19 || b == 51)) ||
        (a == 203 && b == 0) ||
        a >= 224
}
