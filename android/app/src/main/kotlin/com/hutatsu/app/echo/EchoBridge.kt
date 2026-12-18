package com.hutatsu.app.echo

import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import com.hutatsu.app.dexgate.ApkTrust
import com.hutatsu.app.dexgate.DexTrustMirror
import dalvik.system.DexClassLoader
import dev.brahmkshatriya.echo.common.clients.AlbumClient
import dev.brahmkshatriya.echo.common.clients.ArtistClient
import dev.brahmkshatriya.echo.common.clients.ExtensionClient
import dev.brahmkshatriya.echo.common.clients.HomeFeedClient
import dev.brahmkshatriya.echo.common.clients.RadioClient
import dev.brahmkshatriya.echo.common.clients.LoginClient
import dev.brahmkshatriya.echo.common.clients.LyricsClient
import dev.brahmkshatriya.echo.common.clients.PlaylistClient
import dev.brahmkshatriya.echo.common.clients.SearchFeedClient
import dev.brahmkshatriya.echo.common.clients.TrackClient
import dev.brahmkshatriya.echo.common.helpers.WebViewClient
import dev.brahmkshatriya.echo.common.helpers.WebViewRequest
import dev.brahmkshatriya.echo.common.models.Album
import dev.brahmkshatriya.echo.common.models.Artist
import dev.brahmkshatriya.echo.common.models.EchoMediaItem
import dev.brahmkshatriya.echo.common.models.ExtensionType
import dev.brahmkshatriya.echo.common.models.Feed
import dev.brahmkshatriya.echo.common.models.ImageHolder
import dev.brahmkshatriya.echo.common.models.Lyrics
import dev.brahmkshatriya.echo.common.models.ImportType
import dev.brahmkshatriya.echo.common.models.Message
import dev.brahmkshatriya.echo.common.models.Metadata
import dev.brahmkshatriya.echo.common.models.NetworkConnection
import dev.brahmkshatriya.echo.common.models.Playlist
import dev.brahmkshatriya.echo.common.models.Radio
import dev.brahmkshatriya.echo.common.models.Shelf
import dev.brahmkshatriya.echo.common.models.Streamable
import dev.brahmkshatriya.echo.common.models.Track
import dev.brahmkshatriya.echo.common.providers.GlobalSettingsProvider
import dev.brahmkshatriya.echo.common.providers.LyricsExtensionsProvider
import dev.brahmkshatriya.echo.common.providers.MessageFlowProvider
import dev.brahmkshatriya.echo.common.providers.MetadataProvider
import dev.brahmkshatriya.echo.common.providers.MiscExtensionsProvider
import dev.brahmkshatriya.echo.common.providers.MusicExtensionsProvider
import dev.brahmkshatriya.echo.common.providers.NetworkConnectionProvider
import dev.brahmkshatriya.echo.common.providers.TrackerExtensionsProvider
import dev.brahmkshatriya.echo.common.providers.WebViewClientProvider
import dev.brahmkshatriya.echo.common.settings.Settings
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeout
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import java.io.File

/**
 * MethodChannel bridge for Echo music extensions (ronde 59).
 *
 * Extensions are third-party DEX with full app access — the
 * ronde-52 gate (pin mirror verified before any classloader
 * exists) is the boundary, not a sandbox. Only `music`
 * extensions load; the manifest feature and id must match
 * what the index claimed. No login is performed: the
 * WebView client refuses, no credentials are injected, and
 * per-extension settings start empty on this device.
 * Queries, track payloads and stream URLs are never logged.
 */
class EchoBridge(
    private val context: Context,
    private val scope: CoroutineScope
) {
    private data class Loaded(
        val metadata: Metadata,
        val client: ExtensionClient
    )

    private val loaded = mutableMapOf<String, Loaded>()
    private val json = Json { ignoreUnknownKeys = true }

    fun attach(channel: MethodChannel) {
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "apkTrustInfo" -> {
                    val path = call.argument<String>("path")
                    if (path == null) {
                        result.error("BAD_ARGS", "path required", null)
                    } else {
                        scope.launch(Dispatchers.IO) {
                            val info = ApkTrust.info(context, path)
                            withContext(Dispatchers.Main) {
                                result.success(info)
                            }
                        }
                    }
                }
                "install" -> {
                    val artifactKey = call.argument<String>("artifactKey")
                    val path = call.argument<String>("path")
                    val expectedId = call.argument<String>("expectedId")
                    val expectedType =
                        call.argument<String>("expectedType") ?: "music"
                    if (artifactKey == null || path == null ||
                        expectedId == null
                    ) {
                        result.error("BAD_ARGS", "args required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch(Dispatchers.IO) {
                        val outcome = runCatching {
                            load(artifactKey, File(path), expectedId, expectedType)
                        }
                        withContext(Dispatchers.Main) {
                            outcome.fold(
                                onSuccess = { result.success(it) },
                                onFailure = {
                                    result.error(
                                        "LOAD",
                                        it.message ?: "load failed",
                                        null
                                    )
                                }
                            )
                        }
                    }
                }
                "unregister" -> {
                    val artifactKey = call.argument<String>("artifactKey")
                    if (artifactKey != null) {
                        synchronized(loaded) { loaded.remove(artifactKey) }
                        // Only a real uninstall clears settings;
                        // a rollback unregister keeps them for
                        // the restored old version (R59 review
                        // MEDIUM-4, Kotatsu pattern).
                        if (call.argument<Boolean>("clearSettings") == true) {
                            context.getSharedPreferences(
                                prefsName(artifactKey), Context.MODE_PRIVATE
                            ).edit().clear().apply()
                        }
                    }
                    result.success(null)
                }
                "search" -> {
                    val artifactKey = call.argument<String>("artifactKey")
                    val query = call.argument<String>("query") ?: ""
                    if (artifactKey == null) {
                        result.error("BAD_ARGS", "artifactKey required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch(Dispatchers.IO) {
                        val outcome = runCatching {
                            withTimeout(30_000) { search(artifactKey, query) }
                        }
                        withContext(Dispatchers.Main) {
                            outcome.fold(
                                onSuccess = { result.success(it) },
                                onFailure = {
                                    result.error("SEARCH", "search failed", null)
                                }
                            )
                        }
                    }
                }
                "resolve" -> {
                    val artifactKey = call.argument<String>("artifactKey")
                    @Suppress("UNCHECKED_CAST")
                    val track = call.argument<Map<String, Any?>>("track")
                    val trackId = call.argument<String>("trackId")
                    val isExplicit =
                        call.argument<Boolean>("isExplicit") ?: false
                    if (artifactKey == null || track == null) {
                        result.error("BAD_ARGS", "args required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch(Dispatchers.IO) {
                        val outcome = runCatching {
                            withTimeout(30_000) {
                                resolve(
                                    artifactKey, track, trackId, isExplicit
                                )
                            }
                        }
                        withContext(Dispatchers.Main) {
                            outcome.fold(
                                onSuccess = { result.success(it) },
                                onFailure = {
                                    result.error(
                                        "RESOLVE", "resolve failed", null
                                    )
                                }
                            )
                        }
                    }
                }
                "homeFeed" -> {
                    val artifactKey = call.argument<String>("artifactKey")
                    if (artifactKey == null) {
                        result.error("BAD_ARGS", "artifactKey required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch(Dispatchers.IO) {
                        val outcome = runCatching {
                            withTimeout(30_000) { homeFeed(artifactKey) }
                        }
                        withContext(Dispatchers.Main) {
                            outcome.fold(
                                onSuccess = { result.success(it) },
                                onFailure = {
                                    result.error(
                                        "CATALOG", "catalog failed", null
                                    )
                                }
                            )
                        }
                    }
                }
                "catalogDetail", "radio" -> {
                    val artifactKey = call.argument<String>("artifactKey")
                    val kind = call.argument<String>("kind")
                    val entityId = call.argument<String>("entityId")
                    val isExplicit =
                        call.argument<Boolean>("isExplicit") ?: false
                    @Suppress("UNCHECKED_CAST")
                    val payload =
                        call.argument<Map<String, Any?>>("payload")
                    if (artifactKey == null || kind == null ||
                        entityId == null || payload == null
                    ) {
                        result.error("BAD_ARGS", "args required", null)
                        return@setMethodCallHandler
                    }
                    val isRadio = call.method == "radio"
                    scope.launch(Dispatchers.IO) {
                        val outcome = runCatching {
                            withTimeout(30_000) {
                                if (isRadio) {
                                    radio(
                                        artifactKey, kind, entityId,
                                        isExplicit, payload
                                    )
                                } else {
                                    catalogDetail(
                                        artifactKey, kind, entityId,
                                        isExplicit, payload
                                    )
                                }
                            }
                        }
                        withContext(Dispatchers.Main) {
                            outcome.fold(
                                onSuccess = { result.success(it) },
                                onFailure = {
                                    result.error(
                                        "CATALOG", "catalog failed", null
                                    )
                                }
                            )
                        }
                    }
                }
                "lyrics" -> {
                    val artifactKey = call.argument<String>("artifactKey")
                    val clientId = call.argument<String>("clientId") ?: ""
                    @Suppress("UNCHECKED_CAST")
                    val track = call.argument<Map<String, Any?>>("track")
                    if (artifactKey == null || track == null) {
                        result.error("BAD_ARGS", "args required", null)
                        return@setMethodCallHandler
                    }
                    scope.launch(Dispatchers.IO) {
                        val outcome = runCatching {
                            withTimeout(30_000) {
                                lyrics(artifactKey, clientId, track)
                            }
                        }
                        withContext(Dispatchers.Main) {
                            outcome.fold(
                                onSuccess = { result.success(it) },
                                onFailure = {
                                    result.error(
                                        "LYRICS", "lyrics failed", null
                                    )
                                }
                            )
                        }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    /**
     * Per-extension settings file name. The encoding must be
     * injective (R59 review MEDIUM-4): replacing punctuation
     * with "_" made ids `a-b` and `a_b` share one
     * SharedPreferences, leaking settings (which can hold a
     * token the extension stored itself) across extensions.
     * Base64url of the UTF-8 artifact key is injective and
     * filename-safe; the `echo_ext2_` prefix keeps it apart
     * from the old lossy names, which are deliberately not
     * migrated (a shared legacy file cannot be attributed to
     * one extension safely).
     */
    private fun prefsName(artifactKey: String): String =
        "echo_ext2_" + java.util.Base64.getUrlEncoder().withoutPadding()
            .encodeToString(artifactKey.toByteArray(Charsets.UTF_8))

    private fun identityOf(artifactKey: String): String {
        val at = artifactKey.indexOf('@')
        return if (at <= 0) "echo:$artifactKey"
        else "echo:${artifactKey.substring(0, at)}:" +
            artifactKey.substring(at + 1)
    }

    private suspend fun load(
        artifactKey: String,
        file: File,
        expectedId: String,
        expectedType: String
    ): Map<String, Any?> {
        require(DexTrustMirror.verify(context, identityOf(artifactKey), file)) {
            "Extension blocked by the trust gate"
        }
        val metadata = parseManifest(file)
        require(
            metadata.type == ExtensionType.MUSIC ||
                metadata.type == ExtensionType.LYRICS
        ) { "Only music and lyrics extensions are supported" }
        require(metadata.type.feature == expectedType) {
            "Extension type does not match the index"
        }
        require(metadata.id == expectedId) {
            "Extension id does not match the index"
        }
        val optimizedDir = File(context.codeCacheDir, "echo-dex")
            .apply { mkdirs() }
        file.setReadOnly()
        val loader = DexClassLoader(
            file.absolutePath,
            optimizedDir.absolutePath,
            null,
            context.classLoader
        )
        val clazz = loader.loadClass(metadata.className)
        val client = clazz.getConstructor().newInstance() as? ExtensionClient
            ?: error("Extension class is not an Echo client")
        inject(artifactKey, metadata, client)
        withTimeout(15_000) { client.onInitialize() }
        synchronized(loaded) { loaded[artifactKey] = Loaded(metadata, client) }
        return mapOf(
            "version" to metadata.version,
            "name" to metadata.name,
            "author" to metadata.author,
            "className" to metadata.className,
            "hasSearch" to (client is SearchFeedClient),
            "hasTrack" to (client is TrackClient),
            // Catalog/radio capability (pilihan 18). LibraryFeed
            // is deliberately not reported or called: it needs
            // an account login Hutatsu does not perform.
            "hasHomeFeed" to (client is HomeFeedClient),
            "hasRadio" to (client is RadioClient),
            "hasAlbum" to (client is AlbumClient),
            "hasArtist" to (client is ArtistClient),
            "hasPlaylist" to (client is PlaylistClient),
            "hasLyrics" to (client is LyricsClient),
            "needsLogin" to (client is LoginClient)
        )
    }

    @Suppress("Deprecation")
    private fun parseManifest(file: File): Metadata {
        val flags = PackageManager.GET_META_DATA or
            PackageManager.GET_CONFIGURATIONS or
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                PackageManager.GET_SIGNING_CERTIFICATES
            } else {
                PackageManager.GET_SIGNATURES
            }
        val info = context.packageManager
            .getPackageArchiveInfo(file.absolutePath, flags)
            ?: error("Unreadable extension package")
        val meta = info.applicationInfo?.metaData
            ?: error("Extension metadata missing")
        val feature = info.reqFeatures
            ?.firstOrNull {
                it.name?.startsWith("dev.brahmkshatriya.echo.") == true
            }?.name?.substringAfter("dev.brahmkshatriya.echo.")
            ?: error("Extension type missing")
        val type = ExtensionType.entries.firstOrNull { it.feature == feature }
            ?: error("Unknown extension type")
        fun required(key: String): String =
            meta.getString(key)?.takeIf { it.isNotBlank() }
                ?: error("Extension metadata missing")
        fun optional(key: String): String? =
            meta.getString(key)?.takeIf { it.isNotBlank() }
        return Metadata(
            className = required("class"),
            path = file.absolutePath,
            importType = ImportType.File,
            type = type,
            id = required("id"),
            name = required("name"),
            version = required("version"),
            description = required("description"),
            author = required("author"),
            authorUrl = optional("author_url"),
            icon = optional("icon_url")?.let {
                ImageHolder.NetworkRequestImageHolder(
                    dev.brahmkshatriya.echo.common.models.NetworkRequest(it),
                    false
                )
            },
            repoUrl = optional("repo_url"),
            updateUrl = optional("update_url"),
            preservedPackages = optional("preserved_packages")
                ?.split(",")?.map { it.trim() }?.filter { it.isNotEmpty() }
                ?: emptyList(),
            isEnabled = meta.getBoolean("enabled", true)
        )
    }

    private fun settingsFor(artifactKey: String): Settings {
        val prefs = context.getSharedPreferences(
            prefsName(artifactKey), Context.MODE_PRIVATE
        )
        return object : Settings {
            override fun getString(key: String): String? =
                prefs.getString(key, null)

            override fun putString(key: String, value: String?) {
                prefs.edit().apply {
                    if (value == null) remove(key) else putString(key, value)
                }.apply()
            }

            override fun getStringSet(key: String): Set<String>? =
                prefs.getStringSet(key, null)

            override fun putStringSet(key: String, value: Set<String>?) {
                prefs.edit().apply {
                    if (value == null) remove(key)
                    else putStringSet(key, value)
                }.apply()
            }

            override fun getInt(key: String): Int? =
                if (prefs.contains(key)) prefs.getInt(key, 0) else null

            override fun putInt(key: String, value: Int?) {
                prefs.edit().apply {
                    if (value == null) remove(key) else putInt(key, value)
                }.apply()
            }

            override fun getBoolean(key: String): Boolean? =
                if (prefs.contains(key)) prefs.getBoolean(key, false)
                else null

            override fun putBoolean(key: String, value: Boolean?) {
                prefs.edit().apply {
                    if (value == null) remove(key)
                    else putBoolean(key, value)
                }.apply()
            }
        }
    }

    private val emptySettings = object : Settings {
        override fun getString(key: String): String? = null
        override fun putString(key: String, value: String?) {}
        override fun getStringSet(key: String): Set<String>? = null
        override fun putStringSet(key: String, value: Set<String>?) {}
        override fun getInt(key: String): Int? = null
        override fun putInt(key: String, value: Int?) {}
        override fun getBoolean(key: String): Boolean? = null
        override fun putBoolean(key: String, value: Boolean?) {}
    }

    private fun inject(
        artifactKey: String,
        metadata: Metadata,
        client: ExtensionClient
    ) {
        client.setSettings(settingsFor(artifactKey))
        if (client is MetadataProvider) client.setMetadata(metadata)
        if (client is GlobalSettingsProvider) {
            client.setGlobalSettings(emptySettings)
        }
        if (client is MessageFlowProvider) {
            client.setMessageFlow(MutableSharedFlow<Message>())
        }
        if (client is NetworkConnectionProvider) {
            client.setNetworkConnection(NetworkConnection.Unmetered)
        }
        if (client is WebViewClientProvider) {
            // Login/WebView interception is not performed in
            // Hutatsu: no cookies, headers or passwords are
            // ever handed to an extension.
            client.setWebViewClient(object : WebViewClient {
                override suspend fun await(
                    showWebView: Boolean,
                    reason: String,
                    request: WebViewRequest<String>
                ): Result<String?> = Result.failure(
                    IllegalStateException("Login is not supported")
                )
            })
        }
        // Cross-extension providers stay empty: meta/combine
        // extensions cannot reach other extensions through
        // Hutatsu.
        if (client is MusicExtensionsProvider) {
            client.setMusicExtensions(emptyList())
        }
        if (client is LyricsExtensionsProvider) {
            client.setLyricsExtensions(emptyList())
        }
        if (client is TrackerExtensionsProvider) {
            client.setTrackerExtensions(emptyList())
        }
        if (client is MiscExtensionsProvider) {
            client.setMiscExtensions(emptyList())
        }
        if (client is LoginClient) client.setLoginUser(null)
    }

    private fun clientFor(artifactKey: String): ExtensionClient =
        synchronized(loaded) { loaded[artifactKey]?.client }
            ?: error("Extension not loaded")

    private suspend fun search(
        artifactKey: String,
        query: String
    ): List<Map<String, Any?>> {
        val client = clientFor(artifactKey) as? SearchFeedClient
            ?: error("Extension does not support search")
        val feed = client.loadSearchFeed(query)
        val tracks = mutableListOf<Track>()
        collectTracks(client, feed, tracks, 0)
        return tracks.take(100).mapNotNull { trackMap(it) }
    }

    // Iteration budget shared across one search walk: the
    // output cap alone does not bound the walk when shelves
    // or items yield nothing (categories, unopenable
    // albums) — a hostile extension could make the bridge
    // iterate a huge first page inside the call timeout.
    private class WalkBudget(var remaining: Int = 1000) {
        fun take(): Boolean = remaining-- > 0
    }

    private suspend fun collectTracks(
        // The same extension object, viewed through whichever
        // client interfaces it implements (search/album/...).
        client: Any,
        feed: Feed<Shelf>,
        out: MutableList<Track>,
        depth: Int,
        budget: WalkBudget = WalkBudget()
    ) {
        // Artist/album shelves can nest; a hostile or broken
        // extension must not recurse without bound.
        if (depth > 3) return
        val data = feed.getPagedData(feed.notSortTabs.firstOrNull())
        val page = data.pagedData.loadPage(null)
        for (shelf in page.data) {
            if (out.size >= 100) return
            if (!budget.take()) return
            when (shelf) {
                is Shelf.Lists.Tracks ->
                    out.addAll(shelf.list.take(100 - out.size))
                is Shelf.Lists.Items -> {
                    for (item in shelf.list) {
                        if (out.size >= 100) return
                        if (!budget.take()) return
                        collectItem(client, item, out, depth, budget)
                    }
                }
                is Shelf.Item ->
                    collectItem(client, shelf.media, out, depth, budget)
                is Shelf.Lists.Categories -> Unit
                is Shelf.Category -> Unit
            }
        }
    }

    private suspend fun collectItem(
        client: Any,
        item: EchoMediaItem,
        out: MutableList<Track>,
        depth: Int,
        budget: WalkBudget
    ) {
        if (out.size >= 100) return
        when (item) {
            is Track -> out.add(item)
            is Album -> {
                val albumClient = client as? AlbumClient ?: return
                val feed = albumClient.loadTracks(item) ?: return
                val page = feed.getPagedData(
                    feed.notSortTabs.firstOrNull()
                ).pagedData.loadPage(null)
                // Explicit album propagates to its tracks.
                out.addAll(
                    page.data.take(100 - out.size).map {
                        if (item.isExplicit && !it.isExplicit) {
                            it.copy(isExplicit = true)
                        } else {
                            it
                        }
                    }
                )
            }
            is Playlist -> {
                val playlistClient = client as? PlaylistClient ?: return
                val feed = playlistClient.loadTracks(item)
                val page = feed.getPagedData(
                    feed.notSortTabs.firstOrNull()
                ).pagedData.loadPage(null)
                out.addAll(page.data.take(100 - out.size))
            }
            is Artist -> {
                val artistClient = client as? ArtistClient ?: return
                collectTracks(
                        client, artistClient.loadFeed(item), out,
                        depth + 1, budget
                    )
            }
            else -> Unit
        }
    }

    /// One track for the channel, capped like a catalog
    /// entity: strings truncated to the Dart caps, artists
    /// capped BEFORE mapping names, opaque payload at most
    /// 64 KiB and depth-bounded — an oversized or over-deep
    /// payload drops the track, never crosses the channel
    /// unbounded (R78 review).
    private fun trackMap(track: Track): Map<String, Any?>? {
        val payloadJson = json.encodeToString(Track.serializer(), track)
        if (payloadJson.toByteArray(Charsets.UTF_8).size > 64 * 1024) {
            return null
        }
        val payload = json.parseToJsonElement(payloadJson).jsonObject
        if (!jsonShapeOk(payload)) return null
        val cover = (track.cover as? ImageHolder.NetworkRequestImageHolder)
            ?.request?.url
        return mapOf(
            "id" to track.id.take(512),
            "title" to track.title.take(300),
            "type" to track.type.name,
            "artists" to track.artists.take(8).map { it.name.take(200) },
            "album" to track.album?.title?.take(300),
            "durationMs" to track.duration,
            "coverUrl" to cover?.take(2048),
            "isExplicit" to track.isExplicit,
            "track" to payload.toChannelMap()
        )
    }

    /// Iterative depth/node check for a payload about to
    /// cross the channel (mirrors the Dart bind: depth <= 8).
    /// Checked before the recursive channel conversion, so
    /// a deeply nested extras object cannot overflow it.
    private fun jsonShapeOk(root: kotlinx.serialization.json.JsonElement):
        Boolean {
        var nodes = 0
        val stack = ArrayDeque<Pair<kotlinx.serialization.json.JsonElement, Int>>()
        stack.addLast(root to 0)
        while (stack.isNotEmpty()) {
            val (value, depth) = stack.removeLast()
            if (depth > 8) return false
            if (++nodes > 8192) return false
            when (value) {
                is JsonObject ->
                    value.values.forEach { stack.addLast(it to depth + 1) }
                is kotlinx.serialization.json.JsonArray ->
                    value.forEach { stack.addLast(it to depth + 1) }
                else -> Unit
            }
        }
        return true
    }

    private fun JsonObject.toChannelMap(): Map<String, Any?> =
        entries.associate { (k, v) -> k to v.toChannelValue() }

    private fun kotlinx.serialization.json.JsonElement.toChannelValue(): Any? =
        when (this) {
            is JsonObject -> toChannelMap()
            is kotlinx.serialization.json.JsonArray ->
                map { it.toChannelValue() }
            is kotlinx.serialization.json.JsonPrimitive -> when {
                isString -> content
                content == "true" -> true
                content == "false" -> false
                content == "null" -> null
                else -> content.toLongOrNull()
                    ?: content.toDoubleOrNull() ?: content
            }
            else -> null
        }

    // Depth-capped before recursion: Dart binds payloads to
    // depth <= 8, and the bridge re-checks instead of
    // trusting the channel (a deep payload must fail, not
    // overflow the stack).
    private fun channelToJson(
        value: Any?,
        depth: Int = 0
    ): kotlinx.serialization.json.JsonElement {
        require(depth <= 8) { "Catalog payload does not match" }
        return when (value) {
            null -> kotlinx.serialization.json.JsonNull
            is String -> kotlinx.serialization.json.JsonPrimitive(value)
            is Boolean -> kotlinx.serialization.json.JsonPrimitive(value)
            is Number -> kotlinx.serialization.json.JsonPrimitive(value)
            is Map<*, *> -> {
                require(value.size <= 256) {
                    "Catalog payload does not match"
                }
                JsonObject(
                    value.entries.associate {
                        it.key.toString() to
                            channelToJson(it.value, depth + 1)
                    }
                )
            }
            is List<*> -> {
                require(value.size <= 256) {
                    "Catalog payload does not match"
                }
                kotlinx.serialization.json.JsonArray(
                    value.map { channelToJson(it, depth + 1) }
                )
            }
            else -> kotlinx.serialization.json.JsonPrimitive(value.toString())
        }
    }

    private suspend fun resolve(
        artifactKey: String,
        trackMap: Map<String, Any?>,
        trackId: String?,
        isExplicit: Boolean
    ): List<Map<String, Any?>> {
        val client = clientFor(artifactKey) as? TrackClient
            ?: error("Extension does not support playback")
        val track = json.decodeFromJsonElement(
            Track.serializer(),
            channelToJson(trackMap)
        )
        // Binding: the payload Dart gated on must be the
        // payload decoded here — same id, and never explicit
        // under a clean label.
        require(trackId == null || track.id == trackId) {
            "Track payload does not match"
        }
        require(!track.isExplicit || isExplicit) {
            "Track payload does not match"
        }
        val loadedTrack = client.loadTrack(track, false)
        val out = mutableListOf<Map<String, Any?>>()
        // Cap servers/sources walked (R59 review LOW-2): a
        // broken extension must not make resolve iterate
        // without bound inside the call timeout.
        for (server in loadedTrack.servers.take(16)) {
            if (out.size >= 8) break
            val media = runCatching {
                client.loadStreamableMedia(server, false)
            }.getOrNull() ?: continue
            if (media !is Streamable.Media.Server) continue
            for (source in media.sources.take(16)) {
                if (out.size >= 8) break
                // DASH, Raw byte streams, Widevine and video
                // sources are refused honestly in v1.
                if (source !is Streamable.Source.Http) continue
                if (source.decryption != null) continue
                if (source.isVideo) continue
                if (source.type == Streamable.SourceType.DASH) continue
                out.add(
                    mapOf(
                        "url" to source.request.url.take(4096),
                        // Cap headers before the channel, like
                        // Dart re-caps them after it.
                        "headers" to source.request.headers.entries
                            .take(16)
                            .associate {
                                it.key.take(128) to it.value.take(2048)
                            },
                        "kind" to source.type.name,
                        "isVideo" to source.isVideo,
                        "isLive" to source.isLive
                    )
                )
            }
        }
        return out
    }

    // ---- catalog + radio (pilihan 18) ----
    //
    // First page only, capped here and re-capped in Dart:
    // 20 shelves, 50 entities per shelf, 200 entities/tracks
    // total, opaque payload at most 64 KiB of JSON. Category
    // shelves are skipped: their feed is a transient object
    // that cannot cross the channel, and inventing a payload
    // for it would break the binding rule. LibraryFeed is
    // never called.

    private suspend fun firstPageShelves(
        feed: Feed<Shelf>
    ): List<Map<String, Any?>> {
        val page = feed.getPagedData(feed.notSortTabs.firstOrNull())
            .pagedData.loadPage(null)
        val out = mutableListOf<Map<String, Any?>>()
        var total = 0
        // Walk budget: empty/category shelves and unmappable
        // entities do not advance the output caps, so the
        // walk itself is bounded too.
        var examined = 0
        for (shelf in page.data) {
            if (out.size >= 20 || total >= 200) break
            if (++examined > 2000) break
            val entities: List<EchoMediaItem> = when (shelf) {
                is Shelf.Lists.Tracks -> shelf.list
                is Shelf.Lists.Items -> shelf.list
                is Shelf.Item -> listOf(shelf.media)
                is Shelf.Lists.Categories -> continue
                is Shelf.Category -> continue
            }
            val subtitle = when (shelf) {
                is Shelf.Lists<*> -> shelf.subtitle
                else -> null
            }
            val mapped = mutableListOf<Map<String, Any?>>()
            for (item in entities) {
                if (mapped.size >= 50 || total >= 200) break
                if (++examined > 2000) break
                val entity = entityMap(item) ?: continue
                mapped.add(entity)
                total++
            }
            if (mapped.isEmpty()) continue
            out.add(
                mapOf(
                    "id" to shelf.id.take(512),
                    "title" to shelf.title.take(300),
                    "subtitle" to subtitle?.take(300),
                    "entities" to mapped
                )
            )
        }
        return out
    }

    private suspend fun firstPageTracks(
        feed: Feed<Track>,
        inheritedExplicit: Boolean
    ): List<Map<String, Any?>> {
        val page = feed.getPagedData(feed.notSortTabs.firstOrNull())
            .pagedData.loadPage(null)
        return page.data.take(200).mapNotNull { track ->
            trackMap(
                if (inheritedExplicit && !track.isExplicit) {
                    track.copy(isExplicit = true)
                } else {
                    track
                }
            )
        }
    }

    /// One catalog entity. Artist/Playlist/Radio have no
    /// explicit flag in the Echo model: `isExplicit` is sent
    /// as null (unknown), never as a fabricated clean.
    private fun entityMap(item: EchoMediaItem): Map<String, Any?>? {
        val kind = when (item) {
            is Track -> "track"
            is Album -> "album"
            is Artist -> "artist"
            is Playlist -> "playlist"
            is Radio -> "radio"
        }
        if (item is Track &&
            (item.type == Track.Type.Video ||
                item.type == Track.Type.HorizontalVideo)
        ) {
            return null
        }
        val payloadJson = when (item) {
            is Track -> json.encodeToString(Track.serializer(), item)
            is Album -> json.encodeToString(Album.serializer(), item)
            is Artist -> json.encodeToString(Artist.serializer(), item)
            is Playlist ->
                json.encodeToString(Playlist.serializer(), item)
            is Radio -> json.encodeToString(Radio.serializer(), item)
        }
        if (payloadJson.toByteArray(Charsets.UTF_8).size > 64 * 1024) {
            return null
        }
        val payload = json.parseToJsonElement(payloadJson).jsonObject
        if (!jsonShapeOk(payload)) return null
        val cover = (item.cover as? ImageHolder.NetworkRequestImageHolder)
            ?.request?.url
        // Artists capped before mapping names; strings capped
        // to the Dart limits before crossing the channel.
        val artists = when (item) {
            is Track -> item.artists.take(8).map { it.name.take(200) }
            is EchoMediaItem.Lists ->
                item.artists.take(8).map { it.name.take(200) }
            else -> emptyList()
        }
        return mapOf(
            "kind" to kind,
            "id" to item.id.take(512),
            "title" to item.title.take(300),
            "subtitle" to item.subtitleWithOutE?.take(300),
            "artists" to artists,
            "coverUrl" to cover?.take(2048),
            "isExplicit" to when (item) {
                is Track -> item.isExplicit
                is Album -> item.isExplicit
                else -> null
            },
            "isRadioSupported" to item.isRadioSupported,
            "trackCount" to (item as? EchoMediaItem.Lists)?.trackCount,
            "durationMs" to when (item) {
                is Track -> item.duration
                is EchoMediaItem.Lists -> item.duration
                else -> null
            },
            "type" to (item as? Track)?.type?.name,
            "payload" to payload.toChannelMap()
        )
    }

    private fun decodeEntity(
        kind: String,
        entityId: String,
        isExplicit: Boolean,
        payload: Map<String, Any?>
    ): EchoMediaItem {
        val element = channelToJson(payload)
        val item: EchoMediaItem = when (kind) {
            "track" -> json.decodeFromJsonElement(Track.serializer(), element)
            "album" -> json.decodeFromJsonElement(Album.serializer(), element)
            "artist" ->
                json.decodeFromJsonElement(Artist.serializer(), element)
            "playlist" ->
                json.decodeFromJsonElement(Playlist.serializer(), element)
            "radio" -> json.decodeFromJsonElement(Radio.serializer(), element)
            else -> error("Unknown catalog kind")
        }
        // Binding: decoded entity must be the entity Dart
        // gated on, and never explicit under a clean label.
        require(item.id == entityId) { "Catalog payload does not match" }
        val itemExplicit = when (item) {
            is Track -> item.isExplicit
            is Album -> item.isExplicit
            else -> false
        }
        require(!itemExplicit || isExplicit) {
            "Catalog payload does not match"
        }
        return item
    }

    private suspend fun homeFeed(
        artifactKey: String
    ): Map<String, Any?> {
        val client = clientFor(artifactKey) as? HomeFeedClient
            ?: return mapOf("supported" to false)
        return mapOf(
            "supported" to true,
            "shelves" to firstPageShelves(client.loadHomeFeed())
        )
    }

    private suspend fun catalogDetail(
        artifactKey: String,
        kind: String,
        entityId: String,
        isExplicit: Boolean,
        payload: Map<String, Any?>
    ): Map<String, Any?> {
        val client = clientFor(artifactKey)
        val item = decodeEntity(kind, entityId, isExplicit, payload)
        var header: EchoMediaItem = item
        var tracks = emptyList<Map<String, Any?>>()
        var shelves = emptyList<Map<String, Any?>>()
        when (item) {
            is Album -> {
                val albumClient = client as? AlbumClient
                    ?: return mapOf("supported" to false)
                val loaded = albumClient.loadAlbum(item)
                header = loaded
                val inherited = isExplicit || loaded.isExplicit
                albumClient.loadTracks(loaded)?.let {
                    tracks = firstPageTracks(it, inherited)
                }
                albumClient.loadFeed(loaded)?.let {
                    shelves = firstPageShelves(it)
                }
            }
            is Artist -> {
                val artistClient = client as? ArtistClient
                    ?: return mapOf("supported" to false)
                val loaded = artistClient.loadArtist(item)
                header = loaded
                shelves = firstPageShelves(artistClient.loadFeed(loaded))
            }
            is Playlist -> {
                val playlistClient = client as? PlaylistClient
                    ?: return mapOf("supported" to false)
                val loaded = playlistClient.loadPlaylist(item)
                header = loaded
                tracks = firstPageTracks(
                    playlistClient.loadTracks(loaded), isExplicit
                )
                playlistClient.loadFeed(loaded)?.let {
                    shelves = firstPageShelves(it)
                }
            }
            is Radio -> {
                val radioClient = client as? RadioClient
                    ?: return mapOf("supported" to false)
                val loaded = radioClient.loadRadio(item)
                header = loaded
                tracks = firstPageTracks(
                    radioClient.loadTracks(loaded), isExplicit
                )
            }
            is Track -> return mapOf("supported" to false)
        }
        val entity = entityMap(header) ?: error("Catalog entity unusable")
        return mapOf(
            "supported" to true,
            "entity" to entity,
            "tracks" to tracks,
            "shelves" to shelves
        )
    }

    private suspend fun radio(
        artifactKey: String,
        kind: String,
        entityId: String,
        isExplicit: Boolean,
        payload: Map<String, Any?>
    ): Map<String, Any?> {
        val client = clientFor(artifactKey) as? RadioClient
            ?: return mapOf("supported" to false)
        val seed = decodeEntity(kind, entityId, isExplicit, payload)
        require(seed !is Radio) { "Radio cannot seed radio" }
        val generated = client.loadRadio(client.radio(seed, null))
        val entity = entityMap(generated)
            ?: error("Catalog entity unusable")
        return mapOf(
            "supported" to true,
            "entity" to entity,
            "tracks" to firstPageTracks(
                client.loadTracks(generated), isExplicit
            ),
            "shelves" to emptyList<Map<String, Any?>>()
        )
    }

    // ---- lyrics (ronde 77) ----
    private suspend fun lyrics(
        artifactKey: String,
        clientId: String,
        trackMap: Map<String, Any?>
    ): Map<String, Any?>? {
        val client = clientFor(artifactKey) as? LyricsClient
            ?: error("Extension does not support lyrics")
        val track = json.decodeFromJsonElement(
            Track.serializer(),
            channelToJson(trackMap)
        )
        val feed = client.searchTrackLyrics(clientId, track)
        val data = feed.getPagedData(feed.notSortTabs.firstOrNull())
        val page = data.pagedData.loadPage(null)
        for (candidate in page.data.take(5)) {
            val loaded = runCatching {
                client.loadLyrics(candidate)
            }.getOrNull() ?: continue
            val mapped = lyricsMap(loaded)
            if (mapped != null) return mapped
        }
        return null
    }

    private fun lyricsMap(lyrics: Lyrics): Map<String, Any?>? {
        fun itemMap(item: Lyrics.Item): Map<String, Any?> = mapOf(
            "text" to item.text.take(500),
            "startMs" to item.startTime,
            "endMs" to item.endTime
        )
        val base = mapOf<String, Any?>(
            "id" to lyrics.id.take(200),
            "title" to lyrics.title.take(500),
            "subtitle" to lyrics.subtitle?.take(500)
        )
        return when (val lyric = lyrics.lyrics) {
            is Lyrics.Simple -> if (lyric.text.isBlank()) null
                else base + mapOf(
                    "kind" to "Simple",
                    "text" to lyric.text.take(100_000)
                )
            is Lyrics.Timed -> if (lyric.list.isEmpty()) null
                else base + mapOf(
                    "kind" to "Timed",
                    "lines" to lyric.list.take(2000).map { itemMap(it) }
                )
            is Lyrics.WordByWord -> if (lyric.list.isEmpty()) null
                else base + mapOf(
                    "kind" to "WordByWord",
                    "lines" to lyric.list.take(2000).map { line ->
                        val words = line.take(64).map { itemMap(it) }
                        mapOf(
                            "text" to line.take(64)
                                .joinToString(" ") { it.text.take(500) }
                                .take(500),
                            "startMs" to (line.firstOrNull()?.startTime ?: 0L),
                            "endMs" to (line.lastOrNull()?.endTime ?: 0L),
                            "words" to words
                        )
                    }
                )
            null -> null
        }
    }
}
