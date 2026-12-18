package com.hutatsu.app

import android.content.res.ColorStateList
import android.content.res.Configuration
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.view.ViewOutlineProvider
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer

// Extracted from PhonePlayerActivity (god file ronde 5): extension functions
// on PhonePlayerActivity, same package. Pure mechanical move, no behavior change.

@UnstableApi
internal fun PhonePlayerActivity.initNextUpCard(stage: FrameLayout) {
    val view = layoutInflater.inflate(R.layout.phone_next_up_popup, stage, false) as ViewGroup
    nextUpCard = view
    nextUpThumb = view.findViewById(R.id.next_up_thumb)
    nextUpHeaderText = view.findViewById(R.id.next_up_header)
    nextUpTitleText = view.findViewById(R.id.next_up_title)
    nextUpPlayBtn = view.findViewById(R.id.next_up_play)
    nextUpCancelBtn = view.findViewById(R.id.next_up_cancel)
    nextUpProgressBar = view.findViewById(R.id.next_up_progress)

    nextUpCard.clipToOutline = true
    nextUpCard.outlineProvider = object : android.view.ViewOutlineProvider() {
        override fun getOutline(v: View, outline: android.graphics.Outline) {
            outline.setRoundRect(0, 0, v.width, v.height, v.height / 2f)
        }
    }
    nextUpCard.elevation = dpF(6f)
    nextUpThumb.clipToOutline = true
    nextUpThumb.outlineProvider = object : android.view.ViewOutlineProvider() {
        override fun getOutline(v: View, outline: android.graphics.Outline) {
            outline.setOval(0, 0, v.width, v.height)
        }
    }
    nextUpProgressBar.pivotX = 0f

    val playNow = View.OnClickListener {
        val target = nextUpTargetIndex
        if (uiAlive() && nextUpVisible && target >= 0) advanceFromNextUp(target)
    }
    nextUpPlayBtn.setOnClickListener(playNow)
    nextUpCard.setOnClickListener(playNow)
    nextUpCancelBtn.setOnClickListener {
        // Cancelling a card Next opened must not silence the end-of-episode one.
        if (uiAlive()) dismissNextUp(keepDismissed = !nextUpManual)
    }

    stage.addView(
        nextUpCard,
        stage.indexOfChild(findViewById<View>(R.id.loading)),
        FrameLayout.LayoutParams(dp(256), dp(60), Gravity.BOTTOM or Gravity.START).apply {
            marginStart = dp(44)
            bottomMargin = dp(24)
        },
    )
}

@UnstableApi
internal fun PhonePlayerActivity.styleNextUpCard() {
    if (!isNextUpCardInitialized()) return
    nextUpCard.background = android.graphics.drawable.GradientDrawable().apply {
        shape = android.graphics.drawable.GradientDrawable.RECTANGLE
        cornerRadius = dpF(999f)
        setColor(nextUpTheme.surfaceContainerHigh)
        setStroke(dp(1), nextUpTheme.outlineVariant)
    }
    nextUpThumb.background = android.graphics.drawable.GradientDrawable().apply {
        shape = android.graphics.drawable.GradientDrawable.OVAL
        setColor(nextUpTheme.surfaceContainerHighest)
    }
    nextUpHeaderText.setTextColor(nextUpTheme.primary)
    nextUpTitleText.setTextColor(nextUpTheme.onSurface)
    nextUpProgressBar.setBackgroundColor(nextUpTheme.primary)
    nextUpPlayBtn.background = android.graphics.drawable.GradientDrawable().apply {
        shape = android.graphics.drawable.GradientDrawable.OVAL
        setColor(nextUpTheme.primary)
    }
    nextUpPlayBtn.imageTintList = ColorStateList.valueOf(android.graphics.Color.WHITE)
    nextUpCancelBtn.background = android.graphics.drawable.GradientDrawable().apply {
        shape = android.graphics.drawable.GradientDrawable.OVAL
        setColor(nextUpTheme.surfaceContainerHighest)
        setStroke(dp(1), nextUpTheme.outlineVariant)
    }
    nextUpCancelBtn.imageTintList = ColorStateList.valueOf(
        androidx.core.graphics.ColorUtils.setAlphaComponent(nextUpTheme.onSurface, 210),
    )
}

/** Sits above the controls when they are up, and in the corner when they are not. */
@UnstableApi
internal fun PhonePlayerActivity.updateNextUpPlacement(animate: Boolean) {
    if (!isNextUpCardInitialized()) return
    val stage = findViewById<View>(R.id.player_root) ?: return
    val mini = isPortraitCard()
    val controlsUp = controls.visibility == View.VISIBLE && !controlsHiding
    val targetWidth = if (mini) {
        minOf(dp(256), (stage.width - dp(24)).coerceAtLeast(dp(180)))
    } else {
        dp(256)
    }
    val targetStart = dp(if (mini) 12 else 44)
    var targetBottom = dp(if (mini) (if (controlsUp) 48 else 12) else (if (controlsUp) 120 else 24))
    if (!mini && controlsUp && timeText.height > 0 && stage.height > 0) {
        val timeLoc = IntArray(2)
        val stageLoc = IntArray(2)
        timeText.getLocationInWindow(timeLoc)
        stage.getLocationInWindow(stageLoc)
        val measured = stageLoc[1] + stage.height - timeLoc[1] + dp(8)
        if (measured >= dp(88)) targetBottom = measured
    }
    val lp = nextUpCard.layoutParams as FrameLayout.LayoutParams
    if (lp.width != targetWidth || lp.height != dp(60) || lp.marginStart != targetStart ||
        lp.bottomMargin != targetBottom
    ) {
        lp.width = targetWidth
        lp.height = dp(60)
        lp.marginStart = targetStart
        lp.bottomMargin = targetBottom
        nextUpCard.layoutParams = lp
    }
    if (animate && nextUpVisible) {
        nextUpCard.animate().cancel()
        nextUpCard.translationY = 0f
    }
}

/** Shows the card when the credits start (or near the end) and counts down. */
@UnstableApi
internal fun PhonePlayerActivity.syncNextUpTrigger(p: ExoPlayer, posMs: Long, durationMs: Long) {
    if (isMovie || switching || !playbackStarted || p.playbackState != Player.STATE_READY ||
        loadedEpisodeIndex != currentIndex || currentIndex + 1 >= episodeCount
    ) {
        return
    }
    val triggerMs = PhoneNextUpHelpers.resolveOutroTriggerMs(
        skipSegments.filter { it.label == R.string.phone_player_skip_ending }.map { it.start },
        durationMs,
        nextCountdownSecs,
    )
    if (nextUpVisible) {
        // Sought back before the credits: the card has no business being here.
        if (!nextUpManual && triggerMs != null && posMs + 3_000L < triggerMs) {
            dismissNextUp(keepDismissed = false)
        }
        return
    }
    if (!autoplayNext || !showNextPopup || sleepEndOfEpisode || nextUpDismissedForEpisode ||
        controlsLocked || isInPictureInPictureMode || docked || !p.isPlaying
    ) {
        return
    }
    if (triggerMs != null && posMs >= triggerMs) startNextUpCountdown(currentIndex + 1)
}

/**
 * Next button: with the Up Next card on, open the card first and play when
 * its countdown ends (or Play is tapped). A second tap while a Next card is
 * already counting does nothing; a card the credits opened plays at once.
 */
@UnstableApi
internal fun PhonePlayerActivity.onNextTapped() {
    val target = currentIndex + 1
    if (nextUpVisible) {
        if (!nextUpManual) loadEpisode(target)
        return
    }
    if (!showNextPopup || isMovie || controlsLocked || sleepEndOfEpisode || docked ||
        isInPictureInPictureMode || target >= episodeCount || switching
    ) {
        loadEpisode(target)
        return
    }
    // Warm the next episode's links while the card counts down.
    PhonePlayerBridge.channel?.invokeMethod("preheatNext", mapOf("index" to currentIndex))
    startNextUpCountdown(target, manual = true)
}

@UnstableApi
internal fun PhonePlayerActivity.startNextUpCountdown(targetIndex: Int, manual: Boolean = false) {
    if (targetIndex < 0 || targetIndex >= episodeCount || isMovie || switching) return
    nextUpManual = manual
    nextUpTargetIndex = targetIndex
    nextUpVisible = true
    nextUpCountdownTotalMs = nextCountdownSecs * 1000L
    nextUpLastTickMs = android.os.SystemClock.elapsedRealtime()
    nextUpCountdownEndAtMs = nextUpLastTickMs + nextUpCountdownTotalMs

    val epNum = episodeNumbers.getOrNull(targetIndex) ?: (targetIndex + 1)
    nextUpTitleText.text = PhoneNextUpHelpers.formatTitle(
        epNumber = epNum,
        cleanTitle = episodeCleanTitles.getOrNull(targetIndex),
        fallbackLabel = episodeLabels.getOrNull(targetIndex),
        showTitle = titleText.text?.toString(),
        epPrefix = nextUpStrings.epPrefix(epNum),
    )
    val thumbUrl = episodeThumbs.getOrNull(targetIndex).orEmpty().ifEmpty { coverUrl }
    if (thumbUrl.isNotEmpty()) nextUpImages.load(nextUpThumb, thumbUrl) else nextUpImages.clear(nextUpThumb)

    updateNextUpPlacement(animate = false)
    nextUpProgressBar.scaleX = 1f
    nextUpCard.visibility = View.VISIBLE
    nextUpCard.alpha = 0f
    nextUpCard.animate().alpha(1f).setDuration(180L).start()
    handler.removeCallbacks(nextUpTick)
    handler.post(nextUpTick)
}

@UnstableApi
internal fun PhonePlayerActivity.tickNextUpCountdown() {
    if (!uiAlive() || !nextUpVisible) return
    // The card only makes sense while this episode is playing on its own.
    if ((!autoplayNext && !nextUpManual) || sleepEndOfEpisode || docked ||
        isInPictureInPictureMode || switching
    ) {
        hideNextUpCard()
        return
    }
    val now = android.os.SystemClock.elapsedRealtime()
    // Paused, buffering or locked: the end-of-episode countdown waits instead
    // of running out. A card Next opened runs straight through.
    if (!nextUpManual && (player?.isPlaying != true || controlsLocked)) {
        nextUpCountdownEndAtMs += now - nextUpLastTickMs
    }
    nextUpLastTickMs = now
    val remainingMs = (nextUpCountdownEndAtMs - now).coerceAtLeast(0L)
    nextUpHeaderText.text = nextUpStrings.header(((remainingMs + 999L) / 1000L).toInt())
    nextUpProgressBar.scaleX = (remainingMs.toFloat() / nextUpCountdownTotalMs.toFloat()).coerceIn(0f, 1f)
    if (remainingMs <= 0L) {
        advanceFromNextUp(nextUpTargetIndex)
        return
    }
    handler.postDelayed(nextUpTick, 50L)
}

/** Same switch as the end-of-episode autoplay: ask for the episode and play it. */
@UnstableApi
internal fun PhonePlayerActivity.advanceFromNextUp(target: Int) {
    hideNextUpCard()
    if (target == currentIndex + 1) loadEpisode(target)
}

@UnstableApi
internal fun PhonePlayerActivity.dismissNextUp(keepDismissed: Boolean = true) {
    if (keepDismissed) nextUpDismissedForEpisode = true
    hideNextUpCard()
}

@UnstableApi
internal fun PhonePlayerActivity.hideNextUpCard() {
    handler.removeCallbacks(nextUpTick)
    nextUpVisible = false
    nextUpManual = false
    nextUpTargetIndex = -1
    if (isNextUpCardInitialized()) {
        nextUpCard.animate().cancel()
        nextUpCard.visibility = View.GONE
    }
}

/** Mini-card layout: the portrait watch page fits top bar + transport +
 * single action row + time + seek with no overlap (the card is only as
 * tall as the 16:9 stage). Landscape keeps the full-size chrome. */
@UnstableApi
internal fun PhonePlayerActivity.isPortraitCard() =
    watchPage && resources.configuration.orientation == Configuration.ORIENTATION_PORTRAIT

@UnstableApi
internal fun PhonePlayerActivity.quickActionsLayoutRes() =
    if (isPortraitCard()) R.layout.phone_player_quick_actions_portrait
    else R.layout.phone_player_quick_actions

@UnstableApi
internal fun PhonePlayerActivity.inflateQuickActions() {
    val parent = quickActions.parent as ViewGroup
    val index = parent.indexOfChild(quickActions)
    parent.removeViewAt(index)
    quickActions = layoutInflater.inflate(quickActionsLayoutRes(), parent, false) as ViewGroup
    parent.addView(quickActions, index)
    bindQuickActions()
    quickActions.visibility = if (isPortraitCard()) View.GONE else View.VISIBLE
}

@UnstableApi
internal fun PhonePlayerActivity.updateFullscreenTimeRow(mini: Boolean) {
    val row = timeText.parent as LinearLayout
    row.gravity = Gravity.START or Gravity.CENTER_VERTICAL
    var skip = row.findViewById<View>(R.id.quick_mega_skip)
    if (skip == null && !mini && megaSkipEnabled) {
        row.addView(android.widget.Space(this).apply { id = R.id.fullscreen_time_spacer },
            LinearLayout.LayoutParams(0, 1, 1f))
        val pill = LinearLayout(this).apply {
            id = R.id.quick_mega_skip
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
            setPadding(dp(10), 0, dp(12), 0)
            background = android.graphics.drawable.GradientDrawable().apply {
                setColor(0x4D000000)
                cornerRadius = dp(13).toFloat()
            }
            isClickable = true
            isFocusable = true
            contentDescription = getString(R.string.phone_player_mega_skip_description, megaSkipSeconds)
            setOnClickListener {
                val active = player ?: return@setOnClickListener
                val target = PhonePlayerActivity.megaSkipTarget(active.currentPosition, active.duration, megaSkipSeconds)
                    ?: return@setOnClickListener
                active.seekTo(target)
                bumpControls()
            }
        }
        pill.addView(android.widget.ImageView(this).apply {
            setImageDrawable(fullscreenIcon("megaSkip") ?: getDrawable(R.drawable.phone_player_next))
            imageTintList = android.content.res.ColorStateList.valueOf(android.graphics.Color.WHITE)
        }, LinearLayout.LayoutParams(dp(18), dp(18)))
        pill.addView(TextView(this).apply {
            text = getString(R.string.phone_player_mega_skip_label, megaSkipSeconds)
            textSize = 13.5f
            typeface = android.graphics.Typeface.create("sans-serif-medium", android.graphics.Typeface.NORMAL)
            includeFontPadding = false
            setTextColor(android.graphics.Color.WHITE)
            setPadding(dp(5), 0, 0, 0)
        })
        row.addView(pill, LinearLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT, dp(28)))
        skip = pill
    }
    val visibility = if (!mini && megaSkipEnabled) View.VISIBLE else View.GONE
    skip?.visibility = visibility
    row.findViewById<View>(R.id.fullscreen_time_spacer)?.visibility = visibility
}

@UnstableApi
internal fun PhonePlayerActivity.updateOrientationLayout() {
    goImmersive()
    val portrait =
        resources.configuration.orientation == Configuration.ORIENTATION_PORTRAIT
    val video = findViewById<View>(R.id.player_root)
    val root = findViewById<View>(R.id.watch_root)
    if (portrait && watchPage) {
        // Reattach the glow if a previous layout pass flattened it to black;
        // a fresh page starts unfaded. Off (ambientEnabled == false) stays
        // plain black and never (re)starts sampling.
        val ambient = if (ambientEnabled) ambientLayer else null
        if (ambient != null) {
            ambientDrawable?.alpha = 255
            ambientInfoDrawable?.alpha = 255
            root.background = ambient
        } else {
            root.setBackgroundColor(android.graphics.Color.BLACK)
            // applyAmbientColors only ever SETS this background from the
            // sampling loop — stopping that loop leaves whatever glow it
            // last painted here, so clear it explicitly.
            watchPanel?.header?.background = null
        }
        val edgeToEdge = intent.getBooleanExtra(PhonePlayerIntent.EXTRA_PORTRAIT_VIDEO_EDGE_TO_EDGE, false)
        val w = resources.displayMetrics.widthPixels
        val m = if (edgeToEdge) 0 else dp(12)
        video.layoutParams = video.layoutParams.apply {
            height = minOf((w - 2 * m) * 9 / 16, (resources.displayMetrics.heightPixels * .38f).toInt()).coerceAtLeast(1)
            if (this is android.widget.LinearLayout.LayoutParams) {
                setMargins(m, dp(4), m, 0)
            }
        }
        if (edgeToEdge) video.setBackgroundColor(android.graphics.Color.BLACK)
        else video.background = getDrawable(R.drawable.phone_player_video_card)
        cardRadiusPx = if (edgeToEdge) 0f else dp(18).toFloat()
        restoreCardClip(video)
        val info = ensureWatchInfo()
        info?.visibility = View.VISIBLE
        if (ambientEnabled) startAmbient()
    } else {
        root.setBackgroundColor(getColor(R.color.phone_player_background))
        val lp = video.layoutParams
        lp.height = ViewGroup.LayoutParams.MATCH_PARENT
        if (lp is android.widget.LinearLayout.LayoutParams) {
            lp.setMargins(0, 0, 0, 0)
        }
        video.layoutParams = lp
        video.background = null
        cardRadiusPx = 0f
        restoreCardClip(video)
        watchInfo?.visibility = View.GONE
        stopAmbient()
    }
    val topScrim = controls.findViewById<View>(R.id.top_scrim)
    topScrim.setBackgroundResource(if (portrait && watchPage)
        R.drawable.phone_player_scrim_top else R.drawable.phone_player_fullscreen_scrim_top)
    topScrim.layoutParams = topScrim.layoutParams.apply {
        height = resources.getDimensionPixelSize(
            if (portrait && watchPage) R.dimen.phone_player_top_scrim_height_portrait
            else R.dimen.phone_player_top_scrim_height,
        )
    }
    val bottomScrim = controls.findViewById<View>(R.id.bottom_scrim)
    bottomScrim.setBackgroundResource(if (portrait && watchPage)
        R.drawable.phone_player_scrim_bottom else R.drawable.phone_player_fullscreen_scrim_bottom)
    bottomScrim.layoutParams = bottomScrim.layoutParams.apply {
        height = resources.getDimensionPixelSize(
            if (portrait && watchPage) R.dimen.phone_player_bottom_scrim_height_portrait
            else R.dimen.phone_player_bottom_scrim_height,
        )
    }
    val topBar = controls.findViewById<View>(R.id.top_bar)
    val topBarParams = topBar.layoutParams as android.widget.FrameLayout.LayoutParams
    val mini = portrait && watchPage
    updateFullscreenTimeRow(mini)
    for ((id, key, fallback) in listOf(
        Triple(R.id.btn_back, "back", R.drawable.phone_player_back),
        Triple(R.id.btn_previous, "previous", R.drawable.phone_player_previous),
        Triple(R.id.btn_next, "next", R.drawable.phone_player_next),
    )) {
        controls.findViewById<android.widget.ImageView>(id).setImageDrawable(
            fullscreenIcon(if (mini && key == "back") "miniBack" else key) ?: getDrawable(fallback))
    }
    // Portrait card insets the stage, so the bar hugs the card edge like
    // the MPV mini-player back (landscape keeps the fullscreen margins).
    // The title, episode and ⋮ live again inches below in the info panel,
    // so the mini card keeps only Back — otherwise top bar + transport +
    // actions + seek cannot fit the 16:9 stage without overlapping.
    val topSide = if (mini) dp(6) else
        resources.getDimensionPixelSize(R.dimen.phone_player_top_bar_side_margin)
    topBarParams.marginStart = topSide
    topBarParams.marginEnd = topSide
    topBarParams.topMargin = if (mini) dp(6) else
        resources.getDimensionPixelSize(R.dimen.phone_player_top_bar_top_margin)
    topBarParams.bottomMargin = if (mini) 0 else dp(8)
    topBar.layoutParams = topBarParams
    val topPadding = 0
    topBar.setPadding(topPadding, topPadding, topPadding, topPadding)
    controls.findViewById<View>(R.id.title)?.visibility =
        if (mini) View.GONE else View.VISIBLE
    controls.findViewById<View>(R.id.episode_label)?.visibility =
        if (mini || isMovie) View.GONE else View.VISIBLE
    controls.findViewById<View>(R.id.fullscreen_top_actions)?.visibility =
        if (mini) View.GONE else View.VISIBLE
    controls.findViewById<View>(R.id.btn_more)?.visibility =
        if (mini) View.GONE else View.VISIBLE
    // Mini-player back glyph reads smaller (18dp); fullscreen keeps 24dp.
    val backPad = dp(if (mini) 7 else 12)
    controls.findViewById<View>(R.id.btn_back).apply {
        layoutParams = layoutParams.apply { width = dp(if (mini) 32 else 48); height = width }
        background = if (mini) android.graphics.drawable.GradientDrawable().apply {
            shape = android.graphics.drawable.GradientDrawable.OVAL; setColor(0x80000000.toInt())
        } else getDrawable(R.drawable.phone_player_icon_ripple)
    }
    controls.findViewById<android.widget.ImageView>(R.id.btn_back)?.setPadding(backPad, backPad, backPad, backPad)
    // The mini card stacks bar → transport → actions → time → seek with no
    // overlap; fullscreen centers the transport over the picture.
    val transport = controls.findViewById<View>(R.id.transport_row)
    val transportParams = transport.layoutParams as android.widget.FrameLayout.LayoutParams
    transportParams.gravity = if (mini)
        android.view.Gravity.TOP or android.view.Gravity.CENTER_HORIZONTAL
    else android.view.Gravity.CENTER
    transportParams.topMargin = if (mini) ((video.layoutParams.height - dp(116)) * .75f).toInt().coerceAtLeast(0) else 0
    for (id in listOf(R.id.btn_previous, R.id.btn_next)) {
        controls.findViewById<View>(id).apply {
            layoutParams = (layoutParams as android.widget.LinearLayout.LayoutParams).apply {
                width = dp(if (mini) 44 else 46); height = width
                if (id == R.id.btn_previous) marginEnd = dp(if (mini) 16 else 24)
                else marginStart = dp(if (mini) 16 else 24)
            }
        }
    }
    val loadingParams = loading.layoutParams as android.widget.FrameLayout.LayoutParams
    loadingParams.gravity = if (mini) Gravity.TOP or Gravity.CENTER_HORIZONTAL else Gravity.CENTER
    loadingParams.topMargin = if (mini) transportParams.topMargin else 0
    loading.layoutParams = loadingParams
    transport.layoutParams = transportParams
    // Slightly smaller play disc in the mini card so the stack fits.
    val playBox = btnPlay.parent as View
    val playBoxParams = playBox.layoutParams
    playBoxParams.width = dp(if (mini) 56 else 58)
    playBoxParams.height = dp(if (mini) 56 else 58)
    playBox.layoutParams = playBoxParams
    val playPad = dp(12)
    btnPlay.setPadding(playPad, playPad, playPad, playPad)
    // Match the compact fullscreen seek row without changing the mini card.
    val bottomBar = controls.findViewById<View>(R.id.bottom_bar)
    bottomBar.setPadding(dp(4), 0, dp(4), 0)
    val seekBar = controls.findViewById<View>(R.id.seek)
    val seekParams = seekBar.layoutParams
    seekParams.height = dp(if (mini) 24 else 26)
    seekBar.layoutParams = seekParams
    seek.thumb = getDrawable(if (mini) R.drawable.phone_watch_seek_thumb else R.drawable.phone_player_seek_thumb)
    seek.progressDrawable = getDrawable(if (mini) R.drawable.phone_watch_seek_track else R.drawable.phone_player_seek_track)
    // The buffered line, drawn rounded at both ends (the XML clip cut it flat).
    (seek.progressDrawable.mutate() as? android.graphics.drawable.LayerDrawable)
        ?.setDrawableByLayerId(
            android.R.id.secondaryProgress,
            RoundedLevelDrawable(getColor(R.color.phone_player_buffered), dp(if (mini) 3 else 6)),
        )
    val radius = seek.thumb.intrinsicWidth / 2
    seek.setPadding(radius, dp(if (mini) 7 else 6), radius, dp(if (mini) 7 else 6))
    seek.thumbOffset = radius
    val accent = ColorStateList.valueOf(
        intent.getIntExtra(PhonePlayerIntent.EXTRA_ACCENT, getColor(R.color.phone_player_accent)),
    )
    seek.thumbTintList = accent
    seek.progressTintList = accent
    val timeRow = timeText.parent as ViewGroup
    val bar = bottomBar as ViewGroup
    bar.removeView(timeRow)
    bar.addView(timeRow, if (mini) 1 else 0)
    timeRow.setPadding(0, 0, 0, 0)
    timeText.apply {
        textSize = if (mini) 13f else 12.5f
        typeface = android.graphics.Typeface.create(if (mini) "sans-serif" else "sans-serif-medium", if (mini) android.graphics.Typeface.NORMAL else android.graphics.Typeface.BOLD)
        background = if (mini) null else getDrawable(R.drawable.phone_player_time_chip)
        setPadding(dp(if (mini) 0 else 8), dp(if (mini) 0 else 2), dp(if (mini) 0 else 8), dp(if (mini) 0 else 2))
    }
    quickActions.visibility = if (mini) View.GONE else View.VISIBLE
    var expand = timeRow.findViewById<View>(R.id.watch_expand)
    if (expand == null && mini) {
        expand = android.widget.ImageButton(this).apply {
            id = R.id.watch_expand
            setImageDrawable(fullscreenIcon("fullscreen"))
            background = null
            setPadding(dp(4), dp(4), dp(4), dp(4))
            contentDescription = getString(R.string.phone_player_watch_fullscreen)
            setOnClickListener { toggleRotation() }
        }
        timeRow.addView(expand, LinearLayout.LayoutParams(dp(32), dp(32)))
    }
    expand?.visibility = if (mini) View.VISIBLE else View.GONE
    var miniSpace = timeRow.findViewWithTag<View>("mini_time_spacer")
    if (miniSpace == null && mini) {
        miniSpace = android.widget.Space(this).apply { tag = "mini_time_spacer" }
        timeRow.addView(miniSpace, timeRow.indexOfChild(expand), LinearLayout.LayoutParams(0, 1, 1f))
    }
    miniSpace?.visibility = if (mini) View.VISIBLE else View.GONE
    val bottomBarParams = bottomBar.layoutParams as android.widget.FrameLayout.LayoutParams
    bottomBarParams.marginStart = dp(if (mini) 12 else 40)
    bottomBarParams.marginEnd = dp(if (mini) 12 else 40)
    bottomBarParams.bottomMargin = if (mini) dp(4) else
        resources.getDimensionPixelSize(R.dimen.phone_player_bottom_bar_bottom_margin)
    bottomBar.layoutParams = bottomBarParams
    if (mini) {
        timeText.setTextColor(android.graphics.Color.WHITE)
        timeText.text = timeLabel(player?.currentPosition ?: 0L, (player?.duration ?: 0L).coerceAtLeast(0L))
    }
    if (isParentalGuideInitialized()) {
        applyGuideMargins()
        syncGuidePlacement(animate = false)
    }
    if (isNextUpCardInitialized()) updateNextUpPlacement(animate = false)
}
