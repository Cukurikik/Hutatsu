package com.hutatsu.app

import android.net.Uri
import android.os.storage.StorageManager
import android.util.Log
import com.hutatsu.app.cloudstream.PluginHost
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

// Extracted from MainActivity (god file ronde 5): extension functions
// on MainActivity, same package. Pure mechanical move, no behavior change.

internal fun MainActivity.registerCoreChannels(flutterEngine: FlutterEngine) {
    // "hutatsu/companion": Dart <-> native for the phone remote. On the TV,
    // CompanionReceiver uses it to ask Dart for catalogue actions, and Dart
    // reports catalogue `playbackError`s here; every other call goes to the
    // phone-side RemoteCompanionBridge.
    CompanionReceiver.activity = this
    CompanionReceiver.channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/companion").also { channel ->
        channel.setMethodCallHandler { call, result ->
            if (call.method == "playbackError") {
                CompanionReceiver.catalogueError = call.arguments as? String
                result.success(null)
            } else companionRemote.handle(call, result)
        }
    }
    EventChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/player_orientation")
        .setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
                playerOrientationObserver?.disable()
                playerOrientationObserver = PhoneOrientationObserver(this@registerCoreChannels) {
                    events.success(it)
                }.also { it.enable() }
            }
            override fun onCancel(arguments: Any?) {
                playerOrientationObserver?.disable()
                playerOrientationObserver = null
            }
        })
    // Share-target channel (Audit Skills B1): Dart takes parked
    // ACTION_SEND text (take clears, so cold + resume never deliver
    // twice). Dart re-caps and gates Kids/incognito/identity.
    shareTargetChannel = MethodChannel(
        flutterEngine.dartExecutor.binaryMessenger,
        "hutatsu/share_target",
    ).also { ch ->
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "takePendingShares" -> {
                    val items = synchronized(pendingShares) {
                        val copy = pendingShares.toList()
                        pendingShares.clear()
                        copy
                    }
                    result.success(items)
                }
                else -> result.notImplemented()
            }
        }
    }
    // C7: FLAG_SECURE per sensitive route (login/pairing/backup/
    // profile lock). Dart SecureScreenObserver decides by route
    // name; this handler only flips the window flag.
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/secure_screen")
        .setMethodCallHandler { call, result ->
            if (call.method == "setSecure") {
                val secure = call.argument<Boolean>("secure") ?: false
                runOnUiThread {
                    if (secure) {
                        window.addFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(android.view.WindowManager.LayoutParams.FLAG_SECURE)
                    }
                }
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    discordPresence = DiscordPresenceBridge(this, flutterEngine.dartExecutor.binaryMessenger)
    ContinueWidget.register(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
    WatchNextChannel.register(applicationContext, flutterEngine.dartExecutor.binaryMessenger)

    // Bridge mega-repo plugins → our repo list: when a plugin's load() calls
    // RepositoryManager.addRepository(...), forward each URL to Dart so it
    // goes through the real CloudStreamManager.addRepo(). Purely additive.
    com.lagradost.cloudstream3.plugins.RepositoryManager.onRepoAdded = { url ->
        runOnUiThread { csChannel?.invokeMethod("onRepoAdded", url) }
    }

    // Same idea for a Cloudflare challenge PluginHost's shared-client
    // interceptor sees (applyBaseClient): forward host + best-effort
    // source id so Dart can flag it in the same CfSolveNeeded latch the
    // JS-provider path uses. Static wiring — doesn't force `host` (the
    // lazy PluginHost) to construct here.
    PluginHost.onCfChallenge = { chHost, chUrl, sourceId ->
        runOnUiThread {
            csChannel?.invokeMethod(
                "onCfChallenge",
                mapOf("host" to chHost, "url" to chUrl, "sourceId" to sourceId),
            )
        }
    }

    // TV ExoPlayer spike (SP0) — register the SurfaceView PlatformView.
    flutterEngine.platformViewsController.registry.registerViewFactory(
        "hutatsu/exoplayer_view",
        ExoPlayerViewFactory(flutterEngine.dartExecutor.binaryMessenger),
    )

    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
        .setMethodCallHandler { call, result ->
            when (call.method) {
                "frame" -> {
                    val url = call.argument<String>("url")
                    val positionMs = (call.argument<Number>("positionMs") ?: 0).toLong()
                    val headers = call.argument<Map<String, String>>("headers")
                    val maxWidth = (call.argument<Number>("maxWidth") ?: 320).toInt()
                    if (url == null) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    executor.execute {
                        val bytes = extractFrame(url, positionMs, headers, maxWidth)
                        runOnUiThread { result.success(bytes) }
                    }
                }
                "release" -> {
                    executor.execute {
                        releaseRetriever()
                        runOnUiThread { result.success(null) }
                    }
                }
                else -> result.notImplemented()
            }
        }

    // Online scrub previews — keyframe_thumbs (standalone range-request +
    // single-keyframe decode, no mpv involved). Same executor as the local
    // (MMR) "frame" channel above: the two never run for the same preview
    // session, so sharing the thread is free.
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/keyframe_thumbs")
        .setMethodCallHandler { call, result ->
            when (call.method) {
                "frame" -> {
                    val url = call.argument<String>("url")
                    val positionMs = (call.argument<Number>("positionMs") ?: 0).toLong()
                    val headers = call.argument<Map<String, String>>("headers")
                    if (url == null) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    val flatHeaders = headers?.flatMap { (k, v) -> listOf(k, v) }
                        ?.toTypedArray() ?: arrayOf()
                    executor.execute {
                        val bytes = try {
                            keyframethumbs.Native.requestThumbnail(url, positionMs, flatHeaders)
                        } catch (e: Throwable) {
                            android.util.Log.e("KeyframeThumbs", "requestThumbnail failed", e)
                            null
                        }
                        runOnUiThread {
                            result.success(if (bytes == null || bytes.isEmpty()) null else bytes)
                        }
                    }
                }
                "release" -> executor.execute {
                    runCatching { keyframethumbs.Native.releaseThumbnailSession() }
                    runOnUiThread { result.success(null) }
                }
                else -> result.notImplemented()
            }
        }

    // Manga page OCR/offline translation. Kept on its own method channel so
    // the reader feature does not alter player or source bridge behavior.
    MethodChannel(
        flutterEngine.dartExecutor.binaryMessenger,
        "hutatsu/manga_translation",
    ).setMethodCallHandler(MangaTranslationBridge(applicationContext))

    // External-player channel: list installed players + hand a stream off to
    // one via ACTION_VIEW (URL + headers + subtitles + title).
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/external_player")
        .setMethodCallHandler { call, result ->
            when (call.method) {
                "getPlayers" -> result.success(installedPlayers())
                "launch" -> launchExternal(call, result)
                "proxyUrl" -> {
                    try {
                        val url = call.argument<String>("url")
                        @Suppress("UNCHECKED_CAST")
                        val headers = (call.argument<Map<String, String>>("headers"))
                            ?: emptyMap()
                        if (url.isNullOrEmpty()) {
                            result.success(null)
                        } else {
                            result.success(ExternalStreamProxy.proxyUrl(url, headers))
                        }
                    } catch (e: Exception) {
                        android.util.Log.w("ext-player", "proxyUrl failed: ${e.message}")
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }

    // Unknown document providers return null rather than measuring a different drive.
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/storage")
        .setMethodCallHandler { call, result ->
            when (call.method) {
                "freeBytes" -> {
                    try {
                        val destination = call.argument<String>("destination")
                        val privateStorage = call.argument<Boolean>("privateStorage") == true
                        val storagePath = when {
                            privateStorage -> applicationContext.filesDir.path
                            destination.isNullOrBlank() -> android.os.Environment.getExternalStorageDirectory().path
                            destination.startsWith("/") -> destination
                            destination.startsWith("content://") -> {
                                val root = android.provider.DocumentsContract
                                    .getTreeDocumentId(Uri.parse(destination)).substringBefore(':')
                                val sm = getSystemService(android.content.Context.STORAGE_SERVICE) as StorageManager
                                getExternalFilesDirs(null).firstOrNull { file ->
                                    if (file == null) false else {
                                        val volume = sm.getStorageVolume(file)
                                        if (root.equals("primary", ignoreCase = true)) volume?.isPrimary == true
                                        else volume?.uuid?.equals(root, ignoreCase = true) == true
                                    }
                                }?.path
                            }
                            else -> null
                        }
                        result.success(storagePath?.let { android.os.StatFs(it).availableBytes })
                    } catch (e: Exception) {
                        android.util.Log.w("storage", "freeBytes failed: ${e.message}")
                        result.success(null)
                    }
                }
                else -> result.notImplemented()
            }
        }

    // Volume-key paging: the reader turns this on while it's open and off
    // when it closes. Bidirectional — Dart sets the flag, native pushes
    // "volumeKey" back with the direction.
    volumeKeyChannel = MethodChannel(
        flutterEngine.dartExecutor.binaryMessenger,
        "hutatsu/volume_keys",
    ).apply {
        setMethodCallHandler { call, result ->
            when (call.method) {
                "setEnabled" -> {
                    volumeKeyPaging = call.argument<Boolean>("enabled") ?: false
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
