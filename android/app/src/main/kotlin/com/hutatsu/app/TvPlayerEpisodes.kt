package com.hutatsu.app

import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.widget.TextView
import androidx.core.view.doOnLayout
import androidx.media3.common.util.UnstableApi

// Extracted from TvPlayerActivity (god file ronde 5): extension functions
// on TvPlayerActivity, same package. Pure mechanical move, no behavior change.

// ── Options menu (Quality / Audio / Subtitles / Speed / Volume) ───────────
@UnstableApi
internal fun TvPlayerActivity.resetMenuPanelLayout() {
    val scroll = menuPanel as? LockedScrollView ?: return
    scroll.scrollLocked = false
    scroll.isFillViewport = false
    menuContent.layoutParams = menuContent.layoutParams.apply {
        height = android.view.ViewGroup.LayoutParams.WRAP_CONTENT
    }
}

/** Header + range rail stay fixed; only the inner episode list scrolls. */
@UnstableApi
internal fun TvPlayerActivity.prepareEpisodesPanelLayout() {
    val scroll = menuPanel as? LockedScrollView ?: return
    scroll.scrollLocked = true
    scroll.isFillViewport = true
    scroll.scrollTo(0, 0)
    menuContent.layoutParams = menuContent.layoutParams.apply {
        height = android.view.ViewGroup.LayoutParams.MATCH_PARENT
    }
}

@UnstableApi
internal fun TvPlayerActivity.episodeListScroll(): android.widget.ScrollView =
    android.widget.ScrollView(this).apply {
        tag = "episode-list-scroll"
        layoutParams = android.widget.LinearLayout.LayoutParams(
            android.view.ViewGroup.LayoutParams.MATCH_PARENT,
            0,
            1f,
        )
        isVerticalScrollBarEnabled = false
        overScrollMode = View.OVER_SCROLL_NEVER
    }

/** Opens the menu as a small popover right above the button that opened it. */
@UnstableApi
internal fun TvPlayerActivity.showPanel() {
    // Controls stay up under the popover (the opener lights up); no blur, just
    // flat translucent fills.
    showControls()
    cancelAutoHide()
    val scroll = menuPanel as LockedScrollView
    val dm = resources.displayMetrics
    val episodes = menuOpener === btnEpisodes
    val info = menuOpener === btnInfo
    val width = dp(
        when {
            episodes && episodeRangeCount() > 1 -> 520
            episodes -> 340
            info -> 360
            else -> 300
        },
    )
    val lp = scroll.layoutParams as android.widget.FrameLayout.LayoutParams
    lp.width = width
    lp.height = if (episodes) dp(260) else android.view.ViewGroup.LayoutParams.WRAP_CONTENT
    lp.gravity = Gravity.BOTTOM or Gravity.END
    scroll.maxHeightPx = dp(if (info) 330 else 280)
    // Right edge lines up with the opener's right edge; bottom sits above the row.
    val opener = menuOpener
    var endMargin = dp(44)
    var bottomMargin = dp(130)
    var openerCenterX = dm.widthPixels - dp(44) - width / 2f
    if (opener != null && opener.isShown && opener.width > 0) {
        val loc = IntArray(2)
        opener.getLocationInWindow(loc)
        openerCenterX = loc[0] + opener.width / 2f
        endMargin = (dm.widthPixels - (loc[0] + opener.width))
            .coerceIn(dp(24), (dm.widthPixels - width - dp(24)).coerceAtLeast(dp(24)))
        val rowLoc = IntArray(2)
        buttonRow.getLocationInWindow(rowLoc)
        bottomMargin = (dm.heightPixels - rowLoc[1] + dp(10)).coerceAtLeast(dp(60))
    }
    lp.marginEnd = endMargin
    lp.bottomMargin = bottomMargin
    scroll.layoutParams = lp
    scroll.background = android.graphics.drawable.GradientDrawable().apply {
        cornerRadius = dp(24).toFloat()
        setColor(TvPlayerActivity.POPOVER_FILL)
        setStroke(dp(1), TvPlayerActivity.GLASS_STROKE)
    }
    // Row buttons must not steal focus from the open menu.
    (buttonRow as android.view.ViewGroup).descendantFocusability =
        android.view.ViewGroup.FOCUS_BLOCK_DESCENDANTS
    menuOpen = true
    menuPanel.visibility = View.VISIBLE
    menuPanel.scrollTo(0, 0)
    // Springs open out of the button that opened it, so it is obvious where it came from.
    menuPanel.animate().cancel()
    menuPanel.alpha = 0f
    menuPanel.scaleX = 0.3f
    menuPanel.scaleY = 0.3f
    menuPanel.doOnLayout { v ->
        v.pivotX = (openerCenterX - v.left).coerceIn(0f, v.width.toFloat())
        v.pivotY = v.height.toFloat()
        v.animate().alpha(1f).scaleX(1f).scaleY(1f).setDuration(260)
            .setInterpolator(android.view.animation.OvershootInterpolator(0.7f)).start()
    }
    circleButtons.forEach { applyCircleFocus(it, false) }
    btnHint.visibility = View.INVISIBLE
}

/** Builds the menu content and shows the panel, landing focus on the last
 *  chosen / currently-selected option instead of always the first row. */
@UnstableApi
internal fun TvPlayerActivity.showMenu(opener: View, build: () -> Unit) {
    menuOpener = opener
    firstSelectedRow = null
    focusTarget = null
    // Quality / Sources / Episodes are flat menus — not the AV stack.
    if (opener !== btnAudioSubs) {
        avMenuActive = false
        avStack.clear()
    }
    resetMenuPanelLayout()
    menuContent.removeAllViews()
    build()
    showPanel()
    menuContent.post {
        (focusTarget ?: firstSelectedRow ?: firstFocusable(menuContent))?.requestFocus()
    }
}

/** Quality — HLS variants or the distinct per-source resolutions. */
@UnstableApi
internal fun TvPlayerActivity.openQualityMenu() = showMenu(btnQuality) { buildQualityMenu() }

/** Sources — the full resolved stream/mirror list. */
@UnstableApi
internal fun TvPlayerActivity.openSourcesMenu() = fetchSources {
    if (!isFinishing && !isDestroyed) showMenu(btnSources) { buildSourcesMenu() }
}

/** The "Episodes" list — jump to any episode via the same bridge switch. */
@UnstableApi
internal fun TvPlayerActivity.openEpisodes() {
    menuOpener = btnEpisodes
    firstSelectedRow = null
    focusTarget = null
    avMenuActive = false
    avStack.clear()
    episodeRangeIndex = if (episodeCount > 0) currentIndex / TvPlayerActivity.EPISODE_RANGE_CHUNK else 0
    buildEpisodesPanel()
    showPanel()
    menuContent.post { focusEpisodeMenuTarget() }
}

@UnstableApi
internal fun TvPlayerActivity.episodeRangeCount(): Int =
    if (episodeCount <= 0) 0
    else (episodeCount + TvPlayerActivity.EPISODE_RANGE_CHUNK - 1) / TvPlayerActivity.EPISODE_RANGE_CHUNK

@UnstableApi
internal fun TvPlayerActivity.episodeDisplayNumber(index: Int): Int {
    val label = episodeLabels.getOrNull(index) ?: return index + 1
    val m = Regex("""Episode\s+(\d+)""", RegexOption.IGNORE_CASE).find(label)
    return m?.groupValues?.get(1)?.toIntOrNull() ?: (index + 1)
}

@UnstableApi
internal fun TvPlayerActivity.episodeRangeLabel(rangeIndex: Int): String {
    if (episodeCount == 0) return ""
    val startIdx = (rangeIndex * TvPlayerActivity.EPISODE_RANGE_CHUNK).coerceIn(0, episodeCount - 1)
    val endIdx = ((rangeIndex + 1) * TvPlayerActivity.EPISODE_RANGE_CHUNK - 1).coerceIn(0, episodeCount - 1)
    return "${episodeDisplayNumber(startIdx)}–${episodeDisplayNumber(endIdx)}"
}

@UnstableApi
internal fun TvPlayerActivity.buildEpisodesPanel() {
    menuContent.removeAllViews()
    resetMenuPanelLayout()
    prepareEpisodesPanelLayout()
    sectionHeader("Episodes")
    val rangeCount = episodeRangeCount()
    if (rangeCount <= 1) {
        val listScroll = episodeListScroll()
        val list = android.widget.LinearLayout(this).apply {
            orientation = android.widget.LinearLayout.VERTICAL
            layoutParams = android.widget.FrameLayout.LayoutParams(
                android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                android.view.ViewGroup.LayoutParams.WRAP_CONTENT,
            )
        }
        addEpisodeRows(0, episodeCount, list)
        listScroll.addView(list)
        menuContent.addView(listScroll)
        return
    }
    episodeRangeIndex = episodeRangeIndex.coerceIn(0, rangeCount - 1)
    val start = episodeRangeIndex * TvPlayerActivity.EPISODE_RANGE_CHUNK
    val end = minOf(start + TvPlayerActivity.EPISODE_RANGE_CHUNK, episodeCount)

    // Pin the range rail on the left; only the episode list scrolls.
    val body = android.widget.LinearLayout(this).apply {
        orientation = android.widget.LinearLayout.HORIZONTAL
        gravity = Gravity.TOP
        layoutParams = android.widget.LinearLayout.LayoutParams(
            android.view.ViewGroup.LayoutParams.MATCH_PARENT,
            0,
            1f,
        )
    }

    val rail = android.widget.LinearLayout(this).apply {
        orientation = android.widget.LinearLayout.VERTICAL
        layoutParams = android.widget.LinearLayout.LayoutParams(
            dp(96),
            android.view.ViewGroup.LayoutParams.WRAP_CONTENT,
        ).apply {
            marginEnd = dp(12)
            gravity = Gravity.TOP
        }
    }
    for (r in 0 until rangeCount) {
        rail.addView(
            rangeChip(
                rangeIndex = r,
                label = episodeRangeLabel(r),
                selected = r == episodeRangeIndex,
            ) {
                if (r != episodeRangeIndex) {
                    episodeRangeIndex = r
                    firstSelectedRow = null
                    focusTarget = null
                    buildEpisodesPanel()
                    menuContent.post { focusEpisodeMenuTarget(preferRange = true) }
                }
            },
        )
        if (r < rangeCount - 1) {
            rail.addView(
                View(this).apply {
                    layoutParams = android.widget.LinearLayout.LayoutParams(
                        android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                        dp(8),
                    )
                },
            )
        }
    }

    // Many ranges (>~700 eps): rail gets its own locked scroll — stays put
    // while browsing episodes; unlock only when a chip holds focus.
    val railContainer: View = if (rangeCount > 14) {
        LockedScrollView(this).apply {
            tag = "range-rail-scroll"
            scrollLocked = true
            layoutParams = android.widget.LinearLayout.LayoutParams(
                dp(96),
                android.view.ViewGroup.LayoutParams.MATCH_PARENT,
            ).apply { marginEnd = dp(12) }
            isVerticalScrollBarEnabled = false
            overScrollMode = View.OVER_SCROLL_NEVER
            isFocusable = false
            addView(
                rail.apply {
                    layoutParams = android.widget.FrameLayout.LayoutParams(
                        android.view.ViewGroup.LayoutParams.MATCH_PARENT,
                        android.view.ViewGroup.LayoutParams.WRAP_CONTENT,
                    )
                },
            )
        }
    } else {
        rail
    }
    body.addView(railContainer)

    val listScroll = episodeListScroll().apply {
        layoutParams = android.widget.LinearLayout.LayoutParams(
            0,
            android.view.ViewGroup.LayoutParams.MATCH_PARENT,
            1f,
        )
    }
    val list = android.widget.LinearLayout(this).apply {
        orientation = android.widget.LinearLayout.VERTICAL
        layoutParams = android.widget.FrameLayout.LayoutParams(
            android.view.ViewGroup.LayoutParams.MATCH_PARENT,
            android.view.ViewGroup.LayoutParams.WRAP_CONTENT,
        )
    }
    addEpisodeRows(start, end, list)
    listScroll.addView(list)
    body.addView(listScroll)
    menuContent.addView(body)
    scrollRangeRailToSelected()
}

@UnstableApi
internal fun TvPlayerActivity.rangeRailScroll(): LockedScrollView? =
    menuContent.findViewWithTag("range-rail-scroll") as? LockedScrollView

@UnstableApi
internal fun TvPlayerActivity.setRangeRailLocked(locked: Boolean) {
    rangeRailScroll()?.scrollLocked = locked
}

@UnstableApi
internal fun TvPlayerActivity.scrollRangeRailToSelected() {
    val scroll = rangeRailScroll() ?: return
    val chip = menuContent.findViewWithTag<View>("range-$episodeRangeIndex") ?: return
    scroll.post { scroll.scrollToIgnoringLock(0, chip.top.coerceAtLeast(0)) }
}

@UnstableApi
internal fun TvPlayerActivity.addEpisodeRows(
    from: Int,
    until: Int,
    parent: android.widget.LinearLayout,
) {
    for (i in from until until) {
        val label = episodeLabels.getOrNull(i) ?: "Episode ${i + 1}"
        val isFiller = i < fillerFlags.size && fillerFlags[i]
        val rowLabel = if (isFiller) "$label  · FILLER" else label
        episodeOption(parent, i, rowLabel, selected = i == currentIndex) {
            if (i != currentIndex) loadEpisode(i)
        }
    }
}

@UnstableApi
internal fun TvPlayerActivity.rangeChip(
    rangeIndex: Int,
    label: String,
    selected: Boolean,
    onSelect: () -> Unit,
): TextView {
    return TextView(this).apply {
        tag = "range-$rangeIndex"
        text = label
        textSize = 13f
        gravity = Gravity.CENTER
        isFocusable = true
        isFocusableInTouchMode = true
        minHeight = dp(32)
        setPadding(dp(10), dp(8), dp(10), dp(8))
        setTextColor(if (selected) android.graphics.Color.WHITE else 0xFFE8E8EC.toInt())
        if (selected) setTypeface(typeface, android.graphics.Typeface.BOLD)
        background = rangeChipBg(selected, focused = false)
        onFocusChangeListener = View.OnFocusChangeListener { v, has ->
            if (has) setRangeRailLocked(false)
            v.background = rangeChipBg(selected, has)
            (v as TextView).setTextColor(
                if (has) android.graphics.Color.BLACK
                else if (selected) android.graphics.Color.WHITE else 0xFFE8E8EC.toInt(),
            )
        }
        bindSingleTapActivate { onSelect() }
        setOnKeyListener { _, keyCode, event ->
            if (event.action != KeyEvent.ACTION_DOWN) return@setOnKeyListener false
            if (keyCode == KeyEvent.KEYCODE_DPAD_RIGHT) {
                focusEpisodeFromRangeChip()
                true
            } else false
        }
    }
}

@UnstableApi
internal fun TvPlayerActivity.focusSelectedRangeChip() {
    menuContent.findViewWithTag<View>("range-$episodeRangeIndex")?.requestFocus()
}

@UnstableApi
internal fun TvPlayerActivity.focusEpisodeFromRangeChip() {
    val rangeStart = episodeRangeIndex * TvPlayerActivity.EPISODE_RANGE_CHUNK
    val rangeEnd = minOf(rangeStart + TvPlayerActivity.EPISODE_RANGE_CHUNK, episodeCount)
    val target = if (currentIndex in rangeStart until rangeEnd) {
        currentIndex
    } else {
        rangeStart
    }
    val row = menuContent.findViewWithTag<View>("ep-$target")
    row?.requestFocus()
    row?.let { scrollEpisodeIntoView(it) }
}

@UnstableApi
internal fun TvPlayerActivity.rangeChipBg(selected: Boolean, focused: Boolean): android.graphics.drawable.GradientDrawable {
    return android.graphics.drawable.GradientDrawable().apply {
        cornerRadius = dp(20).toFloat()
        setColor(if (focused) android.graphics.Color.WHITE else if (selected) 0x57FFFFFF else TvPlayerActivity.ROW_FILL)
    }
}

@UnstableApi
internal fun TvPlayerActivity.episodeOption(
    parent: android.widget.LinearLayout,
    index: Int,
    label: String,
    selected: Boolean,
    onSelect: () -> Unit,
) {
    val row = TextView(this).apply {
        tag = "ep-$index"
        text = label
        setTextColor(if (selected) android.graphics.Color.WHITE else 0xFFB6B6C0.toInt())
        textSize = 14f
        maxLines = 1
        ellipsize = android.text.TextUtils.TruncateAt.END
        if (selected) setTypeface(typeface, android.graphics.Typeface.BOLD)
        isFocusable = true
        setPadding(dp(16), dp(8), dp(16), dp(8))
        background = pillBg(if (selected) TvPlayerActivity.ROW_SELECTED else TvPlayerActivity.ROW_FILL)
        onFocusChangeListener = View.OnFocusChangeListener { v, has ->
            if (has) setRangeRailLocked(true)
            v.background = pillBg(if (has) android.graphics.Color.WHITE else if (selected) TvPlayerActivity.ROW_SELECTED else TvPlayerActivity.ROW_FILL)
            (v as TextView).setTextColor(
                if (has) android.graphics.Color.BLACK
                else if (selected) android.graphics.Color.WHITE else 0xFFB6B6C0.toInt(),
            )
        }
        bindSingleTapActivate {
            lastFocusLabel = label
            onSelect()
            closeMenu()
        }
        setOnKeyListener { _, keyCode, event ->
            if (event.action != KeyEvent.ACTION_DOWN) return@setOnKeyListener false
            if (keyCode == KeyEvent.KEYCODE_DPAD_LEFT &&
                episodeRangeCount() > 1
            ) {
                focusSelectedRangeChip()
                true
            } else false
        }
    }
    if (selected && firstSelectedRow == null) firstSelectedRow = row
    if (label == lastFocusLabel) focusTarget = row
    parent.addView(
        row,
        android.widget.LinearLayout.LayoutParams(
            android.view.ViewGroup.LayoutParams.MATCH_PARENT,
            android.view.ViewGroup.LayoutParams.WRAP_CONTENT,
        ).apply { bottomMargin = dp(3) },
    )
}

@UnstableApi
internal fun TvPlayerActivity.focusEpisodeMenuTarget(preferRange: Boolean = false) {
    if (preferRange) {
        menuContent.findViewWithTag<TextView>("range-$episodeRangeIndex")?.requestFocus()
        return
    }
    val target = menuContent.findViewWithTag<View>("ep-$currentIndex")
    target?.requestFocus()
    target?.let { scrollEpisodeIntoView(it) }
        ?: firstSelectedRow?.requestFocus()
        ?: firstFocusable(menuContent)?.requestFocus()
}

@UnstableApi
internal fun TvPlayerActivity.scrollEpisodeIntoView(row: View) {
    var parent = row.parent
    while (parent != null) {
        if (parent is android.widget.ScrollView && parent.tag == "episode-list-scroll") {
            val scroll = parent
            scroll.post { scroll.smoothScrollTo(0, row.top) }
            return
        }
        parent = (parent as? View)?.parent
    }
}

@UnstableApi
internal fun TvPlayerActivity.closeMenu() {
    menuOpen = false
    avMenuActive = false
    avStack.clear()
    menuPanel.visibility = View.GONE
    menuContent.removeAllViews()
    resetMenuPanelLayout()
    (buttonRow as android.view.ViewGroup).descendantFocusability =
        android.view.ViewGroup.FOCUS_AFTER_DESCENDANTS
    circleButtons.forEach { applyCircleFocus(it, false) }
    bumpControls()
    (menuOpener ?: root).requestFocus()
}

@UnstableApi
internal fun TvPlayerActivity.firstFocusable(group: android.view.ViewGroup): View? {
    for (i in 0 until group.childCount) {
        val c = group.getChildAt(i)
        if (c.isFocusable) return c
    }
    return null
}
