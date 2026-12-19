package com.hutatsu.app

import android.animation.Animator
import android.animation.AnimatorListenerAdapter
import android.animation.ObjectAnimator
import android.content.Context
import android.graphics.Color
import android.view.Gravity
import android.view.View
import android.view.animation.LinearInterpolator
import android.widget.FrameLayout
import android.widget.TextView

/**
 * Danmaku (scrolling comments) renderer for the native TV player.
 *
 * Dart stays the gate authority: this view only draws what a
 * `displayAllowed` payload hands it, and a clear payload always
 * applies. Payloads for a different episode than the one on screen
 * are held pending and only applied when that episode actually
 * loads — comments never render over the wrong episode. Item text
 * is re-sanitised here as defence in depth and is never logged.
 *
 * Scheduling mirrors the other surfaces: scroll items cross in 8 s,
 * top/bottom items stay ~4 s, at most [MAX_BURST_PER_TICK] spawn per
 * tick and [MAX_ACTIVE] are on screen, a seek repositions the cursor
 * without replaying the skipped span, and pausing freezes the
 * animations with the player. The view is decorative only: not
 * focusable, not clickable, hidden from accessibility.
 */
class DanmakuOverlayView(context: Context) : FrameLayout(context) {

    private data class Item(
        val offsetMs: Long,
        val text: String,
        val type: String,
        val color: Int,
    )

    private var items: List<Item> = emptyList()
    private var cursor = 0
    private var displayAllowed = false
    private var episodeIndex = -1
    private var pending: Map<*, *>? = null
    private var lastPositionMs = -1L
    private var playing = false
    private var scrollLane = 0
    private var staticLane = 0
    private val animators = mutableListOf<ObjectAnimator>()

    init {
        isFocusable = false
        isClickable = false
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO_HIDE_DESCENDANTS
    }

    /** The episode now on screen; applies a held payload if it matches. */
    fun setEpisode(index: Int) {
        episodeIndex = index
        clearActive()
        lastPositionMs = -1L
        val held = pending
        pending = null
        if (held != null && (held["episodeIndex"] as? Number)?.toInt() == index) {
            applyPayload(held)
        } else {
            items = emptyList()
            cursor = 0
            displayAllowed = false
        }
    }

    /** Local clear while an episode switch is in flight. */
    fun clearForSwitch() {
        pending = null
        items = emptyList()
        cursor = 0
        displayAllowed = false
        lastPositionMs = -1L
        clearActive()
    }

    /**
     * Applies one Dart payload (`displayAllowed` / `episodeIndex` /
     * `items`). A clear payload always applies (fail-closed direction);
     * an item payload for another episode is held, never rendered.
     */
    fun applyPayload(payload: Map<*, *>?) {
        if (payload == null || payload["displayAllowed"] != true) {
            pending = null
            items = emptyList()
            cursor = 0
            displayAllowed = false
            clearActive()
            return
        }
        val index = (payload["episodeIndex"] as? Number)?.toInt() ?: -1
        if (index != episodeIndex) {
            pending = payload
            return
        }
        pending = null
        val raw = payload["items"] as? List<*> ?: emptyList<Any?>()
        val parsed = ArrayList<Item>(minOf(raw.size, MAX_ITEMS))
        for (entry in raw) {
            if (parsed.size >= MAX_ITEMS) break
            val map = entry as? Map<*, *> ?: continue
            val offset = (map["offsetMs"] as? Number)?.toLong() ?: continue
            if (offset < 0) continue
            val text = sanitize(map["text"] as? String ?: continue) ?: continue
            val type = (map["type"] as? String)?.takeIf {
                it == "scroll" || it == "top" || it == "bottom"
            } ?: "scroll"
            val color = (map["color"] as? Number)?.toInt() ?: Color.WHITE
            parsed.add(Item(offset, text, type, if (color == 0) Color.WHITE else color))
        }
        parsed.sortBy { it.offsetMs }
        items = parsed
        displayAllowed = true
        // Never burst-replay comments whose moment already passed.
        cursor = if (lastPositionMs > 0) lowerBound(lastPositionMs) else 0
    }

    /** Position heartbeat from the player ticker (~500 ms). */
    fun tick(positionMs: Long, isPlaying: Boolean) {
        if (isPlaying != playing) {
            playing = isPlaying
            for (animator in animators) {
                if (playing) animator.resume() else animator.pause()
            }
        }
        if (!displayAllowed || positionMs < 0) return
        if (lastPositionMs >= 0 &&
            (positionMs < lastPositionMs - SEEK_BACK_MS ||
                positionMs > lastPositionMs + SEEK_FWD_MS)
        ) {
            // Seek: drop what is on screen and reposition without
            // replaying the skipped span. An item exactly at the seek
            // point stays eligible.
            clearActive()
            cursor = lowerBound(positionMs)
        }
        lastPositionMs = positionMs
        var spawned = 0
        while (cursor < items.size && items[cursor].offsetMs <= positionMs) {
            val item = items[cursor]
            cursor++
            if (spawned >= MAX_BURST_PER_TICK || animators.size >= MAX_ACTIVE) {
                continue // excess dropped, never queued stale
            }
            spawn(item)
            spawned++
        }
    }

    private fun lowerBound(positionMs: Long): Int {
        var lo = 0
        var hi = items.size
        while (lo < hi) {
            val mid = (lo + hi) / 2
            if (items[mid].offsetMs < positionMs) lo = mid + 1 else hi = mid
        }
        return lo
    }

    private fun spawn(item: Item) {
        if (width == 0) return
        val tv = TextView(context).apply {
            text = item.text
            setTextColor(item.color)
            textSize = 20f
            setShadowLayer(4f, 0f, 2f, Color.BLACK)
            maxLines = 1
            includeFontPadding = false
            isFocusable = false
            importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        }
        val laneHeight = dp(34)
        val params = LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT)
        val animator: ObjectAnimator
        when (item.type) {
            "top", "bottom" -> {
                val lane = staticLane++ % STATIC_LANES
                params.gravity = Gravity.CENTER_HORIZONTAL or
                    if (item.type == "top") Gravity.TOP else Gravity.BOTTOM
                if (item.type == "top") {
                    params.topMargin = dp(28) + lane * laneHeight
                } else {
                    params.bottomMargin = dp(96) + lane * laneHeight
                }
                animator = ObjectAnimator.ofFloat(tv, View.ALPHA, 1f, 1f, 0f).apply {
                    duration = STATIC_MS
                }
            }
            else -> {
                val lane = scrollLane++ % SCROLL_LANES
                params.gravity = Gravity.TOP or Gravity.START
                params.topMargin = dp(28) + lane * laneHeight
                val textWidth = tv.paint.measureText(item.text)
                tv.translationX = width.toFloat()
                animator = ObjectAnimator.ofFloat(
                    tv, View.TRANSLATION_X, width.toFloat(), -textWidth,
                ).apply {
                    duration = SCROLL_MS
                    interpolator = LinearInterpolator()
                }
            }
        }
        addView(tv, params)
        animator.addListener(object : AnimatorListenerAdapter() {
            override fun onAnimationEnd(animation: Animator) {
                animators.remove(animator)
                removeView(tv)
            }

            override fun onAnimationCancel(animation: Animator) {
                animators.remove(animator)
                removeView(tv)
            }
        })
        animators.add(animator)
        animator.start()
        if (!playing) animator.pause()
    }

    private fun clearActive() {
        val copy = animators.toList()
        animators.clear()
        for (animator in copy) animator.cancel()
        removeAllViews()
    }

    override fun onDetachedFromWindow() {
        clearActive()
        super.onDetachedFromWindow()
    }

    private fun dp(v: Int) = (v * resources.displayMetrics.density).toInt()

    companion object {
        private const val MAX_ITEMS = 5000
        private const val MAX_ACTIVE = 60
        private const val MAX_BURST_PER_TICK = 24
        private const val SCROLL_LANES = 8
        private const val STATIC_LANES = 4
        private const val SCROLL_MS = 8_000L
        private const val STATIC_MS = 4_000L
        private const val SEEK_BACK_MS = 1_500L
        private const val SEEK_FWD_MS = 2_500L
        private const val MAX_TEXT = 100

        /**
         * Defence-in-depth text clean: control/bidi/zero-width removed,
         * whitespace collapsed, capped. Null when nothing displayable.
         */
        private fun sanitize(raw: String): String? {
            val sb = StringBuilder(raw.length)
            var lastWasSpace = true
            for (ch in raw) {
                when {
                    ch.code < 0x20 || ch.code == 0x7F -> {
                        if (!lastWasSpace) sb.append(' ')
                        lastWasSpace = true
                    }
                    ch.code in 0x200B..0x200F || ch.code in 0x202A..0x202E ||
                        ch.code in 0x2066..0x2069 || ch.code == 0xFEFF -> Unit
                    ch.isWhitespace() -> {
                        if (!lastWasSpace) sb.append(' ')
                        lastWasSpace = true
                    }
                    else -> {
                        sb.append(ch)
                        lastWasSpace = false
                    }
                }
            }
            val cleaned = sb.toString().trim()
            if (cleaned.isEmpty()) return null
            return if (cleaned.length <= MAX_TEXT) cleaned
            else cleaned.substring(0, MAX_TEXT).trimEnd()
        }
    }
}
