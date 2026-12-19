package com.hutatsu.app

import android.content.Intent
import android.os.storage.StorageManager
import android.speech.RecognizerIntent
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Extracted from MainActivity (god file ronde 5): extension functions
// on MainActivity, same package. Pure mechanical move, no behavior change.

internal fun MainActivity.registerPlayerChannels(flutterEngine: FlutterEngine) {
    // Download channel: stream-copy remux of a concatenated-TS HLS download
    // into a real MP4 (MediaExtractor → MediaMuxer). Runs off the main thread;
    // returns false on any failure so Dart can fall back to a .ts file.
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/download")
        .setMethodCallHandler { call, result ->
            when (call.method) {
                // Smart downloads Wi-Fi gate (ronde 68): true = metered,
                // false = proven unmetered, null = no active network.
                // Same ConnectivityManager signal the torrent engine
                // uses; Dart treats null/error as unknown and holds.
                "isMetered" -> {
                    try {
                        val cm = getSystemService(android.content.Context.CONNECTIVITY_SERVICE)
                            as? android.net.ConnectivityManager
                        if (cm?.activeNetwork == null) {
                            result.success(null)
                        } else {
                            result.success(cm.isActiveNetworkMetered)
                        }
                    } catch (_: Exception) {
                        result.success(null)
                    }
                }
                // Metered policy (B8): roaming-aware network facts.
                // hasNetwork=false -> offline; roaming=true outranks
                // metered in Dart. Nulls are honest unknowns.
                "networkFacts" -> {
                    try {
                        val cm = getSystemService(android.content.Context.CONNECTIVITY_SERVICE)
                            as? android.net.ConnectivityManager
                        val network = cm?.activeNetwork
                        if (cm == null || network == null) {
                            result.success(mapOf(
                                "hasNetwork" to false,
                                "metered" to null,
                                "roaming" to null,
                            ))
                        } else {
                            val caps = cm.getNetworkCapabilities(network)
                            result.success(mapOf(
                                "hasNetwork" to true,
                                "metered" to cm.isActiveNetworkMetered,
                                "roaming" to (caps?.let {
                                    !it.hasCapability(
                                        android.net.NetworkCapabilities
                                            .NET_CAPABILITY_NOT_ROAMING
                                    )
                                }),
                            ))
                        }
                    } catch (_: Exception) {
                        result.success(null)
                    }
                }
                "remuxTsToMp4" -> {
                    val input = call.argument<String>("input")
                    val output = call.argument<String>("output")
                    if (input.isNullOrEmpty() || output.isNullOrEmpty()) {
                        result.error("BAD_ARGS", "input/output required", null)
                    } else {
                        Thread {
                            val ok = com.hutatsu.app.download.TsRemuxer.remux(input, output)
                            runOnUiThread { result.success(ok) }
                        }.start()
                    }
                }
                // Detected storage volumes the app can write to WITHOUT the SAF
                // picker (which Android TV usually lacks): internal + any SD/USB
                // drive, as app-specific external dirs from getExternalFilesDirs.
                // Each: {path, label, removable}. This is how CloudStream lets a
                // TV pick a USB/SSD with just the D-pad.
                "listDownloadVolumes" -> {
                    val out = ArrayList<Map<String, Any?>>()
                    try {
                        val sm = getSystemService(android.content.Context.STORAGE_SERVICE) as StorageManager
                        getExternalFilesDirs(null).forEachIndexed { i, f ->
                            if (f == null) return@forEachIndexed
                            var label = if (i == 0) "Internal storage" else "Removable drive"
                            var removable = i > 0
                            try {
                                val vol = sm.getStorageVolume(f)
                                if (vol != null) {
                                    vol.getDescription(this)?.takeIf { it.isNotBlank() }?.let { label = it }
                                    removable = vol.isRemovable
                                }
                            } catch (_: Exception) {}
                            out.add(mapOf(
                                "path" to f.absolutePath,
                                "label" to label,
                                "removable" to removable,
                            ))
                        }
                    } catch (_: Exception) {}
                    result.success(out)
                }
                else -> result.notImplemented()
            }
        }

    // Native TV-player channel (bidirectional). Dart→native: launch. The same
    // channel is stored in tvBridge so TvPlayerActivity can call native→Dart
    // (resolveEpisode / saveProgress).
    MainActivity.tvBridge = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/tv_player")
        .also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "launch" -> launchTvPlayer(call, result)
                    "setDanmakuOverlay" -> {
                        TvPlayerActivity.active?.applyDanmakuOverlay(
                            call.arguments as? Map<*, *>,
                        )
                        result.success(null)
                    }
                    "setDanmakuState" -> {
                        TvPlayerActivity.active?.applyDanmakuState(
                            call.arguments as? Map<*, *>,
                        )
                        result.success(null)
                    }
                    "setFillerInfo" -> {
                        val flags = call.argument<List<*>>("fillerFlags")
                            ?.map { it == true }?.toBooleanArray()
                        val auto = call.argument<Boolean>("autoSkipFiller")
                        TvPlayerActivity.active?.applyFillerInfo(flags, auto)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }

    // Native phone-player channel; the object owns everything else.
    PhonePlayerBridge.register(flutterEngine, this)

    // Notifications channel: deliver the "new episode" notification a CS
    // worker posted (its launch intent carries notif_payload) to Dart so it
    // can open that show's Detail. getInitialNotification covers cold/back
    // launch; onNewIntent (below) covers a tap while the app is running.
    notifChannel = MethodChannel(
        flutterEngine.dartExecutor.binaryMessenger,
        "hutatsu/notifications",
    ).also { ch ->
        ch.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialNotification" -> {
                    val payload = intent?.getStringExtra("notif_payload")
                    intent?.removeExtra("notif_payload") // consume once
                    result.success(payload)
                }
                else -> result.notImplemented()
            }
        }
    }

    // PiP channel: Dart arms/disarms auto-PiP while the player is on screen.
    // Home-screen icon picker. Each choice is an <activity-alias> in the
    // manifest; switching means enabling one and disabling the rest.
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/app_icon")
        .setMethodCallHandler { call, result ->
            when (call.method) {
                "current" -> result.success(currentIconAlias())
                "set" -> {
                    val id = call.argument<String>("id")
                    if (id == null || !ICON_ALIASES.containsKey(id)) {
                        result.error("BAD_ARGS", "unknown icon id: $id", null)
                        return@setMethodCallHandler
                    }
                    try {
                        applyIconAlias(id)
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("ICON", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

    // Legacy Hutatsu app: detect + one-tap uninstall (see the helpers
    // above). The channel name is Hutatsu's own — the legacy package id
    // only appears as the argument, never as an identifier of this app.
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/legacy_app")
        .setMethodCallHandler { call, result ->
            when (call.method) {
                "isInstalled" -> result.success(isLegacyAppInstalled())
                "uninstall" -> {
                    try {
                        uninstallLegacyApp()
                        result.success(true)
                    } catch (e: Exception) {
                        result.error("UNINSTALL", e.message, null)
                    }
                }
                else -> result.notImplemented()
            }
        }

    val pipChannel =
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/pip")
    // Same channel both ways now: Dart arms auto-PiP and pushes playback
    // state down it, and a tapped window button comes back up it.
    pip.onControl = { control ->
        val dock = PhonePlayerActivity.active?.takeIf { it.docked }
        if (dock == null) pipChannel.invokeMethod(control, null)
        else dock.onDockPipControl(control)
    }
    pip.register()
    pipChannel.setMethodCallHandler { call, result ->
        when (call.method) {
            "setAutoPip" -> {
                autoPipEnabled = (call.arguments as? Boolean) ?: false
                // Android 12+ only; below that onUserLeaveHint covers it.
                pip.autoEnter = if (phoneDockActive) phoneDockAutoPip else autoPipEnabled
                result.success(true)
            }
            // Playback state + video size, so the window can show the right
            // play/pause icon and size itself to the actual video instead
            // of a hardcoded 16:9.
            "setState" -> {
                val a = call.arguments as? Map<*, *>
                pip.setState(
                    (a?.get("playing") as? Boolean) ?: true,
                    (a?.get("width") as? Int) ?: 0,
                    (a?.get("height") as? Int) ?: 0,
                )
                result.success(true)
            }
            "enter" -> result.success(pip.enter(null))
            else -> result.notImplemented()
        }
    }

    phoneVoiceSearch?.dispose()
    phoneVoiceSearch = PhoneVoiceSearchBridge(this, flutterEngine.dartExecutor.binaryMessenger)

    // Voice search (TV): open the system speech dialog and hand the
    // recognised phrase back to Dart. Uses ACTION_RECOGNIZE_SPEECH so no
    // RECORD_AUDIO permission is needed — the recogniser records in its own
    // process. isAvailable gates the mic button so it never shows on a box
    // without a recogniser.
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/voice_search")
        .setMethodCallHandler { call, result ->
            when (call.method) {
                "isAvailable" -> {
                    val i = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                    result.success(i.resolveActivity(packageManager) != null)
                }
                "listen" -> startVoiceSearch(call.argument<String>("prompt"), result)
                else -> result.notImplemented()
            }
        }

    // Soft-IME force-show for TV text fields. Flutter's TextInput.show is
    // often cancelled on leanback (`PHASE_CLIENT_REPORT_REQUESTED_VISIBLE_TYPES`);
    // this retries via InputMethodManager + WindowInsetsController.
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "hutatsu/ime")
        .setMethodCallHandler { call, result ->
            when (call.method) {
                "show" -> {
                    showImeForced()
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

    // Torrent channel: native libtorrent4j streaming engine (Phase 1).
    // Inert until Dart calls startStream — only wires the channels here.
    TorrentEngine(applicationContext, flutterEngine.dartExecutor.binaryMessenger)

    // Torrent DOWNLOAD engine (Phase 2) — separate persistent session +
    // channels; inert until Dart calls enqueue.
    TorrentDownloadEngine(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
}
