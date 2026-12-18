package com.hutatsu.app

import android.content.res.ColorStateList
import android.os.Build
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import androidx.media3.common.util.UnstableApi

// Extracted from PhonePlayerActivity (god file ronde 5): extension functions
// on PhonePlayerActivity, same package. Pure mechanical move, no behavior change.

@UnstableApi
internal fun PhonePlayerActivity.speedTickRun(runnable: Runnable) {
    val view = loadingSpeed
    if (view != null && loadingOverlay.visibility == View.VISIBLE) {
        val rx = android.net.TrafficStats.getUidRxBytes(android.os.Process.myUid())
        val now = android.os.SystemClock.elapsedRealtime()
        if (rx != android.net.TrafficStats.UNSUPPORTED.toLong() && lastRxBytes >= 0 && now > lastRxAt) {
            val perSec = (rx - lastRxBytes) * 1000.0 / (now - lastRxAt)
            if (perSec >= 1024) {
                view.text = if (perSec >= 1024 * 1024) "%.1f MB/s".format(perSec / (1024 * 1024))
                else "${(perSec / 1024).toInt()} KB/s"
                view.visibility = View.VISIBLE
            } else {
                view.visibility = View.GONE
            }
        }
        lastRxBytes = rx
        lastRxAt = now
    } else {
        lastRxBytes = -1L
    }
    handler.postDelayed(runnable, 1000)
}

@UnstableApi
internal fun PhonePlayerActivity.setLoadingStatus(text: String) {
    loadingStatus.text = text
}

@UnstableApi
internal fun PhonePlayerActivity.showLoading(episodeLabel: String?) {
    handler.removeCallbacks(resolveTimeout)
    // The control chrome duplicates the loading title and reads through the
    // scrim; it comes back on the first tap after playback starts.
    handler.removeCallbacks(hideRunnable)
    controlsHiding = false
    controls.animate().cancel()
    controls.visibility = View.GONE
    loadingOverlay.visibility = View.VISIBLE
    if (loadingActions.visibility == View.VISIBLE) {
        loadingTitlePulse.visibility = View.VISIBLE
        loadingTitlePulse.startPulse()
    }
    loadingActions.visibility = View.GONE
    setLoadErrorHeading(false)
    loadingStatus.visibility = View.VISIBLE
    loadingEpisode.text = episodeLabel ?: episodeText.text
    setLoadingStatus(getString(R.string.phone_player_status_finding))
    setBuffering(false)
}

/** The center pause button is the same solid accent circle the indicator
 *  draws over; hide it while buffering or the morph reads as one blob. */
@UnstableApi
internal fun PhonePlayerActivity.setBuffering(visible: Boolean) {
    val busy = visible || (isPortraitCard() && !playbackStarted && loadingActions.visibility != View.VISIBLE)
    loading.visibility =
        if (busy && loadingOverlay.visibility != View.VISIBLE) View.VISIBLE else View.GONE
    btnPlay.visibility = if (busy) View.INVISIBLE else View.VISIBLE
}

@UnstableApi
internal fun PhonePlayerActivity.hideLoading() {
    handler.removeCallbacks(resolveTimeout)
    handler.removeCallbacks(startTimeout)
    loadingOverlay.visibility = View.GONE
    loadingSpeed?.visibility = View.GONE
    loadingTitlePulse.stopPulse()
    setBuffering(false)
    everPlayed = true
}

@UnstableApi
internal fun PhonePlayerActivity.showLoadError(message: String) {
    handler.removeCallbacks(resolveTimeout)
    handler.removeCallbacks(startTimeout)
    loadingOverlay.visibility = View.VISIBLE
    loadingStatus.visibility = View.VISIBLE
    setLoadingStatus(message)
    if (message == getString(R.string.phone_player_error_load)) loadingStatus.visibility = View.GONE
    loadingActions.visibility = View.VISIBLE
    setLoadErrorHeading(true)
    loadingSpeed?.visibility = View.GONE
    loadingTitlePulse.stopPulse()
    loadingTitlePulse.visibility = View.GONE
    setBuffering(false)
}

@UnstableApi
internal fun PhonePlayerActivity.setLoadErrorHeading(visible: Boolean) {
    findViewById<View>(R.id.loading_error_title).visibility = if (visible) View.VISIBLE else View.GONE
    loadingStatus.layoutParams = (loadingStatus.layoutParams as ViewGroup.MarginLayoutParams).apply {
        topMargin = dp(if (visible) 4 else 16)
    }
}

@UnstableApi
internal fun PhonePlayerActivity.updateEpisodeNavigation() {
    val prev = findViewById<View>(R.id.btn_previous)
    val next = findViewById<View>(R.id.btn_next)
    val hasPrev = currentIndex > 0
    val hasNext = currentIndex + 1 < episodeCount
    prev.visibility = if (hasPrev && !isMovie) View.VISIBLE else View.INVISIBLE
    next.visibility = if (hasNext && !isMovie) View.VISIBLE else View.INVISIBLE
    prev.isEnabled = hasPrev
    next.isEnabled = hasNext
    prev.alpha = if (hasPrev) 1f else 0.4f
    next.alpha = if (hasNext) 1f else 0.4f
    prev.isFocusable = hasPrev
    next.isFocusable = hasNext
    refreshWatchInfo()
}

@UnstableApi
internal fun PhonePlayerActivity.controlSpec(key: String): Triple<Int, Int, () -> Unit>? = when (key) {
    "speed" -> Triple(R.id.quick_speed, R.string.phone_player_title_speed, { showSpeedMenu() })
    "tracks" -> Triple(R.id.quick_tracks, R.string.phone_player_title_tracks, { showTracksMenu() })
    "quality" -> Triple(R.id.quick_quality, R.string.phone_player_title_quality, { showQualityMenu() })
    "sources" -> Triple(R.id.quick_sources, R.string.phone_player_title_sources, { showSourceMenu() })
    "more" -> Triple(R.id.quick_more, R.string.phone_player_title_more, { showMoreMenu() })
    "episodes" -> if (isMovie) null else
        Triple(R.id.quick_episodes, R.string.phone_player_title_episodes, { showEpisodeMenu() })
    "rotate" -> Triple(R.id.btn_rotate, R.string.phone_player_menu_rotate, { toggleRotation() })
    "fit" -> Triple(R.id.quick_display, R.string.phone_player_menu_display, { cycleDisplayMode() })
    "cast" -> if (castSupported) Triple(R.id.quick_cast, R.string.phone_player_menu_cast, { pickCast() }) else null
    "info" -> Triple(R.id.quick_info, R.string.phone_player_title_playback_info, { showInfo() })
    "lock" -> Triple(R.id.btn_controls_lock, R.string.phone_player_lock_controls, { setControlsLocked(true) })
    "settings" -> Triple(R.id.btn_controls_settings, R.string.phone_player_arrange_controls, { showControlArrangement() })
    else -> null
}

@UnstableApi
internal fun PhonePlayerActivity.fullscreenIcon(key: String): android.graphics.drawable.Drawable? {
    fullscreenIcons[key]?.let { return it }
    val font = controlIconFont ?: return null
    val glyph = PhonePlayerControlLayout.iconCodePoints[key] ?: return null
    val size = dp(when (key) { "play", "pause" -> 34; "previous", "next" -> 26; else -> 24 })
    val bitmap = android.graphics.Bitmap.createBitmap(size, size, android.graphics.Bitmap.Config.ARGB_8888)
    bitmap.density = resources.displayMetrics.densityDpi
    val paint = android.graphics.Paint(android.graphics.Paint.ANTI_ALIAS_FLAG).apply {
        typeface = font
        textSize = size.toFloat()
        color = android.graphics.Color.WHITE
        textAlign = android.graphics.Paint.Align.CENTER
    }
    android.graphics.Canvas(bitmap).drawText(String(Character.toChars(glyph)), size / 2f,
        size / 2f - (paint.ascent() + paint.descent()) / 2f, paint)
    return android.graphics.drawable.BitmapDrawable(resources, bitmap).also { fullscreenIcons[key] = it }
}

@UnstableApi
internal fun PhonePlayerActivity.controlButton(key: String): View? {
    val (viewId, label, action) = controlSpec(key) ?: return null
    val fallback = when (key) {
        "speed" -> R.drawable.phone_player_speed
        "tracks" -> R.drawable.phone_player_tracks
        "quality" -> R.drawable.phone_player_quality
        "sources" -> R.drawable.phone_player_sources
        "more" -> R.drawable.phone_player_more
        "episodes" -> R.drawable.phone_player_episodes
        "rotate" -> R.drawable.phone_player_rotate
        "fit" -> R.drawable.phone_player_display
        "cast" -> R.drawable.phone_player_cast
        "info" -> R.drawable.phone_player_info
        "lock" -> android.R.drawable.ic_lock_lock
        else -> android.R.drawable.ic_menu_preferences
    }
    return android.widget.ImageButton(this).apply {
        id = viewId
        setImageDrawable(fullscreenIcon(key) ?: getDrawable(fallback))
        setPadding(dp(12), dp(12), dp(12), dp(12))
        scaleType = android.widget.ImageView.ScaleType.CENTER_INSIDE
        imageTintList = android.content.res.ColorStateList.valueOf(android.graphics.Color.WHITE)
        contentDescription = getString(label)
        if (android.os.Build.VERSION.SDK_INT >= 26) tooltipText = getString(label)
        isClickable = true
        isFocusable = true
        background = android.graphics.drawable.RippleDrawable(
            android.content.res.ColorStateList.valueOf(0x33FFFFFF), null,
            android.graphics.drawable.GradientDrawable().apply {
                shape = android.graphics.drawable.GradientDrawable.OVAL
                setColor(android.graphics.Color.WHITE)
            },
        )
        setOnClickListener { bumpControls(); action() }
    }
}

@UnstableApi
internal fun PhonePlayerActivity.applyFullscreenControls() {
    if (isPortraitCard()) return
    val topBar = controls.findViewById<LinearLayout>(R.id.top_bar)
    var top = topBar.findViewById<LinearLayout>(R.id.fullscreen_top_actions)
    if (top == null) {
        top = LinearLayout(this).apply {
            id = R.id.fullscreen_top_actions
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        topBar.addView(top, LinearLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT, dp(48)))
    }
    top.visibility = View.VISIBLE
    controls.findViewById<View>(R.id.btn_more)?.visibility = View.GONE
    fun fill(group: LinearLayout, keys: List<String>) {
        group.removeAllViews()
        for (key in keys) controlButton(key)?.let {
            group.addView(it, LinearLayout.LayoutParams(dp(48), dp(48)))
        }
        group.visibility = if (group.childCount == 0) View.GONE else View.VISIBLE
    }
    fill(top, controlLayout.top + listOf("lock", "settings"))
    val left = quickActions.findViewById<LinearLayout>(R.id.fullscreen_actions_left) ?: return
    val right = quickActions.findViewById<LinearLayout>(R.id.fullscreen_actions_right) ?: return
    fill(left, controlLayout.left)
    fill(right, controlLayout.right)
    // The same 48dp controls scroll on narrow windows instead of shrinking hit targets.
    (left.parent as View).minimumWidth = dp((left.childCount + right.childCount) * 48 + 16)
}

@UnstableApi
internal fun PhonePlayerActivity.showControlArrangement() {
    handler.removeCallbacks(hideRunnable)
    val keys = listOf("speed", "tracks", "quality", "sources", "more", "episodes", "rotate", "fit", "cast", "info")
        .filter { it != "episodes" || !isMovie }
    val labels = keys.map { key ->
        val label = when (key) {
            "cast" -> getString(R.string.phone_player_menu_cast)
            else -> getString(controlSpec(key)!!.second)
        }
        val slot = controlLayout.asMap().entries.firstOrNull { key in it.value }?.key ?: "hidden"
        "$label · ${controlSlotLabel(slot)}"
    }.toTypedArray()
    PhonePlayerSheet(this)
        .setTitle(R.string.phone_player_arrange_controls)
        .setItems(labels) { _, index ->
            val key = keys[index]
            val slots = listOf("top", "left", "right", "hidden")
            val current = controlLayout.asMap().entries.firstOrNull { key in it.value }?.key ?: "hidden"
            PhonePlayerSheet(this)
                .setTitle(labels[index].substringBefore(" · "))
                .setSingleChoiceItems(slots.map { controlSlotLabel(it) }.toTypedArray(), slots.indexOf(current)) { dialog, choice ->
                    dialog.dismiss()
                    val next = controlLayout.move(key, slots[choice])
                    if (next == null) {
                        toast(getString(R.string.phone_player_controls_limit))
                        return@setSingleChoiceItems
                    }
                    val channel = PhonePlayerBridge.channel
                    if (channel == null) {
                        toast(getString(R.string.phone_player_controls_save_error))
                        return@setSingleChoiceItems
                    }
                    channel.invokeMethod("saveControlLayout", next.asMap() + ("sessionId" to sessionId), object : io.flutter.plugin.common.MethodChannel.Result {
                        override fun success(result: Any?) {
                            if (!uiAlive()) return
                            if (result == true) {
                                controlLayout = next
                                applyFullscreenControls()
                                bumpControls()
                            } else toast(getString(R.string.phone_player_controls_save_error))
                        }
                        override fun error(code: String, message: String?, details: Any?) {
                            if (uiAlive()) toast(getString(R.string.phone_player_controls_save_error))
                        }
                        override fun notImplemented() {
                            if (uiAlive()) toast(getString(R.string.phone_player_controls_save_error))
                        }
                    })
                }.setOnDismissListener { bumpControls() }.show()
        }.setOnDismissListener { bumpControls() }.show()
}

@UnstableApi
internal fun PhonePlayerActivity.controlSlotLabel(slot: String) = getString(when (slot) {
    "top" -> R.string.phone_player_controls_top
    "left" -> R.string.phone_player_controls_left
    "right" -> R.string.phone_player_controls_right
    else -> R.string.phone_player_controls_hidden
})

@UnstableApi
internal fun PhonePlayerActivity.setControlsLocked(locked: Boolean) {
    if (locked) {
        restoreSpeedAfterHold()
        updateSegmentButton(null)
        if (isNextUpCardInitialized()) nextUpCard.visibility = View.GONE
    } else if (isNextUpCardInitialized() && nextUpVisible) {
        nextUpCard.visibility = View.VISIBLE
    }
    controlsLocked = locked
    if (unlockControl == null) {
        val column = LinearLayout(this).apply {
            id = R.id.btn_controls_unlock
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER
            isClickable = true
            isFocusable = true
            contentDescription = getString(R.string.phone_player_unlock_controls)
            setOnClickListener { setControlsLocked(false) }
        }
        column.addView(TextView(this).apply {
            text = String(Character.toChars(PhonePlayerControlLayout.iconCodePoints.getValue("unlock")))
            typeface = controlIconFont
            textSize = 24f
            setTextColor(android.graphics.Color.WHITE)
            gravity = Gravity.CENTER
            background = getDrawable(R.drawable.phone_player_transport_disc)
        }, LinearLayout.LayoutParams(dp(48), dp(48)))
        column.addView(TextView(this).apply {
            text = getString(R.string.phone_player_unlock_controls)
            textSize = 13f
            setTextColor(android.graphics.Color.WHITE)
            setShadowLayer(dp(4).toFloat(), 0f, dp(1).toFloat(), 0xCC000000.toInt())
            setPadding(0, dp(8), 0, 0)
            maxLines = 1
        }, LinearLayout.LayoutParams(
            // Its own wrap-content width: left to the default (match-parent)
            // it was squeezed to the icon's 48dp and "Tap to unlock" wrapped,
            // with the second line cut off.
            ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        // Soft dark vignette so the hint reads on any picture; it isn't
        // clickable, so taps still reach the player's own listener.
        val vignette = View(this).apply {
            setBackgroundResource(R.drawable.phone_player_lock_vignette)
            isClickable = false
            isFocusable = false
        }
        (findViewById<View>(R.id.player_root) as ViewGroup).addView(vignette,
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT))
        unlockVignette = vignette
        (findViewById<View>(R.id.player_root) as ViewGroup).addView(column,
            FrameLayout.LayoutParams(ViewGroup.LayoutParams.WRAP_CONTENT,
                ViewGroup.LayoutParams.WRAP_CONTENT, Gravity.CENTER))
        unlockControl = column
    }
    setUnlockHintVisible(locked)
    if (locked) {
        handler.removeCallbacks(hideRunnable)
        controls.animate().cancel()
        controlsHiding = false
        controls.visibility = View.GONE
    } else { restoreControls(); bumpControls() }
}

@UnstableApi
internal fun PhonePlayerActivity.bindQuickActions() {
    if (quickActions.findViewById<View>(R.id.fullscreen_actions_left) != null) {
        applyFullscreenControls()
        return
    }
    quickActions.findViewById<View>(R.id.btn_rotate).setOnClickListener { toggleRotation() }
    quickActions.findViewById<View>(R.id.quick_episodes)?.apply {
        visibility = if (isMovie) View.GONE else View.VISIBLE
        setOnClickListener { showEpisodeMenu() }
    }
    quickActions.findViewById<View>(R.id.quick_sources).setOnClickListener { showSourceMenu() }
    quickActions.findViewById<View>(R.id.quick_tracks).setOnClickListener { showTracksMenu() }
    quickActions.findViewById<View>(R.id.quick_quality).setOnClickListener { showQualityMenu() }
    quickActions.findViewById<View>(R.id.quick_speed).setOnClickListener { showSpeedMenu() }
    quickActions.findViewById<View>(R.id.quick_display).setOnClickListener { showDisplayMenu() }
}

/** dp→px for the appearance-only layout tweaks below. */
@UnstableApi
internal fun PhonePlayerActivity.dp(value: Int) =
    (value * resources.displayMetrics.density + 0.5f).toInt()

@UnstableApi
internal fun PhonePlayerActivity.dpF(value: Float): Float = value * resources.displayMetrics.density

// ── Up Next card ───────────────────────────────────────────────────────
