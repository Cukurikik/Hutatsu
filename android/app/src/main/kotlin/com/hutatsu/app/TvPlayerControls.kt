package com.hutatsu.app

import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.widget.ImageView
import android.widget.TextView
import androidx.core.view.isVisible
import androidx.media3.common.C
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi

// Extracted from TvPlayerActivity (god file ronde 5): extension functions
// on TvPlayerActivity, same package. Pure mechanical move, no behavior change.

@UnstableApi
internal fun TvPlayerActivity.tickerRun(runnable: Runnable) {
    updateProgress()
    updateSkip()
    danmakuOverlay?.tick(
        player?.currentPosition?.coerceAtLeast(0L) ?: -1L,
        player?.isPlaying == true,
    )
    // Slow heartbeat: keeps the live tracker's progress moving during
    // continuous playback (event reports alone only cover the start).
    val now = android.os.SystemClock.elapsedRealtime()
    if (now - lastTrackingAt >= 10_000L) {
        lastTrackingAt = now
        val p = player
        if (p != null && p.isPlaying && p.duration > 0) {
            MainActivity.tvBridge?.invokeMethod(
                "trackingTick",
                mapOf(
                    "index" to currentIndex,
                    "positionMs" to p.currentPosition.coerceAtLeast(0L),
                    "durationMs" to p.duration,
                    "playing" to true,
                ),
            )
        }
    }
    handler.postDelayed(runnable, 500)
}

/** Skip / Up-next card: flat dark fill, thin border; focused = white outline and a solid white icon circle. */
@UnstableApi
internal fun TvPlayerActivity.applyCardFocus(card: View, icon: ImageView, focused: Boolean) {
    card.background = android.graphics.drawable.GradientDrawable().apply {
        cornerRadius = dp(16).toFloat()
        setColor(TvPlayerActivity.POPOVER_FILL)
        setStroke(if (focused) dp(2) else dp(1), if (focused) android.graphics.Color.WHITE else TvPlayerActivity.GLASS_STROKE)
    }
    icon.background = android.graphics.drawable.GradientDrawable().apply {
        shape = android.graphics.drawable.GradientDrawable.OVAL
        setColor(if (focused) android.graphics.Color.WHITE else 0x24FFFFFF)
    }
    androidx.core.widget.ImageViewCompat.setImageTintList(
        icon,
        android.content.res.ColorStateList.valueOf(
            if (focused) android.graphics.Color.BLACK else android.graphics.Color.WHITE,
        ),
    )
    val scale = if (focused) 1.03f else 1f
    card.animate().scaleX(scale).scaleY(scale).setDuration(140).start()
}

/** Round control-row button: translucent idle, solid white + black icon when
 *  focused, brighter idle fill while its popover is open. */
@UnstableApi
internal fun TvPlayerActivity.applyCircleFocus(b: ImageView, focused: Boolean) {
    val open = menuOpen && b === menuOpener
    b.background = android.graphics.drawable.GradientDrawable().apply {
        shape = android.graphics.drawable.GradientDrawable.OVAL
        setColor(if (focused || open) android.graphics.Color.WHITE else TvPlayerActivity.GLASS_FILL)
        if (!focused && !open) setStroke(dp(1), TvPlayerActivity.GLASS_STROKE)
    }
    androidx.core.widget.ImageViewCompat.setImageTintList(
        b,
        android.content.res.ColorStateList.valueOf(
            if (focused || open) android.graphics.Color.BLACK else android.graphics.Color.WHITE,
        ),
    )
    val scale = if (focused || open) 1.06f else 1f
    b.animate().scaleX(scale).scaleY(scale).setDuration(120).start()
}

/** Elapsed time rides under the playhead; clamps so it never runs into -remaining. */
@UnstableApi
internal fun TvPlayerActivity.placeElapsed(pos: Long, dur: Long) {
    val w = timeBar.width
    if (w <= 0 || dur <= 0) { positionText.translationX = 0f; return }
    positionText.measure(0, 0)
    val half = positionText.measuredWidth / 2f
    val maxX = (w - positionText.measuredWidth - durationText.measuredWidth - dp(8)).coerceAtLeast(0).toFloat()
    positionText.translationX = (w * (pos.toFloat() / dur) - half).coerceIn(0f, maxX)
}

/** Label of the focused round button, centred under it (null = hidden). */
@UnstableApi
internal fun TvPlayerActivity.updateHint(v: View?) {
    if (v == null || actionRow.alpha < 0.5f) {
        btnHint.visibility = View.INVISIBLE
        return
    }
    btnHint.text = v.contentDescription
    btnHint.visibility = View.VISIBLE
    bottomBlock.post {
        val center = actionRow.left + buttonRow.left + v.left + v.width / 2f
        val max = (bottomBlock.width - btnHint.width).coerceAtLeast(0).toFloat()
        btnHint.translationX = (center - btnHint.width / 2f).coerceIn(0f, max)
    }
}

/** Frame + time bubble above the playhead while scrubbing (◀▶ or touch). */
@UnstableApi
internal fun TvPlayerActivity.showScrubPreview(positionMs: Long) {
    val p = player ?: return
    val dur = p.duration
    if (dur <= 0) return
    val host = controls as android.widget.FrameLayout
    val hostLoc = IntArray(2)
    val barLoc = IntArray(2)
    host.getLocationInWindow(hostLoc)
    timeBar.getLocationInWindow(barLoc)
    val frac = (positionMs.toFloat() / dur).coerceIn(0f, 1f)
    val cx = (barLoc[0] - hostLoc[0]) + timeBar.width * frac
    val top = (barLoc[1] - hostLoc[1]).toFloat()
    seekPreview?.show(positionMs, fmt(positionMs), cx, top)
    handler.removeCallbacks(endScrubUi)
    if (!scrubbing) handler.postDelayed(endScrubUi, TvPlayerActivity.SCRUB_HIDE_MS)
}

// ── Controls visibility ──────────────────────────────────────────────────
@UnstableApi
internal fun TvPlayerActivity.showControls() {
    if (pauseSheet.visibility == View.VISIBLE) hidePauseSheet()
    val wasHidden = controls.visibility != View.VISIBLE
    controls.visibility = View.VISIBLE
    controlsVisible = true
    // First show after being hidden: pre-decode the frames around the playhead.
    if (wasHidden) player?.let { seekPreview?.warm(it.currentPosition, it.duration) }
}

@UnstableApi
internal fun TvPlayerActivity.hideControls() {
    if (rowFocused || scrubbing || menuOpen) return // never yank chrome mid-row / mid-scrub / mid-menu
    controls.visibility = View.GONE
    controlsVisible = false
}

/** Show controls and (re)arm the auto-hide — but only while actually playing
 *  and not navigating the button row, so a paused player keeps its controls
 *  (and the pause glyph) on screen. */
@UnstableApi
internal fun TvPlayerActivity.bumpControls() {
    if (menuOpen) return
    showControls()
    handler.removeCallbacks(hideRunnable)
    if (!rowFocused && !scrubbing && player?.isPlaying == true) {
        handler.postDelayed(hideRunnable, TvPlayerActivity.AUTO_HIDE_MS)
    }
}

/** Touch on empty video/chrome:
 *  - side menu open → dismiss the menu
 *  - controls visible → play/pause (same as remote OK; shows center glyph)
 *  - controls hidden → show controls
 *  Menu rows / control pills still consume their own taps. */
@UnstableApi
internal fun TvPlayerActivity.toggleControlsFromTouch() {
    if (menuOpen) {
        closeMenu()
        return
    }
    if (controls.visibility == View.VISIBLE) {
        togglePlayPause()
    } else {
        bumpControls()
    }
}

@UnstableApi
internal fun TvPlayerActivity.cancelAutoHide() = handler.removeCallbacks(hideRunnable)

// Some TV remotes/HDMI-CEC send Back as ESCAPE (or another code) instead of
// KEYCODE_BACK — the OLD Flutter player handled goBack AND escape for exactly
// this reason. Treat all back-like keycodes as Back.
@UnstableApi
internal fun TvPlayerActivity.isBack(kc: Int) =
    kc == KeyEvent.KEYCODE_BACK || kc == KeyEvent.KEYCODE_ESCAPE

@UnstableApi
internal fun TvPlayerActivity.updateProgress() {
    val p = player ?: return
    val dur = if (p.duration > 0) p.duration else 0L
    // While a seek is pending, show the target so the bar/time don't snap back
    // to the old position between presses and the commit.
    val pos = if (seekTarget >= 0) seekTarget else p.currentPosition.coerceAtLeast(0)
    timeBar.setDuration(dur)
    // Don't fight the finger — DefaultTimeBar owns position while scrubbing.
    if (!scrubbing) {
        timeBar.setPosition(pos)
        positionText.text = fmt(pos)
    }
    timeBar.setBufferedPosition(p.bufferedPosition.coerceAtLeast(0))
    durationText.text = "-" + fmt((dur - pos).coerceAtLeast(0))
    placeElapsed(pos, dur)
    updateNextCard(pos, dur)
}

// Keep the screen on only while actively playing or buffering, released on
// pause — matching CloudStream — instead of pinning it on for the whole
// session. On a TV this lets the screensaver return when you pause and walk
// away, while never letting it kick in mid-episode.
@UnstableApi
internal fun TvPlayerActivity.syncKeepScreenOn() {
    val p = player
    playerView.keepScreenOn = p != null && p.playWhenReady &&
            (p.playbackState == Player.STATE_READY ||
                    p.playbackState == Player.STATE_BUFFERING)
}

/** Paused (and ready) for a few seconds → show the pause sheet; playing → drop it. */
@UnstableApi
internal fun TvPlayerActivity.updatePlayPauseIcon() {
    val p = player
    handler.removeCallbacks(showPauseSheetRunnable)
    if (p != null && !p.playWhenReady && p.playbackState == Player.STATE_READY) {
        handler.postDelayed(showPauseSheetRunnable, TvPlayerActivity.PAUSE_SHEET_MS)
    } else if (pauseSheet.visibility == View.VISIBLE) {
        pauseSheet.visibility = View.GONE
    }
}

/** Writes the current title / episode / synopsis / cast into the pause sheet. */
@UnstableApi
internal fun TvPlayerActivity.fillPauseSheet() {
    val title = intent.getStringExtra(TvPlayerActivity.EXTRA_TITLE).orEmpty()
    val epLabel = episodeLabels.getOrNull(currentIndex).orEmpty()
    findViewById<TextView>(R.id.pause_title).text = title
    findViewById<TextView>(R.id.pause_meta).apply {
        text = pauseYear
        visibility = if (text.isBlank()) View.GONE else View.VISIBLE
    }
    findViewById<TextView>(R.id.pause_episode).apply {
        text = epLabel
        visibility = if (epLabel.isBlank()) View.GONE else View.VISIBLE
    }
    findViewById<TextView>(R.id.pause_synopsis).apply {
        text = pauseSynopsis.trim()
        visibility = if (text.isBlank()) View.GONE else View.VISIBLE
    }
    val cast = pauseCast.filter { it.isNotBlank() }.take(5)
    val chips = findViewById<android.widget.LinearLayout>(R.id.pause_cast)
    chips.removeAllViews()
    for (name in cast) {
        chips.addView(TextView(this).apply {
            text = name
            setTextColor(android.graphics.Color.WHITE)
            textSize = 13f
            setPadding(dp(12), dp(6), dp(12), dp(6))
            background = pillBg(0x1FFFFFFF).apply { cornerRadius = dp(10).toFloat() }
        }, android.widget.LinearLayout.LayoutParams(-2, -2).apply { marginEnd = dp(8) })
    }
    val hasCast = cast.isNotEmpty()
    chips.visibility = if (hasCast) View.VISIBLE else View.GONE
    findViewById<View>(R.id.pause_cast_label).visibility = if (hasCast) View.VISIBLE else View.GONE
}

@UnstableApi
internal fun TvPlayerActivity.showPauseSheet() {
    val p = player ?: return
    if (p.playWhenReady || switching || isFinishing) return
    // Mid-navigation (row focused, menu open, scrubbing): try again later.
    if (menuOpen || rowFocused || scrubbing || seekTarget >= 0) {
        handler.postDelayed(showPauseSheetRunnable, TvPlayerActivity.PAUSE_SHEET_MS)
        return
    }
    requestPauseInfo()
    fillPauseSheet()

    cancelAutoHide()
    controls.visibility = View.GONE
    controlsVisible = false
    pauseSheet.alpha = 0f
    pauseSheet.visibility = View.VISIBLE
    pauseSheet.animate().alpha(1f).setDuration(220).start()
}

/** Drop the sheet; if still paused it returns after the next quiet spell. */
@UnstableApi
internal fun TvPlayerActivity.hidePauseSheet() {
    handler.removeCallbacks(showPauseSheetRunnable)
    pauseSheet.animate().cancel()
    pauseSheet.visibility = View.GONE
    val p = player
    if (p != null && !p.playWhenReady) handler.postDelayed(showPauseSheetRunnable, TvPlayerActivity.PAUSE_SHEET_MS * 2)
}

/** "Up next" info card for the last few seconds of an episode. */
@UnstableApi
internal fun TvPlayerActivity.updateNextCard(pos: Long, dur: Long) {
    val remaining = dur - pos
    val show = dur > 0 && currentIndex < episodeCount - 1 && remaining in 1..(TvPlayerActivity.UP_NEXT_SECS * 1000) &&
        !menuOpen && pauseSheet.visibility != View.VISIBLE && skipButton.visibility != View.VISIBLE
    if (!show) {
        if (nextCard.visibility == View.VISIBLE) {
            val wasFocused = nextCard.isFocused
            nextCard.visibility = View.GONE
            if (wasFocused) root.requestFocus()
        }
        return
    }
    val nextIdx = nextAutoplayIndex()
    nextTitle.text = episodeLabels.getOrNull(nextIdx).orEmpty().ifBlank { getString(R.string.tv_next_episode) }
    nextSub.text = getString(R.string.tv_up_next, ((remaining / 1000) + 1).toInt())
    val thumb = episodeThumbs.getOrNull(nextIdx).orEmpty()
    if (thumb.isBlank()) {
        nextThumb.visibility = View.GONE
    } else {
        nextThumb.visibility = View.VISIBLE
        if (nextThumb.tag != thumb) { nextThumb.setImageDrawable(null); nextThumb.loadPlaybackArtwork(thumb) }
    }
    if (nextCard.visibility != View.VISIBLE) nextCard.visibility = View.VISIBLE
}

// ── Playback actions ─────────────────────────────────────────────────────
@UnstableApi
internal fun TvPlayerActivity.togglePlayPause() {
    val p = player ?: return
    if (p.playWhenReady) {
        p.pause()
        userPaused = true
        reportTiming(playing = false)
    } else {
        p.play()
        userPaused = false
        reportTiming(playing = true)
    }
    bumpControls()
}

/** Accelerating step: single taps jump 10s; holding ◀▶ ramps to 30s then 60s
 *  so you can scrub across a long video quickly (repeatCount rises while held). */
@UnstableApi
internal fun TvPlayerActivity.seekStep(repeat: Int): Long = when {
    repeat < 3 -> seekButtonDurationMs
    repeat < 10 -> seekButtonDurationMs * 3
    else -> seekButtonDurationMs * 6
}

@UnstableApi
internal fun TvPlayerActivity.seekBy(deltaMs: Long) {
    if (!seekButtonsEnabled) return
    val p = player ?: return
    val dur = if (p.duration > 0) p.duration else Long.MAX_VALUE
    val base = if (seekTarget >= 0) seekTarget else p.currentPosition
    seekTarget = (base + deltaMs).coerceIn(0, dur)
    // Jump the bar + times to the target immediately (updateProgress keeps
    // showing seekTarget until the debounced seek commits), so it feels live.
    updateProgress()
    // Buttons + title fade out; the preview card rides the playhead.
    actionRow.animate().cancel()
    actionRow.alpha = 0f
    btnHint.visibility = View.INVISIBLE
    showScrubPreview(seekTarget)
    handler.removeCallbacks(commitSeek)
    handler.postDelayed(commitSeek, 260)
    bumpControls()
}

@UnstableApi
internal fun TvPlayerActivity.engageSpeed() {
    val p = player ?: return
    speedEngaged = true
    p.playbackParameters = PlaybackParameters(2f)
    speedBadge.visibility = View.VISIBLE
    cancelAutoHide()
    showControls()
}

@UnstableApi
internal fun TvPlayerActivity.disengageSpeed() {
    speedEngaged = false
    player?.playbackParameters = PlaybackParameters(speed) // back to the chosen speed
    speedBadge.visibility = View.GONE
    bumpControls()
}

@UnstableApi
internal fun TvPlayerActivity.updateSpeedPillLabel() {
    val label = if (kotlin.math.abs(speed - 1f) < 0.001f) "1×" else "${speed}×"
    btnSpeed.contentDescription = getString(R.string.tv_btn_speed_fmt, label)
    if (btnSpeed.isFocused) updateHint(btnSpeed)
}

/**
 * Info (ⓘ): a read-only popover with what is playing right now — provider,
 * server, Sub/Dub, quality and the decoded stream details. Built once when
 * opened (no refresh timer); Back closes it like any other popover.
 */
@UnstableApi
internal fun TvPlayerActivity.openInfoPanel() = showMenu(btnInfo) { buildInfoPanel() }

/** Fills the Info popover from [infoEntries]. */
@UnstableApi
internal fun TvPlayerActivity.buildInfoPanel() {
    menuTitle(getString(R.string.tv_menu_info))
    for ((label, value) in infoEntries()) infoRow(label, value)
}

/**
 * What the Info popover shows, as (label string, value) pairs in order,
 * from the current source map and ExoPlayer's selected formats. Blank
 * values are dropped by the readers. Shared with the phone remote's Info
 * sheet (see [companionState]).
 */
@UnstableApi
internal fun TvPlayerActivity.infoEntries(): List<Pair<Int, String?>> {
    val rows = mutableListOf<Pair<Int, String?>>()
    val src = currentSourceInfo
    val p = player
    rows += R.string.tv_info_source to providerName
    rows += R.string.tv_info_server to currentServerName()
    val audioTag = (src["audioTag"] as? String).orEmpty()
    rows += R.string.tv_info_audio to audioTag.ifBlank { category.replaceFirstChar { it.uppercaseChar() } }
    val quality = (src["quality"] as? String).orEmpty()
    if (!quality.equals("auto", ignoreCase = true)) rows += R.string.tv_info_quality to quality
    val video = p?.videoFormat
    if (video != null) {
        if (video.width > 0 && video.height > 0) {
            rows += R.string.tv_info_resolution to "${video.width}×${video.height}"
        }
        rows += R.string.tv_info_video_codec to codecName(video)
        if (video.frameRate > 0f) {
            rows += R.string.tv_info_frame_rate to String.format(java.util.Locale.US, "%.2f fps", video.frameRate)
        }
        val bitrate = if (video.bitrate > 0) video.bitrate else video.averageBitrate
        if (bitrate > 0) rows += R.string.tv_info_bitrate to bitrateLabel(bitrate)
    }
    val audio = p?.audioFormat
    if (audio != null) {
        val channels = if (audio.channelCount > 0) " · ${audio.channelCount} ch" else ""
        rows += R.string.tv_info_audio_codec to codecName(audio) + channels
    }
    val groups = p?.currentTracks?.groups.orEmpty()
    rows += R.string.tv_info_audio_track to selectedTrackLabel(groups, C.TRACK_TYPE_AUDIO)
    rows += R.string.tv_info_subtitle_track to
        (selectedTrackLabel(groups, C.TRACK_TYPE_TEXT) ?: getString(R.string.tv_info_off))
    rows += R.string.tv_info_decoder to when (decoderMode) {
        TvPlayerActivity.DECODER_MODE_HARDWARE_ONLY -> "Hardware"
        TvPlayerActivity.DECODER_MODE_SOFTWARE_FIRST -> "Software first"
        else -> "Hardware first"
    }
    rows += R.string.tv_info_speed to if (kotlin.math.abs(speed - 1f) < 0.001f) "1×" else "${speed}×"
    return rows
}

/** The playing server's own name, else its label in the Server picker, else null. */
@UnstableApi
internal fun TvPlayerActivity.currentServerName(): String? {
    (currentSourceInfo["serverName"] as? String)?.takeIf { it.isNotBlank() }?.let { return it }
    val url = currentSourceInfo["url"] as? String ?: return null
    return episodeSources.firstOrNull { it["url"] == url }?.get("label") as? String
}

/** Short codec name ("H.264", "HEVC", "AAC") for [f], else its raw codecs / MIME string. */
@UnstableApi
internal fun TvPlayerActivity.codecName(f: androidx.media3.common.Format): String = when (f.sampleMimeType) {
    MimeTypes.VIDEO_H264 -> "H.264"
    MimeTypes.VIDEO_H265 -> "HEVC"
    MimeTypes.VIDEO_AV1 -> "AV1"
    MimeTypes.VIDEO_VP9 -> "VP9"
    MimeTypes.VIDEO_MPEG2 -> "MPEG-2"
    MimeTypes.AUDIO_AAC -> "AAC"
    MimeTypes.AUDIO_AC3 -> "AC-3"
    MimeTypes.AUDIO_E_AC3, MimeTypes.AUDIO_E_AC3_JOC -> "E-AC-3"
    MimeTypes.AUDIO_OPUS -> "Opus"
    MimeTypes.AUDIO_MPEG -> "MP3"
    MimeTypes.AUDIO_FLAC -> "FLAC"
    MimeTypes.AUDIO_DTS -> "DTS"
    else -> f.codecs ?: f.sampleMimeType?.substringAfter('/') ?: "—"
}

/** Bits per second as "4.2 Mbps" / "640 kbps". */
@UnstableApi
internal fun TvPlayerActivity.bitrateLabel(bps: Int): String =
    if (bps >= 1_000_000) String.format(java.util.Locale.US, "%.1f Mbps", bps / 1_000_000f)
    else "${bps / 1000} kbps"

/**
 * One read-only Info row: name on the left, value on the right (wraps to two
 * lines when long). Skipped when [value] is blank. Focusable so the D-pad can
 * scroll a long panel; focus is the same white pill as the menu rows.
 */
@UnstableApi
internal fun TvPlayerActivity.infoRow(labelRes: Int, value: String?) {
    if (value.isNullOrBlank()) return
    val row = android.widget.LinearLayout(this).apply {
        orientation = android.widget.LinearLayout.HORIZONTAL
        isFocusable = true
        isFocusableInTouchMode = true
        setPadding(dp(14), dp(6), dp(14), dp(6))
        background = pillBg(TvPlayerActivity.ROW_FILL)
        addView(TextView(this@infoRow).apply {
            text = getString(labelRes)
            tag = "label"
            setTextColor(0x99FFFFFF.toInt())
            textSize = 12.5f
            maxLines = 1
        })
        addView(TextView(this@infoRow).apply {
            text = value
            tag = "value"
            setTextColor(android.graphics.Color.WHITE)
            textSize = 13f
            gravity = Gravity.END
            maxLines = 2
            ellipsize = android.text.TextUtils.TruncateAt.END
            layoutParams = android.widget.LinearLayout.LayoutParams(
                0, android.widget.LinearLayout.LayoutParams.WRAP_CONTENT, 1f,
            ).apply { marginStart = dp(12) }
        })
        onFocusChangeListener = View.OnFocusChangeListener { v, has ->
            v.background = pillBg(if (has) android.graphics.Color.WHITE else TvPlayerActivity.ROW_FILL)
            v.findViewWithTag<TextView>("label")
                ?.setTextColor(if (has) 0x99000000.toInt() else 0x99FFFFFF.toInt())
            v.findViewWithTag<TextView>("value")
                ?.setTextColor(if (has) android.graphics.Color.BLACK else android.graphics.Color.WHITE)
        }
    }
    menuContent.addView(
        row,
        android.widget.LinearLayout.LayoutParams(
            android.view.ViewGroup.LayoutParams.MATCH_PARENT,
            android.view.ViewGroup.LayoutParams.WRAP_CONTENT,
        ).apply { bottomMargin = dp(3) },
    )
}

/** Settings (⋯): aspect ratio, next episode, MegaSkip and the ± seek jumps. */
@UnstableApi
internal fun TvPlayerActivity.openMoreMenu() = showMenu(btnMore) { buildMoreMenu() }

@UnstableApi
internal fun TvPlayerActivity.rebuildMoreMenu() {
    focusTarget = null
    menuContent.removeAllViews()
    buildMoreMenu()
    menuContent.post { (focusTarget ?: firstFocusable(menuContent))?.requestFocus() }
}

@UnstableApi
internal fun TvPlayerActivity.buildMoreMenu() {
    menuTitle(getString(R.string.tv_menu_settings))
    // Only when the video doesn't already fill the screen (else the toggle is a no-op).
    if (btnAspectRatio.isVisible) {
        navRow(getString(R.string.tv_aspect_ratio), aspectRatios[currentAspectRatio].first) {
            changeAspectRatio()
            rebuildMoreMenu()
        }
    }
    if (currentIndex < episodeCount - 1) {
        navRow(getString(R.string.tv_next_episode), episodeLabels.getOrNull(nextAutoplayIndex())) {
            closeMenu()
            loadEpisode(nextAutoplayIndex())
        }
    }
    if (btnMegaskip.visibility == View.VISIBLE) {
        navRow(getString(R.string.tv_skip_ahead), "+${megaSkipSecs}s") {
            closeMenu()
            seekBy(megaSkipSecs * 1000L)
        }
    }
    navRow(
        getString(R.string.tv_danmaku),
        when {
            danmakuEnabled -> getString(R.string.tv_danmaku_on)
            danmakuCanEnable -> getString(R.string.tv_danmaku_off)
            else -> getString(R.string.tv_danmaku_unavailable)
        },
    ) { toggleDanmaku() }
    if (seekButtonsEnabled) {
        val secs = (seekButtonDurationMs / 1000L).coerceAtLeast(1L)
        navRow(getString(R.string.tv_back_secs, secs.toInt()), null) { closeMenu(); seekBy(-seekButtonDurationMs) }
        navRow(getString(R.string.tv_forward_secs, secs.toInt()), null) { closeMenu(); seekBy(seekButtonDurationMs) }
    }
}

/** Playback speed — same popover as Quality / Audio & Subs. */
@UnstableApi
internal fun TvPlayerActivity.openSpeedMenu() = showMenu(btnSpeed) { buildSpeedMenu() }

@UnstableApi
internal fun TvPlayerActivity.buildSpeedMenu() {
    menuTitle("Speed")
    val speeds = listOf(0.5f, 0.75f, 1.0f, 1.25f, 1.5f, 2.0f)
    for (s in speeds) {
        option(
            if (s == 1.0f) "Normal" else "${s}×",
            selected = kotlin.math.abs(speed - s) < 0.001f,
        ) {
            speed = s
            player?.playbackParameters = PlaybackParameters(s)
            updateSpeedPillLabel()
            MainActivity.tvBridge?.invokeMethod(
                "setDefaultSpeed", mapOf("speed" to s.toDouble()),
            )
        }
    }
}

// ── Button-row focus (zone 1 = top-right actions, zone 2 = bottom) ────────
@UnstableApi
internal fun TvPlayerActivity.enterZone(zone: Int) {
    showControls()
    focusZone = zone
    cancelAutoHide()
    btnEpisodes.requestFocus()
}

@UnstableApi
internal fun TvPlayerActivity.exitRow() {
    focusZone = 0
    root.requestFocus()
    bumpControls()
}
