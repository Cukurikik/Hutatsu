package com.hutatsu.app.ireader

import android.content.Context
import android.content.SharedPreferences
import android.webkit.CookieManager
import io.ktor.client.HttpClient
import io.ktor.client.engine.okhttp.OkHttp
import io.ktor.client.plugins.HttpTimeout
import io.ktor.client.plugins.UserAgent
import io.ktor.client.plugins.contentnegotiation.ContentNegotiation
import io.ktor.serialization.kotlinx.json.json
import ireader.core.http.BrowserEngine
import ireader.core.http.DEFAULT_USER_AGENT
import ireader.core.http.HttpClientsInterface
import ireader.core.prefs.Preference
import ireader.core.prefs.PreferenceStore
import kotlinx.serialization.json.Json
import okhttp3.Cookie
import okhttp3.CookieJar
import okhttp3.HttpUrl

/**
 * Host services for IReader extensions (ronde 54): Ktor clients on
 * the OkHttp engine the app already ships, sharing the WebView
 * cookie store so a Cloudflare solve in the app's WebView carries
 * over, plus a per-package preference namespace.
 */
class IReaderHttpClients : HttpClientsInterface {
    private val cookieJar = object : CookieJar {
        override fun loadForRequest(url: HttpUrl): List<Cookie> {
            val raw = CookieManager.getInstance().getCookie(url.toString())
                ?: return emptyList()
            return raw.split(";").mapNotNull { part ->
                Cookie.parse(url, part.trim())
            }
        }

        override fun saveFromResponse(url: HttpUrl, cookies: List<Cookie>) {
            val manager = CookieManager.getInstance()
            cookies.forEach { manager.setCookie(url.toString(), it.toString()) }
            manager.flush()
        }
    }

    private fun buildClient(): HttpClient = HttpClient(OkHttp) {
        engine {
            config {
                cookieJar(cookieJar)
            }
        }
        install(ContentNegotiation) {
            json(Json { ignoreUnknownKeys = true })
        }
        install(HttpTimeout) {
            requestTimeoutMillis = 30_000
            connectTimeoutMillis = 15_000
            socketTimeoutMillis = 30_000
        }
        install(UserAgent) {
            agent = DEFAULT_USER_AGENT
        }
        expectSuccess = false
    }

    override val default: HttpClient by lazy { buildClient() }
    override val cloudflareClient: HttpClient by lazy { buildClient() }
    override val browser: BrowserEngine = object : BrowserEngine {
        override suspend fun load(url: String): String =
            throw UnsupportedOperationException(
                "IReader BrowserEngine is not provided by this host; " +
                    "use the in-app Cloudflare WebView flow.",
            )
    }
}

/** SharedPreferences-backed store, one file per extension package. */
class IReaderPreferenceStore(
    context: Context,
    pkg: String,
) : PreferenceStore {
    private val prefs: SharedPreferences = context.getSharedPreferences(
        "ireader_prefs_$pkg",
        Context.MODE_PRIVATE,
    )

    private fun <T> pref(
        key: String,
        defaultValue: T,
        read: (SharedPreferences, String, T) -> T,
        write: (SharedPreferences.Editor, String, T) -> Unit,
    ): Preference<T> = Preference(
        key = key,
        defaultValue = defaultValue,
        getter = { read(prefs, key, defaultValue) },
        setter = { value ->
            prefs.edit().also { write(it, key, value) }.apply()
        },
        deleter = { prefs.edit().remove(key).apply() },
    )

    override fun getString(key: String, defaultValue: String) =
        pref(key, defaultValue,
            { p, k, d -> p.getString(k, d) ?: d },
            { e, k, v -> e.putString(k, v) })

    override fun getLong(key: String, defaultValue: Long) =
        pref(key, defaultValue,
            { p, k, d -> p.getLong(k, d) },
            { e, k, v -> e.putLong(k, v) })

    override fun getInt(key: String, defaultValue: Int) =
        pref(key, defaultValue,
            { p, k, d -> p.getInt(k, d) },
            { e, k, v -> e.putInt(k, v) })

    override fun getFloat(key: String, defaultValue: Float) =
        pref(key, defaultValue,
            { p, k, d -> p.getFloat(k, d) },
            { e, k, v -> e.putFloat(k, v) })

    override fun getBoolean(key: String, defaultValue: Boolean) =
        pref(key, defaultValue,
            { p, k, d -> p.getBoolean(k, d) },
            { e, k, v -> e.putBoolean(k, v) })

    override fun getStringSet(key: String, defaultValue: Set<String>) =
        pref(key, defaultValue,
            { p, k, d -> p.getStringSet(k, d) ?: d },
            { e, k, v -> e.putStringSet(k, v) })

    override fun <E : Enum<E>> getEnum(
        key: String,
        defaultValue: E,
    ): Preference<E> = pref(
        key,
        defaultValue,
        { p, k, d ->
            val raw = p.getString(k, null)
            d.javaClass.enumConstants?.firstOrNull { it.name == raw } ?: d
        },
        { e, k, v -> e.putString(k, v.name) },
    )
}
