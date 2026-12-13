package eu.kanade.tachiyomi.source

import eu.kanade.tachiyomi.source.model.Page

/**
 * Novel extension contract (Tsundoku / NovelSourcery, ronde 53).
 * FQCN and member shape match the upstream source-api stub:
 * a novel source is a [Source] whose [Source.getPageList] returns a
 * single [Page] for the chapter, and [fetchPageText] returns that
 * chapter's HTML text. The host sanitises the HTML before reading.
 */
interface NovelSource {
    val isNovelSource: Boolean
        get() = true

    suspend fun fetchPageText(page: Page): String
}
