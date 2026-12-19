package com.hutatsu.app

import androidx.media3.common.util.UnstableApi
import io.flutter.plugin.common.MethodChannel

// Danmaku overlay native ExoPlayer (merge gelombang8 box1, diport ke
// struktur god-file split): overlay di atas video, di bawah chrome;
// state dari Dart (otoritas gate), semua default tertutup.

/**
 * Danmaku overlay above the video, below pause sheet/controls so
 * chrome always wins. Decorative: never focusable or clickable.
 */
@UnstableApi
internal fun TvPlayerActivity.installDanmakuOverlay() {
    val overlay = DanmakuOverlayView(this)
    val rootLayout = root as android.widget.FrameLayout
    rootLayout.addView(
        overlay,
        rootLayout.indexOfChild(playerView) + 1,
        android.widget.FrameLayout.LayoutParams(
            android.view.ViewGroup.LayoutParams.MATCH_PARENT,
            android.view.ViewGroup.LayoutParams.MATCH_PARENT,
        ),
    )
    overlay.setEpisode(currentIndex)
    danmakuOverlay = overlay
}

/** Late danmaku payload from Dart (gate flip / load finished). */
@UnstableApi
internal fun TvPlayerActivity.applyDanmakuOverlay(payload: Map<*, *>?) {
    runOnUiThread {
        if (payload?.get("displayAllowed") == true) {
            danmakuDisplayAllowed = true
        } else if (payload != null) {
            danmakuDisplayAllowed = false
        }
        danmakuOverlay?.applyPayload(payload)
    }
}

/** Late danmaku menu state from Dart (profile/incognito flip). */
@UnstableApi
internal fun TvPlayerActivity.applyDanmakuState(state: Map<*, *>?) {
    runOnUiThread {
        danmakuEnabled = state?.get("danmakuEnabled") == true
        danmakuCanEnable = state?.get("danmakuCanEnable") == true
        danmakuDisplayAllowed = state?.get("danmakuDisplayAllowed") == true
        if (menuOpen && menuOpener === btnMore) rebuildMoreMenu()
    }
}

/** Pull the current overlay payload once a stream has loaded. */
@UnstableApi
internal fun TvPlayerActivity.requestDanmakuItems() {
    MainActivity.tvBridge?.invokeMethod(
        "danmakuOverlayItems",
        mapOf("index" to currentIndex),
        object : MethodChannel.Result {
            override fun success(result: Any?) {
                applyDanmakuOverlay(result as? Map<*, *>)
            }
            override fun error(code: String, msg: String?, details: Any?) {}
            override fun notImplemented() {}
        },
    )
}

/**
 * Settings-menu danmaku toggle. Dart re-checks the gate at
 * activation; turning off always works. Off + gate closed is an
 * honest no-op row (focusable, labelled unavailable).
 */
@UnstableApi
internal fun TvPlayerActivity.toggleDanmaku() {
    if (danmakuToggleInFlight) return
    if (!danmakuEnabled && !danmakuCanEnable) return
    val bridge = MainActivity.tvBridge ?: return
    danmakuToggleInFlight = true
    bridge.invokeMethod(
        "toggleDanmaku", null,
        object : MethodChannel.Result {
            override fun success(result: Any?) {
                danmakuToggleInFlight = false
                applyDanmakuState(result as? Map<*, *>)
                requestDanmakuItems()
            }
            override fun error(code: String, msg: String?, details: Any?) {
                danmakuToggleInFlight = false
            }
            override fun notImplemented() {
                danmakuToggleInFlight = false
            }
        },
    )
}
