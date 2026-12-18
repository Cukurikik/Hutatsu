package com.hutatsu.app

import android.content.res.ColorStateList
import android.content.res.Configuration
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import androidx.media3.common.util.UnstableApi

// Extracted from PhonePlayerActivity (god file ronde 5): extension functions
// on PhonePlayerActivity, same package. Pure mechanical move, no behavior change.

/** Pill, time bubble and double-tap labels. Built in code so no layout
 * file changes; all translucent dark like the chrome scrims. */
@UnstableApi
internal fun PhonePlayerActivity.createGestureOverlays() {
    val root = findViewById<ViewGroup>(R.id.player_root)
    val density = resources.displayMetrics.density
    fun pill(): android.graphics.drawable.GradientDrawable =
        android.graphics.drawable.GradientDrawable().apply {
            shape = android.graphics.drawable.GradientDrawable.RECTANGLE
            cornerRadius = 20f * density
            setColor(0xCC0B0B0FL.toInt())
        }

    val pullColors = ColorStateList(
        arrayOf(intArrayOf(android.R.attr.state_selected), intArrayOf()),
        intArrayOf(
            intent.getIntExtra(PhonePlayerIntent.EXTRA_ACCENT, getColor(R.color.phone_player_accent)),
            android.graphics.Color.WHITE,
        ),
    )
    rotationPullArrow = TextView(this).apply {
        setTextColor(pullColors)
        textSize = 16f
    }
    rotationPullProgress = ProgressBar(this, null, android.R.attr.progressBarStyleHorizontal).apply {
        max = 100
        progressTintList = pullColors
        progressBackgroundTintList = ColorStateList.valueOf(0x40FFFFFF)
    }
    rotationPullHint = LinearLayout(this).apply {
        gravity = Gravity.CENTER_VERTICAL
        background = pill()
        setPadding(dp(10), dp(6), dp(10), dp(6))
        visibility = View.GONE
        addView(rotationPullArrow)
        addView(rotationPullProgress, LinearLayout.LayoutParams(dp(48), dp(3)).apply {
            marginStart = dp(6)
        })
    }
    root.addView(rotationPullHint, FrameLayout.LayoutParams(
        ViewGroup.LayoutParams.WRAP_CONTENT,
        ViewGroup.LayoutParams.WRAP_CONTENT,
        Gravity.TOP or Gravity.CENTER_HORIZONTAL,
    ).apply { topMargin = dp(16) })

    hudPill =
        LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            // Same breathing room around the rail as the mpv player.
            setPadding((12 * density).toInt(), (14 * density).toInt(), (12 * density).toInt(), (14 * density).toInt())
            visibility = View.GONE
        }
    hudLabel =
        TextView(this).apply {
            setTextColor(0xFFFFFFFFL.toInt())
            textSize = 12.5f
            typeface = android.graphics.Typeface.create("sans-serif-medium", android.graphics.Typeface.NORMAL)
            setShadowLayer(8f * density, 0f, 0f, 0xCC000000L.toInt())
        }
    hudBar =
        HudRailView(this, 0xFFFF4D57L.toInt()).apply {
            layoutParams =
                LinearLayout.LayoutParams((6 * density).toInt(), (118 * density).toInt()).apply {
                    topMargin = (10 * density).toInt()
                    bottomMargin = (10 * density).toInt()
                }
        }
    hudIcon =
        android.widget.ImageView(this).apply {
            layoutParams = LinearLayout.LayoutParams((20 * density).toInt(), (20 * density).toInt())
            setColorFilter(0xFFFFFFFFL.toInt())
        }
    hudPill.addView(hudLabel)
    hudPill.addView(hudBar)
    hudPill.addView(hudIcon)
    root.addView(
        hudPill,
        FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.CENTER_VERTICAL or Gravity.END,
        ),
    )

    seekBubble =
        TextView(this).apply {
            setTextColor(0xFFF9F4F5L.toInt())
            textSize = 14f
            typeface = android.graphics.Typeface.MONOSPACE
            background = pill()
            setPadding(
                (14 * density).toInt(),
                (8 * density).toInt(),
                (14 * density).toInt(),
                (8 * density).toInt(),
            )
            visibility = View.GONE
        }
    root.addView(
        seekBubble,
        FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.TOP or Gravity.CENTER_HORIZONTAL,
        ).apply { topMargin = (72 * density).toInt() },
    )

    holdSpeedBadge = TextView(this).apply {
        text = "2×"
        setTextColor(android.graphics.Color.WHITE)
        textSize = 13.5f
        typeface = android.graphics.Typeface.create("sans-serif-medium", 0)
        gravity = Gravity.CENTER_VERTICAL
        background = pill().apply {
            cornerRadius = dp(13).toFloat()
            setColor(0x80000000.toInt())
        }
        setPaddingRelative(dp(10), dp(6), dp(12), dp(6))
        val icon = getDrawable(R.drawable.ic_seek_forward)?.apply {
            setBounds(0, 0, dp(18), dp(18))
        }
        setCompoundDrawablesRelative(icon, null, null, null)
        compoundDrawablePadding = dp(5)
        visibility = View.GONE
    }
    root.addView(
        holdSpeedBadge,
        FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.TOP or Gravity.CENTER_HORIZONTAL,
        ).apply { topMargin = dp(12) },
    )

    fun seekLabel(): TextView =
        TextView(this).apply {
            setTextColor(0xFFFFFFFFL.toInt())
            textSize = 22f
            typeface = android.graphics.Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER
            visibility = View.GONE
        }
    dblLeft = seekLabel()
    dblRight = seekLabel()
    root.addView(
        dblLeft,
        FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.CENTER_VERTICAL or Gravity.START,
        ).apply { marginStart = (64 * density).toInt() },
    )
    root.addView(
        dblRight,
        FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT,
            ViewGroup.LayoutParams.WRAP_CONTENT,
            Gravity.CENTER_VERTICAL or Gravity.END,
        ).apply { marginEnd = (64 * density).toInt() },
    )
}

/** Routes a touch to swipe/pinch handling, falling back to the tap
 * detector only while no custom gesture owns the stream. */
@UnstableApi
internal fun PhonePlayerActivity.handlePlayerTouch(
    v: View,
    ev: MotionEvent,
    taps: android.view.GestureDetector,
) {
    // The card is on its way into the app's mini player; leave it alone.
    if (pendingHostFront != null) return
    val action = ev.actionMasked
    val holding = speedBeforeHold != null
    when (action) {
        MotionEvent.ACTION_DOWN -> {
            singleFingerRotation = true
            downX = ev.x
            downY = ev.y
            rotationDownX = ev.rawX
            rotationDownY = ev.rawY
            pullLastY = ev.rawY
            pullLastTime = ev.eventTime
            pullVelocity = 0f
        }
        MotionEvent.ACTION_POINTER_DOWN -> {
            singleFingerRotation = false
            restoreSpeedAfterHold()
            if (minimizeP > 0f) settleMinimize(false) else resetRotationPull()
        }
        MotionEvent.ACTION_CANCEL -> {
            restoreSpeedAfterHold()
            if (minimizeP > 0f) settleMinimize(false) else resetRotationPull()
        }
        MotionEvent.ACTION_UP -> restoreSpeedAfterHold()
    }
    val rotationY = ev.rawY - rotationDownY
    val rotationX = kotlin.math.abs(ev.rawX - rotationDownX)
    if (action == MotionEvent.ACTION_MOVE && ev.eventTime > pullLastTime) {
        val speed = (ev.rawY - pullLastY) * 1000f / (ev.eventTime - pullLastTime)
        pullVelocity = pullVelocity * .5f + speed * .5f
        pullLastY = ev.rawY
        pullLastTime = ev.eventTime
    }
    if (isPortraitCard() || (holding && action != MotionEvent.ACTION_POINTER_DOWN)) {
        taps.onTouchEvent(ev)
        val up = -rotationY
        val pullingUp = singleFingerRotation && !holding && up > rotationX
        val pullingDown = isPortraitCard() && singleFingerRotation && !holding &&
            rotationY > rotationX && canMinimize()
        if (action == MotionEvent.ACTION_MOVE && !holding) {
            if (pullingDown && rotationY >= dp(12)) {
                // The whole page follows the finger toward the mini player.
                minimizeAnimator?.cancel()
                applyMinimize((rotationY / minimizeTravel()).coerceIn(0f, 1f))
            } else {
                if (minimizeP > 0f) resetMinimize()
                if (pullingUp && up >= dp(12)) updateRotationPull(v, rotationY)
                else resetRotationPull()
            }
        }
        if (action == MotionEvent.ACTION_UP && !holding) {
            val fullscreen = pullingUp && up >= dp(PhonePlayerActivity.ROTATION_PULL_DISTANCE_DP)
            val morphing = minimizeP > 0f
            // Past a quarter of the way or flicked down finishes the move;
            // flicking back up cancels even a long pull.
            val flick = dp(800)
            val commit = pullingDown && morphing &&
                (pullVelocity > flick || (pullVelocity > -flick && minimizeP >= .25f))
            if (morphing) settleMinimize(commit) else resetRotationPull(animate = !fullscreen)
            when {
                fullscreen -> toggleRotation()
                morphing -> Unit
                else -> v.performClick()
            }
        }
        return
    }
    // Let the detector see the move or second finger that claims the gesture,
    // so it cancels the pending long press before swipe or pinch takes over.
    if (action == MotionEvent.ACTION_CANCEL ||
        (!pinchActive && gestureMode == 0 &&
            (pinchEndAt == 0L || android.os.SystemClock.uptimeMillis() - pinchEndAt > 300L))
    ) {
        taps.onTouchEvent(ev)
    }
    when (action) {
        MotionEvent.ACTION_DOWN -> {
            pointers.clear()
            pointers[ev.getPointerId(0)] = ev.x to ev.y
            gestureMode = 0
        }
        MotionEvent.ACTION_POINTER_DOWN -> {
            pointers[ev.getPointerId(ev.actionIndex)] = ev.getX(ev.actionIndex) to ev.getY(ev.actionIndex)
            if (pointers.size == 2) startPinch()
        }
        MotionEvent.ACTION_MOVE -> {
            val id = ev.getPointerId(0)
            if (pointers.containsKey(id)) pointers[id] = ev.x to ev.y
            for (i in 1 until ev.pointerCount) {
                pointers[ev.getPointerId(i)] = ev.getX(i) to ev.getY(i)
            }
            if (pinchActive && pointers.size >= 2) {
                updatePinch()
            } else if (gestureMode == 0 && pointers.size == 1) {
                val dx = ev.x - downX
                val dy = ev.y - downY
                val slop = 24f * resources.displayMetrics.density
                val adx = kotlin.math.abs(dx)
                val ady = kotlin.math.abs(dy)
                // A swipe has to be clearly along one axis (and a vertical one
                // has to travel a little way) before it takes over, so a
                // sloppy diagonal thumb move does neither.
                val horizontal = adx > slop && adx > ady * PhoneGestureMath.DOMINANCE_RATIO
                val vertical = ady > kotlin.math.max(slop, vHeight() * PhoneGestureMath.VERTICAL_START_FRACTION) &&
                    ady > adx * PhoneGestureMath.DOMINANCE_RATIO
                if (horizontal || vertical) {
                    gestureMode = when {
                        horizontal -> 1
                        singleFingerRotation &&
                            resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE &&
                            downX >= v.width / 3f && downX <= v.width * 2 / 3f -> 3
                        else -> 2
                    }
                    if (gestureMode == 1 || gestureMode == 2) {
                        // Count from where the swipe was recognised, not from the
                        // touch-down: the slop travelled to get here would otherwise
                        // show up as an instant jump in time, brightness or volume.
                        val startX = downX
                        downX = ev.x
                        downY = ev.y
                        if (gestureMode == 1) startHSeek() else startVSlide(startX)
                    }
                }
            } else if (gestureMode == 1) {
                updateHSeek(ev.x)
            } else if (gestureMode == 2) {
                updateVSlide(ev.y)
            }
            if (gestureMode == 3 && singleFingerRotation && rotationY > rotationX) {
                updateRotationPull(v, rotationY)
            } else if (gestureMode == 3) {
                resetRotationPull()
            }
        }
        MotionEvent.ACTION_POINTER_UP -> {
            pointers.remove(ev.getPointerId(ev.actionIndex))
            if (pinchActive && pointers.size < 2) endPinch()
            // The remaining finger starts fresh so its drift can't inherit
            // the pinch's travel as a swipe.
            if (pointers.size == 1) {
                val (_, p) = pointers.entries.first()
                downX = p.first
                downY = p.second
                gestureMode = 0
            }
        }
        MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
            if (gestureMode == 1 && ev.actionMasked == MotionEvent.ACTION_UP) commitHSeek()
            if (gestureMode == 2) endVSlide()
            val returnToPortrait = gestureMode == 3 && singleFingerRotation &&
                action == MotionEvent.ACTION_UP && rotationY >= dp(PhonePlayerActivity.ROTATION_PULL_DISTANCE_DP) &&
                rotationY > rotationX
            if (gestureMode == 3 && action == MotionEvent.ACTION_UP) {
                resetRotationPull(animate = !returnToPortrait)
            }
            if (pinchActive) endPinch()
            pointers.clear()
            gestureMode = 0
            // Only a real release is a "click"; firing on every ACTION_MOVE
            // spams TalkBack with a click event per drag sample.
            if (returnToPortrait) showWatchPage()
            else if (action == MotionEvent.ACTION_UP) v.performClick()
        }
    }
}
