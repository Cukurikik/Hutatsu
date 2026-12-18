package com.hutatsu.app

import android.view.View
import android.widget.ImageView
import android.widget.TextView
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.TimeBar
import io.flutter.plugin.common.MethodChannel

// Extracted from TvPlayerActivity (god file ronde 5): extension functions
// on TvPlayerActivity, same package. Pure mechanical move, no behavior change.

// ── Online subtitle search (OpenSubtitles, via the native→Dart bridge) ────
@UnstableApi
internal fun TvPlayerActivity.searchSubtitlesOnline() {
    val bridge = MainActivity.tvBridge ?: return
    toast("Searching subtitles…")
    bridge.invokeMethod(
        "searchSubtitles",
        emptyMap<String, Any?>(),
        object : MethodChannel.Result {
            override fun success(result: Any?) {
                @Suppress("UNCHECKED_CAST")
                val list = result as? List<Map<String, Any?>> ?: emptyList()
                runOnUiThread { showSubtitleResults(list) }
            }
            override fun error(code: String, msg: String?, details: Any?) {
                runOnUiThread { toast(msg ?: "Subtitle search failed") }
            }
            override fun notImplemented() {}
        },
    )
}

@UnstableApi
internal fun TvPlayerActivity.showSubtitleResults(results: List<Map<String, Any?>>) {
    if (results.isEmpty()) { toast("No subtitles found"); return }
    showMenu(btnAudioSubs) {
        sectionHeader("Search results")
        results.forEachIndexed { i, r ->
            val name = r["name"] as? String ?: "Subtitle ${i + 1}"
            val lang = r["language"] as? String
            val label = if (lang.isNullOrBlank()) name else "$name  ·  ${langName(lang) ?: lang}"
            option(label, selected = false) { downloadSubtitle(i) }
        }
    }
}

@UnstableApi
internal fun TvPlayerActivity.downloadSubtitle(index: Int) {
    val bridge = MainActivity.tvBridge ?: return
    toast("Downloading subtitle…")
    bridge.invokeMethod(
        "downloadSubtitle",
        mapOf("index" to index),
        object : MethodChannel.Result {
            override fun success(result: Any?) {
                @Suppress("UNCHECKED_CAST")
                val m = result as? Map<String, Any?>
                val path = m?.get("path") as? String
                if (path == null) { runOnUiThread { toast("Couldn't download subtitle") }; return }
                runOnUiThread {
                    addDownloadedSubtitle(
                        path,
                        m["language"] as? String,
                        m["name"] as? String,
                        m["format"] as? String,
                    )
                }
            }
            override fun error(code: String, msg: String?, details: Any?) {
                runOnUiThread { toast(msg ?: "Couldn't download subtitle") }
            }
            override fun notImplemented() {}
        },
    )
}

/** Add a downloaded subtitle to the current stream and reload it in place
 *  (same position). SELECTION_FLAG_DEFAULT makes ExoPlayer show it at once. */
@UnstableApi
internal fun TvPlayerActivity.addDownloadedSubtitle(path: String, lang: String?, label: String?, format: String?) {
    val uri = android.net.Uri.fromFile(java.io.File(path))
    val isSrt = (format ?: "").contains("srt", true) || path.lowercase().endsWith(".srt")
    val cfg = MediaItem.SubtitleConfiguration.Builder(uri)
        .setMimeType(if (isSrt) MimeTypes.APPLICATION_SUBRIP else MimeTypes.TEXT_VTT)
        .setLanguage(lang)
        .setLabel(label ?: "OpenSubtitles")
        .setSelectionFlags(C.SELECTION_FLAG_DEFAULT)
        .build()
    currentSubs.add(cfg)
    val url = currentUrl ?: return
    val pos = player?.currentPosition ?: 0L
    loadStream(url, currentHeaders, currentSubs.toList(), currentMime, pos,
        currentDrmKid, currentDrmKey)
    toast("Subtitle added")
}

@UnstableApi
internal fun TvPlayerActivity.toast(msg: String) {
    android.widget.Toast.makeText(this, msg, android.widget.Toast.LENGTH_SHORT).show()
}

@UnstableApi
internal fun TvPlayerActivity.applyVolume(percent: Int) {
    volumePercent = percent.coerceIn(100, 200)
    val gainMb = (((volumePercent - 100) / 100f) * 600f).toInt()
    try {
        if (loudness == null) loudness = android.media.audiofx.LoudnessEnhancer(player!!.audioSessionId)
        loudness?.setTargetGain(gainMb)
        loudness?.enabled = gainMb > 0
    } catch (_: Exception) { /* effect unavailable on this device */ }
}

@UnstableApi
internal fun TvPlayerActivity.langName(code: String?): String? {
    if (code.isNullOrBlank() || code == "und") return null
    return try {
        java.util.Locale(code).displayLanguage.ifBlank { code }
    } catch (_: Exception) { code }
}

@UnstableApi
internal fun TvPlayerActivity.sectionHeader(title: String) {
    menuContent.addView(TextView(this).apply {
        text = title.uppercase()
        setTextColor(0x80FFFFFF.toInt())
        textSize = 12.5f
        setTypeface(typeface, android.graphics.Typeface.BOLD)
        letterSpacing = 0.09f
        val t = if (menuContent.childCount == 0) dp(2) else dp(22)
        setPadding(dp(4), t, 0, dp(8))
    })
}

/** Summary / nav row: label left, optional trailing value right, no check. */
@UnstableApi
internal fun TvPlayerActivity.navRow(label: String, trailing: String?, onSelect: () -> Unit) {
    val row = android.widget.LinearLayout(this).apply {
        orientation = android.widget.LinearLayout.HORIZONTAL
        isFocusable = true
        isFocusableInTouchMode = true
        setPadding(dp(16), dp(9), dp(16), dp(9))
        background = pillBg(TvPlayerActivity.ROW_FILL)
        addView(TextView(this@navRow).apply {
            text = label
            tag = "label"
            setTextColor(android.graphics.Color.WHITE)
            textSize = 14f
            layoutParams = android.widget.LinearLayout.LayoutParams(
                0, android.widget.LinearLayout.LayoutParams.WRAP_CONTENT, 1f,
            )
        })
        if (trailing != null) {
            addView(TextView(this@navRow).apply {
                text = trailing
                setTextColor(0x8CFFFFFF.toInt())
                textSize = 13f
                tag = "trailing"
            })
        }
        onFocusChangeListener = View.OnFocusChangeListener { v, has ->
            v.background = pillBg(if (has) android.graphics.Color.WHITE else TvPlayerActivity.ROW_FILL)
            val lbl = (v as android.widget.LinearLayout).findViewWithTag<TextView>("label")
            lbl?.setTextColor(if (has) android.graphics.Color.BLACK else android.graphics.Color.WHITE)
            val trail = v.findViewWithTag<TextView>("trailing")
            trail?.setTextColor(if (has) 0x99000000.toInt() else 0x8CFFFFFF.toInt())
        }
        bindSingleTapActivate {
            lastFocusLabel = label
            onSelect()
        }
    }
    if (label == lastFocusLabel) focusTarget = row
    menuContent.addView(
        row,
        android.widget.LinearLayout.LayoutParams(
            android.view.ViewGroup.LayoutParams.MATCH_PARENT,
            android.view.ViewGroup.LayoutParams.WRAP_CONTENT,
        ).apply { bottomMargin = dp(3) },
    )
}

@UnstableApi
internal fun TvPlayerActivity.option(
    label: String,
    selected: Boolean,
    closeOnSelect: Boolean = true,
    onSelect: () -> Unit,
) {
    val row = TextView(this).apply {
        text = label
        setTextColor(if (selected) android.graphics.Color.WHITE else 0xFFB6B6C0.toInt())
        textSize = 14f
        if (selected) setTypeface(typeface, android.graphics.Typeface.BOLD)
        isFocusable = true
        setPadding(dp(16), dp(8), dp(16), dp(8))
        background = pillBg(if (selected) TvPlayerActivity.ROW_SELECTED else TvPlayerActivity.ROW_FILL)
        onFocusChangeListener = View.OnFocusChangeListener { v, has ->
            v.background = pillBg(if (has) android.graphics.Color.WHITE else if (selected) TvPlayerActivity.ROW_SELECTED else TvPlayerActivity.ROW_FILL)
            (v as TextView).setTextColor(
                if (has) android.graphics.Color.BLACK
                else if (selected) android.graphics.Color.WHITE else 0xFFB6B6C0.toInt()
            )
        }
        bindSingleTapActivate {
            lastFocusLabel = label
            onSelect()
            if (closeOnSelect) closeMenu()
        }
    }
    if (selected && firstSelectedRow == null) firstSelectedRow = row
    if (label == lastFocusLabel) focusTarget = row
    menuContent.addView(
        row,
        android.widget.LinearLayout.LayoutParams(
            android.view.ViewGroup.LayoutParams.MATCH_PARENT,
            android.view.ViewGroup.LayoutParams.WRAP_CONTENT,
        ).apply { bottomMargin = dp(3) },
    )
}

@UnstableApi
internal fun TvPlayerActivity.pillBg(color: Int) = android.graphics.drawable.GradientDrawable().apply {
    cornerRadius = dp(18).toFloat() // rows are full pills inside the rounded popover
    setColor(color)
}

@UnstableApi
internal fun TvPlayerActivity.dp(v: Int) = (v * resources.displayMetrics.density).toInt()

@UnstableApi
internal fun TvPlayerActivity.bindViews() {
    root = findViewById(R.id.player_root)
    playerView = findViewById(R.id.player_view)
    playerView.keepSubtitlesInViewport()
    loading = findViewById(R.id.loading)
    skipButton = findViewById(R.id.skip_button)
    skipIcon = findViewById(R.id.skip_icon)
    skipTitle = findViewById(R.id.skip_title)
    skipSub = findViewById(R.id.skip_sub)
    menuPanel = findViewById(R.id.menu_panel)
    menuContent = findViewById(R.id.menu_content)
    controls = findViewById(R.id.controls)
    timeBar = findViewById(R.id.time_bar)
    positionText = findViewById(R.id.position)
    durationText = findViewById(R.id.duration)
    speedBadge = findViewById(R.id.speed_badge)
    buttonRow = findViewById(R.id.button_row)
    btnEpisodes = findViewById(R.id.btn_episodes)
    btnQuality = findViewById(R.id.btn_quality)
    btnSources = findViewById(R.id.btn_sources)
    btnAudioSubs = findViewById(R.id.btn_audio_subs)
    btnNext = findViewById(R.id.btn_next)
    btnAspectRatio = findViewById(R.id.btn_ratio)
    btnMegaskip = findViewById(R.id.btn_megaskip)
    btnSpeed = findViewById(R.id.btn_speed)
    btnMore = findViewById(R.id.btn_more)
    btnInfo = findViewById(R.id.btn_info)
    btnHint = findViewById(R.id.btn_hint)
    actionRow = findViewById(R.id.action_row)
    bottomBlock = findViewById(R.id.bottom_block)
    pauseSheet = findViewById(R.id.pause_sheet)
    nextCard = findViewById(R.id.next_card)
    nextIcon = findViewById(R.id.next_icon)
    nextThumb = findViewById(R.id.next_thumb)
    nextThumb.background = android.graphics.drawable.GradientDrawable().apply {
        setColor(0x14FFFFFF)
        cornerRadius = dp(8).toFloat()
    }
    nextThumb.clipToOutline = true
    nextTitle = findViewById(R.id.next_title)
    nextSub = findViewById(R.id.next_sub)
    seekPreview = TvSeekPreview(controls as android.widget.FrameLayout)
    btnSeekBackward = findViewById(R.id.btn_seek_backward)
    btnSeekForward = findViewById(R.id.btn_seek_forward)
    fillerBadge = findViewById(R.id.filler_badge)
    // MegaSkip pill: label + visibility from the megaSkip prefs (launch extras).
    megaSkipSecs = intent.getIntExtra(TvPlayerActivity.EXTRA_MEGASKIP_SECS, 85)
    btnMegaskip.text = "+${megaSkipSecs}s"
    btnMegaskip.visibility =
        if (intent.getBooleanExtra(TvPlayerActivity.EXTRA_MEGASKIP, true)) View.VISIBLE else View.GONE

    // Seek ±N s pills — wired for D-pad focus highlight + OK (layout alone
    // leaves them focusable but visually inert and with no click handler).
    val seekSecs = (seekButtonDurationMs / 1000L).coerceAtLeast(1L)
    val seekLabel = "${seekSecs}s"
    btnSeekBackward.text = seekLabel
    btnSeekForward.text = seekLabel
    btnSeekBackward.contentDescription = "Seek back $seekLabel"
    btnSeekForward.contentDescription = "Seek forward $seekLabel"
    val seekVis = if (seekButtonsEnabled) View.VISIBLE else View.GONE
    btnSeekBackward.visibility = seekVis
    btnSeekForward.visibility = seekVis

    findViewById<TextView>(R.id.title).text = intent.getStringExtra(TvPlayerActivity.EXTRA_TITLE) ?: ""
    // episode_label / filler badge are set by updateEpisodeUi.
}

@UnstableApi
internal fun TvPlayerActivity.styleControls() {
    timeBar.setPlayedColor(android.graphics.Color.WHITE)
    timeBar.setScrubberColor(android.graphics.Color.WHITE)
    // Not D-pad focusable (◀▶ keys still seek) but touch-scrubbable below.
    timeBar.isFocusable = false
    timeBar.addListener(object : TimeBar.OnScrubListener {
        override fun onScrubStart(bar: TimeBar, position: Long) {
            scrubbing = true
            seekTarget = -1L
            handler.removeCallbacks(commitSeek)
            cancelAutoHide()
            showControls()
            handler.removeCallbacks(endScrubUi)
            actionRow.alpha = 0f
            positionText.text = fmt(position)
            placeElapsed(position, player?.duration ?: 0L)
            showScrubPreview(position)
        }

        override fun onScrubMove(bar: TimeBar, position: Long) {
            positionText.text = fmt(position)
            placeElapsed(position, player?.duration ?: 0L)
            showScrubPreview(position)
        }

        override fun onScrubStop(bar: TimeBar, position: Long, canceled: Boolean) {
            scrubbing = false
            handler.postDelayed(endScrubUi, 250)
            if (!canceled) {
                seekTarget = -1L
                player?.seekTo(position)
                reportTiming(positionMs = position)
            }
            bumpControls()
        }
    })

    for (b in circleButtons) {
        // Focusable even in touch mode so requestFocus() works on emulators
        // (real TVs are always in D-pad/non-touch mode anyway).
        applyCircleFocus(b, false)
        b.onFocusChangeListener = View.OnFocusChangeListener { v, hasFocus ->
            applyCircleFocus(v as ImageView, hasFocus)
            if (hasFocus) {
                focusZone = 2
                cancelAutoHide()
                updateHint(v)
            } else if (currentFocus == null || currentFocus !in circleButtons) {
                updateHint(null)
            }
        }
    }
    // Single-tap on touchscreens: highlight + fire (focusableInTouchMode alone
    // would eat the first tap for focus only). Next uses nextAutoplayIndex so
    // autoSkipFiller applies to the button as well as binge autoplay.
    btnEpisodes.bindSingleTapActivate { openEpisodes() }
    btnQuality.bindSingleTapActivate { openQualityMenu() }
    btnSources.bindSingleTapActivate { openSourcesMenu() }
    btnAudioSubs.bindSingleTapActivate { openAvMenu() }
    btnNext.bindSingleTapActivate { loadEpisode(nextAutoplayIndex()) }
    btnAspectRatio.bindSingleTapActivate { changeAspectRatio() }
    btnSeekBackward.bindSingleTapActivate { seekBy(-seekButtonDurationMs) }
    btnSeekForward.bindSingleTapActivate { seekBy(seekButtonDurationMs) }
    btnMegaskip.bindSingleTapActivate { seekBy(megaSkipSecs * 1000L) }
    btnSpeed.bindSingleTapActivate { openSpeedMenu() }
    btnMore.bindSingleTapActivate { openMoreMenu() }
    btnInfo.bindSingleTapActivate { openInfoPanel() }
    updateSpeedPillLabel()

    applyCardFocus(skipButton, skipIcon, false)
    skipButton.onFocusChangeListener =
        View.OnFocusChangeListener { _, has -> applyCardFocus(skipButton, skipIcon, has) }
    applyCardFocus(nextCard, nextIcon, false)
    nextCard.onFocusChangeListener =
        View.OnFocusChangeListener { _, has -> applyCardFocus(nextCard, nextIcon, has) }
    nextCard.bindSingleTapActivate { loadEpisode(nextAutoplayIndex()) }
    skipButton.bindSingleTapActivate {
        if (activeSkipEnd > 0) {
            val end = activeSkipEnd
            player?.seekTo(end)
            seekTarget = -1L
            reportTiming(positionMs = end)
        }
        hideSkip()
    }

    // Touchscreen TVs: tap empty video / chrome to show or hide controls.
    // Wired on playerView (controls GONE) and controls (controls VISIBLE) so
    // we never attach a click listener to the focusable root — that would
    // collide with D-pad OK play/pause.
    playerView.setOnClickListener { toggleControlsFromTouch() }
    controls.isFocusable = false
    controls.setOnClickListener { toggleControlsFromTouch() }
}
