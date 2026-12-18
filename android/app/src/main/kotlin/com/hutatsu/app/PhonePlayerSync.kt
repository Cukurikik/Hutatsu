package com.hutatsu.app

import android.content.pm.ActivityInfo
import android.os.Build
import android.view.View
import android.view.WindowManager
import android.widget.FrameLayout
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.RenderersFactory
import io.github.anilbeesetti.nextlib.media3ext.ffdecoder.NextRenderersFactory

// Extracted from PhonePlayerActivity (god file ronde 5): extension functions
// on PhonePlayerActivity, same package. Pure mechanical move, no behavior change.

@UnstableApi
internal fun PhonePlayerActivity.tickerRun(runnable: Runnable) {
    syncProgress()
    // A slow heartbeat keeps live tracking (Simkl) advancing during
    // continuous playback; events alone only report the first second.
    val now = android.os.SystemClock.elapsedRealtime()
    if (now - lastPresenceAt >= 10_000L) {
        lastPresenceAt = now
        if (player?.isPlaying == true) sendDiscordPresence()
    }
    // Keeps Continue Watching and the finish-line check moving during
    // playback, so a killed app loses seconds, not the whole episode.
    if (now - lastProgressAt >= 5_000L) {
        lastProgressAt = now
        if (player?.isPlaying == true) sendProgress(periodic = true)
    }
    if (!scrubbing && isSeekPreviewInitialized()) {
        player?.let { seekPreview.warm(it.currentPosition, it.duration) }
    }
    handler.postDelayed(runnable, 250L)
}

@UnstableApi
internal fun PhonePlayerActivity.syncPlayIcon() {
    val playing = player?.let { it.playWhenReady && it.playbackState != Player.STATE_ENDED } == true
    btnPlay.contentDescription = if (playing) getString(R.string.phone_player_state_pause) else getString(R.string.phone_player_state_play)
    val resource = if (playing) R.drawable.ic_pip_pause else R.drawable.ic_pip_play
    if (btnPlay.tag == resource) return
    btnPlay.tag = resource
    val interpolator = android.view.animation.AnimationUtils.loadInterpolator(
        this,
        android.R.interpolator.fast_out_slow_in
    )
    btnPlay.animate().cancel()
    btnPlay.animate()
        .alpha(0f)
        .scaleX(0.7f)
        .scaleY(0.7f)
        .setDuration(120L)
        .setInterpolator(interpolator)
        .withEndAction {
            if (btnPlay.tag != resource) return@withEndAction
            if (isPortraitCard()) btnPlay.setImageResource(resource)
            else btnPlay.setImageDrawable(fullscreenIcon(
                if (resource == R.drawable.ic_pip_pause) "pause" else "play") ?: getDrawable(resource))
            btnPlay.animate()
                .alpha(1f)
                .scaleX(1f)
                .scaleY(1f)
                .setDuration(150L)
                .setInterpolator(interpolator)
                .start()
        }
        .start()
}

@UnstableApi
internal fun PhonePlayerActivity.updateSegmentFill() {
    segmentFill.clipBounds = android.graphics.Rect(
        0, 0, (segmentFill.width * segmentProgress / 10_000), segmentFill.height,
    )
}

@UnstableApi
internal fun PhonePlayerActivity.segmentControlsVisible() = controls.visibility == View.VISIBLE && !controlsHiding

@UnstableApi
internal fun PhonePlayerActivity.updateSegmentButton(segment: PhoneSkipSegment?) {
    if (activeSegment != segment) {
        activeSegment = segment
        segmentTimer.cancel()
        segmentProgress = 0
        updateSegmentFill()
        if (segment != null) {
            segmentLabel.setText(segment.label)
            segmentFill.setText(segment.label)
            segmentButton.contentDescription = getString(segment.label)
        }
    }
    if (segment == null) {
        segmentButton.visibility = View.GONE
        return
    }

    val controlsVisible = segmentControlsVisible()
    if (segmentProgress < 10_000) {
        if (segmentTimer.isPaused) segmentTimer.resume()
        else if (!segmentTimer.isStarted) segmentTimer.start()
    }
    segmentButton.visibility = if (controlsVisible || segmentProgress < 10_000) {
        View.VISIBLE
    } else View.GONE

    val params = segmentButton.layoutParams as FrameLayout.LayoutParams
    val bottom = dp(if (isPortraitCard()) 52 else if (controlsVisible) 120 else 28)
    if (params.bottomMargin != bottom) {
        params.bottomMargin = bottom
        segmentButton.layoutParams = params
    }
}

/**
 * Keeps the content-warnings card clear of the top bar: while the controls
 * are up it sits just under the title block; once they hide it floats up to
 * the corner. Called wherever the controls show or hide.
 */
@UnstableApi
internal fun PhonePlayerActivity.applyGuideMargins() {
    val params = parentalGuide.layoutParams as FrameLayout.LayoutParams
    // Lines up with the back arrow's glyph: fullscreen = 32dp bar margin + 12dp
    // icon padding; portrait card = 6dp bar margin + 7dp padding on the mini back.
    params.marginStart = dp(if (isPortraitCard()) 13 else 44)
    params.topMargin = dp(PhonePlayerActivity.GUIDE_TOP_DP)
    parentalGuide.layoutParams = params
}

@UnstableApi
internal fun PhonePlayerActivity.syncGuidePlacement(animate: Boolean = true) {
    if (!isParentalGuideInitialized()) return
    val bar = findViewById<View>(R.id.top_bar)
    val controlsUp = controls.visibility == View.VISIBLE && !controlsHiding
    val target = if (controlsUp && bar != null && bar.height > 0) {
        (bar.bottom + dp(8) - dp(PhonePlayerActivity.GUIDE_TOP_DP)).coerceAtLeast(0).toFloat()
    } else 0f
    guideShift?.cancel()
    if (!animate) {
        parentalGuide.translationY = target
        return
    }
    guideShift = android.animation.ObjectAnimator
        .ofFloat(parentalGuide, View.TRANSLATION_Y, target)
        .setDuration(220)
        .apply { start() }
}

/** Asks Dart for the content-warnings card once per episode and plays it. */
@UnstableApi
internal fun PhonePlayerActivity.showParentalGuide() {
    val index = currentIndex
    if (guideShownFor == index) return
    // Never over the docked mini player.
    if (docked && dockView != null) return
    guideShownFor = index
    val generation = mediaGeneration
    PhonePlayerBridge.channel?.invokeMethod(
        "parentalGuideFor",
        mapOf("sessionId" to sessionId, "index" to index),
        object : io.flutter.plugin.common.MethodChannel.Result {
            override fun success(result: Any?) {
                if (!uiAlive() || index != currentIndex) return
                if (generation != mediaGeneration || isInPictureInPictureMode) {
                    // Dropped (a subtitle/source switch, or PiP): ask again on the next first frame.
                    if (guideShownFor == index) guideShownFor = -1
                    return
                }
                val warnings = (result as? List<*>).orEmpty().mapNotNull {
                    val row = it as? Map<*, *> ?: return@mapNotNull null
                    val label = row["label"] as? String ?: return@mapNotNull null
                    val severity = row["severity"] as? String ?: return@mapNotNull null
                    label to severity
                }
                syncGuidePlacement(animate = false)
                parentalGuide.show(warnings)
            }
            override fun error(code: String, message: String?, details: Any?) {}
            override fun notImplemented() {}
        },
    )
}

@UnstableApi
internal fun PhonePlayerActivity.syncSkipSegments(p: ExoPlayer, position: Long, duration: Long) {
    if (!playbackStarted || switching || p.playbackState != Player.STATE_READY ||
        loadedEpisodeIndex != currentIndex || loadingOverlay.visibility == View.VISIBLE
    ) {
        updateSegmentButton(null)
        return
    }
    if (!skipsRequested) {
        skipsRequested = true
        val sourceFactory = currentSourceFactory
        val index = currentIndex
        val generation = mediaGeneration
        PhonePlayerBridge.channel?.invokeMethod(
            "skipsFor",
            mapOf("sessionId" to sessionId, "index" to index, "durationMs" to duration),
            object : io.flutter.plugin.common.MethodChannel.Result {
                override fun success(result: Any?) {
                    if (!uiAlive() || player !== p || currentSourceFactory !== sourceFactory ||
                        index != currentIndex || generation != mediaGeneration) return
                    val response = result as? Map<*, *> ?: return
                    showSegmentButton = response["manual"] == true
                    skipSegments = (response["segments"] as? List<*>).orEmpty().mapNotNull {
                        val row = it as? Map<*, *> ?: return@mapNotNull null
                        val start = (row["start"] as? Number)?.toLong() ?: return@mapNotNull null
                        val end = (row["end"] as? Number)?.toLong() ?: return@mapNotNull null
                        if (start < 0 || end <= start || end > duration) return@mapNotNull null
                        val label = when (row["type"]) {
                            "recap" -> R.string.phone_player_skip_recap
                            "ed", "mixed-ed" -> R.string.phone_player_skip_ending
                            else -> R.string.phone_player_skip_opening
                        }
                        PhoneSkipSegment(start, end, label, row["auto"] == true)
                    }
                }
                override fun error(code: String, message: String?, details: Any?) {}
                override fun notImplemented() {}
            },
        )
    }
    val auto = if (p.isPlaying && !scrubbing) skipSegments.firstOrNull {
        it.auto && it.start !in autoSkipped && position >= it.start && position < it.end - 1_000
    } else null
    if (auto != null) {
        autoSkipped.add(auto.start)
        p.seekTo(auto.end)
        updateSegmentButton(null)
        return
    }
    updateSegmentButton(if (showSegmentButton && !controlsLocked && !isInPictureInPictureMode && !scrubbing) {
        skipSegments.firstOrNull { position >= it.start && position < it.end }
    } else null)
}

@UnstableApi
internal fun PhonePlayerActivity.syncProgress() {
    val p = player ?: return
    val live = p.isCurrentMediaItemLive
    if (live != liveStream) {
        liveStream = live
        seek.visibility = if (live) View.INVISIBLE else View.VISIBLE
    }
    if (live) {
        if (!scrubbing) timeText.text = "● LIVE"
        return
    }
    val d = p.duration
    if (d > 0) {
        val pos = p.currentPosition
        syncSkipSegments(p, pos, d)
        syncNextUpTrigger(p, pos, d)
        // The lighter section of the bar: how far ahead of you is already
        // downloaded, like the mpv player's buffered line.
        seek.secondaryProgress = (p.bufferedPosition * 1000 / d).toInt().coerceIn(0, 1000)
        if (!scrubbing) {
            // Keep the drawable at the current position when rotation replaces the track.
            seek.progress = (pos * 1000 / d).toInt().coerceIn(0, 1000)
            timeText.text = timeLabel(pos, d)
            seek.contentDescription = getString(R.string.phone_player_desc_seek) + ", " + fmt(pos) + " of " + fmt(d)
        }
    }
}

@UnstableApi
internal fun PhonePlayerActivity.restoreControls() {
    controlsHiding = false
    controls.animate().cancel()
    controls.visibility = View.VISIBLE
    controls.alpha = 1f
    controls.scaleX = 1f
    controls.scaleY = 1f
}

/**
 * Motion for the control buttons: the top bar drops in, the bottom bar
 * rises, the play button grows a little. The shadows are not touched, so
 * they stay on the screen edges and only fade with the container.
 */
@UnstableApi
internal fun PhonePlayerActivity.animateControlParts(show: Boolean, durationMs: Long) {
    val shift = dp(14).toFloat()
    val interpolator = android.view.animation.AnimationUtils.loadInterpolator(
        this, android.R.interpolator.fast_out_slow_in,
    )
    val parts = listOf(
        controls.findViewById<View>(R.id.top_bar) to -shift,
        controls.findViewById<View>(R.id.bottom_bar) to shift,
    )
    for ((view, offset) in parts) {
        view ?: continue
        view.animate().cancel()
        if (show) view.translationY = offset
        view.animate().translationY(if (show) 0f else offset)
            .setDuration(durationMs).setInterpolator(interpolator).start()
    }
    controls.findViewById<View>(R.id.transport_row)?.let { mid ->
        mid.animate().cancel()
        if (show) { mid.scaleX = 0.9f; mid.scaleY = 0.9f }
        mid.animate().scaleX(if (show) 1f else 0.9f).scaleY(if (show) 1f else 0.9f)
            .setDuration(durationMs).setInterpolator(interpolator).start()
    }
}

@UnstableApi
internal fun PhonePlayerActivity.showControls() {
    if (controlsLocked) { setUnlockHintVisible(true); return }
    controlsHiding = false
    controls.animate().cancel()
    controls.visibility = View.VISIBLE
    if (controls.width > 0 && controls.height > 0) {
        controls.pivotX = controls.width / 2f
        controls.pivotY = controls.height / 2f
    }
    // Fade only. The controls used to zoom too, which pulled the top and
    // bottom shadows away from the screen edges while they animated.
    controls.alpha = 0f
    controls.scaleX = 1f
    controls.scaleY = 1f
    syncGuidePlacement()
    updateNextUpPlacement(animate = true)
    animateControlParts(show = true, durationMs = 260L)
    controls.animate()
        .alpha(1f)
        .setDuration(220L)
        .setInterpolator(
            android.view.animation.AnimationUtils.loadInterpolator(
                this,
                android.R.interpolator.fast_out_slow_in
            )
        )
        .start()
    syncPlayIcon()
    syncProgress()
    bumpControls()
}

@UnstableApi
internal fun PhonePlayerActivity.hideControls() {
    if (scrubbing) return
    controlsHiding = true
    controls.animate().cancel()
    if (controls.width > 0 && controls.height > 0) {
        controls.pivotX = controls.width / 2f
        controls.pivotY = controls.height / 2f
    }
    syncGuidePlacement()
    updateNextUpPlacement(animate = true)
    animateControlParts(show = false, durationMs = 200L)
    controls.animate()
        .alpha(0f)
        .setDuration(200L)
        .setInterpolator(
            android.view.animation.AnimationUtils.loadInterpolator(
                this,
                android.R.interpolator.linear_out_slow_in
            )
        )
        .withEndAction {
            if (controlsHiding && controls.alpha == 0f) {
                controls.visibility = View.GONE
                controlsHiding = false
            }
        }
        .start()
    handler.removeCallbacks(hideRunnable)
}

/** Restart the auto-hide countdown; paused playback keeps the bar up. */
@UnstableApi
internal fun PhonePlayerActivity.bumpControls() {
    if (controlsLocked) return
    if (controlsHiding) restoreControls()
    handler.removeCallbacks(hideRunnable)
    if (player?.isPlaying == true) handler.postDelayed(hideRunnable, 4_000L)
}

@UnstableApi
internal fun PhonePlayerActivity.timeLabel(pos: Long, d: Long): String {
    val total = if (showRemaining) "-" + fmt((d - pos).coerceAtLeast(0L)) else fmt(d)
    return if (isPortraitCard()) fmt(pos).padStart(5, '0') + " / " + total.padStart(5, '0')
    else fmt(pos) + " / " + total
}

@UnstableApi
internal fun PhonePlayerActivity.fmt(ms: Long): String {
    if (ms <= 0) return "0:00"
    val total = ms / 1000
    val s = total % 60
    val m = (total / 60) % 60
    val h = total / 3600
    return if (h > 0) String.format("%d:%02d:%02d", h, m, s)
    else String.format("%d:%02d", m, s)
}

@UnstableApi
internal fun PhonePlayerActivity.subtitlesFromIntent(): List<MediaItem.SubtitleConfiguration> = subtitlesFrom(
    (intent.getStringArrayExtra(PhonePlayerIntent.EXTRA_SUB_URLS) ?: emptyArray()).toList(),
    (intent.getStringArrayExtra(PhonePlayerIntent.EXTRA_SUB_LANGS) ?: emptyArray()).toList(),
    (intent.getStringArrayExtra(PhonePlayerIntent.EXTRA_SUB_LABELS) ?: emptyArray()).toList(),
    (intent.getStringArrayExtra(PhonePlayerIntent.EXTRA_SUB_FORMATS) ?: emptyArray()).toList(),
    (intent.getBooleanArrayExtra(PhonePlayerIntent.EXTRA_SUB_DEFAULTS) ?: BooleanArray(0)).toList(),
)

@UnstableApi
internal fun PhonePlayerActivity.subtitlesFrom(
    urls: List<String>,
    langs: List<String>,
    labels: List<String>,
    formats: List<String>,
    defaults: List<Boolean>,
): List<MediaItem.SubtitleConfiguration> {
    val defaultIndex = defaults.indexOfFirst { it }
    val fallbackIndex = if (urls.isEmpty()) -1 else 0
    val selectedDefault = if (defaultIndex >= 0) defaultIndex else fallbackIndex
    return urls.mapIndexedNotNull { i, rawUrl ->
        if (rawUrl.isEmpty()) return@mapIndexedNotNull null
        val format = formats.getOrNull(i).orEmpty()
        MediaItem.SubtitleConfiguration.Builder(android.net.Uri.parse(rawUrl))
            .setMimeType(subtitleMime(format, rawUrl))
            .setLanguage(langs.getOrNull(i))
            .setLabel(labels.getOrNull(i))
            .setSelectionFlags(if (i == selectedDefault) C.SELECTION_FLAG_DEFAULT else 0)
            .build()
    }
}

@UnstableApi
internal fun PhonePlayerActivity.subtitleMime(format: String, url: String): String {
    val f = format.lowercase()
    val u = url.lowercase()
    return when {
        f == "vtt" || f == "webvtt" -> MimeTypes.TEXT_VTT
        f == "ass" || f == "ssa" -> MimeTypes.TEXT_SSA
        f == "ttml" || f == "dfxp" -> "application/ttml+xml"
        f == "srt" || f == "subrip" -> MimeTypes.APPLICATION_SUBRIP
        u.contains(".vtt") -> MimeTypes.TEXT_VTT
        u.contains(".ass") || u.contains(".ssa") -> MimeTypes.TEXT_SSA
        u.contains(".ttml") || u.contains(".dfxp") -> "application/ttml+xml"
        u.contains(".srt") -> MimeTypes.APPLICATION_SUBRIP
        else -> MimeTypes.TEXT_VTT
    }
}

@UnstableApi
internal fun PhonePlayerActivity.initialDecoderMode(): String =
    intent.getStringExtra(PhonePlayerIntent.EXTRA_DECODER_MODE)
        ?: if (intent.getBooleanExtra(PhonePlayerIntent.EXTRA_SW_DECODE, false)) "sw" else "auto"

@UnstableApi
internal fun PhonePlayerActivity.renderersFactory(mode: String): RenderersFactory {
    val factory = if (mode == "direct") {
        DefaultRenderersFactory(this)
    } else {
        NextRenderersFactory(this).setExtensionRendererMode(
            if (mode == "sw") DefaultRenderersFactory.EXTENSION_RENDERER_MODE_PREFER
            else DefaultRenderersFactory.EXTENSION_RENDERER_MODE_ON,
        )
    }
    return factory.setEnableDecoderFallback(true)
}

/** Tell Dart the session ended, with where it ended. Runs exactly once. */
@UnstableApi
internal fun PhonePlayerActivity.reportClosed(
    positionMs: Long = player?.currentPosition ?: 0L,
    durationMs: Long = (player?.duration ?: 0L).coerceAtLeast(0L),
) {
    if (reported) return
    reported = true
    PhonePlayerBridge.channel?.invokeMethod(
        "playerClosed",
        mapOf(
            "sessionId" to sessionId,
            PhonePlayerIntent.RESULT_POSITION to if (liveStream) 0L else positionMs,
            PhonePlayerIntent.RESULT_DURATION to durationMs,
            "engineFallback" to engineFallbackRequested,
            "ended" to (player?.playbackState == Player.STATE_ENDED),
            "url" to currentUrl,
            PhonePlayerIntent.RESULT_EP_INDEX to loadedEpisodeIndex,
            PhonePlayerIntent.RESULT_PLAYBACK_ERROR to playbackError,
        ),
    )
}

@UnstableApi
internal fun PhonePlayerActivity.showWatchPage(): Boolean {
    if (watchPage) return false
    val wasPortraitFullscreen = portraitFullscreen
    portraitFullscreen = false
    watchPage = true
    requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
    updateOrientationLayout()
    if (wasPortraitFullscreen) inflateQuickActions()
    return true
}

@UnstableApi
internal fun PhonePlayerActivity.goImmersive() {
    val portraitPage = isPortraitCard()
    // The activity theme is Theme.Black.NoTitleBar.Fullscreen, which
    // never draws system bar backgrounds — statusBarColor below is a
    // no-op without this, so the bar stayed opaque black regardless of
    // what we set it to.
    androidx.core.view.WindowCompat.setDecorFitsSystemWindows(window, false)
    // The activity theme also hides the status bar through a window flag.
    if (portraitPage) {
        window.clearFlags(WindowManager.LayoutParams.FLAG_FULLSCREEN)
    } else {
        window.addFlags(WindowManager.LayoutParams.FLAG_FULLSCREEN)
    }
    @Suppress("DEPRECATION")
    window.statusBarColor = android.graphics.Color.TRANSPARENT
    @Suppress("DEPRECATION")
    window.navigationBarColor = android.graphics.Color.TRANSPARENT
    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
        // A contrast scrim would paint a flat band over the glow in
        // exactly the place mpv shows it through.
        window.isStatusBarContrastEnforced = false
        window.isNavigationBarContrastEnforced = false
    }
    val root = findViewById<View>(R.id.watch_root)
    val statusBarId = resources.getIdentifier("status_bar_height", "dimen", "android")
    val topInset = if (portraitPage && statusBarId > 0) resources.getDimensionPixelSize(statusBarId) else 0
    root?.setPadding(root.paddingLeft, topInset, root.paddingRight, root.paddingBottom)
    @Suppress("DEPRECATION")
    window.decorView.systemUiVisibility = if (portraitPage) {
        // LIGHT_STATUS_BAR/LIGHT_NAVIGATION_BAR deliberately absent:
        // white icons read over the ambient wash, like mpv.
        View.SYSTEM_UI_FLAG_LAYOUT_STABLE or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN or
            View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
    } else (
        View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
            or View.SYSTEM_UI_FLAG_FULLSCREEN
            or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
            or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
            or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
            or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
        )
}
