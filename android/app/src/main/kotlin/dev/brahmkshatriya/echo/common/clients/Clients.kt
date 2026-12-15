package dev.brahmkshatriya.echo.common.clients

import dev.brahmkshatriya.echo.common.helpers.WebViewRequest
import dev.brahmkshatriya.echo.common.models.Album
import dev.brahmkshatriya.echo.common.models.Artist
import dev.brahmkshatriya.echo.common.models.Chapter
import dev.brahmkshatriya.echo.common.models.DownloadContext
import dev.brahmkshatriya.echo.common.models.EchoMediaItem
import dev.brahmkshatriya.echo.common.models.Feed
import dev.brahmkshatriya.echo.common.models.Lyrics
import dev.brahmkshatriya.echo.common.models.Playlist
import dev.brahmkshatriya.echo.common.models.Progress
import dev.brahmkshatriya.echo.common.models.QuickSearchItem
import dev.brahmkshatriya.echo.common.models.Radio
import dev.brahmkshatriya.echo.common.models.Shelf
import dev.brahmkshatriya.echo.common.models.Streamable
import dev.brahmkshatriya.echo.common.models.Track
import dev.brahmkshatriya.echo.common.models.TrackDetails
import dev.brahmkshatriya.echo.common.models.User
import dev.brahmkshatriya.echo.common.providers.SettingsProvider
import dev.brahmkshatriya.echo.common.settings.Settings
import kotlinx.coroutines.flow.MutableStateFlow
import java.io.File

interface ExtensionClient : SettingsProvider {
    suspend fun onExtensionSelected() {}
    suspend fun onInitialize() {}
}

interface SearchFeedClient {
    suspend fun loadSearchFeed(query: String): Feed<Shelf>
}

interface QuickSearchClient : SearchFeedClient {
    suspend fun quickSearch(query: String): List<QuickSearchItem>
    suspend fun deleteQuickSearch(item: QuickSearchItem)
}

interface HomeFeedClient {
    suspend fun loadHomeFeed(): Feed<Shelf>
}

interface LibraryFeedClient {
    suspend fun loadLibraryFeed(): Feed<Shelf>
}

interface TrackClient {
    suspend fun loadTrack(track: Track, isDownload: Boolean): Track
    suspend fun loadStreamableMedia(
        streamable: Streamable,
        isDownload: Boolean
    ): Streamable.Media

    suspend fun loadFeed(track: Track): Feed<Shelf>?
}

interface TrackChapterClient {
    suspend fun getChapters(track: Track): List<Chapter>
}

interface AlbumClient {
    suspend fun loadAlbum(album: Album): Album
    suspend fun loadTracks(album: Album): Feed<Track>?
    suspend fun loadFeed(album: Album): Feed<Shelf>?
}

interface ArtistClient {
    suspend fun loadArtist(artist: Artist): Artist
    suspend fun loadFeed(artist: Artist): Feed<Shelf>
}

interface PlaylistClient {
    suspend fun loadPlaylist(playlist: Playlist): Playlist
    suspend fun loadTracks(playlist: Playlist): Feed<Track>
    suspend fun loadFeed(playlist: Playlist): Feed<Shelf>?
}

interface PlaylistEditClient : PlaylistClient {
    suspend fun listEditablePlaylists(
        track: Track?
    ): List<Pair<Playlist, Boolean>>

    suspend fun createPlaylist(title: String, description: String?): Playlist
    suspend fun deletePlaylist(playlist: Playlist)
    suspend fun editPlaylistMetadata(
        playlist: Playlist,
        title: String,
        description: String?
    )

    suspend fun addTracksToPlaylist(
        playlist: Playlist,
        tracks: List<Track>,
        index: Int,
        new: List<Track>
    )

    suspend fun removeTracksFromPlaylist(
        playlist: Playlist,
        tracks: List<Track>,
        indexes: List<Int>
    )

    suspend fun moveTrackInPlaylist(
        playlist: Playlist,
        tracks: List<Track>,
        fromIndex: Int,
        toIndex: Int
    )
}

interface PlaylistEditCoverClient : PlaylistEditClient {
    suspend fun editPlaylistCover(playlist: Playlist, cover: File?)
}

interface PlaylistEditPrivacyClient : PlaylistEditClient {
    suspend fun setPrivacy(playlist: Playlist, isPrivate: Boolean)
}

interface PlaylistEditorListenerClient : PlaylistEditClient {
    suspend fun onEnterPlaylistEditor(
        playlist: Playlist,
        tracks: List<Track>
    )

    suspend fun onExitPlaylistEditor(playlist: Playlist, tracks: List<Track>)
}

interface RadioClient {
    suspend fun loadRadio(radio: Radio): Radio
    suspend fun loadTracks(radio: Radio): Feed<Track>
    suspend fun radio(item: EchoMediaItem, context: EchoMediaItem?): Radio
}

interface FollowClient {
    suspend fun isFollowing(item: EchoMediaItem): Boolean
    suspend fun getFollowersCount(item: EchoMediaItem): Long?
    suspend fun followItem(item: EchoMediaItem, shouldFollow: Boolean)
}

interface HideClient {
    suspend fun hideItem(item: EchoMediaItem, shouldHide: Boolean)
    suspend fun isItemHidden(item: EchoMediaItem): Boolean
}

interface LikeClient {
    suspend fun likeItem(item: EchoMediaItem, shouldLike: Boolean)
    suspend fun isItemLiked(item: EchoMediaItem): Boolean
}

interface SaveClient {
    suspend fun saveToLibrary(item: EchoMediaItem, shouldSave: Boolean)
    suspend fun isItemSaved(item: EchoMediaItem): Boolean
}

interface ShareClient {
    suspend fun onShare(item: EchoMediaItem): String
}

interface SettingsChangeListenerClient : SettingsProvider {
    suspend fun onSettingsChanged(settings: Settings, key: String?)
}

sealed interface LoginClient {
    interface WebView : LoginClient {
        val webViewRequest: WebViewRequest<List<User>>
    }

    interface CustomInput : LoginClient {
        val forms: List<Form>
        suspend fun onLogin(
            key: String,
            data: Map<String, String?>
        ): List<User>
    }

    data class Form(
        val key: String,
        val label: String,
        val icon: InputField.Type,
        val inputFields: List<InputField>
    )

    data class InputField(
        val type: Type,
        val key: String,
        val label: String,
        val isRequired: Boolean,
        val regex: Regex? = null
    ) {
        enum class Type { Email, Username, Password, Number, Url, Misc }
    }

    fun setLoginUser(user: User?)
    suspend fun getCurrentUser(): User?
}

interface LyricsClient : ExtensionClient {
    suspend fun searchTrackLyrics(clientId: String, track: Track): Feed<Lyrics>
    suspend fun loadLyrics(lyrics: Lyrics): Lyrics
}

interface LyricsSearchClient : LyricsClient {
    suspend fun searchLyrics(query: String): Feed<Lyrics>
}

interface TrackerClient : ExtensionClient {
    suspend fun onTrackChanged(details: TrackDetails?)
    suspend fun onPlayingStateChanged(
        details: TrackDetails?,
        isPlaying: Boolean
    )
}

interface TrackerMarkClient : TrackerClient {
    suspend fun getMarkAsPlayedDuration(details: TrackDetails): Long?
    suspend fun onMarkAsPlayed(details: TrackDetails)
}

interface DownloadClient : ExtensionClient {
    suspend fun getDownloadTracks(
        extensionId: String,
        item: EchoMediaItem,
        context: EchoMediaItem?
    ): List<DownloadContext>

    val concurrentDownloads: Int
    suspend fun selectServer(context: DownloadContext): Streamable
    suspend fun selectSources(
        context: DownloadContext,
        server: Streamable.Media.Server
    ): List<Streamable.Source>

    suspend fun download(
        progressFlow: MutableStateFlow<Progress>,
        context: DownloadContext,
        source: Streamable.Source
    ): File

    suspend fun merge(
        progressFlow: MutableStateFlow<Progress>,
        context: DownloadContext,
        files: List<File>
    ): File

    suspend fun tag(
        progressFlow: MutableStateFlow<Progress>,
        context: DownloadContext,
        file: File
    ): File
}
