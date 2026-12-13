package ireader.core.source

import ireader.core.http.HttpClientsInterface
import ireader.core.prefs.PreferenceStore
import ireader.core.source.model.ChapterInfo
import ireader.core.source.model.CommandList
import ireader.core.source.model.FilterList
import ireader.core.source.model.Listing
import ireader.core.source.model.MangaInfo
import ireader.core.source.model.MangasPageInfo
import ireader.core.source.model.Page

/**
 * Host-vendored IReader source contract (ronde 54). See Models.kt
 * for the compatibility-surface caveat.
 */
interface Source {
    val id: Long
    val name: String
    val lang: String

    suspend fun getMangaDetails(
        manga: MangaInfo,
        commands: CommandList = emptyList(),
    ): MangaInfo

    suspend fun getChapterList(
        manga: MangaInfo,
        commands: CommandList = emptyList(),
    ): List<ChapterInfo>

    suspend fun getPageList(
        chapter: ChapterInfo,
        commands: CommandList = emptyList(),
    ): List<Page>

    suspend fun getRecommendations(manga: MangaInfo): List<MangaInfo> =
        emptyList()

    val supportsPaginatedChapters: Boolean
        get() = false

    suspend fun getChapterListPaged(
        manga: MangaInfo,
        page: Int,
    ): List<ChapterInfo> = getChapterList(manga)

    suspend fun getChapterPageCount(manga: MangaInfo): Int = 1
}

interface CatalogSource : Source {
    /** Content type; novel by default. Not a trust signal. */
    val type: Long
        get() = TYPE_NOVEL

    suspend fun getMangaList(sort: Listing?, page: Int): MangasPageInfo

    suspend fun getMangaList(
        filters: FilterList,
        page: Int,
    ): MangasPageInfo

    fun getListings(): List<Listing> = emptyList()

    fun getFilters(): FilterList = emptyList()

    fun getCommands(): CommandList = emptyList()

    companion object {
        const val TYPE_NOVEL: Long = 0L
        const val TYPE_MANGA: Long = 1L
        const val TYPE_MOVIE: Long = 2L
    }
}

/**
 * Host services handed to every extension instance. The generated
 * `tachiyomix.extension.Extension` constructor takes exactly this.
 * Preferences are namespaced per extension package by the host;
 * there is no settings-activity contract in this ecosystem.
 */
class Dependencies(
    val httpClients: HttpClientsInterface,
    val preferences: PreferenceStore,
)
