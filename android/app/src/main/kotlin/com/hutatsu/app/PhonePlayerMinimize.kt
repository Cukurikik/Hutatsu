package com.hutatsu.app

import android.animation.ValueAnimator
import android.graphics.Matrix
import android.media.AudioManager
import android.os.Build
import android.provider.Settings
import android.view.Gravity
import android.view.HapticFeedbackConstants
import android.view.TextureView
import android.view.View
import android.view.ViewGroup
import android.view.ViewOutlineProvider
import android.view.animation.DecelerateInterpolator
import android.widget.FrameLayout
import androidx.media3.common.util.UnstableApi

// Extracted from PhonePlayerActivity (god file ronde 5): extension functions
// on PhonePlayerActivity, same package. Pure mechanical move, no behavior change.

@UnstableApi
internal fun PhonePlayerActivity.rotationMotionEnabled() = Build.VERSION.SDK_INT < Build.VERSION_CODES.O ||
    android.animation.ValueAnimator.areAnimatorsEnabled()

@UnstableApi
internal fun PhonePlayerActivity.updateRotationPull(video: View, distance: Float) {
    val progress = (kotlin.math.abs(distance) * 100 / dp(PhonePlayerActivity.ROTATION_PULL_DISTANCE_DP)).toInt().coerceAtMost(100)
    video.animate().cancel()
    video.translationY = if (rotationMotionEnabled())
        (distance * .5f).coerceIn(-dp(36).toFloat(), dp(36).toFloat()) else 0f
    rotationPullArrow.text = if (distance < 0) "↑" else "↓"
    rotationPullArrow.isSelected = progress == 100
    rotationPullProgress.isSelected = progress == 100
    rotationPullProgress.progress = progress
    rotationPullHint.visibility = View.VISIBLE
}

@UnstableApi
internal fun PhonePlayerActivity.resetRotationPull(animate: Boolean = true) {
    if (!isRotationPullHintInitialized()) return
    val video = findViewById<View>(R.id.player_root)
    if (animate && rotationPullHint.visibility != View.VISIBLE) return
    rotationPullHint.visibility = View.GONE
    video.animate().cancel()
    if (animate && rotationMotionEnabled() && video.translationY != 0f) {
        video.animate().translationY(0f).setDuration(160).start()
    } else {
        video.translationY = 0f
    }
}

// ── Drag the watch page into the mini player ─────────────────────────
// Same morph as the Flutter watch page: p is 0 (full page) → 1 (video in
// the mini player's spot). The video travels and shrinks, the info fades,
// and the page's black dissolves so the app behind shows through.

/**
 * The video's resting clip: rounded at [cardRadiusPx] on the portrait card,
 * none otherwise. Set explicitly (not left to the background drawable) and
 * put back after every drag, so the card keeps its corners at rest.
 */
@UnstableApi
internal fun PhonePlayerActivity.restoreCardClip(video: View) {
    morphClipInstalled = false
    val radius = cardRadiusPx
    if (radius > 0f) {
        video.outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: android.graphics.Outline) {
                outline.setRoundRect(0, 0, view.width, view.height, radius)
            }
        }
        video.clipToOutline = true
    } else {
        video.outlineProvider = ViewOutlineProvider.BACKGROUND
        video.clipToOutline = false
    }
    video.invalidateOutline()
}

/** Mirrors defaultDockRect() in in_app_mini_player.dart. The mini player lives
 * in the app's window, which can be shorter than the screen (it stops above
 * the navigation bar), so its area is measured from that window. */
@UnstableApi
internal fun PhonePlayerActivity.dockRectPx(): android.graphics.RectF {
    val decor = window.decorView
    val d = resources.displayMetrics.density
    val bars = androidx.core.view.ViewCompat.getRootWindowInsets(decor)
        ?.getInsets(androidx.core.view.WindowInsetsCompat.Type.systemBars())
    val hostView = PhonePlayerBridge.dockHost()?.findViewById<View>(android.R.id.content)
        ?.takeIf { it.width > 0 && it.height > 0 }
    val origin = IntArray(2)
    hostView?.getLocationOnScreen(origin)
    val winW = hostView?.width ?: decor.width
    val winH = hostView?.height ?: decor.height
    // Only the app window's own bars count; the player may hide the nav bar.
    val barsLeft = if (hostView != null) 0 else bars?.left ?: 0
    val barsRight = if (hostView != null) 0 else bars?.right ?: 0
    val barsBottom = if (hostView != null) 0 else bars?.bottom ?: 0
    val left = maxOf(barsLeft.toFloat(), 12 * d)
    val top = 12 * d
    val right = maxOf(barsRight.toFloat(), 12 * d)
    val bottom = maxOf(barsBottom.toFloat(), 96 * d)
    val areaW = winW - left - right
    val areaH = winH - top - bottom
    val width = minOf(216 * d, minOf(360 * d, minOf(areaW, areaH * 16 / 9)))
    val rtl = decor.layoutDirection == View.LAYOUT_DIRECTION_RTL
    val x = origin[0] + left + if (rtl) 0f else areaW - width
    val y = origin[1] + top + areaH - width * 9 / 16
    return android.graphics.RectF(x, y, x + width, y + width * 9 / 16)
}

/** Where the video's parent sits on screen; the dock rect is in screen coordinates. */
@UnstableApi
internal fun PhonePlayerActivity.parentOrigin(): IntArray {
    val origin = IntArray(2)
    (findViewById<View>(R.id.player_root).parent as? View)?.getLocationOnScreen(origin)
    return origin
}

@UnstableApi
internal fun PhonePlayerActivity.minimizeTravel(): Float {
    val video = findViewById<View>(R.id.player_root)
    return maxOf(1f, dockRectPx().top - parentOrigin()[1] - video.top)
}

@UnstableApi
internal fun PhonePlayerActivity.applyMinimize(p: Float) {
    if (p <= 0f) { resetMinimize(); return }
    val video = findViewById<View>(R.id.player_root)
    val page = findViewById<View>(R.id.watch_root)
    if (!minimizeAnnounced) {
        minimizeAnnounced = true
        PhonePlayerBridge.channel?.invokeMethod("minimizeStart", mapOf("sessionId" to sessionId))
    }
    if (morphBackdrop == null) {
        morphBackdrop = page.background
        // Only while moving does the app behind need to show through.
        // A plain transparent colour draws nothing, so some phones (OnePlus) keep
        // every old frame of the shrinking card as a trail. CLEAR wipes it.
        window.setBackgroundDrawable(object : android.graphics.drawable.Drawable() {
            override fun draw(canvas: android.graphics.Canvas) {
                canvas.drawColor(android.graphics.Color.TRANSPARENT, android.graphics.PorterDuff.Mode.CLEAR)
            }
            override fun setAlpha(alpha: Int) {}
            override fun setColorFilter(cf: android.graphics.ColorFilter?) {}
            @Deprecated("Deprecated in Java")
            override fun getOpacity() = android.graphics.PixelFormat.TRANSPARENT
        })
    }
    minimizeP = p
    val dock = dockRectPx()
    val origin = parentOrigin()
    dock.offset(-origin[0].toFloat(), -origin[1].toFloat())
    val end = dock.width() / video.width
    val scale = 1f + (end - 1f) * p
    video.pivotX = 0f
    video.pivotY = 0f
    video.scaleX = scale
    video.scaleY = scale
    video.translationX = (video.left + (dock.left - video.left) * p) - video.left
    video.translationY = (video.top + (dock.top - video.top) * p) - video.top
    // Corners ease from the card's own radius to the mini player's 16dp.
    // Counted in on-screen size, then divided by the scale the view is
    // drawn at, so the first touch doesn't snap them square.
    val screenRadius = cardRadiusPx + (16 * resources.displayMetrics.density - cardRadiusPx) * p
    morphRadius = screenRadius / scale
    if (!morphClipInstalled) {
        morphClipInstalled = true
        video.outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: android.graphics.Outline) {
                outline.setRoundRect(0, 0, view.width, view.height, morphRadius)
            }
        }
        video.clipToOutline = true
    }
    video.invalidateOutline()
    page.setBackgroundColor(android.graphics.Color.argb(((1f - p) * 255).toInt(), 0, 0, 0))
    watchInfo?.let {
        it.alpha = (1f - p * 3f).coerceIn(0f, 1f)
        it.translationY = p * dp(80)
    }
    // Captions don't shrink with the card, so they fade out early instead.
    playerView.subtitleView?.alpha = (1f - p * 3f).coerceIn(0f, 1f)
}

@UnstableApi
internal fun PhonePlayerActivity.resetMinimize() {
    if (minimizeAnnounced) {
        minimizeAnnounced = false
        // Only a move that was given up; a finished one is announced by playerDocked.
        if (!docked) {
            PhonePlayerBridge.channel?.invokeMethod("minimizeCancel", mapOf("sessionId" to sessionId))
        }
    }
    minimizeAnimator?.cancel()
    minimizeAnimator = null
    minimizeP = 0f
    val video = findViewById<View>(R.id.player_root) ?: return
    video.translationX = 0f
    video.translationY = 0f
    video.scaleX = 1f
    video.scaleY = 1f
    restoreCardClip(video)
    morphBackdrop?.let { findViewById<View>(R.id.watch_root)?.background = it }
    if (morphBackdrop != null) {
        window.setBackgroundDrawable(android.graphics.drawable.ColorDrawable(android.graphics.Color.BLACK))
    }
    morphBackdrop = null
    dockFreeze?.let { (it.parent as? ViewGroup)?.removeView(it) }
    dockFreeze = null
    watchInfo?.let { it.alpha = 1f; it.translationY = 0f }
    playerView.subtitleView?.alpha = 1f
}

/** Finishes the move into the mini player ([commit]) or springs back. */
@UnstableApi
internal fun PhonePlayerActivity.settleMinimize(commit: Boolean) {
    minimizeAnimator?.cancel()
    val from = minimizeP
    val to = if (commit) 1f else 0f
    if (!rotationMotionEnabled()) {
        if (commit) applyMinimize(1f)
        finishMinimize(commit)
        return
    }
    var cancelled = false
    minimizeAnimator = ValueAnimator.ofFloat(from, to).apply {
        duration = (120 + 260 * kotlin.math.abs(to - from)).toLong()
        interpolator = DecelerateInterpolator(1.6f)
        addUpdateListener { applyMinimize((it.animatedValue as Float).coerceAtLeast(0.0001f)) }
        addListener(object : android.animation.AnimatorListenerAdapter() {
            override fun onAnimationCancel(animation: android.animation.Animator) { cancelled = true }
            override fun onAnimationEnd(animation: android.animation.Animator) {
                if (!cancelled) finishMinimize(commit)
            }
        })
        start()
    }
}

@UnstableApi
internal fun PhonePlayerActivity.finishMinimize(commit: Boolean) {
    // The card stays in the dock's spot until the app takes over; if the
    // hand-over is refused it returns to the full page.
    if (!commit || !minimizeToApp(morphed = true)) resetMinimize()
}

/** The portrait watch page can morph; fullscreen and no-animation can't. */
@UnstableApi
internal fun PhonePlayerActivity.canMorph() = isPortraitCard() && rotationMotionEnabled()

/** Back chevron / back press: the same move, without a finger. */
@UnstableApi
internal fun PhonePlayerActivity.minimizeWithMorph(): Boolean {
    if (!canMinimize()) return false
    if (!canMorph() || minimizeP > 0f) return minimizeToApp()
    applyMinimize(0.0001f)
    settleMinimize(true)
    return true
}

@UnstableApi
internal fun PhonePlayerActivity.restoreSpeedAfterHold() {
    val previous = speedBeforeHold ?: return
    speedBeforeHold = null
    player?.playbackParameters = previous
    holdSpeedBadge.visibility = View.GONE
}

/** Accumulating double-tap label, Dantotsu-style: "-20s", "+30s". */
@UnstableApi
internal fun PhonePlayerActivity.flashSeekLabel(dir: Int) {
    if (dir < 0) {
        dblAccumL -= seekMs
        dblLeft.text = "-${dblAccumL / 1000}s"
        dblLeft.visibility = View.VISIBLE
        dblLeft.alpha = 1f
    } else {
        dblAccumR += seekMs
        dblRight.text = "+${dblAccumR / 1000}s"
        dblRight.visibility = View.VISIBLE
        dblRight.alpha = 1f
    }
    handler.removeCallbacks(resetDbl)
    handler.postDelayed(resetDbl, 800L)
}

// ── Horizontal scrub: full width maps to a minute or a few (PhoneGestureMath) ──
@UnstableApi
internal fun PhonePlayerActivity.startHSeek() {
    val p = player ?: return
    if (p.duration <= 0 || liveStream) {
        gestureMode = 0
        return
    }
    hSeekBase = p.currentPosition
    hSeekTarget = hSeekBase
    handler.removeCallbacks(hideHud)
    updateSeekBubble()
}

@UnstableApi
internal fun PhonePlayerActivity.updateHSeek(x: Float) {
    val p = player ?: return
    val d = p.duration
    if (d <= 0) return
    hSeekTarget = PhoneGestureMath.scrubTargetMs(hSeekBase, x - downX, vWidth(), d)
    updateSeekBubble()
}

@UnstableApi
internal fun PhonePlayerActivity.updateSeekBubble() {
    val delta = (hSeekTarget - hSeekBase) / 1000
    val sign = if (delta >= 0) "+" else "-"
    seekBubble.text = "${fmt(hSeekTarget)}  ($sign${kotlin.math.abs(delta)}s)"
    seekBubble.visibility = View.VISIBLE
}

@UnstableApi
internal fun PhonePlayerActivity.commitHSeek() {
    player?.seekTo(hSeekTarget)
    seekBubble.visibility = View.GONE
    bumpControls()
}

// ── Vertical slide: left = brightness, right = volume (MX-style) ───────
@UnstableApi
internal fun PhonePlayerActivity.startVSlide(x: Float) {
    val w = vWidth()
    if (w <= 0) {
        gestureMode = 0
        return
    }
    vIsBrightness = x < w / 2f
    // The rail goes on the side away from the finger: brightness (swiped on
    // the left) shows on the right, volume (swiped on the right) on the left.
    // Placed like the mpv player's rail: 88% of the way from the centre to the
    // edge, which leaves 6% of the free width between the rail and the edge.
    val hudLp = hudPill.layoutParams as FrameLayout.LayoutParams
    hudLp.gravity = Gravity.CENTER_VERTICAL or (if (vIsBrightness) Gravity.END else Gravity.START)
    val edge = (0.06f * (w - dp(62))).toInt().coerceAtLeast(dp(16))
    hudLp.marginStart = edge
    hudLp.marginEnd = edge
    // Start/end margins only take effect once the params are set again (a
    // plain requestLayout kept the first swipe at the edge), so set the left
    // and right ones directly and hand the params back to the view.
    hudLp.leftMargin = edge
    hudLp.rightMargin = edge
    hudPill.layoutParams = hudLp
    lastHudPct = -1
    vStart =
        if (vIsBrightness) {
            val attr = window.attributes.screenBrightness
            if (attr >= 0) attr else systemBrightness()
        } else {
            val audio = getSystemService(android.content.Context.AUDIO_SERVICE) as AudioManager
            audio.getStreamVolume(AudioManager.STREAM_MUSIC).toFloat() /
                audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC).coerceAtLeast(1)
        }
    handler.removeCallbacks(hideHud)
}

@UnstableApi
internal fun PhonePlayerActivity.systemBrightness(): Float =
    runCatching {
        Settings.System.getInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS) / 255f
    }.getOrDefault(0.5f)

@UnstableApi
internal fun PhonePlayerActivity.updateVSlide(y: Float) {
    val h = vHeight()
    if (h <= 0) return
    // Drag up raises the value; the whole height spans the full range, so
    // each step of the finger is a small, controllable change.
    val v = PhoneGestureMath.slideValue(vStart, downY - y, h)
    if (vIsBrightness) {
        val lp = window.attributes
        lp.screenBrightness = v
        window.attributes = lp
    } else {
        val audio = getSystemService(android.content.Context.AUDIO_SERVICE) as AudioManager
        audio.setStreamVolume(
            AudioManager.STREAM_MUSIC,
            kotlin.math.max(0, Math.round(v * audio.getStreamMaxVolume(AudioManager.STREAM_MUSIC))),
            0, // no OS volume popup; the HUD below says it instead
        )
    }
    val pct = Math.round(v * 100)
    hudLabel.text = "$pct%"
    hudBar.progress = pct
    hudIcon.setImageResource(
        when {
            vIsBrightness -> R.drawable.hud_brightness
            pct == 0 -> R.drawable.hud_volume_off
            else -> R.drawable.hud_volume
        },
    )
    hudPill.visibility = View.VISIBLE
    // Haptic tick on the landmarks, like the MPV player.
    val marks = if (vIsBrightness) intArrayOf(0, 50, 100) else intArrayOf(0, 100)
    if (lastHudPct >= 0) {
        for (b in marks) {
            if ((lastHudPct - b) * (pct - b) <= 0 && lastHudPct != pct) {
                hudPill.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
                break
            }
        }
    }
    lastHudPct = pct
}

@UnstableApi
internal fun PhonePlayerActivity.endVSlide() {
    handler.removeCallbacks(hideHud)
    handler.postDelayed(hideHud, 500L)
}

// ── Pinch-to-zoom on the TextureView ────────────────────────────────────
@UnstableApi
internal fun PhonePlayerActivity.resetZoom() {
    zoom = 1f
    panX = 0f
    panY = 0f
    pinchActive = false
    val tex = textureView() ?: return
    tex.setTransform(Matrix())
    tex.invalidate()
}

@UnstableApi
internal fun PhonePlayerActivity.textureView(): TextureView? =
    runCatching { playerView.videoSurfaceView as? TextureView }.getOrNull()

@UnstableApi
internal fun PhonePlayerActivity.startPinch() {
    if (textureView() == null) return
    // A pinch cancels any swipe in flight; the scrub never commits.
    if (gestureMode == 1) seekBubble.visibility = View.GONE
    gestureMode = 0
    val pts = pointers.values.toList()
    pinchBaseSpan = span(pts[0], pts[1])
    pinchBaseZoom = zoom
    pinchActive = pinchBaseSpan > 0f
}

@UnstableApi
internal fun PhonePlayerActivity.updatePinch() {
    val tex = textureView() ?: return
    val pts = pointers.values.toList()
    if (pts.size < 2 || pinchBaseSpan <= 0f) return
    val w = tex.width.toFloat()
    val h = tex.height.toFloat()
    if (w <= 0f || h <= 0f) return
    val newZoom = (pinchBaseZoom * span(pts[0], pts[1]) / pinchBaseSpan).coerceIn(1f, 4f)
    if (newZoom > 1f) {
        // Focal-anchored: the content point under the fingers stays put,
        // so the video grows around your grip instead of sliding away.
        val f = focal(pts[0], pts[1])
        val ratio = newZoom / zoom.coerceAtLeast(1f)
        panX = f.first - (f.first - panX) * ratio
        panY = f.second - (f.second - panY) * ratio
        val maxX = w * (newZoom - 1f) / 2f
        val maxY = h * (newZoom - 1f) / 2f
        panX = panX.coerceIn(-maxX, maxX)
        panY = panY.coerceIn(-maxY, maxY)
    } else {
        panX = 0f
        panY = 0f
    }
    zoom = newZoom
    val m = Matrix()
    m.postTranslate(-w / 2f, -h / 2f)
    m.postScale(zoom, zoom)
    m.postTranslate(w / 2f + panX, h / 2f + panY)
    tex.setTransform(m)
    tex.invalidate()
}

@UnstableApi
internal fun PhonePlayerActivity.endPinch() {
    pinchActive = false
    pinchEndAt = android.os.SystemClock.uptimeMillis()
    if (zoom <= 1.05f) resetZoom()
    // Let a lingering finger start over instead of inheriting travel.
    if (pointers.size == 1) {
        val (_, p) = pointers.entries.first()
        downX = p.first
        downY = p.second
    }
    gestureMode = 0
}

@UnstableApi
internal fun PhonePlayerActivity.span(a: Pair<Float, Float>, b: Pair<Float, Float>): Float =
    kotlin.math.hypot((a.first - b.first).toDouble(), (a.second - b.second).toDouble()).toFloat()

@UnstableApi
internal fun PhonePlayerActivity.focal(a: Pair<Float, Float>, b: Pair<Float, Float>): Pair<Float, Float> =
    (a.first + b.first) / 2f to (a.second + b.second) / 2f

@UnstableApi
internal fun PhonePlayerActivity.vWidth(): Float = findViewById<View>(R.id.player_root).width.toFloat()

@UnstableApi
internal fun PhonePlayerActivity.vHeight(): Float = findViewById<View>(R.id.player_root).height.toFloat()
