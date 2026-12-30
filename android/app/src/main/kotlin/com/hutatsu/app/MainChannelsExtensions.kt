package com.hutatsu.app

import android.content.pm.ActivityInfo
import androidx.work.Constraints
import androidx.work.ExistingWorkPolicy
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.workDataOf
import java.util.concurrent.TimeUnit
import android.content.pm.PackageManager
import android.net.Uri
import com.hutatsu.app.aniyomi.AniyomiBridge
import com.hutatsu.app.cast.CastManager
import com.hutatsu.app.mihon.MihonBridge
import com.hutatsu.app.tsundoku.TsundokuBridge
import com.hutatsu.app.ireader.IReaderBridge
import com.hutatsu.app.kotatsu.KotatsuBridge
import com.hutatsu.app.echo.EchoBridge
import com.hutatsu.app.dexgate.HutatsuExtDexBridge
import com.hutatsu.app.extensions.SecondaryExtensionBridge
import com.hutatsu.app.tiles.TileBridge
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

// Extracted from MainActivity (god file ronde 5): extension functions
// on MainActivity, same package. Pure mechanical move, no behavior change.

internal fun MainActivity.registerExtensionChannels(flutterEngine: FlutterEngine) {
    // Aniyomi channel: load Aniyomi anime-extension APKs, register sources,
    // and expose them to the Flutter layer for browse/search/play. Mirrors the
    // CloudStream channel registration style above.
    val aniyomiChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/aniyomi")
    AniyomiBridge(applicationContext, extensionScope("aniyomi")).attach(aniyomiChannel)

    // Mihon channel: same idea for manga — load Mihon manga-extension APKs,
    // register sources, and expose them for browse/search/read. Separate
    // bridge and separate source registry from Aniyomi's; nothing shared.
    val mihonChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/mihon")
    MihonBridge(applicationContext, extensionScope("mihon")).attach(mihonChannel)

    // Tsundoku channel (ronde 53): novel DEX extensions, separate
    // bridge/registry/gate identity from Mihon.
    val tsundokuChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/tsundoku")
    TsundokuBridge(applicationContext, extensionScope("tsundoku")).attach(tsundokuChannel)

    // IReader channel (ronde 54): novel DEX extensions, separate
    // bridge/registry/gate identity from Tsundoku and Mihon.
    val ireaderChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/ireader")
    IReaderBridge(applicationContext, extensionScope("ireader")).attach(ireaderChannel)
    val kotatsuChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/kotatsu")
    KotatsuBridge(applicationContext, extensionScope("kotatsu")).attach(kotatsuChannel)
    val echoChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/echo")
    EchoBridge(applicationContext, extensionScope("echo")).attach(echoChannel)
    // Ekstensi Terkelola R2.3: loader DEX in-process paket R2
    // (gerbang pin native sebelum classloader, rollback di Dart).
    val hutatsuExtChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/ext_dex")
    HutatsuExtDexBridge.attach(applicationContext, extensionScope("hutatsu_ext"), hutatsuExtChannel)

    // Secondary extension APKs (Model B, AIDL IPC). Opt-in behind a Dart feature flag;
    // registering the channel does not alter Model A (headless JS) behavior.
    val secondaryExtChannel = MethodChannel(
        flutterEngine.dartExecutor.binaryMessenger,
        SecondaryExtensionBridge.CHANNEL_NAME,
    )
    SecondaryExtensionBridge(applicationContext).attach(secondaryExtChannel)

    // Tile channel: decodes just the visible region of a tall manga/manhwa
    // page (BitmapRegionDecoder) instead of the whole page, for the reader's
    // tiled-page path. Same registration shape as the two bridges above.
    val tileChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/tiles")
    TileBridge(extensionScope("tiles")).attach(tileChannel)

    // Novel-fetch channel: routes the LNReader plugin's HTTP requests
    // through native OkHttp (see NovelHttp.kt) instead of Dio/dart:io.
    // Android's platform TLS stack gets a Chrome-like fingerprint that
    // Cloudflare-gated novel hosts (webnovel.com) don't 403 — headers
    // alone don't clear that gate. Dart falls back to Dio itself if this
    // channel throws or is missing, so a bad response here never breaks
    // a working source.
    // The novel client must present the device's real WebView UA — see
    // NovelHttp.deviceUserAgent. It is read on the first novel request, not
    // here: reading it starts Chromium, which cost ~1.5 s of the main
    // thread at every app start.
    NovelHttp.appContext = applicationContext
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/novel_http")
        .setMethodCallHandler { call, result ->
            if (call.method != "request") {
                result.notImplemented()
                return@setMethodCallHandler
            }
            val url = call.argument<String>("url")
            if (url.isNullOrBlank()) {
                result.error("bad_args", "url required", null)
                return@setMethodCallHandler
            }
            val method = call.argument<String>("method") ?: "GET"
            @Suppress("UNCHECKED_CAST")
            val headers = call.argument<Map<String, String>>("headers") ?: emptyMap()
            val body = call.argument<String>("body")
            CoroutineScope(Dispatchers.IO).launch {
                try {
                    val resp = NovelHttp.request(url, method, headers, body)
                    runOnUiThread {
                        result.success(
                            mapOf(
                                "status" to resp.status,
                                "body" to resp.body,
                                "url" to resp.url,
                                "headers" to resp.headers,
                                "cloudflare" to resp.cloudflare,
                            ),
                        )
                    }
                } catch (e: Exception) {
                    runOnUiThread { result.error("novel_http_failed", e.message, null) }
                }
            }
        }

    // Device-class detection: lets Dart know if the app is running on an
    // Android TV / Leanback device. Returns false on phones/tablets so every
    // TV layout branch is a no-op on the phone build.
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.hutatsu.app/device")
        .setMethodCallHandler { call, result ->
            when (call.method) {
                // Use PackageManager's ABI-specific extraction directory,
                // rather than relying on the device linker's basename search.
                "mpvLibraryPath" -> {
                    val library = java.io.File(applicationInfo.nativeLibraryDir, "libmpv.so")
                    if (library.isFile) {
                        result.success(library.absolutePath)
                    } else {
                        result.error("native_library_missing",
                            "libmpv.so missing from ${library.parent}; ABIs=${android.os.Build.SUPPORTED_ABIS.joinToString()}", null)
                    }
                }
                // Both landscape sides by sensor, even with Auto-rotate off. Flutter's
                // own landscape lock maps to USER_LANDSCAPE, which obeys that toggle.
                "sensorLandscape" -> {
                    requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
                    result.success(null)
                }
                "isTv" -> {
                    val uiModeManager = getSystemService(android.content.Context.UI_MODE_SERVICE) as android.app.UiModeManager
                    val isTv = uiModeManager.currentModeType == android.content.res.Configuration.UI_MODE_TYPE_TELEVISION ||
                            packageManager.hasSystemFeature(android.content.pm.PackageManager.FEATURE_LEANBACK) ||
                            packageManager.hasSystemFeature("android.software.leanback_only")
                    result.success(isTv)
                }
                // Does a SAF content:// document still exist on disk? Used by
                // the Downloads screen to prune entries whose file was deleted
                // outside the app. On ANY uncertainty we return true so a valid
                // download is never wrongly removed from the list.
                "documentExists" -> {
                    val uriStr = call.argument<String>("uri")
                    if (uriStr.isNullOrEmpty()) {
                        result.success(true)
                        return@setMethodCallHandler
                    }
                    val exists = try {
                        androidx.documentfile.provider.DocumentFile
                            .fromSingleUri(applicationContext, android.net.Uri.parse(uriStr))
                            ?.exists() ?: true
                    } catch (e: Exception) {
                        true
                    }
                    result.success(exists)
                }
                // Byte size of a SAF content:// document (-1 if unknown) —
                // lets the download content-guard reject a tiny stub (e.g. a
                // DASH .mpd manifest MovieBox serves) that landed in a custom
                // folder, same as it already does for default downloads.
                "documentSize" -> {
                    val uriStr = call.argument<String>("uri")
                    if (uriStr.isNullOrEmpty()) {
                        result.success(-1L)
                        return@setMethodCallHandler
                    }
                    val size = try {
                        androidx.documentfile.provider.DocumentFile
                            .fromSingleUri(applicationContext, android.net.Uri.parse(uriStr))
                            ?.length() ?: -1L
                    } catch (e: Exception) {
                        -1L
                    }
                    result.success(size)
                }
                // Move a finished local file into a user-picked SAF tree
                // folder (persisted permission → works without a foreground
                // activity). Used by HLS downloads, whose background isolate
                // can't do the SAF write. Returns the new content:// URI (or
                // null on failure, so the caller keeps the local file).
                "moveIntoTree" -> {
                    val localPath = call.argument<String>("localPath")
                    val treeUri = call.argument<String>("treeUri")
                    val filename = call.argument<String>("filename")
                    val mimeType = call.argument<String>("mimeType") ?: "video/mp4"
                    if (localPath.isNullOrEmpty() || treeUri.isNullOrEmpty() || filename.isNullOrEmpty()) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    executor.execute {
                        val out: String? = try {
                            val tree = androidx.documentfile.provider.DocumentFile
                                .fromTreeUri(applicationContext, android.net.Uri.parse(treeUri))
                            tree?.findFile(filename)?.delete() // replace an old copy
                            val doc = tree?.createFile(mimeType, filename)
                            if (doc != null) {
                                applicationContext.contentResolver.openOutputStream(doc.uri)?.use { os ->
                                    java.io.File(localPath).inputStream().use { it.copyTo(os) }
                                }
                                java.io.File(localPath).delete()
                                doc.uri.toString()
                            } else {
                                null
                            }
                        } catch (e: Exception) {
                            null
                        }
                        runOnUiThread { result.success(out) }
                    }
                }
                else -> result.notImplemented()
            }
        }

    // Cast channel: load media onto a Chromecast + transport controls.
    // CastContext init is guarded in CastManager — safe on devices without Play Services.
    val cm = CastManager(this).also { castManager = it }
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/cast")
        .setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "init" -> result.success(cm.init())
                    "loadMedia" -> {
                        @Suppress("UNCHECKED_CAST")
                        val args = call.arguments as? Map<String, Any?> ?: emptyMap()
                        cm.loadMedia(args)
                        result.success(null)
                    }
                    "play" -> { cm.play(); result.success(null) }
                    "pause" -> { cm.pause(); result.success(null) }
                    "seek" -> {
                        val ms = (call.argument<Number>("ms") ?: 0).toInt()
                        cm.seek(ms)
                        result.success(null)
                    }
                    "stop" -> { cm.stop(); result.success(null) }
                    "pickDevice" -> { cm.pickDevice(); result.success(null) }
                    "startDiscovery" -> { cm.startDiscovery(); result.success(null) }
                    "stopDiscovery" -> { cm.stopDiscovery(); result.success(null) }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("cast_error", e.message, null)
            }
        }
    EventChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/cast/events")
        .setStreamHandler(cm)

    // B4: persistent OS scheduler for the managed-extension
    // index retry. Unique one-time WorkManager work; the
    // worker only stamps a due marker (no network, no
    // install, no arbitrary code). retryAt is the earliest
    // time, not a promise — Doze/battery saver may delay.
    MethodChannel(
        flutterEngine.dartExecutor.binaryMessenger,
        "hutatsu/index_retry_scheduler",
    ).setMethodCallHandler { call, result ->
        when (call.method) {
            "schedule" -> {
                val uniqueName =
                    call.argument<String>("uniqueName")
                val delayMs =
                    (call.argument<Number>("delayMs") ?: 0L)
                        .toLong()
                val attempt =
                    (call.argument<Number>("attempt") ?: 0)
                        .toInt()
                val requiresNetwork =
                    call.argument<Boolean>("requiresNetwork")
                        ?: true
                val requiresBatteryNotLow =
                    call.argument<Boolean>(
                        "requiresBatteryNotLow",
                    ) ?: true
                if (uniqueName != "hutatsu-index-retry" ||
                    attempt !in 1..IndexRetryWorker.MAX_ATTEMPT
                ) {
                    result.success(false)
                    return@setMethodCallHandler
                }
                val clampedDelayMs = delayMs.coerceIn(
                    60_000L,
                    7L * 24 * 60 * 60 * 1000,
                )
                val constraints = Constraints.Builder()
                    .apply {
                        if (requiresNetwork) {
                            setRequiredNetworkType(
                                NetworkType.CONNECTED,
                            )
                        }
                        if (requiresBatteryNotLow) {
                            setRequiresBatteryNotLow(true)
                        }
                    }
                    .build()
                val request =
                    OneTimeWorkRequestBuilder<IndexRetryWorker>()
                        .setInitialDelay(
                            clampedDelayMs,
                            TimeUnit.MILLISECONDS,
                        )
                        .setConstraints(constraints)
                        .setInputData(
                            workDataOf(
                                IndexRetryWorker.KEY_ATTEMPT to
                                    attempt,
                            ),
                        )
                        .addTag(uniqueName)
                        .build()
                WorkManager.getInstance(applicationContext)
                    .enqueueUniqueWork(
                        uniqueName,
                        ExistingWorkPolicy.REPLACE,
                        request,
                    )
                result.success(true)
            }
            "cancel" -> {
                val uniqueName =
                    call.argument<String>("uniqueName")
                if (uniqueName == "hutatsu-index-retry") {
                    WorkManager.getInstance(applicationContext)
                        .cancelUniqueWork(uniqueName)
                    result.success(true)
                } else {
                    result.success(false)
                }
            }
            "takeDue" -> {
                val prefs = getSharedPreferences(
                    IndexRetryWorker.PREFS,
                    android.content.Context.MODE_PRIVATE,
                )
                val attempt = prefs.getInt(
                    IndexRetryWorker.KEY_DUE_ATTEMPT,
                    0,
                )
                val atMs = prefs.getLong(
                    IndexRetryWorker.KEY_DUE_AT_MS,
                    0L,
                )
                prefs.edit()
                    .remove(IndexRetryWorker.KEY_DUE_ATTEMPT)
                    .remove(IndexRetryWorker.KEY_DUE_AT_MS)
                    .apply()
                if (attempt in 1..IndexRetryWorker.MAX_ATTEMPT &&
                    atMs > 0L
                ) {
                    result.success(
                        mapOf(
                            "attempt" to attempt,
                            "atMs" to atMs,
                        ),
                    )
                } else {
                    result.success(null)
                }
            }
            else -> result.notImplemented()
        }
    }
}
