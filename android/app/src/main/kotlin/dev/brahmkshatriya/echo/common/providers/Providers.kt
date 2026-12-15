package dev.brahmkshatriya.echo.common.providers

import dev.brahmkshatriya.echo.common.LyricsExtension
import dev.brahmkshatriya.echo.common.MiscExtension
import dev.brahmkshatriya.echo.common.MusicExtension
import dev.brahmkshatriya.echo.common.TrackerExtension
import dev.brahmkshatriya.echo.common.helpers.WebViewClient
import dev.brahmkshatriya.echo.common.models.Message
import dev.brahmkshatriya.echo.common.models.Metadata
import dev.brahmkshatriya.echo.common.models.NetworkConnection
import dev.brahmkshatriya.echo.common.settings.Setting
import dev.brahmkshatriya.echo.common.settings.Settings
import kotlinx.coroutines.flow.MutableSharedFlow

interface SettingsProvider {
    suspend fun getSettingItems(): List<Setting>
    fun setSettings(settings: Settings)
}

interface GlobalSettingsProvider {
    fun setGlobalSettings(globalSettings: Settings)
}

interface MetadataProvider {
    fun setMetadata(metadata: Metadata)
}

interface MessageFlowProvider {
    fun setMessageFlow(messageFlow: MutableSharedFlow<Message>)
}

interface NetworkConnectionProvider {
    fun setNetworkConnection(networkConnection: NetworkConnection)
}

interface WebViewClientProvider {
    fun setWebViewClient(webViewClient: WebViewClient)
}

interface MusicExtensionsProvider {
    val requiredMusicExtensions: List<String>
    fun setMusicExtensions(extensions: List<MusicExtension>)
}

interface LyricsExtensionsProvider {
    val requiredLyricsExtensions: List<String>
    fun setLyricsExtensions(extensions: List<LyricsExtension>)
}

interface TrackerExtensionsProvider {
    val requiredTrackerExtensions: List<String>
    fun setTrackerExtensions(extensions: List<TrackerExtension>)
}

interface MiscExtensionsProvider {
    val requiredMiscExtensions: List<String>
    fun setMiscExtensions(extensions: List<MiscExtension>)
}
