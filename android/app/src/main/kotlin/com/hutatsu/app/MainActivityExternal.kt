package com.hutatsu.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.speech.RecognizerIntent
import android.util.Log
import android.view.View
import android.view.ViewGroup
import android.view.inputmethod.InputMethodManager
import androidx.core.content.ContextCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import com.hutatsu.app.cloudstream.CsPluginLoaderActivity
import java.util.concurrent.TimeUnit
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

// Extracted from MainActivity (god file ronde 5): extension functions
// on MainActivity, same package. Pure mechanical move, no behavior change.

// The known players first, in the curated order above, then anything else on
// the device that can open a video.
//
// The hardcoded list used to be the whole answer, which meant a player we'd
// never heard of was invisible even when installed — the picker claimed the
// user had nothing when they had Kodi or their OEM's player sitting right
// there. Known players stay on top because their intent extras are known, so
// subtitles and the resume position actually reach them; the rest play fine
// but may ignore those extras, which is why they're flagged for the UI to
// show under their own heading.
internal fun MainActivity.installedPlayers(): List<Map<String, String>> {
    val out = mutableListOf<Map<String, String>>()
    val seen = mutableSetOf<String>()
    for ((pkg, label) in knownPlayers) {
        try {
            packageManager.getPackageInfo(pkg, 0)
            if (seen.add(pkg)) {
                out.add(mapOf("package" to pkg, "label" to label, "known" to "1"))
            }
        } catch (_: Exception) { /* not installed */ }
    }
    // Probed with an https URL because that's what we actually hand over —
    // an app that only claims content:// or file:// can't play our streams,
    // so leaving it out of the list is the correct answer, not a gap.
    for (mime in arrayOf("video/*", "application/x-mpegURL")) {
        try {
            val probe = Intent(Intent.ACTION_VIEW).setDataAndType(
                Uri.parse("https://example.com/video.mp4"),
                mime,
            )
            // MATCH_DEFAULT_ONLY: startActivity needs CATEGORY_DEFAULT on the
            // target filter, so anything without it would fail to launch.
            val hits = packageManager.queryIntentActivities(
                probe,
                PackageManager.MATCH_DEFAULT_ONLY,
            )
            for (ri in hits) {
                val info = ri.activityInfo ?: continue
                val pkg = info.packageName ?: continue
                if (pkg == packageName || !seen.add(pkg)) continue
                // The application label, not the activity's — activity labels
                // are often "Open with …" or blank.
                val label = info.applicationInfo
                    ?.let { packageManager.getApplicationLabel(it).toString() }
                    ?.takeIf { it.isNotBlank() }
                    ?: pkg
                out.add(mapOf("package" to pkg, "label" to label, "known" to "0"))
            }
        } catch (e: Exception) {
            Log.w(MainActivity.TAG, "queryIntentActivities($mime) failed: ${e.message}")
        }
    }
    return out
}

/// A content:// URI another app may read for [path], or null when the
/// file is outside the dirs res/xml/video_paths.xml covers (or is gone).
///
/// Android 7+ throws FileUriExposedException for a file:// handed to
/// another app, so a FileProvider is the only way to pass a downloaded
/// episode to an external player.
internal fun MainActivity.sharableUri(path: String): android.net.Uri? = try {
    androidx.core.content.FileProvider.getUriForFile(
        this,
        "$packageName.videoprovider",
        java.io.File(path),
    )
} catch (e: Exception) {
    Log.w(MainActivity.TAG, "no content uri for a downloaded file: ${e.message}")
    null
}

/// Downloaded sidecars live in private app_flutter storage, which the
/// FileProvider intentionally does not expose. Copy only the subtitle file
/// into its configured cache path, then hand the cache content URI to the
/// external player. Cache files remain available after this activity
/// returns and Android may evict them when storage is needed.
internal fun MainActivity.shareSubtitleFile(path: String): Uri? {
    val shared = stageSubtitleFile(path, cacheDir, ::sharableUri)
    if (shared == null) {
        Log.w(MainActivity.TAG, "could not stage subtitle for external playback: $path")
    }
    return shared
}

@Suppress("UNCHECKED_CAST")
internal fun MainActivity.launchExternal(call: MethodCall, result: MethodChannel.Result) {
    try {
        val url = call.argument<String>("url")
        if (url == null) { result.success(mapOf("launched" to false)); return }
        val pkg = call.argument<String>("package")
        val title = call.argument<String>("title")
        val headers = call.argument<Map<String, String>>("headers")
        val positionMs = (call.argument<Number>("positionMs") ?: 0).toLong()
        val subs = call.argument<List<Map<String, String>>>("subtitles")
        val lower = url.lowercase()
        val mime = when {
            lower.contains("m3u8") -> "application/x-mpegURL" // HLS (incl. ?token= URLs)
            lower.contains(".mpd") -> "application/dash+xml"  // MPEG-DASH
            else -> "video/*"
        }

        val intent = Intent(Intent.ACTION_VIEW)
        intent.setDataAndType(Uri.parse(url), mime)
        if (!pkg.isNullOrEmpty()) intent.setPackage(pkg)
        // No FLAG_ACTIVITY_NEW_TASK: it would break startActivityForResult,
        // and we need the result back to know if the player actually played.
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)

        title?.let { intent.putExtra("title", it); intent.putExtra("name", it) }
        if (positionMs > 0) intent.putExtra("position", positionMs.toInt())

        // Headers: MX Player / Just Player read a flat String[] of k,v,k,v.
        if (!headers.isNullOrEmpty()) {
            val arr = ArrayList<String>()
            for ((k, v) in headers) { arr.add(k); arr.add(v) }
            intent.putExtra("headers", arr.toTypedArray())
            headers["User-Agent"]?.let { intent.putExtra("User-Agent", it) }
        }
        // Remote subtitle URLs keep their previous extras. Downloaded
        // sidecars are staged in the FileProvider cache and shared with a
        // temporary read grant so external apps can actually open them.
        val externalSubs = resolveExternalSubtitleTracks(subs, ::shareSubtitleFile)
        attachExternalSubtitles(intent, externalSubs)

        // Complete any stale pending launch defensively, then wait for this
        // one's result in onActivityResult.
        pendingPlayerResult?.let {
            try { it.success(mapOf("launched" to true, "played" to true)) } catch (_: Exception) {}
        }
        pendingPlayerResult = result
        try {
            startActivityForResult(intent, MainActivity.EXT_PLAYER_REQUEST)
        } catch (e: android.content.ActivityNotFoundException) {
            // A DOWNLOADED episode arrives as a bare filesystem path, which
            // is a URI with no scheme at all. Most players guess it is a
            // file; a strict one (com.ttee.leeplayer in the reports)
            // resolves nothing and dies right here — every launched=false
            // in the logs is a local .mp4, never a stream. Re-offer it as
            // content://, the only form Android has let us hand another app
            // since API 24. Streams are untouched: they already have a
            // scheme, so this branch skips them.
            val shared = if (Uri.parse(url).scheme == null) sharableUri(url) else null
            if (shared != null) {
                Log.w(MainActivity.TAG, "no activity for a bare path in $pkg — retrying as content://")
                intent.setDataAndType(shared, mime)
                intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                try {
                    startActivityForResult(intent, MainActivity.EXT_PLAYER_REQUEST)
                    return
                } catch (_: android.content.ActivityNotFoundException) {
                    // Still nothing — fall through to the mime retry.
                }
            }
            // The precise mime above is a hint, not a requirement: plenty of
            // players advertise video/* and nothing else, so an HLS stream
            // sent as application/x-mpegURL resolves to no activity and the
            // launch dies here — the app then falls back to the built-in
            // player and the chosen app looks like it was ignored. Retry
            // once as video/*, which is what every video app claims.
            if (mime == "video/*") throw e
            Log.w(MainActivity.TAG, "no activity for $mime in $pkg — retrying as video/*")
            intent.setDataAndType(Uri.parse(url), "video/*")
            startActivityForResult(intent, MainActivity.EXT_PLAYER_REQUEST)
        }
    } catch (e: Exception) {
        Log.w(MainActivity.TAG, "launchExternal failed: ${e.message}")
        pendingPlayerResult = null
        result.success(mapOf("launched" to false))
    }
}

// Load CloudStream plugins that cast the load context to an AppCompatActivity
// (our host is a FlutterActivity) by handing them a real one:
// CsPluginLoaderActivity loads them against itself. Called from csExecutor
// (install / listSources); blocks that background thread until the loader
// finishes. No-op when [paths] is empty (the normal case → zero overhead).
internal fun MainActivity.loadPluginsViaActivity(paths: List<String>) {
    if (paths.isEmpty()) return
    val latch = java.util.concurrent.CountDownLatch(1)
    CsPluginLoaderActivity.onComplete = { latch.countDown() }
    runOnUiThread {
        try {
            val intent = Intent(this, CsPluginLoaderActivity::class.java)
            intent.putExtra(CsPluginLoaderActivity.EXTRA_PATHS, paths.toTypedArray())
            startActivity(intent)
        } catch (e: Exception) {
            Log.w(MainActivity.TAG, "CsPluginLoaderActivity launch failed: ${e.message}")
            latch.countDown()
        }
    }
    runCatching { latch.await(25, java.util.concurrent.TimeUnit.SECONDS) }
    CsPluginLoaderActivity.onComplete = null
}

@Suppress("UNCHECKED_CAST")
internal fun MainActivity.launchTvPlayer(call: MethodCall, result: MethodChannel.Result) {
    try {
        val url = call.argument<String>("url")
        val resolveOnOpen = call.argument<Boolean>("resolveOnOpen") == true
        if (url.isNullOrEmpty() && !resolveOnOpen) {
            result.success(mapOf("launched" to false))
            return
        }
        val intent = Intent(this, TvPlayerActivity::class.java)
        intent.putExtra(TvPlayerActivity.EXTRA_RESOLVE_ON_OPEN, resolveOnOpen)
        intent.putExtra(TvPlayerActivity.EXTRA_URL, url)
        for (key in listOf("loadingArtwork", "loadingLogo")) {
            call.argument<String>(key)?.let { intent.putExtra(key, it) }
        }
        val artworkHeaders = call.argument<Map<String, String>>("loadingArtworkHeaders")
        intent.putExtra(
            "loadingArtworkHeaders",
            artworkHeaders.orEmpty().flatMap { (key, value) -> listOf(key, value) }.toTypedArray(),
        )
        call.argument<String>("title")?.let { intent.putExtra(TvPlayerActivity.EXTRA_TITLE, it) }
        call.argument<String>("synopsis")?.let { intent.putExtra(TvPlayerActivity.EXTRA_SYNOPSIS, it) }
        call.argument<String>("year")?.let { intent.putExtra(TvPlayerActivity.EXTRA_YEAR, it) }
        call.argument<List<String>>("cast")?.let { intent.putExtra(TvPlayerActivity.EXTRA_CAST, it.toTypedArray()) }
        call.argument<String>("episodeLabel")?.let { intent.putExtra(TvPlayerActivity.EXTRA_EP_LABEL, it) }
        call.argument<String>("mimeType")?.let { intent.putExtra(TvPlayerActivity.EXTRA_MIME, it) }
        call.argument<String>("drmKid")?.let { intent.putExtra(TvPlayerActivity.EXTRA_DRM_KID, it) }
        call.argument<String>("drmKey")?.let { intent.putExtra(TvPlayerActivity.EXTRA_DRM_KEY, it) }
        call.argument<Number>("accentColor")?.let { intent.putExtra(TvPlayerActivity.EXTRA_ACCENT, it.toInt()) }
        intent.putExtra(TvPlayerActivity.EXTRA_POSITION, (call.argument<Number>("positionMs") ?: 0).toLong())
        intent.putExtra(
            TvPlayerActivity.EXTRA_DECODER_MODE,
            (call.argument<Number>("decoderMode") ?: TvPlayerActivity.DECODER_MODE_HARDWARE_FIRST).toInt(),
        )
        intent.putExtra(TvPlayerActivity.EXTRA_EP_COUNT, (call.argument<Number>("episodeCount") ?: 1).toInt())
        intent.putExtra(TvPlayerActivity.EXTRA_START_INDEX, (call.argument<Number>("startIndex") ?: 0).toInt())
        call.argument<String>("category")?.let { intent.putExtra(TvPlayerActivity.EXTRA_CATEGORY, it) }
        call.argument<List<String>>("episodeLabels")?.let {
            intent.putExtra(TvPlayerActivity.EXTRA_EP_LABELS, it.toTypedArray())
        }
        call.argument<List<String>>("episodeThumbs")?.let {
            intent.putExtra(TvPlayerActivity.EXTRA_EP_THUMBS, it.toTypedArray())
        }
        call.argument<List<String>>("availableCategories")?.let {
            intent.putExtra(TvPlayerActivity.EXTRA_AVAIL_CATS, it.toTypedArray())
        }
        intent.putExtra(TvPlayerActivity.EXTRA_SPEED, (call.argument<Number>("defaultSpeed") ?: 1.0).toFloat())
        intent.putExtra(TvPlayerActivity.EXTRA_VOLUME, (call.argument<Number>("volumeBoost") ?: 100).toInt())
        // Buffer preset → ExoPlayer LoadControl. Defaulting to 0 leaves the
        // media3 defaults in place, so an older Dart caller behaves as before.
        intent.putExtra(TvPlayerActivity.EXTRA_BUF_MIN_MS, (call.argument<Number>("minBufferMs") ?: 0).toInt())
        intent.putExtra(TvPlayerActivity.EXTRA_BUF_MAX_MS, (call.argument<Number>("maxBufferMs") ?: 0).toInt())
        intent.putExtra(TvPlayerActivity.EXTRA_BUF_BYTES, (call.argument<Number>("targetBufferBytes") ?: 0).toInt())
        intent.putExtra(TvPlayerActivity.EXTRA_BUF_BACK_MS, (call.argument<Number>("backBufferMs") ?: 0).toInt())
        intent.putExtra(TvPlayerActivity.EXTRA_BUF_START_MS, (call.argument<Number>("startBufferMs") ?: 0).toInt())
        intent.putExtra(TvPlayerActivity.EXTRA_BUF_REBUFFER_MS, (call.argument<Number>("rebufferMs") ?: 0).toInt())
        intent.putExtra(TvPlayerActivity.EXTRA_SUB_SCALE, (call.argument<Number>("subtitleScale") ?: 1.0).toFloat())
        // Subtitle style is pre-computed Dart-side (captionStyleFromPrefs) so
        // both TV players render identically — pass the finished values.
        intent.putExtra(TvPlayerActivity.EXTRA_SUB_FG, (call.argument<Number>("subtitleFgColor") ?: -1).toInt())
        intent.putExtra(TvPlayerActivity.EXTRA_SUB_BG_COLOR, (call.argument<Number>("subtitleBgColor") ?: 0).toInt())
        intent.putExtra(TvPlayerActivity.EXTRA_SUB_EDGE, call.argument<Boolean>("subtitleEdge") ?: true)
        val edgeTypeArg = call.argument<Number>("subtitleEdgeType")
        val edgeType = edgeTypeArg?.toInt()
            ?: if (call.argument<Boolean>("subtitleEdge") == true) 1 else 0
        intent.putExtra(TvPlayerActivity.EXTRA_SUB_EDGE_TYPE, edgeType)
        call.argument<String>("subtitleColorHex")?.let {
            intent.putExtra(TvPlayerActivity.EXTRA_SUB_COLOR_HEX, it)
        }
        call.argument<String>("subtitleOutlineType")?.let {
            intent.putExtra(TvPlayerActivity.EXTRA_SUB_OUTLINE_TYPE, it)
        }
        call.argument<String>("subtitleFontFamily")?.let {
            intent.putExtra(TvPlayerActivity.EXTRA_SUB_FONT_FAMILY, it)
        }
        intent.putExtra(
            TvPlayerActivity.EXTRA_SUB_POS_PREF,
            (call.argument<Number>("subtitlePositionPref") ?: 95).toInt(),
        )
        intent.putExtra(
            TvPlayerActivity.EXTRA_SUB_BG_OPACITY,
            (call.argument<Number>("subtitleBgOpacity") ?: 0.0).toFloat(),
        )
        call.argument<String>("subtitleFontPath")?.let { intent.putExtra(TvPlayerActivity.EXTRA_SUB_FONT, it) }
        intent.putExtra(TvPlayerActivity.EXTRA_SUB_HAS_KEY, call.argument<Boolean>("subtitleApiKeySet") ?: false)
        intent.putExtra(TvPlayerActivity.EXTRA_MEGASKIP, call.argument<Boolean>("megaSkip") ?: true)
        intent.putExtra(TvPlayerActivity.EXTRA_MEGASKIP_SECS, (call.argument<Number>("megaSkipSeconds") ?: 85).toInt())
        intent.putExtra(TvPlayerActivity.EXTRA_SKIP_INTRO, call.argument<Boolean>("skipIntro") ?: true)
        intent.putExtra(TvPlayerActivity.EXTRA_AUTO_SKIP_OP, call.argument<Boolean>("autoSkipOp") ?: false)
        intent.putExtra(TvPlayerActivity.EXTRA_AUTO_SKIP_RECAP, call.argument<Boolean>("autoSkipRecap") ?: false)
        intent.putExtra(TvPlayerActivity.EXTRA_AUTO_SKIP_ED, call.argument<Boolean>("autoSkipEd") ?: false)
        intent.putExtra(
            TvPlayerActivity.EXTRA_AUTO_SKIP_FILLER,
            call.argument<Boolean>("autoSkipFiller") ?: false,
        )
        call.argument<List<*>>("fillerFlags")?.let { raw ->
            intent.putExtra(
                TvPlayerActivity.EXTRA_FILLER_FLAGS,
                raw.map { it == true }.toBooleanArray(),
            )
        }

        // Danmaku state, fail-closed: absent means off/unavailable.
        intent.putExtra(
            TvPlayerActivity.EXTRA_DANMAKU_ENABLED,
            call.argument<Boolean>("danmakuEnabled") ?: false,
        )
        intent.putExtra(
            TvPlayerActivity.EXTRA_DANMAKU_CAN_ENABLE,
            call.argument<Boolean>("danmakuCanEnable") ?: false,
        )
        intent.putExtra(
            TvPlayerActivity.EXTRA_DANMAKU_DISPLAY,
            call.argument<Boolean>("danmakuDisplayAllowed") ?: false,
        )

        // Seek Buttons
        intent.putExtra(TvPlayerActivity.ENABLE_SEEK_BUTTONS, call.argument<Boolean>(TvPlayerActivity.ENABLE_SEEK_BUTTONS) ?: true)
        intent.putExtra(TvPlayerActivity.SEEK_BUTTON_DURATION, (call.argument<Int>(TvPlayerActivity.SEEK_BUTTON_DURATION) ?: 10).toLong())

        val headers = call.argument<Map<String, String>>("headers")
        if (!headers.isNullOrEmpty()) {
            val arr = ArrayList<String>()
            for ((k, v) in headers) { arr.add(k); arr.add(v) }
            intent.putExtra(TvPlayerActivity.EXTRA_HEADERS, arr.toTypedArray())
        }
        val subs = call.argument<List<Map<String, String>>>("subtitles")
        if (!subs.isNullOrEmpty()) {
            intent.putExtra(TvPlayerActivity.EXTRA_SUB_URLS, subs.mapNotNull { it["url"] }.toTypedArray())
            intent.putExtra(TvPlayerActivity.EXTRA_SUB_LANGS, subs.map { it["lang"] ?: "" }.toTypedArray())
            intent.putExtra(TvPlayerActivity.EXTRA_SUB_LABELS, subs.map { it["label"] ?: "" }.toTypedArray())
        }

        pendingTvResult?.let { try { it.success(mapOf("launched" to true, "positionMs" to 0L)) } catch (_: Exception) {} }
        pendingTvResult = result
        startActivityForResult(intent, MainActivity.TV_PLAYER_REQUEST)
    } catch (e: Exception) {
        Log.w(MainActivity.TAG, "launchTvPlayer failed: ${e.message}")
        pendingTvResult = null
        result.success(mapOf("launched" to false))
    }
}

// Launch the system voice-recognition dialog for TV search. The result
// (recognised phrase, or null on cancel/none) comes back in onActivityResult.
internal fun MainActivity.startVoiceSearch(prompt: String?, result: MethodChannel.Result) {
    // Fail closed (C5): without this app's microphone grant the system
    // dialog must not open, even though it could record on its own.
    if (ContextCompat.checkSelfPermission(this, Manifest.permission.RECORD_AUDIO) !=
        PackageManager.PERMISSION_GRANTED
    ) {
        result.error("voice_permission", "Microphone permission not granted", null)
        return
    }
    try {
        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(
                RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                RecognizerIntent.LANGUAGE_MODEL_FREE_FORM,
            )
            // One final phrase only: no partial transcripts are
            // requested, retained, or handed to Dart.
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, false)
            putExtra(
                RecognizerIntent.EXTRA_PROMPT,
                prompt?.take(80)?.takeIf { it.isNotBlank() } ?: "Speak the title",
            )
        }
        if (intent.resolveActivity(packageManager) == null) {
            result.error("voice_unavailable", "Voice search is unavailable", null)
            return
        }
        // Complete any stale pending dialog defensively, then wait for this one.
        pendingVoiceResult?.let { try { it.success(null) } catch (_: Exception) {} }
        pendingVoiceResult = result
        startActivityForResult(intent, MainActivity.VOICE_SEARCH_REQUEST)
    } catch (e: Exception) {
        Log.w(MainActivity.TAG, "startVoiceSearch failed: ${e.message}")
        pendingVoiceResult = null
        result.error("voice_failed", "Could not start voice search", null)
    }
}

/// Force the leanback / soft keyboard up. Flutter's TextInput.show alone is
/// frequently cancelled on TV after a readOnly→editable upgrade; calling
/// both IMM and the insets controller covers OEM differences. Must target
/// the FlutterView that owns the InputConnection — decorView is ignored.
internal fun MainActivity.showImeForced() {
    try {
        val root = window?.decorView ?: return
        val view = findFlutterView(root) ?: root
        view.requestFocus()
        val imm = getSystemService(android.content.Context.INPUT_METHOD_SERVICE) as InputMethodManager
        @Suppress("DEPRECATION")
        imm.showSoftInput(view, InputMethodManager.SHOW_FORCED)
        WindowCompat.getInsetsController(window, view)
            .show(WindowInsetsCompat.Type.ime())
    } catch (e: Exception) {
        Log.w(MainActivity.TAG, "showImeForced failed: ${e.message}")
    }
}

internal fun MainActivity.findFlutterView(view: View): View? {
    if (view.javaClass.name.contains("FlutterView")) return view
    if (view is ViewGroup) {
        for (i in 0 until view.childCount) {
            findFlutterView(view.getChildAt(i))?.let { return it }
        }
    }
    return null
}

// Reads a position/duration extra whether the player stored it as Long or Int.
internal fun MainActivity.longExtra(data: Intent, vararg keys: String): Long {
    for (k in keys) {
        val v = data.extras?.get(k)
        if (v is Long) return v
        if (v is Int) return v.toLong()
    }
    return -1L
}
