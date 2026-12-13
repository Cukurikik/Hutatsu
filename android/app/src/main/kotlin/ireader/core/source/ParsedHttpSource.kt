package ireader.core.source

import com.fleeksoft.ksoup.nodes.Document
import com.fleeksoft.ksoup.nodes.Element
import io.ktor.client.request.HttpRequestBuilder
import io.ktor.client.request.request
import io.ktor.client.request.url
import ireader.core.http.asJsoup
import ireader.core.source.model.ChapterInfo
import ireader.core.source.model.CommandList
import ireader.core.source.model.MangaInfo
import ireader.core.source.model.Page

/**
 * Host-vendored IReader parsed-HTML source base (ronde 54),
 * Ksoup-based like upstream. Subclasses supply selectors/parsers;
 * request builders are overridable per stage.
 */
abstract class ParsedHttpSource(
    deps: Dependencies,
) : HttpSource(deps) {

    abstract fun detailParse(document: Document): MangaInfo

    abstract fun chaptersSelector(): String

    abstract fun chapterFromElement(element: Element): ChapterInfo

    abstract fun pageContentParse(document: Document): List<String>

    open fun detailRequest(manga: MangaInfo): HttpRequestBuilder =
        HttpRequestBuilder().apply { url(resolveUrl(manga.key)) }

    open fun chaptersRequest(manga: MangaInfo): HttpRequestBuilder =
        HttpRequestBuilder().apply { url(resolveUrl(manga.key)) }

    open fun pageRequest(chapter: ChapterInfo): HttpRequestBuilder =
        HttpRequestBuilder().apply { url(resolveUrl(chapter.key)) }

    override suspend fun getMangaDetails(
        manga: MangaInfo,
        commands: CommandList,
    ): MangaInfo {
        val document = client.request(detailRequest(manga)).asJsoup()
        val parsed = detailParse(document)
        return parsed.copy(
            key = parsed.key.ifEmpty { manga.key },
            title = parsed.title.ifEmpty { manga.title },
            cover = parsed.cover.ifEmpty { manga.cover },
        )
    }

    override suspend fun getChapterList(
        manga: MangaInfo,
        commands: CommandList,
    ): List<ChapterInfo> {
        val document = client.request(chaptersRequest(manga)).asJsoup()
        return document.select(chaptersSelector()).map(::chapterFromElement)
    }

    open suspend fun getContents(chapter: ChapterInfo): List<String> {
        val document = client.request(pageRequest(chapter)).asJsoup()
        return pageContentParse(document)
    }

    override suspend fun getPageList(
        chapter: ChapterInfo,
        commands: CommandList,
    ): List<Page> = getContents(chapter).map { Page.Text(it) }
}
