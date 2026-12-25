package com.hutatsu.app

import android.app.ActivityManager
import android.content.Intent
import android.view.TextureView
import android.view.View
import android.widget.FrameLayout
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.PlayerView

// Extracted from PhonePlayerActivity (god file ronde 5): extension functions
// on PhonePlayerActivity, same package. Pure mechanical move, no behavior change.

@UnstableApi
internal fun PhonePlayerActivity.canMinimize() =
    inAppMiniPlayerEnabled && !docked && player?.currentMediaItem != null && !isInPictureInPictureMode

@UnstableApi
internal fun PhonePlayerActivity.minimizeToApp(morphed: Boolean = false): Boolean {
    if (!canMinimize()) return false
    val host = PhonePlayerBridge.dockHost()?.takeUnless { it.isFinishing || it.isDestroyed }
        ?: return false
    // Android can put a player restored from PiP in a separate task.
    val hostTask = if (host.taskId != taskId) {
        @Suppress("DEPRECATION")
        getSystemService(ActivityManager::class.java)?.appTasks
            ?.firstOrNull { it.taskInfo.id == host.taskId } ?: return false
    } else {
        null
    }
    docked = true
    pip.autoEnter = false
    updateDockPip()
    PhonePlayerBridge.channel?.invokeMethod(
        "playerDocked",
        mapOf(
            "sessionId" to sessionId,
            "playing" to (player?.isPlaying == true),
            // The card already sits in the dock's spot: no entrance replay.
            "morphed" to morphed,
        ),
    )
    val bringHostToFront = Runnable {
        if (hostTask != null) {
            hostTask.moveToFront()
        } else {
            startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_REORDER_TO_FRONT))
        }
        // The card is already where the mini player sits; no cross-fade.
        @Suppress("DEPRECATION")
        if (morphed) overridePendingTransition(0, 0)
    }
    if (morphed) {
        // Leaving now would blank the card until Flutter's mini player has
        // its first frame. Keep the card up, frozen on its last frame, and
        // swap once the app says its mini player is on screen.
        freezeVideoFrame()
        pendingHostFront = bringHostToFront
        handler.postDelayed(handoffRunnable, 1500)
    } else {
        bringHostToFront.run()
    }
    return true
}

/** Called when the app's mini player is visible (or after a short timeout). */
@UnstableApi
internal fun PhonePlayerActivity.cancelDockHandoff() {
    handler.removeCallbacks(handoffRunnable)
    pendingHostFront = null
}

@UnstableApi
internal fun PhonePlayerActivity.completeDockHandoff() {
    handler.removeCallbacks(handoffRunnable)
    val front = pendingHostFront ?: return
    pendingHostFront = null
    if (!isFinishing && docked) front.run()
}

/** The player's video moves to the app's mini player, so the card keeps a still
 * of the current frame until it leaves. */
@UnstableApi
internal fun PhonePlayerActivity.freezeVideoFrame() {
    val surface = playerView.videoSurfaceView as? android.view.TextureView ?: return
    if (surface.width <= 0 || surface.height <= 0) return
    val bitmap = runCatching { surface.getBitmap(surface.width / 2, surface.height / 2) }.getOrNull()
        ?: return
    val still = android.widget.ImageView(this).apply {
        setImageBitmap(bitmap)
        scaleType = android.widget.ImageView.ScaleType.FIT_CENTER
    }
    playerView.overlayFrameLayout?.addView(
        still,
        FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT),
    )
    dockFreeze = still
}

@UnstableApi
internal fun PhonePlayerActivity.updateDockPip() {
    if (!docked || restoringDock) return
    val activePlayer = player ?: return
    val size = activePlayer.videoSize
    PhonePlayerBridge.dockHost()?.updatePhoneDockPip(
        autoPipEnabled, activePlayer.isPlaying, size.width, size.height,
    )
}

@UnstableApi
internal fun PhonePlayerActivity.reopenPausedPip() {
    if (!pausedFromPip || isFinishing || isDestroyed || isInPictureInPictureMode) return
    pausedFromPip = false
    startActivity(Intent(this, PhonePlayerActivity::class.java).addFlags(
        Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_NO_USER_ACTION,
    ))
}

@UnstableApi
internal fun PhonePlayerActivity.pauseDock() {
    if (docked) player?.pause()
}

@UnstableApi
internal fun PhonePlayerActivity.onDockPipControl(control: String) {
    val activePlayer = player ?: return
    when (control) {
        PipController.DISMISSED -> {
            activePlayer.pause()
            sendProgress()
        }
        PipController.PLAY_PAUSE -> togglePlay()
        PipController.REWIND -> activePlayer.seekTo((activePlayer.currentPosition - 10_000L).coerceAtLeast(0L))
        PipController.FORWARD -> activePlayer.seekTo(activePlayer.currentPosition + 10_000L)
    }
}

@UnstableApi
internal fun PhonePlayerActivity.attachDockView(view: PlayerView) {
    if (!docked || isFinishing) return
    val activePlayer = player ?: return
    val previous = dockView ?: playerView
    dockView = view
    PlayerView.switchTargetView(activePlayer, previous, view)
    scheduleSoftwareSurfaceRefresh()
}

@UnstableApi
internal fun PhonePlayerActivity.detachDockView(view: PlayerView) {
    if (dockView !== view) return
    dockView = null
    player?.let { PlayerView.switchTargetView(it, view, playerView) }
    scheduleSoftwareSurfaceRefresh()
}

@UnstableApi
internal fun PhonePlayerActivity.dockCommand(command: String): Boolean {
    if (!docked || isFinishing) return false
    when (command) {
        "toggleDockPlayback" -> togglePlay()
        "closeDock" -> { cancelDockHandoff(); finish() }
        "restoreDock" -> {
            // Reordering also counts as leaving MainActivity on some devices.
            restoringDock = true
            cancelDockHandoff()
            PhonePlayerBridge.dockHost()?.clearPhoneDockPip(restoring = true)
            // Come back sitting in the mini player's spot, then open out.
            val morphIn = canMorph()
            if (morphIn) applyMinimize(1f)
            startActivity(Intent(this, PhonePlayerActivity::class.java).addFlags(
                Intent.FLAG_ACTIVITY_REORDER_TO_FRONT or Intent.FLAG_ACTIVITY_NO_USER_ACTION,
            ))
            @Suppress("DEPRECATION")
            if (morphIn) overridePendingTransition(0, 0)
        }
        else -> return false
    }
    return true
}

/**
 * Fades the "Tap to unlock" hint (and the light vignette behind it) in or
 * out. While locked it hides itself after a moment; a tap brings it back.
 */
@UnstableApi
internal fun PhonePlayerActivity.setUnlockHintVisible(visible: Boolean) {
    handler.removeCallbacks(hideUnlockHint)
    for (v in listOfNotNull(unlockControl, unlockVignette)) {
        v.animate().cancel()
        if (visible) {
            if (v.visibility != View.VISIBLE) { v.alpha = 0f; v.visibility = View.VISIBLE }
            v.animate().alpha(1f).setDuration(200L).start()
        } else if (!controlsLocked) {
            // Unlocked: the hint must not linger (or stay tappable) while
            // a fade runs; only the locked auto-hide fades out.
            v.alpha = 0f
            v.visibility = View.GONE
        } else {
            v.animate().alpha(0f).setDuration(200L)
                .withEndAction { if (v.alpha == 0f) v.visibility = View.GONE }.start()
        }
    }
    if (visible && controlsLocked) handler.postDelayed(hideUnlockHint, 2500L)
}
