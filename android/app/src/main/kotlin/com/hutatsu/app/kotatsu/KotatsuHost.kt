package com.hutatsu.app.kotatsu

import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.os.Handler
import android.os.Looper
import android.webkit.CookieManager
import android.webkit.WebResourceRequest
import android.webkit.WebResourceResponse
import android.webkit.WebView
import android.webkit.WebViewClient
import com.hutatsu.app.mihon.SourceWebViewActivity
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.HttpUrl
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.ResponseBody.Companion.toResponseBody
import org.koitharu.kotatsu.parsers.MangaLoaderContext
import org.koitharu.kotatsu.parsers.MangaParser
import org.koitharu.kotatsu.parsers.bitmap.Bitmap
import org.koitharu.kotatsu.parsers.bitmap.Rect
import org.koitharu.kotatsu.parsers.config.ConfigKey
import org.koitharu.kotatsu.parsers.config.MangaSourceConfig
import org.koitharu.kotatsu.parsers.model.MangaSource
import org.koitharu.kotatsu.parsers.network.UserAgents
import org.koitharu.kotatsu.parsers.util.LinkResolver
import org.koitharu.kotatsu.parsers.webview.InterceptedRequest
import java.io.ByteArrayOutputStream
import java.util.Locale
import java.util.concurrent.TimeUnit
import kotlin.coroutines.resume

/**
 * Host services for Kotatsu classic plugin parsers (ronde 57):
 * OkHttp sharing the WebView cookie store (a Cloudflare solve in
 * the app WebView carries over), per-artifact+source config in
 * SharedPreferences, headless WebView JS evaluation and URL
 * capture, the visible browser action for captcha/login, and
 * bitmap redraw for descrambled images. What this host cannot
 * provide fails honestly per source instead of crashing:
 * request interception with a predicate script is not offered.
 */
class KotatsuHostContext(
    private val appContext: Context,
    private val artifactKey: String,
    private val parserFactory: (MangaSource) -> MangaParser,
    private val sourcesProvider: () -> List<MangaSource> = { emptyList() },
) : MangaLoaderContext() {

    override val cookieJar: CookieJar = object : CookieJar {
        override fun loadForRequest(url: HttpUrl): List<Cookie> {
            val raw = CookieManager.getInstance().getCookie(url.toString())
                ?: return emptyList()
            return raw.split(";").mapNotNull { Cookie.parse(url, it.trim()) }
        }

        override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
            val manager = CookieManager.getInstance()
            cookies.forEach { manager.setCookie(url.toString(), it.toString()) }
            manager.flush()
        }
    }

    override val httpClient: OkHttpClient by lazy {
        OkHttpClient.Builder()
            .cookieJar(cookieJar)
            .connectTimeout(15, TimeUnit.SECONDS)
            .readTimeout(30, TimeUnit.SECONDS)
            .writeTimeout(30, TimeUnit.SECONDS)
            .addInterceptor { chain ->
                val request = chain.request()
                if (request.header("User-Agent") != null) {
                    chain.proceed(request)
                } else {
                    chain.proceed(
                        request.newBuilder()
                            .header("User-Agent", getDefaultUserAgent())
                            .build(),
                    )
                }
            }
            .build()
    }

    override fun newParserInstance(source: MangaSource): MangaParser =
        parserFactory(source)

    override fun newLinkResolver(link: HttpUrl): LinkResolver =
        object : LinkResolver {
            override val link: HttpUrl = link

            override suspend fun getSource(): MangaSource? {
                val host = link.host.lowercase()
                return sourcesProvider().firstOrNull { source ->
                    runCatching {
                        val parser = parserFactory(source)
                        host == parser.domain.lowercase() ||
                            host.endsWith("." + parser.domain.lowercase())
                    }.getOrDefault(false)
                }
            }

            override suspend fun getManga() =
                getSource()?.let { source ->
                    parserFactory(source).resolveLink(this, link)
                }
        }

    override fun getPreferredLocales(): List<Locale> =
        listOf(Locale.getDefault(), Locale.ENGLISH)

    override fun getDefaultUserAgent(): String = UserAgents.CHROME_MOBILE

    override fun getConfig(source: MangaSource): MangaSourceConfig =
        KotatsuSourceConfig(appContext, artifactKey, source.name)

    @Deprecated("Provide a base url")
    override suspend fun evaluateJs(script: String): String? =
        evaluateJs("about:blank", script, 15_000L)

    override suspend fun evaluateJs(
        baseUrl: String,
        script: String,
        timeout: Long,
    ): String? = withTimeoutOrNull(timeout.coerceIn(1_000L, 60_000L)) {
        suspendCancellableCoroutine { cont ->
            Handler(Looper.getMainLooper()).post {
                val webView = WebView(appContext)
                webView.settings.javaScriptEnabled = true
                webView.settings.domStorageEnabled = true
                webView.settings.userAgentString = getDefaultUserAgent()
                var done = false
                fun finish(value: String?) {
                    if (done) return
                    done = true
                    webView.stopLoading()
                    webView.destroy()
                    if (cont.isActive) cont.resume(value)
                }
                webView.webViewClient = object : WebViewClient() {
                    override fun onPageFinished(view: WebView, url: String) {
                        view.evaluateJavascript(script) { result ->
                            finish(
                                result?.trim()
                                    ?.removeSurrounding("\"")
                                    ?.takeIf { it != "null" },
                            )
                        }
                    }
                }
                cont.invokeOnCancellation {
                    Handler(Looper.getMainLooper()).post {
                        webView.stopLoading()
                        webView.destroy()
                    }
                }
                if (baseUrl.startsWith("http")) {
                    webView.loadUrl(baseUrl)
                } else {
                    webView.loadDataWithBaseURL(
                        "https://localhost/",
                        "<html><body></body></html>",
                        "text/html",
                        "utf-8",
                        null,
                    )
                }
            }
        }
    }

    override fun requestBrowserAction(parser: MangaParser, url: String): Nothing {
        // Open the app's visible WebView so the user can solve
        // the captcha/login; the parser call itself cannot wait
        // for it, so it fails honestly and a retry after solving
        // reuses the shared cookies.
        runCatching {
            val intent = SourceWebViewActivity.intentFor(
                appContext,
                url,
                stayOpen = false,
            ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            appContext.startActivity(intent)
        }
        throw UnsupportedOperationException(
            "Browser action required: $url",
        )
    }

    override suspend fun interceptWebViewRequests(
        url: String,
        interceptorScript: String,
        timeout: Long,
    ): List<InterceptedRequest> {
        throw UnsupportedOperationException(
            "WebView request interception is not available in this host",
        )
    }

    override suspend fun captureWebViewUrls(
        pageUrl: String,
        urlPattern: Regex,
        timeout: Long,
    ): List<String> {
        val captured = mutableListOf<String>()
        withTimeoutOrNull(timeout.coerceIn(1_000L, 60_000L)) {
            suspendCancellableCoroutine<Unit> { cont ->
                Handler(Looper.getMainLooper()).post {
                    val webView = WebView(appContext)
                    webView.settings.javaScriptEnabled = true
                    webView.settings.domStorageEnabled = true
                    webView.settings.userAgentString = getDefaultUserAgent()
                    var done = false
                    fun finish() {
                        if (done) return
                        done = true
                        webView.stopLoading()
                        webView.destroy()
                        if (cont.isActive) cont.resume(Unit)
                    }
                    webView.webViewClient = object : WebViewClient() {
                        override fun shouldInterceptRequest(
                            view: WebView,
                            request: WebResourceRequest,
                        ): WebResourceResponse? {
                            val u = request.url.toString()
                            if (urlPattern.containsMatchIn(u)) {
                                synchronized(captured) { captured.add(u) }
                            }
                            return null
                        }

                        override fun onPageFinished(view: WebView, url: String) {
                            Handler(Looper.getMainLooper())
                                .postDelayed({ finish() }, 2_000L)
                        }
                    }
                    cont.invokeOnCancellation {
                        Handler(Looper.getMainLooper()).post {
                            webView.stopLoading()
                            webView.destroy()
                        }
                    }
                    webView.loadUrl(pageUrl)
                }
            }
        }
        return synchronized(captured) { captured.distinct() }
    }

    override fun createBitmap(width: Int, height: Int): Bitmap =
        KotatsuBitmap(
            android.graphics.Bitmap.createBitmap(
                width.coerceAtLeast(1),
                height.coerceAtLeast(1),
                android.graphics.Bitmap.Config.ARGB_8888,
            ),
        )

    override fun redrawImageResponse(
        response: Response,
        redraw: (image: Bitmap) -> Bitmap,
    ): Response {
        val bytes = response.body?.bytes()
            ?: return response
        val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
            ?: return response.newBuilder()
                .body(bytes.toResponseBody(response.body?.contentType()))
                .build()
        val result = redraw(KotatsuBitmap(decoded)) as? KotatsuBitmap
            ?: return response.newBuilder()
                .body(bytes.toResponseBody(response.body?.contentType()))
                .build()
        val out = ByteArrayOutputStream()
        result.bitmap.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, out)
        return response.newBuilder()
            .body(out.toByteArray().toResponseBody("image/png".toMediaType()))
            .build()
    }
}

class KotatsuBitmap(val bitmap: android.graphics.Bitmap) : Bitmap {
    override val width: Int get() = bitmap.width
    override val height: Int get() = bitmap.height

    override fun drawBitmap(sourceBitmap: Bitmap, src: Rect, dst: Rect) {
        val source = (sourceBitmap as? KotatsuBitmap)?.bitmap ?: return
        Canvas(bitmap).drawBitmap(
            source,
            android.graphics.Rect(src.left, src.top, src.right, src.bottom),
            RectF(
                dst.left.toFloat(),
                dst.top.toFloat(),
                dst.right.toFloat(),
                dst.bottom.toFloat(),
            ),
            Paint(Paint.FILTER_BITMAP_FLAG),
        )
    }
}

/**
 * Per-artifact+source config. Keys are the parser's own
 * [ConfigKey]s; values persist in a namespaced preferences
 * file, defaults come from the key itself. Nothing here is
 * backed up or logged.
 */
class KotatsuSourceConfig(
    context: Context,
    artifactKey: String,
    sourceName: String,
) : MangaSourceConfig {
    private val prefs = context.getSharedPreferences(
        "kotatsu_prefs_${artifactKey}_$sourceName",
        Context.MODE_PRIVATE,
    )

    @Suppress("UNCHECKED_CAST")
    override fun <T> get(key: ConfigKey<T>): T {
        val stored: Any? = when (key) {
            is ConfigKey.Domain ->
                prefs.getString(key.key, null) ?: key.defaultValue
            is ConfigKey.UserAgent ->
                prefs.getString(key.key, null) ?: key.defaultValue
            is ConfigKey.PreferredImageServer ->
                prefs.getString(key.key, null) ?: key.defaultValue
            is ConfigKey.ShowSuspiciousContent ->
                if (prefs.contains(key.key)) {
                    prefs.getBoolean(key.key, key.defaultValue)
                } else {
                    key.defaultValue
                }
            is ConfigKey.SplitByTranslations ->
                if (prefs.contains(key.key)) {
                    prefs.getBoolean(key.key, key.defaultValue)
                } else {
                    key.defaultValue
                }
            is ConfigKey.DisableUpdateChecking ->
                prefs.getBoolean(key.key, key.defaultValue)
            is ConfigKey.InterceptCloudflare ->
                prefs.getBoolean(key.key, key.defaultValue)
        }
        return stored as T
    }

    fun write(key: String, value: Any?): Boolean {
        val editor = prefs.edit()
        when (value) {
            is Boolean -> editor.putBoolean(key, value)
            is String -> editor.putString(key, value)
            null -> editor.remove(key)
            else -> return false
        }
        editor.apply()
        return true
    }

    fun readRaw(key: String): Any? = prefs.all[key]
}
