package ireader.core.http

import com.fleeksoft.ksoup.Ksoup
import com.fleeksoft.ksoup.nodes.Document
import io.ktor.client.HttpClient
import io.ktor.client.statement.HttpResponse
import io.ktor.client.statement.bodyAsText

/** Host-vendored IReader HTTP surface (ronde 54). */
const val DEFAULT_USER_AGENT: String =
    "Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 " +
        "(KHTML, like Gecko) Chrome/120.0.0.0 Mobile Safari/537.36"

/**
 * A browser engine a source may ask for when plain HTTP is not
 * enough. The host implementation is deliberately minimal; a
 * source that needs a real WebView solve goes through the app's
 * Cloudflare WebView flow instead.
 */
interface BrowserEngine {
    suspend fun load(url: String): String
}

interface HttpClientsInterface {
    val default: HttpClient
    val cloudflareClient: HttpClient
    val browser: BrowserEngine
}

/** Parses this response body as an HTML document (Ksoup). */
suspend fun HttpResponse.asJsoup(): Document =
    Ksoup.parse(bodyAsText())

/** Parses this HTML string as a document (Ksoup). */
fun String.asJsoup(baseUri: String = ""): Document =
    if (baseUri.isEmpty()) Ksoup.parse(this) else Ksoup.parse(this, baseUri)
