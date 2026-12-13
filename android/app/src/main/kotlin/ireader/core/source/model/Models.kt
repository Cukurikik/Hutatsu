package ireader.core.source.model

/**
 * Host-vendored IReader source-api model surface (ronde 54).
 *
 * Extensions are compiled against `ireader.core.source` as
 * compileOnly, so the host must provide these exact packages and
 * shapes at runtime. Field order follows the upstream model
 * declarations read during ronde-54 preparation. This is a
 * compatibility surface, not a claim of full upstream parity:
 * members no extension in the official index is proven to need
 * are kept minimal, and the DEX trust gate (not this surface) is
 * what decides whether extension code may load at all.
 */
data class MangaInfo(
    val key: String = "",
    val title: String = "",
    val artist: String = "",
    val author: String = "",
    val description: String = "",
    val genres: List<String> = emptyList(),
    val status: Long = 0L,
    val cover: String = "",
) {
    companion object {
        const val UNKNOWN: Long = 0L
        const val ONGOING: Long = 1L
        const val COMPLETED: Long = 2L
        const val LICENSED: Long = 3L
        const val PUBLISHING_FINISHED: Long = 4L
        const val CANCELLED: Long = 5L
        const val ON_HIATUS: Long = 6L
    }
}

data class ChapterInfo(
    val key: String = "",
    val name: String = "",
    val dateUpload: Long = 0L,
    val number: Float = -1f,
    val scanlator: String = "",
    val type: Long = NOVEL,
) {
    companion object {
        const val MIX: Long = 0L
        const val NOVEL: Long = 1L
        const val MUSIC: Long = 2L
        const val MANGA: Long = 3L
        const val MOVIE: Long = 4L
    }
}

data class MangasPageInfo(
    val mangas: List<MangaInfo> = emptyList(),
    val hasNextPage: Boolean = false,
)

/** A named catalogue listing (popular/latest/…) a source offers. */
open class Listing(val name: String) {
    override fun toString(): String = name
    override fun equals(other: Any?): Boolean =
        other is Listing && other.name == name
    override fun hashCode(): Int = name.hashCode()
}

/**
 * One page of chapter content. [PageUrl] still needs resolving
 * through the source; [PageComplete] variants carry content.
 * Hutatsu's novel path renders [Text] only and errors honestly
 * on the rest (ronde 54).
 */
sealed interface Page {
    sealed interface PageComplete : Page

    data class PageUrl(val url: String) : Page
    data class Text(val text: String) : PageComplete
    data class ImageUrl(val url: String) : PageComplete
    data class ImageBase64(val data: String) : PageComplete
    data class MovieUrl(val url: String) : PageComplete
    data class Subtitle(
        val url: String,
        val language: String = "",
        val name: String = "",
    ) : PageComplete
}

typealias FilterList = List<Filter<*>>
typealias CommandList = List<Command<*>>

/** Catalogue filter; [state] is mutated by the host UI selection. */
sealed class Filter<T>(val name: String, var state: T) {
    class Title(name: String = "Title", state: String = "") :
        Filter<String>(name, state)
    class Note(name: String) : Filter<Unit>(name, Unit)
    class Select(
        name: String,
        val options: Array<String>,
        state: Int = 0,
    ) : Filter<Int>(name, state)
    class Text(name: String, state: String = "") :
        Filter<String>(name, state)
    class Check(name: String, state: Boolean = false) :
        Filter<Boolean>(name, state)
    class Group(
        name: String,
        state: List<Filter<*>> = emptyList(),
    ) : Filter<List<Filter<*>>>(name, state)
    class Sort(
        name: String,
        val options: Array<String>,
        state: Selection? = null,
    ) : Filter<Sort.Selection?>(name, state) {
        data class Selection(val index: Int, val ascending: Boolean = true)
    }
}

/** A per-call command a source accepts for detail/chapter/page. */
open class Command<T>(val name: String, var state: T) {
    class Chapter<T>(name: String, state: T) : Command<T>(name, state)
    class Content<T>(name: String, state: T) : Command<T>(name, state)
}
