package ireader.core.source

import io.ktor.client.HttpClient
import io.ktor.client.request.HttpRequestBuilder
import io.ktor.client.request.get
import io.ktor.client.request.url
import io.ktor.client.statement.bodyAsText
import ireader.core.source.model.MangaInfo
import ireader.core.source.model.Page

/**
 * Host-vendored IReader HTTP source base (ronde 54).
 *
 * The generated extension class extends the author's source,
 * which extends this; the host supplies [Dependencies] (Ktor
 * clients + namespaced preferences) at construction.
 */
abstract class HttpSource(
    val deps: Dependencies? = null,
) : CatalogSource {

    abstract val baseUrl: String
    abstract override val name: String
    abstract override val lang: String

    open val versionId: Int = 1

    /**
     * Stable source id derived from name/lang/versionId, matching
     * the upstream derivation. The host never recomputes identity
     * from this alone: index, manifest and instance ids must agree
     * before a source is listed.
     */
    override val id: Long by lazy {
        val key = "${name.lowercase()}/$lang/$versionId"
        var hash = 0L
        for (c in key) {
            hash = 31 * hash + c.code
        }
        hash and Long.MAX_VALUE
    }

    val client: HttpClient
        get() = deps?.httpClients?.default
            ?: error("IReader source constructed without Dependencies")

    val cloudflareClient: HttpClient
        get() = deps?.httpClients?.cloudflareClient ?: client

    /** Resolves a possibly-relative key against [baseUrl]. */
    open fun resolveUrl(key: String): String = when {
        key.startsWith("http://") || key.startsWith("https://") -> key
        key.startsWith("/") -> baseUrl.trimEnd('/') + key
        else -> baseUrl.trimEnd('/') + "/" + key
    }

    open suspend fun getPage(page: Page.PageUrl): Page.PageComplete =
        Page.Text(client.get(resolveUrl(page.url)).bodyAsText())

    open fun getImageRequest(
        page: Page.ImageUrl,
    ): Pair<HttpClient, HttpRequestBuilder> =
        client to HttpRequestBuilder().apply { url(page.url) }

    open fun getCoverRequest(
        manga: MangaInfo,
    ): Pair<HttpClient, HttpRequestBuilder> =
        client to HttpRequestBuilder().apply { url(resolveUrl(manga.cover)) }

    open fun getCapabilities(): List<String> = emptyList()

    open fun isAvailable(): Boolean = true
}
