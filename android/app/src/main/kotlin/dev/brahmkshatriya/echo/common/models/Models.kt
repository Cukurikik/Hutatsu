package dev.brahmkshatriya.echo.common.models

import kotlinx.serialization.ExperimentalSerializationApi
import kotlinx.serialization.Serializable
import kotlinx.serialization.Transient
import kotlinx.serialization.json.JsonClassDiscriminator
import java.io.InputStream
import java.text.DateFormat
import java.util.Calendar
import java.util.Locale
import kotlin.io.encoding.Base64
import kotlin.io.encoding.ExperimentalEncodingApi

// Hutatsu's own implementation of the Echo extension API
// surface (ronde 59), written from the published contract so
// third-party Echo DEX extensions can link against the host.
// Signatures match the contract; bodies are Hutatsu's.

enum class ExtensionType(val feature: String) {
    MUSIC("music"),
    TRACKER("tracker"),
    LYRICS("lyrics"),
    MISC("misc")
}

enum class ImportType { BuiltIn, App, File }

enum class NetworkConnection { NotConnected, Metered, Unmetered }

@Serializable
data class Metadata(
    val className: String,
    val path: String,
    val importType: ImportType,
    val type: ExtensionType,
    val id: String,
    val name: String,
    val version: String,
    val description: String,
    val author: String,
    val authorUrl: String? = null,
    val icon: ImageHolder? = null,
    val repoUrl: String? = null,
    val updateUrl: String? = null,
    val preservedPackages: List<String> = listOf(),
    val isEnabled: Boolean = true
)

@OptIn(ExperimentalEncodingApi::class)
@Serializable
data class NetworkRequest(
    val url: String,
    val headers: Map<String, String> = emptyMap(),
    val method: Method = Method.GET,
    val bodyBase64: String? = null
) {
    enum class Method { GET, POST, PUT, DELETE, PATCH, HEAD, OPTIONS, TRACE, CONNECT }

    val body: ByteArray? by lazy { bodyBase64?.let { Base64.decode(it) } }
    val lowerCaseHeaders: Map<String, String> by lazy {
        headers.mapKeys { it.key.lowercase() }
    }

    constructor(
        method: Method,
        url: String,
        headers: Map<String, String> = emptyMap(),
        body: ByteArray? = null
    ) : this(url, headers, method, body?.let { Base64.encode(it) })

    companion object {
        fun String.toGetRequest(
            headers: Map<String, String> = emptyMap()
        ): NetworkRequest = NetworkRequest(this, headers)
    }
}

@Serializable
sealed class ImageHolder {
    abstract val crop: Boolean

    @Serializable
    data class NetworkRequestImageHolder(
        val request: NetworkRequest,
        override val crop: Boolean
    ) : ImageHolder()

    @Serializable
    data class ResourceUriImageHolder(
        val uri: String,
        override val crop: Boolean
    ) : ImageHolder()

    @Serializable
    data class ResourceIdImageHolder(
        val resId: Int,
        override val crop: Boolean
    ) : ImageHolder()

    @Serializable
    data class HexColorImageHolder(val hex: String) : ImageHolder() {
        init {
            require(Regex("^#([A-Fa-f0-9]{6}|[A-Fa-f0-9]{8})$").matches(hex)) {
                "Invalid hex color format"
            }
        }
        override val crop: Boolean = false
    }

    companion object {
        fun String.toImageHolder(
            headers: Map<String, String> = mapOf(),
            crop: Boolean = false
        ): NetworkRequestImageHolder = NetworkRequestImageHolder(
            NetworkRequest(this, headers), crop
        )

        fun String.toResourceUriImageHolder(
            crop: Boolean = false
        ): ResourceUriImageHolder = ResourceUriImageHolder(this, crop)

        fun Int.toResourceImageHolder(
            crop: Boolean = false
        ): ResourceIdImageHolder = ResourceIdImageHolder(this, crop)

        fun String.toHexColorImageHolder(): HexColorImageHolder =
            HexColorImageHolder(this)
    }
}

@Serializable
data class Date(val epochTimeMs: Long) : Comparable<Date> {
    val calendar: Calendar by lazy {
        Calendar.getInstance().apply { timeInMillis = epochTimeMs }
    }
    val date: java.util.Date by lazy { calendar.time }

    constructor(year: Int, month: Int? = null, day: Int? = null) : this(
        Calendar.getInstance().apply {
            set(year, (month ?: 1) - 1, day ?: 1)
        }.timeInMillis
    )

    val year: Int by lazy { calendar.get(Calendar.YEAR) }
    val month: Int? by lazy {
        val first = calendar.get(Calendar.MONTH) == Calendar.JANUARY &&
            calendar.get(Calendar.DAY_OF_MONTH) == 1
        if (first) null else calendar.get(Calendar.MONTH) + 1
    }
    val day: Int? by lazy {
        if (calendar.get(Calendar.DAY_OF_MONTH) == 1) null
        else calendar.get(Calendar.DAY_OF_MONTH)
    }

    override fun compareTo(other: Date): Int = date.compareTo(other.date)

    override fun toString(): String =
        if (month == null || day == null) year.toString()
        else DateFormat.getDateInstance(DateFormat.SHORT, Locale.getDefault())
            .format(date)

    companion object {
        fun Int.toYearDate(): Date = Date(this)
    }
}

@OptIn(ExperimentalSerializationApi::class)
@JsonClassDiscriminator("mediaItemType")
@Serializable
sealed interface EchoMediaItem {
    val id: String
    val title: String
    val cover: ImageHolder?
    val description: String?
    val background: ImageHolder?
    val subtitle: String?
    val extras: Map<String, String>
    val isRadioSupported: Boolean
    val isFollowable: Boolean
    val isSaveable: Boolean
    val isLikeable: Boolean
    val isHideable: Boolean
    val isShareable: Boolean
    val isExplicit: Boolean get() = false
    val isPrivate: Boolean get() = false
    val subtitleWithOutE: String?
    val subtitleWithE: String?
        get() = buildString {
            if (isExplicit) append("\uD83C\uDD74 ")
            append(subtitleWithOutE ?: "")
        }.trim().ifBlank { null }

    @Serializable
    sealed interface Lists : EchoMediaItem {
        val artists: List<Artist>
        val trackCount: Long?
        val duration: Long? get() = null
        val date: Date? get() = null
        val label: String? get() = null
        val type: Album.Type? get() = null
        override val subtitleWithOutE: String?
            get() = subtitle ?: artists.joinToString(", ") { it.name }
                .trim().ifBlank { null }
    }

    fun sameAs(other: EchoMediaItem): Boolean =
        this::class == other::class && id == other.id

    fun toShelf(): Shelf.Item = Shelf.Item(this)

    fun copyMediaItem(
        id: String = this.id,
        title: String = this.title,
        cover: ImageHolder? = this.cover,
        description: String? = this.description,
        subtitle: String? = this.subtitle,
        extras: Map<String, String> = this.extras,
        isRadioSupported: Boolean = this.isRadioSupported,
        isFollowable: Boolean = this.isFollowable,
        isSaveable: Boolean = this.isSaveable
    ): EchoMediaItem = when (this) {
        is Artist -> copy(
            id = id, name = title, cover = cover, bio = description,
            subtitle = subtitle, extras = extras,
            isRadioSupported = isRadioSupported,
            isFollowable = isFollowable, isSaveable = isSaveable
        )
        is Album -> copy(
            id = id, title = title, cover = cover,
            description = description, subtitle = subtitle,
            extras = extras, isRadioSupported = isRadioSupported,
            isFollowable = isFollowable, isSaveable = isSaveable
        )
        is Playlist -> copy(
            id = id, title = title, cover = cover,
            description = description, subtitle = subtitle,
            extras = extras, isRadioSupported = isRadioSupported,
            isFollowable = isFollowable, isSaveable = isSaveable
        )
        is Radio -> copy(
            id = id, title = title, cover = cover,
            description = description, subtitle = subtitle,
            extras = extras, isFollowable = isFollowable,
            isSaveable = isSaveable
        )
        is Track -> copy(
            id = id, title = title, cover = cover,
            description = description, subtitle = subtitle,
            extras = extras, isRadioSupported = isRadioSupported,
            isFollowable = isFollowable, isSaveable = isSaveable
        )
    }
}

@Serializable
data class Artist(
    override val id: String,
    val name: String,
    override val cover: ImageHolder? = null,
    val bio: String? = null,
    override val background: ImageHolder? = cover,
    val banners: List<ImageHolder> = listOf(),
    override val subtitle: String? = null,
    override val extras: Map<String, String> = mapOf(),
    override val isRadioSupported: Boolean = true,
    override val isFollowable: Boolean = true,
    override val isSaveable: Boolean = true,
    override val isLikeable: Boolean = false,
    override val isHideable: Boolean = false,
    override val isShareable: Boolean = true
) : EchoMediaItem {
    override val title: String = name
    override val description: String? = bio
    override val subtitleWithOutE: String? = subtitle
}

@Serializable
data class Album(
    override val id: String,
    override val title: String,
    override val type: Type? = null,
    override val cover: ImageHolder? = null,
    override val artists: List<Artist> = listOf(),
    override val trackCount: Long? = null,
    override val duration: Long? = null,
    val releaseDate: Date? = null,
    override val description: String? = null,
    override val background: ImageHolder? = cover,
    override val label: String? = null,
    override val isExplicit: Boolean = false,
    override val subtitle: String? = null,
    override val extras: Map<String, String> = mapOf(),
    override val isRadioSupported: Boolean = true,
    override val isFollowable: Boolean = false,
    override val isSaveable: Boolean = true,
    override val isLikeable: Boolean = false,
    override val isHideable: Boolean = false,
    override val isShareable: Boolean = true
) : EchoMediaItem.Lists {
    override val date: Date? = releaseDate
    override val subtitleWithOutE: String? = subtitle
        ?: artists.joinToString(", ") { it.name }.trim().ifBlank { null }

    enum class Type { PreRelease, Single, EP, LP, Compilation, Show, Book }
}

@Serializable
data class Playlist(
    override val id: String,
    override val title: String,
    val isEditable: Boolean,
    override val isPrivate: Boolean = true,
    override val cover: ImageHolder? = null,
    val authors: List<Artist> = listOf(),
    override val trackCount: Long? = null,
    override val duration: Long? = null,
    val creationDate: Date? = null,
    override val description: String? = null,
    override val background: ImageHolder? = cover,
    override val subtitle: String? = null,
    override val extras: Map<String, String> = mapOf(),
    override val isRadioSupported: Boolean = true,
    override val isFollowable: Boolean = false,
    override val isSaveable: Boolean = true,
    override val isLikeable: Boolean = false,
    override val isHideable: Boolean = false,
    override val isShareable: Boolean = true
) : EchoMediaItem.Lists {
    override val artists: List<Artist> = authors
    override val date: Date? = creationDate
}

@Serializable
data class Radio(
    override val id: String,
    override val title: String,
    override val cover: ImageHolder? = null,
    val authors: List<Artist> = listOf(),
    override val trackCount: Long? = null,
    override val description: String? = null,
    override val subtitle: String? = null,
    override val extras: Map<String, String> = mapOf(),
    override val isFollowable: Boolean = false,
    override val isSaveable: Boolean = false,
    override val isLikeable: Boolean = false,
    override val isHideable: Boolean = false,
    override val isShareable: Boolean = true
) : EchoMediaItem.Lists {
    override val isRadioSupported: Boolean = false
    override val artists: List<Artist> = authors
    override val background: ImageHolder? = null
}

@Serializable
data class Track(
    override val id: String,
    override val title: String,
    val type: Type = Type.Song,
    override val cover: ImageHolder? = null,
    val artists: List<Artist> = listOf(),
    val album: Album? = null,
    val duration: Long? = null,
    val playedDuration: Long? = null,
    val plays: Long? = null,
    val releaseDate: Date? = null,
    override val description: String? = null,
    override val background: ImageHolder? = cover,
    val genres: List<String> = listOf(),
    val isrc: String? = null,
    val albumOrderNumber: Long? = null,
    val albumDiscNumber: Long? = null,
    val playlistAddedDate: Date? = null,
    override val isExplicit: Boolean = false,
    override val subtitle: String? = null,
    override val extras: Map<String, String> = mapOf(),
    val isPlayable: Playable = Playable.Yes,
    val streamables: List<Streamable> = listOf(),
    override val isRadioSupported: Boolean = true,
    override val isFollowable: Boolean = false,
    override val isSaveable: Boolean = true,
    override val isLikeable: Boolean = true,
    override val isHideable: Boolean = true,
    override val isShareable: Boolean = true
) : EchoMediaItem {
    enum class Type { Song, Podcast, VideoSong, Video, HorizontalVideo }

    @Serializable
    sealed interface Playable {
        @Serializable
        data object Yes : Playable

        @Serializable
        data object RegionLocked : Playable

        @Serializable
        data object Unreleased : Playable

        @Serializable
        data class No(val reason: String) : Playable
    }

    val subtitles: List<Streamable> by lazy {
        streamables.filter { it.type == Streamable.MediaType.Subtitle }
    }
    val servers: List<Streamable> by lazy {
        streamables.filter { it.type == Streamable.MediaType.Server }
    }
    val backgrounds: List<Streamable> by lazy {
        streamables.filter { it.type == Streamable.MediaType.Background }
    }

    override val subtitleWithOutE: String? = subtitle ?: buildString {
        if (duration != null) append(duration.toDurationString())
        val names = artists.joinToString(", ") { it.name }
        if (names.isNotBlank()) {
            if (duration != null) append(" • ")
            append(names)
        }
    }.trim().ifBlank { null }

    override val subtitleWithE: String? = buildString {
        if (isExplicit) append("\uD83C\uDD74 ")
        append(subtitleWithOutE ?: "")
    }.trim().ifBlank { null }

    companion object {
        fun Long.toDurationString(): String {
            val seconds = this / 1000
            val minutes = seconds / 60
            val hours = minutes / 60
            return buildString {
                if (hours > 0) {
                    append(String.format(Locale.getDefault(), "%02d:", hours))
                }
                append(
                    String.format(
                        Locale.getDefault(), "%02d:%02d",
                        minutes % 60, seconds % 60
                    )
                )
            }.trim()
        }
    }
}

@Serializable
data class Streamable(
    val id: String,
    val quality: Int,
    val type: MediaType,
    val title: String? = null,
    val extras: Map<String, String> = mapOf()
) {
    @OptIn(ExperimentalSerializationApi::class)
    @JsonClassDiscriminator("mediaType")
    @Serializable
    sealed class Media {
        @Serializable
        data class Subtitle(val url: String, val type: SubtitleType) : Media()

        @Serializable
        data class Server(
            val sources: List<Source>,
            val merged: Boolean
        ) : Media()

        @Serializable
        data class Background(val request: NetworkRequest) : Media()

        companion object {
            fun Source.toMedia(): Server = Server(listOf(this), false)

            fun String.toBackgroundMedia(
                headers: Map<String, String> = mapOf()
            ): Background = Background(NetworkRequest(this, headers))

            fun String.toServerMedia(
                headers: Map<String, String> = mapOf(),
                type: SourceType = SourceType.Progressive,
                isVideo: Boolean = false
            ): Server = Source.Http(
                NetworkRequest(this, headers), type, isVideo = isVideo
            ).toMedia()

            fun String.toSubtitleMedia(type: SubtitleType): Subtitle =
                Subtitle(this, type)
        }
    }

    @OptIn(ExperimentalSerializationApi::class)
    @JsonClassDiscriminator("decryptionType")
    @Serializable
    sealed class Decryption {
        @Serializable
        data class Widevine(
            val license: NetworkRequest,
            val isMultiSession: Boolean
        ) : Decryption()
    }

    @OptIn(ExperimentalSerializationApi::class)
    @JsonClassDiscriminator("sourceType")
    @Serializable
    sealed class Source {
        abstract val id: String
        abstract val quality: Int
        abstract val title: String?
        abstract val isVideo: Boolean
        abstract val isLive: Boolean

        @Serializable
        data class Http(
            val request: NetworkRequest,
            val type: SourceType = SourceType.Progressive,
            val decryption: Decryption? = null,
            override val quality: Int = 0,
            override val title: String? = null,
            override val isVideo: Boolean = false,
            override val isLive: Boolean = false
        ) : Source() {
            override val id: String = request.url
        }

        @Serializable
        data class Raw(
            @Transient val streamProvider: InputProvider? = null,
            override val id: String,
            override val quality: Int = 0,
            override val title: String? = null,
            override val isVideo: Boolean = false,
            override val isLive: Boolean = false
        ) : Source()

        companion object {
            fun String.toSource(
                headers: Map<String, String> = mapOf(),
                type: SourceType = SourceType.Progressive,
                isVideo: Boolean = false,
                isLive: Boolean = false
            ): Http = Http(
                NetworkRequest(this, headers), type,
                isVideo = isVideo, isLive = isLive
            )

            fun InputProvider.toSource(
                id: String,
                isVideo: Boolean = false,
                isLive: Boolean = false
            ): Raw = Raw(this, id, isVideo = isVideo, isLive = isLive)
        }
    }

    fun interface InputProvider {
        suspend fun provide(position: Long, length: Long): Pair<InputStream, Long>
    }

    companion object {
        fun server(
            id: String,
            quality: Int,
            title: String? = null,
            extras: Map<String, String> = mapOf()
        ): Streamable = Streamable(id, quality, MediaType.Server, title, extras)

        fun background(
            id: String,
            quality: Int,
            title: String? = null,
            extras: Map<String, String> = mapOf()
        ): Streamable =
            Streamable(id, quality, MediaType.Background, title, extras)

        fun subtitle(
            id: String,
            title: String? = null,
            extras: Map<String, String> = mapOf()
        ): Streamable = Streamable(id, 0, MediaType.Subtitle, title, extras)
    }

    enum class MediaType { Background, Server, Subtitle }
    enum class SubtitleType { VTT, SRT, ASS }
    enum class SourceType { Progressive, HLS, DASH }
}

@Serializable
data class Tab(
    val id: String,
    val title: String,
    val isSort: Boolean = false,
    val extras: Map<String, String> = emptyMap()
)

data class Feed<T : Any>(
    val tabs: List<Tab>,
    val getPagedData: suspend (Tab?) -> Data<T>
) {
    val notSortTabs: List<Tab> = tabs.filterNot { it.isSort }

    data class Data<T : Any>(
        val pagedData: dev.brahmkshatriya.echo.common.helpers.PagedData<T>,
        val buttons: Buttons? = null,
        val background: ImageHolder? = null
    )

    @Serializable
    data class Buttons(
        val showSearch: Boolean = true,
        val showSort: Boolean = true,
        val showPlayAndShuffle: Boolean = false,
        val customTrackList: List<Track>? = null
    ) {
        companion object {
            val EMPTY: Buttons = Buttons(
                showSearch = false,
                showSort = false,
                showPlayAndShuffle = false,
                customTrackList = null
            )
        }
    }

    companion object {
        fun <T : Any> dev.brahmkshatriya.echo.common.helpers.PagedData<T>
            .toFeedData(
                buttons: Buttons? = null,
                background: ImageHolder? = null
            ): Data<T> = Data(this, buttons, background)

        fun <T : Any> dev.brahmkshatriya.echo.common.helpers.PagedData<T>
            .toFeed(
                buttons: Buttons? = null,
                background: ImageHolder? = null
            ): Feed<T> = Feed(listOf()) { toFeedData(buttons, background) }

        fun <T : Any> List<T>.toFeedData(
            buttons: Buttons? = null,
            background: ImageHolder? = null
        ): Data<T> = Data(
            dev.brahmkshatriya.echo.common.helpers.PagedData.Single { this },
            buttons, background
        )

        fun <T : Any> List<T>.toFeed(
            buttons: Buttons? = null,
            background: ImageHolder? = null
        ): Feed<T> = Feed(listOf()) { toFeedData(buttons, background) }

        suspend fun <T : Any> Feed<T>.loadAll(): List<T> =
            if (tabs.isEmpty()) pagedDataOfFirst().loadAll()
            else notSortTabs.flatMap { getPagedData(it).pagedData.loadAll() }

        suspend fun <T : Any> Feed<T>.pagedDataOfFirst():
            dev.brahmkshatriya.echo.common.helpers.PagedData<T> =
            getPagedData(notSortTabs.firstOrNull()).pagedData
    }
}

@OptIn(ExperimentalSerializationApi::class)
@JsonClassDiscriminator("shelfType")
@Serializable
sealed interface Shelf {
    val id: String
    val title: String
    val extras: Map<String, String>

    @OptIn(ExperimentalSerializationApi::class)
    @JsonClassDiscriminator("shelfType")
    @Serializable
    sealed interface Lists<T : Any> : Shelf {
        val list: List<T>
        val subtitle: String?
        val type: Type
        val more: Feed<Shelf>?

        enum class Type { Linear, Grid }

        @Serializable
        data class Items(
            override val id: String,
            override val title: String,
            override val list: List<EchoMediaItem>,
            override val subtitle: String? = null,
            override val type: Type = Type.Linear,
            @Transient override val more: Feed<Shelf>? = null,
            override val extras: Map<String, String> = mapOf()
        ) : Lists<EchoMediaItem>

        @Serializable
        data class Tracks(
            override val id: String,
            override val title: String,
            override val list: List<Track>,
            override val subtitle: String? = null,
            override val type: Type = Type.Linear,
            @Transient override val more: Feed<Shelf>? = null,
            override val extras: Map<String, String> = mapOf()
        ) : Lists<Track>

        @Serializable
        data class Categories(
            override val id: String,
            override val title: String,
            override val list: List<Category>,
            override val subtitle: String? = null,
            override val type: Type = Type.Linear,
            @Transient override val more: Feed<Shelf>? = null,
            override val extras: Map<String, String> = mapOf()
        ) : Lists<Category>
    }

    @Serializable
    data class Item(val media: EchoMediaItem) : Shelf {
        override val id: String = media.id
        override val title: String = media.title
        override val extras: Map<String, String> = media.extras
    }

    @Serializable
    data class Category(
        override val id: String,
        override val title: String,
        @Transient val feed: Feed<Shelf>? = null,
        val subtitle: String? = null,
        val image: ImageHolder? = null,
        val backgroundColor: String? = null,
        override val extras: Map<String, String> = mapOf()
    ) : Shelf
}

@Serializable
data class Lyrics(
    val id: String,
    val title: String,
    val subtitle: String? = null,
    val lyrics: Lyric? = null,
    val extras: Map<String, String> = emptyMap()
) {
    @Serializable
    sealed class Lyric

    @Serializable
    data class Simple(val text: String) : Lyric()

    @Serializable
    data class Timed(
        val list: List<Item>,
        val fillTimeGaps: Boolean = true
    ) : Lyric()

    @Serializable
    data class WordByWord(
        val list: List<List<Item>>,
        val fillTimeGaps: Boolean = true
    ) : Lyric()

    @Serializable
    data class Item(val text: String, val startTime: Long, val endTime: Long)
}

@Serializable
data class Chapter(
    val name: String,
    val startTime: Long,
    val endTime: Long? = null,
    val skipType: SkipType = SkipType.NONE
) {
    enum class SkipType { NONE, SKIP, ASK }
}

@Serializable
data class DownloadContext(
    val extensionId: String,
    val track: Track,
    val sortOrder: Int? = null,
    val context: EchoMediaItem? = null
)

@Serializable
data class Progress(
    val size: Long = 0,
    val progress: Long = 0,
    val speed: Long = 0
)

@Serializable
data class TrackDetails(
    val extensionId: String,
    val track: Track,
    val context: EchoMediaItem?,
    val currentPosition: Long,
    val totalDuration: Long?
)

@Serializable
data class User(
    val id: String,
    val name: String,
    val cover: ImageHolder? = null,
    val subtitle: String? = null,
    val extras: Map<String, String> = emptyMap()
)

data class Message(val message: String, val action: Action? = null) {
    data class Action(val name: String, val handler: () -> Unit)
}

@OptIn(ExperimentalSerializationApi::class)
@JsonClassDiscriminator("quickSearchItemType")
@Serializable
sealed class QuickSearchItem {
    abstract val searched: Boolean

    @Serializable
    data class Query(
        val query: String,
        override val searched: Boolean,
        val extras: Map<String, String> = mapOf()
    ) : QuickSearchItem()

    @Serializable
    data class Media(
        val media: EchoMediaItem,
        override val searched: Boolean
    ) : QuickSearchItem()

    open val title: String
        get() = when (this) {
            is Query -> query
            is Media -> media.title
        }

    fun sameAs(other: QuickSearchItem): Boolean = when (this) {
        is Query -> other is Query && query == other.query
        is Media -> other is Media && media.sameAs(other.media)
    }
}
