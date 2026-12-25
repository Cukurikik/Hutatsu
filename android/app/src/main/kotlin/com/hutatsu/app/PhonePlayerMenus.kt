package com.hutatsu.app

import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.os.Build
import android.view.View
import android.view.WindowManager
import androidx.media3.common.C
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.AspectRatioFrameLayout

// Extracted from PhonePlayerActivity (god file ronde 5): extension functions
// on PhonePlayerActivity, same package. Pure mechanical move, no behavior change.

/** Switch Sub/Dub in place: Dart re-resolves the SAME episode through the
 * normal catalogue path and hands back a payload whose position is the
 * one sent up — never episode one, never zero. */
@UnstableApi
internal fun PhonePlayerActivity.switchCategory(category: String) {
    val ch = PhonePlayerBridge.channel ?: return
    handler.removeCallbacks(hideRunnable)
    setBuffering(true)
    val generation = ++mediaGeneration
    val position = player?.currentPosition ?: 0L
    ch.invokeMethod(
        "switchCategory",
        mapOf(
            "category" to category,
            "index" to currentIndex,
            "positionMs" to position,
        ),
        object : io.flutter.plugin.common.MethodChannel.Result {
            @Suppress("UNCHECKED_CAST")
            override fun success(result: Any?) {
                if (!uiAlive()) return
                setBuffering(false)
                val m = result as? Map<String, Any?>
                if (generation != mediaGeneration || m == null) {
                    if (m == null) toast(getString(R.string.phone_player_error_load))
                    else bumpControls()
                    return
                }
                currentCategory = category
                applyResolved(currentIndex, m, generation)
            }

            override fun error(code: String, msg: String?, details: Any?) {
                if (!uiAlive()) return
                setBuffering(false)
                toast(getString(R.string.phone_player_error_load))
                bumpControls()
            }

            override fun notImplemented() {
                if (!uiAlive()) return
                setBuffering(false)
                bumpControls()
            }
        },
    )
}

@UnstableApi
internal fun PhonePlayerActivity.showQualityMenu() {
    val p = player ?: return
    handler.removeCallbacks(hideRunnable)
    val video = p.currentTracks.groups.filter { it.type == C.TRACK_TYPE_VIDEO }
    val videoTracks = video.flatMap { g -> (0 until g.length).map { g to it } }
    if (videoTracks.size < 2) {
        toast(getString(R.string.phone_player_toast_single_quality))
        bumpControls()
        return
    }
    val labels = mutableListOf("Auto")
    val picks = mutableListOf<TrackSelectionOverride?>(null)
    for ((g, i) in videoTracks.sortedByDescending { (g, i) -> g.getTrackFormat(i).height }) {
        val h = g.getTrackFormat(i).height
        labels += if (h > 0) "${h}p" else "Track ${labels.size}"
        picks += TrackSelectionOverride(g.mediaTrackGroup, i)
    }
    PhonePlayerSheet(this)
        .setTitle(getString(R.string.phone_player_title_quality))
        .setItems(labels.toTypedArray()) { _, which ->
            val pick = picks[which]
            p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
                .clearOverridesOfType(C.TRACK_TYPE_VIDEO)
                .setTrackTypeDisabled(C.TRACK_TYPE_VIDEO, false)
                .apply { if (pick != null) addOverride(pick) }
                .build()
            bumpControls()
        }
        .setOnDismissListener { bumpControls() }
        .showForPlayer()
}

@UnstableApi
internal fun PhonePlayerActivity.toggleRotation() {
    if (portraitFullscreen) {
        showWatchPage()
        return
    }
    requestedOrientation = if (resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE)
        ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
    else ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
    bumpControls()
}

/** "Ambient player screen" setting, flipped live from the More menu.
 * [updateOrientationLayout] already knows how to apply/clear the glow and
 * start/stop sampling, so re-running it is the whole live-apply step. */
@UnstableApi
internal fun PhonePlayerActivity.toggleAmbient() {
    ambientEnabled = !ambientEnabled
    updateOrientationLayout()
    bumpControls()
    PhonePlayerBridge.channel?.invokeMethod("setAmbientPlayer", mapOf("value" to ambientEnabled))
}

@UnstableApi
internal fun PhonePlayerActivity.cycleDisplayMode() {
    val modes = intArrayOf(AspectRatioFrameLayout.RESIZE_MODE_FIT,
        AspectRatioFrameLayout.RESIZE_MODE_FILL, AspectRatioFrameLayout.RESIZE_MODE_ZOOM)
    resizeIndex = (resizeIndex + 1) % modes.size
    playerView.resizeMode = modes[resizeIndex]
    bumpControls()
}

@UnstableApi
internal fun PhonePlayerActivity.showDisplayMenu() {
    handler.removeCallbacks(hideRunnable)
    val modes = intArrayOf(
        AspectRatioFrameLayout.RESIZE_MODE_FIT,
        AspectRatioFrameLayout.RESIZE_MODE_FILL,
        AspectRatioFrameLayout.RESIZE_MODE_ZOOM
    )
    val labels = arrayOf(
        getString(R.string.phone_player_mode_fit),
        getString(R.string.phone_player_mode_fill),
        getString(R.string.phone_player_mode_zoom)
    )
    PhonePlayerSheet(this)
        .setTitle(getString(R.string.phone_player_menu_display))
        .setSingleChoiceItems(labels, resizeIndex) { dialog, which ->
            dialog.dismiss()
            resizeIndex = which
            playerView.resizeMode = modes[which]
            bumpControls()
        }
        .setOnDismissListener { bumpControls() }
        .showForPlayer()
}

@UnstableApi
internal fun PhonePlayerActivity.pickCast() {
    castManager?.pickDevice()
    bumpControls()
}

@UnstableApi
internal fun PhonePlayerActivity.setSleep(minutes: Int, endOfEpisode: Boolean = false) {
    sleepRunnable?.let(handler::removeCallbacks)
    sleepRunnable = null
    sleepMinutes = minutes
    sleepEndOfEpisode = endOfEpisode
    sleepActive = endOfEpisode || minutes > 0
    if (minutes > 0) {
        val run = Runnable { fireSleepTimer() }
        sleepRunnable = run
        handler.postDelayed(run, minutes * 60_000L)
    }
    val closing = if (sleepCloseApp) " · closes the app" else ""
    toast(when {
        endOfEpisode -> "Sleep timer: end of this episode$closing"
        minutes > 0 -> "Sleep timer set for $minutes min$closing"
        else -> "Sleep timer off"
    })
}

@UnstableApi
internal fun PhonePlayerActivity.fireSleepTimer() {
    sleepRunnable?.let(handler::removeCallbacks)
    sleepRunnable = null
    sleepActive = false
    sleepEndOfEpisode = false
    sleepMinutes = 0
    player?.pause()
    if (sleepCloseApp) finishAndRemoveTask()
}

@UnstableApi
internal fun PhonePlayerActivity.showSleepMenu() {
    handler.removeCallbacks(hideRunnable)
    val lengths = listOf(5, 15, 30, 45, 60)
    val labels = mutableListOf("Off")
    lengths.forEach { labels += "$it min" }
    labels += "End of episode"
    labels += if (sleepCloseApp) "Close the app when it ends: on" else "Close the app when it ends: off"
    val checked = when {
        !sleepActive -> 0
        sleepEndOfEpisode -> lengths.size + 1
        else -> lengths.indexOf(sleepMinutes).let { if (it >= 0) it + 1 else 0 }
    }
    PhonePlayerSheet(this)
        .setTitle("Sleep timer")
        .setSingleChoiceItems(labels.toTypedArray(), checked) { dialog, which ->
            dialog.dismiss()
            when {
                which == 0 -> setSleep(0)
                which <= lengths.size -> setSleep(lengths[which - 1])
                which == lengths.size + 1 -> setSleep(0, endOfEpisode = true)
                else -> {
                    sleepCloseApp = !sleepCloseApp
                    toast(if (sleepCloseApp) "The app will close when the timer ends" else "The app will stay open")
                    showSleepMenu()
                }
            }
        }
        .setOnDismissListener { bumpControls() }
        .showForPlayer()
}

@UnstableApi
internal fun PhonePlayerActivity.showMoreMenu(fullList: Boolean = false) {
    handler.removeCallbacks(hideRunnable)
    val portrait = isPortraitCard()
    val portraitShortcuts = setOf("tracks", "sources", "episodes", "rotate")
    val items = mutableListOf<Triple<String, Int, () -> Unit>>()
    fun add(label: Int, icon: Int, shortcut: String? = null, action: () -> Unit) {
        if (shortcut != null && !fullList) {
            val duplicate = if (portrait) {
                shortcut in portraitShortcuts
            } else {
                val id = controlSpec(shortcut)?.first
                id != null && controls.findViewById<View>(id)?.visibility == View.VISIBLE
            }
            if (duplicate) return
        }
        items += Triple(getString(label), icon, action)
    }

    if (portrait) {
        add(R.string.phone_player_watch_fullscreen, R.drawable.phone_player_display) {
            portraitFullscreen = true
            watchPage = false
            requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
            updateOrientationLayout()
            inflateQuickActions()
            bumpControls()
        }
    }
    add(R.string.phone_player_title_speed, R.drawable.phone_player_speed, "speed") { showSpeedMenu() }
    add(R.string.phone_player_title_tracks, R.drawable.phone_player_tracks, "tracks") { showTracksMenu() }
    add(R.string.phone_player_title_quality, R.drawable.phone_player_quality, "quality") { showQualityMenu() }
    add(R.string.phone_player_menu_sources, R.drawable.phone_player_sources, "sources") { showSourceMenu() }
    if (!isMovie) {
        add(R.string.phone_player_menu_episodes, R.drawable.phone_player_episodes, "episodes") { showEpisodeMenu() }
    }
    add(R.string.phone_player_menu_display, R.drawable.phone_player_display, "fit") { showDisplayMenu() }
    add(R.string.phone_player_menu_rotate, R.drawable.phone_player_rotate, "rotate") { toggleRotation() }
    if (castSupported) {
        add(R.string.phone_player_menu_cast, R.drawable.phone_player_cast, "cast") { pickCast() }
    }
    if (!portrait) {
        add(R.string.phone_player_arrange_controls, android.R.drawable.ic_menu_preferences, "settings") {
            showControlArrangement()
        }
    }
    items += Triple(
        if (sleepActive) "Sleep timer: on" else "Sleep timer",
        R.drawable.sheet_ic_sleep,
    ) { showSleepMenu() }
    if (player?.currentMediaItem != null && !switching) {
        add(R.string.phone_player_menu_decoder, R.drawable.phone_player_display) { showDecoderMenu() }
    }
    add(R.string.phone_player_menu_switch_player, R.drawable.phone_player_sources) { requestManualSwitch() }
    val ambientLabel = if (ambientEnabled) R.string.phone_player_menu_ambient_on
        else R.string.phone_player_menu_ambient_off
    add(ambientLabel, R.drawable.phone_player_display) { toggleAmbient() }
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
        add(R.string.phone_player_menu_pip, R.drawable.ic_pip_play) { pip.enter(null) }
    }
    if (canMinimize()) {
        add(R.string.phone_player_menu_minimize, R.drawable.ic_pip_play) { minimizeWithMorph() }
    }
    add(R.string.phone_player_menu_info, R.drawable.phone_player_info, "info") { showInfo() }
    val dialog = PhonePlayerSheet(this)
        .setItemIcons(items.map { it.second })
        .setTitle(getString(R.string.phone_player_title_more))
        .setItems(items.map { it.first }.toTypedArray()) { dialog, index ->
            dialog.dismiss()
            items[index].third()
        }
        .setOnDismissListener {
            moreDialog = null
            bumpControls()
        }
        .showForPlayer()
    moreDialog = dialog
}

@UnstableApi
internal fun PhonePlayerActivity.showDecoderMenu() {
    val modes = arrayOf("copy", "direct", "sw", "auto")
    val labels = arrayOf(
        getString(R.string.phone_player_decoder_hardware_plus),
        getString(R.string.phone_player_decoder_system),
        getString(R.string.phone_player_decoder_software),
        getString(R.string.phone_player_decoder_auto),
    )
    val mode = decoderOverride ?: defaultDecoderMode
    val selected = modes.indexOf(mode)
    PhonePlayerSheet(this)
        .setTitle(getString(R.string.phone_player_menu_decoder))
        .setSingleChoiceItems(labels, selected) { dialog, index ->
            dialog.dismiss()
            val choice = modes[index]
            if (choice != defaultDecoderMode || index != selected) {
                if (index != selected && !switchDecoder(choice)) return@setSingleChoiceItems
                defaultDecoderMode = choice
                PhonePlayerBridge.channel?.invokeMethod(
                    "setVideoDecoder", mapOf("sessionId" to sessionId, "mode" to choice),
                )
            }
        }
        .setOnDismissListener { bumpControls() }
        .showForPlayer()
}

@UnstableApi
internal fun PhonePlayerActivity.switchDecoder(mode: String): Boolean {
    val previous = player ?: return false
    val item = previous.currentMediaItem ?: return false
    val factory = currentSourceFactory ?: return false
    if (switching || failoverInFlight || engineFallbackRequested) return false
    val position = previous.currentPosition
    val playing = previous.playWhenReady
    val source = factory.createMediaSource(item)
    decoderOverride = mode
    val replacement = replaceDecoderPlayer(mode)
    replacement.setMediaSource(source, position)
    replacement.playWhenReady = playing
    replacement.prepare()
    return true
}

@UnstableApi
internal fun PhonePlayerActivity.scheduleSoftwareSurfaceRefresh() {
    handler.removeCallbacks(refreshSoftwareSurface)
    handler.postDelayed(refreshSoftwareSurface, 400L)
}

@UnstableApi
internal fun PhonePlayerActivity.replaceDecoderPlayer(mode: String): ExoPlayer {
    val previous = checkNotNull(player)
    val target = dockView ?: playerView
    val replacement = createPlayer(mode)
    replacement.trackSelectionParameters = previous.trackSelectionParameters
    replacement.playbackParameters = previous.playbackParameters
    replacement.volume = previous.volume
    target.player = null
    previous.release()
    player = replacement
    target.player = replacement
    return replacement
}

/** User-tapped Switch Player — bypasses the auto-fallback toggle. */
@UnstableApi
internal fun PhonePlayerActivity.requestManualSwitch() {
    if (failoverInFlight || engineFallbackRequested) return
    val channel = PhonePlayerBridge.channel ?: return
    channel.invokeMethod("tryOtherPlayer", mapOf(
        "sessionId" to sessionId, "index" to currentIndex, "url" to currentUrl,
        "positionMs" to (player?.currentPosition ?: 0L), "manual" to true,
    ), object : io.flutter.plugin.common.MethodChannel.Result {
        override fun success(result: Any?) {
            if (result == true) { engineFallbackRequested = true; finish() }
        }
        override fun error(code: String, message: String?, details: Any?) {}
        override fun notImplemented() {}
    })
}

@UnstableApi
internal fun PhonePlayerActivity.showInfo() {
    handler.removeCallbacks(hideRunnable)
    val p = player
    val pos = p?.currentPosition ?: 0L
    val dur = p?.duration ?: 0L
    val speed = p?.playbackParameters?.speed
        ?: intent.getFloatExtra(PhonePlayerIntent.EXTRA_SPEED, 1f)
    val mirrorLabel = mirrors.firstOrNull { it["url"] == currentUrl }
        ?.get("label") as? String
    val source = if (!mirrorLabel.isNullOrBlank()) {
        mirrorLabel
    } else {
        runCatching { android.net.Uri.parse(currentUrl).host ?: currentUrl }
            .getOrDefault(currentUrl)
    }
    val message = listOf(
        titleText.text.toString(),
        episodeText.text.toString(),
        "${fmt(pos)} / ${fmt(dur)}",
        source,
        "${speed}x",
    ).filter { it.isNotEmpty() }.joinToString("\n")
    PhonePlayerSheet(this)
        .setTitle(getString(R.string.phone_player_title_playback_info))
        .setMessage(message)
        .setPositiveButton(android.R.string.ok, null)
        .setOnDismissListener { bumpControls() }
        .showForPlayer()
}

@UnstableApi
internal fun PhonePlayerActivity.updateKeepScreenOn() {
    val active = player?.let {
        it.isPlaying || it.playbackState == Player.STATE_BUFFERING
    } == true
    if (keepScreenOn && active) {
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    } else {
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }
}

/** Activity-only event: it never writes history or changes the player. */
@UnstableApi
internal fun PhonePlayerActivity.sendDiscordPresence() {
    val p = player ?: return
    if (reported || !playbackStarted || p.duration <= 0) return
    PhonePlayerBridge.channel?.invokeMethod(
        "discordPresence",
        mapOf(
            "index" to loadedEpisodeIndex,
            "sessionId" to sessionId,
            "positionMs" to p.currentPosition.coerceAtLeast(0L),
            "durationMs" to p.duration,
            "playing" to (p.playWhenReady && p.playbackState != Player.STATE_ENDED),
            "actualPlaying" to p.isPlaying,
            "completed" to (p.playbackState == Player.STATE_ENDED),
        ),
    )
}

/** [periodic] saves are frequent, so Dart keeps them off the cloud. */
@UnstableApi
internal fun PhonePlayerActivity.sendProgress(periodic: Boolean = false) {
    val p = player ?: return
    // Not gated on duration: some streams never report one, and resume
    // still has to work for them.
    if (!playbackStarted || liveStream) return
    PhonePlayerBridge.channel?.invokeMethod(
        "saveProgress",
        mapOf(
            "index" to loadedEpisodeIndex,
            "positionMs" to p.currentPosition.coerceAtLeast(0L),
            "durationMs" to p.duration.coerceAtLeast(0L),
            "ended" to (p.playbackState == Player.STATE_ENDED),
            "periodic" to periodic,
        ),
    )
}

@UnstableApi
internal fun PhonePlayerActivity.togglePlay() {
    val p = player ?: return
    when {
        p.playbackState == Player.STATE_ENDED -> {
            p.seekToDefaultPosition()
            p.play()
        }
        p.playWhenReady -> p.pause()
        else -> p.play()
    }
    syncPlayIcon()
    bumpControls()
}

@UnstableApi
internal fun PhonePlayerActivity.seekBy(deltaMs: Long) {
    val p = player ?: return
    p.seekTo((p.currentPosition + deltaMs).coerceAtLeast(0L))
    bumpControls()
}

// ── Gesture overlays + handling (MPV parity, Views only) ──────────────
