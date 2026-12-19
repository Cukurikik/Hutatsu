package com.hutatsu.app

import android.app.Activity
import android.animation.ValueAnimator
import android.content.Intent
import android.content.res.Configuration
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import androidx.media3.ui.PlayerView
import com.hutatsu.app.cast.CastManager

/**
 * The phone's own native video player.
 *
 * Exists because libmpv fails to link on Android 8 and older — media_kit never
 * initialises there, so the Flutter player comes up white. Reached only when
 * Settings → Playback → the experimental player toggle is on.
 *
 * Nothing about the TV player is shared or subclassed: that file belongs to
 * someone else, and a base class would mean two people editing one file and
 * each able to break the other's platform. The engine setup below is therefore
 * deliberately duplicated, and a decoding or buffering fix has to be made in
 * both places.
 */
@UnstableApi
class PhonePlayerActivity : Activity() {

    companion object {
        /** Resting top margin of the content-warnings card (controls hidden). */
        internal const val GUIDE_TOP_DP = 24

        internal const val TAG = "PhonePlayer"
        internal const val REQUEST_SUBTITLE_FILE = 7311
        internal const val ROTATION_PULL_DISTANCE_DP = 64

        internal fun megaSkipTarget(position: Long, duration: Long, seconds: Int): Long? {
            if (duration <= 0) return null
            val start = position.coerceIn(0L, duration)
            return start + minOf(seconds.coerceIn(5, 180) * 1000L, duration - start)
        }

        /** Foreground player, so the bridge can push late updates. */
        @JvmStatic
        @Volatile
        var active: PhonePlayerActivity? = null
    }

    internal var player: ExoPlayer? = null

    internal lateinit var playerView: PlayerView

    internal lateinit var loading: View

    internal lateinit var loadingOverlay: View

    internal lateinit var loadingBackdrop: android.widget.ImageView

    internal lateinit var loadingTitle: android.widget.TextView

    internal lateinit var loadingEpisode: android.widget.TextView

    internal lateinit var loadingStatus: android.widget.TextView

    internal var loadingSpeed: android.widget.TextView? = null

    // Live download speed on the startup loader: the app's own received-bytes
    // counter, sampled once a second. (ExoPlayer's per-request samples were
    // tiny and bursty — 11 KB/s next to 5 MB/s — so they made a poor monitor.)
    internal var lastRxBytes = -1L

    internal var lastRxAt = 0L

    internal val speedTick = object : Runnable {
        override fun run() { speedTickRun(this) }
    }

    internal lateinit var loadingActions: View

    internal lateinit var loadingTitlePulse: PlaybackTitlePulse

    internal val resolveTimeout = Runnable {
        if (switching) {
            mediaGeneration++
            failSwitch(getString(R.string.phone_player_error_timeout))
        }
    }

    /** A source that buffers forever must not look like a frozen app. */
    internal val startTimeout = Runnable {
        if (!playbackStarted) failover()
    }

    internal lateinit var controls: android.widget.FrameLayout

    internal lateinit var quickActions: ViewGroup

    internal lateinit var btnPlay: android.widget.ImageView

    internal lateinit var seek: android.widget.SeekBar

    internal lateinit var seekPreview: PhoneSeekPreview

    internal lateinit var timeText: android.widget.TextView

    internal lateinit var titleText: android.widget.TextView

    internal lateinit var episodeText: android.widget.TextView

    internal val handler = android.os.Handler(android.os.Looper.getMainLooper())

    internal val hideRunnable = Runnable { hideControls() }

    internal var scrubbing = false

    internal var controlsHiding = false

    // ── MPV-parity touch gestures ──────────────────────────────────────────
    // Same set as the MPV player: tap toggles chrome; double-tap sides seek
    // (accumulating, with a transient label); horizontal swipe scrubs with a
    // time bubble; vertical swipe left/right adjusts brightness/volume with a
    // Netflix-style HUD; pinch zooms the TextureView (1–4x, pans when zoomed).
    internal var gestureMode = 0 // 0 idle, 1 horizontal scrub, 2 vertical slide, 3 rotate

    internal var singleFingerRotation = false

    internal var rotationDownX = 0f

    internal var rotationDownY = 0f

    // Smoothed downward speed (px/s) of the single finger, for flick-to-minimize.
    internal var pullLastY = 0f

    internal var pullLastTime = 0L

    internal var pullVelocity = 0f

    internal var speedBeforeHold: PlaybackParameters? = null

    internal var downX = 0f

    internal var downY = 0f

    internal var hSeekBase = 0L

    internal var hSeekTarget = 0L

    internal var vStart = 0f

    internal var vIsBrightness = true

    internal var lastHudPct = -1

    internal val pointers = LinkedHashMap<Int, Pair<Float, Float>>()

    internal var pinchActive = false

    internal var pinchEndAt = 0L

    internal var pinchBaseSpan = 0f

    internal var pinchBaseZoom = 1f

    internal var zoom = 1f

    internal var panX = 0f

    internal var panY = 0f

    internal var dblAccumL = 0L

    internal var dblAccumR = 0L

    internal val resetDbl =
        Runnable {
            dblAccumL = 0L
            dblAccumR = 0L
            dblLeft.visibility = View.GONE
            dblRight.visibility = View.GONE
        }

    internal val hideHud =
        Runnable {
            hudPill.visibility = View.GONE
            seekBubble.visibility = View.GONE
        }

    // Brightness / volume indicator: a bare vertical rail on the side opposite the
    // swiping finger (brightness right, volume left), no background.
    internal lateinit var hudPill: LinearLayout

    internal lateinit var hudBar: HudRailView

    internal lateinit var hudLabel: TextView

    internal lateinit var hudIcon: android.widget.ImageView

    internal lateinit var seekBubble: TextView

    internal lateinit var holdSpeedBadge: TextView

    internal lateinit var rotationPullHint: LinearLayout

    internal lateinit var rotationPullArrow: TextView

    internal lateinit var rotationPullProgress: ProgressBar

    internal lateinit var dblLeft: TextView

    internal lateinit var dblRight: TextView

    internal var lastPresenceAt = 0L

    internal var lastProgressAt = 0L

    internal val ticker = object : Runnable {
        override fun run() { tickerRun(this) }
    }

    internal lateinit var segmentButton: FrameLayout

    internal lateinit var parentalGuide: ParentalGuideOverlay

    internal var guideShownFor = -1

    internal var guideShift: android.animation.ObjectAnimator? = null

    internal lateinit var segmentLabel: TextView

    internal lateinit var segmentFill: TextView

    internal var segmentProgress = 0

    internal val segmentTimer by lazy {
        android.animation.ValueAnimator.ofInt(0, 10_000).apply {
            duration = 10_000L
            interpolator = android.view.animation.LinearInterpolator()
            addUpdateListener {
                val progress = it.animatedValue as Int
                segmentProgress = progress
                updateSegmentFill()
                if (progress == 10_000 && !segmentControlsVisible()) {
                    segmentButton.visibility = View.GONE
                }
            }
        }
    }

    internal var activeSegment: PhoneSkipSegment? = null

    internal var skipSegments = emptyList<PhoneSkipSegment>()

    internal var showSegmentButton = false

    internal var skipsRequested = false

    internal val autoSkipped = mutableSetOf<Long>()

    // Up Next card: a countdown pill near the end of an episode.
    internal lateinit var nextUpTheme: PhoneNextUpTheme

    internal lateinit var nextUpStrings: PhoneNextUpStrings

    internal lateinit var nextUpImages: PhoneWatchImages

    internal lateinit var nextUpCard: ViewGroup

    internal lateinit var nextUpThumb: android.widget.ImageView

    internal lateinit var nextUpHeaderText: TextView

    internal lateinit var nextUpTitleText: TextView

    internal lateinit var nextUpPlayBtn: android.widget.ImageButton

    internal lateinit var nextUpCancelBtn: android.widget.ImageButton

    internal lateinit var nextUpProgressBar: View

    internal var nextUpVisible = false

    internal var nextUpTargetIndex = -1

    internal var nextUpDismissedForEpisode = false

    /** The card was opened by tapping Next, not by the credits. */
    internal var nextUpManual = false

    internal var showNextPopup = true

    internal var nextCountdownSecs = 6

    internal var nextUpCountdownTotalMs = 6_000L

    internal var nextUpCountdownEndAtMs = 0L

    internal var episodeThumbs: Array<String> = emptyArray()

    internal var coverUrl = ""

    internal var nextUpLastTickMs = 0L

    internal var episodeNumbers: IntArray = IntArray(0)

    internal var episodeCleanTitles: Array<String> = emptyArray()

    internal val nextUpTick = object : Runnable {
        override fun run() {
            tickNextUpCountdown()
        }
    }

    internal var currentIndex = 0

    // The selected episode can change while the previous stream is still loaded.
    internal var loadedEpisodeIndex = 0

    /** True once the first stream has produced frames: later episode taps
     * resolve inside the miniplayer instead of the fullscreen loader. */
    internal var everPlayed = false

    internal var playbackError = false

    internal var reported = false

    // ── Portrait watch page ──────────────────────────────────────────────
    // Same session concept as the Flutter page: the video+controls area
    // (player_root) stays the live player; the info panel below is
    // presentation only. Fullscreen (landscape) hides the panel and expands
    // the same container — ExoPlayer and PlayerView are never rebuilt.
    var sessionId = 0L
        internal set

    internal var playerOrientation = "landscape"

    internal var watchPage = false

    internal var portraitFullscreen = false

    internal var orientationObserver: PhoneOrientationObserver? = null

    internal var categories: List<String> = emptyList()

    internal var currentCategory = "sub"

    internal var pendingDesc: String? = null

    internal var descExpanded = false

    internal var watchInfo: ViewGroup? = null

    internal var watchPanel: PhoneWatchPage? = null

    internal var episodeCount = 1

    internal var episodeLabels: Array<String> = emptyArray()

    internal var isMovie = false

    internal var switching = false

    internal var mediaGeneration = 0

    internal var failoverInFlight = false

    internal var engineFallbackRequested = false

    internal val pip by lazy { PipController(this) }

    internal var docked = false
        internal set

    internal var dockView: PlayerView? = null

    internal var restoringDock = false

    internal var inAppMiniPlayerEnabled = true

    internal var pendingHostFront: Runnable? = null

    internal val handoffRunnable = Runnable { completeDockHandoff() }

    internal var dockFreeze: android.widget.ImageView? = null

    internal var pausedFromPip = false

    internal var autoPipEnabled = false

    internal var currentUrl = ""

    internal val attemptedUrls = mutableSetOf<String>()

    internal var refreshedForbiddenLinks = false

    internal var autoplayNext = true

    internal var ambientEnabled = true

    internal var seekMs = 10_000L

    internal var megaSkipEnabled = true

    internal var megaSkipSeconds = 85

    internal var keepScreenOn = true

    internal var subtitlePreference = ""

    internal var subtitleScale = 1f

    internal var subtitlePosition = 95

    internal var subtitleBackground = android.graphics.Color.TRANSPARENT

    internal var subtitleForeground = android.graphics.Color.WHITE

    internal var subtitleOutlineType = "soft"

    internal var subtitleOutlineWidth = 2f

    internal var subtitleEdgeColor = android.graphics.Color.BLACK

    internal var subtitleFontPath: String? = null

    internal var subtitleTypeface: android.graphics.Typeface? = null

    internal var subtitleStyleDialog: android.app.Dialog? = null

    internal var subtitlePreferenceApplied = false

    internal var pendingAddonSubtitleId: String? = null

    internal var currentSourceFactory: DefaultMediaSourceFactory? = null

    internal var playbackDiskCache: androidx.media3.datasource.cache.Cache? = null

    internal var playbackStarted = false

    internal var resizeIndex = 0

    internal var controlLayout = PhonePlayerControlLayout()

    internal var controlsLocked = false

    internal var unlockControl: View? = null

    internal var unlockVignette: View? = null

    internal val hideUnlockHint = Runnable { setUnlockHintVisible(false) }

    internal val controlIconFont by lazy {
        runCatching {
            android.graphics.Typeface.createFromAsset(assets, "flutter_assets/fonts/MaterialIcons-Regular.otf")
        }.getOrNull()
    }

    internal var mirrors: List<Map<String, Any?>> = emptyList()

    internal var castManager: CastManager? = null

    internal var castSupported = false

    internal var episodePanel: PhoneEpisodePanel? = null

    internal var moreDialog: android.app.Dialog? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        onCreateBody(savedInstanceState)
    }

    internal val fullscreenIcons = mutableMapOf<String, android.graphics.drawable.Drawable>()

    override fun onConfigurationChanged(newConfig: Configuration) {
        restoreSpeedAfterHold()
        resetRotationPull(animate = false)
        super.onConfigurationChanged(newConfig)
        moreDialog?.dismiss()
        episodePanel?.dismiss()
        watchPage = !portraitFullscreen && newConfig.orientation == Configuration.ORIENTATION_PORTRAIT
        updateOrientationLayout()
        inflateQuickActions()
    }

    internal var ambientHandler: android.os.Handler? = null

    internal var ambientDrawable: android.graphics.drawable.GradientDrawable? = null

    internal var ambientLayer: android.graphics.drawable.LayerDrawable? = null

    internal var ambientInfoDrawable: android.graphics.drawable.GradientDrawable? = null

    internal var ambientAnimator: android.animation.ValueAnimator? = null

    internal var ambientTopColor = android.graphics.Color.BLACK

    internal var ambientBottomColor = android.graphics.Color.BLACK

    internal var ambientReady = false

    internal val ambientRunnable = object : Runnable {
        override fun run() { ambientRunnableRun(this) }
    }

    internal var watchDownloadSheet: PhoneWatchDownloadSheet? = null

    internal fun android.app.AlertDialog.Builder.showForPlayer(): android.app.AlertDialog =
        show().also { if (isPortraitCard()) PhoneWatchMotion.enter(it) }

    // Subtitle delay. The original external track is remembered so every change is
    // measured from it: the new copy replaces the last one, and Reset brings the
    // original back. All of it is dropped when the episode changes.
    internal var delaySource: MediaItem.SubtitleConfiguration? = null

    internal var delayMs = 0

    internal val shiftedUris = mutableSetOf<android.net.Uri>()

    @Deprecated("The Activity Result API needs a ComponentActivity; this screen is a plain Activity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: android.content.Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQUEST_SUBTITLE_FILE || resultCode != RESULT_OK) return
        val uri = data?.data ?: return
        val name = contentResolver.query(uri, arrayOf(android.provider.OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null } ?: uri.lastPathSegment.orEmpty()
        // Copied into the app's cache: the picker's access ends with this screen,
        // and Dart needs a plain file to translate.
        val copy = try {
            val ext = name.substringAfterLast('.', "srt").take(8).filter { it.isLetterOrDigit() }.ifEmpty { "srt" }
            java.io.File(cacheDir, "loaded_subtitle_${System.currentTimeMillis()}.$ext").also { file ->
                contentResolver.openInputStream(uri)?.use { input -> file.outputStream().use { input.copyTo(it) } }
                    ?: throw java.io.IOException("no stream")
            }
        } catch (_: Exception) {
            toast("Couldn't read that file")
            return
        }
        attachSubtitle(
            MediaItem.SubtitleConfiguration.Builder(android.net.Uri.fromFile(copy))
                .setMimeType(subtitleMime("", name))
                .setLabel(name.substringBeforeLast('.').ifBlank { "Subtitle" })
                .build(),
        )
    }

    // Sleep timer, same choices as the MPV player: a few lengths, the end of the
    // episode, and an option to close the app instead of only pausing.
    internal var sleepRunnable: Runnable? = null

    internal var sleepActive = false

    internal var sleepEndOfEpisode = false

    internal var sleepCloseApp = false

    internal var sleepMinutes = 0

    /**
     * The FFmpeg (software) video renderer remembers its output surface by a JNI
     * handle. After the surface is swapped (mini player, PiP, restore) the new one
     * can carry the same handle, so it keeps drawing into the dead surface and the
     * picture stays black with no error. A fresh player forgets the old surface.
     * Hardware decode isn't affected. Waits a moment so the swap has settled.
     */
    internal val refreshSoftwareSurface = Runnable {
        if (isFinishing || isDestroyed) return@Runnable
        if ((decoderOverride ?: defaultDecoderMode) == "sw") switchDecoder("sw")
    }

    internal var minimizeP = 0f

    internal var minimizeAnimator: ValueAnimator? = null

    internal var morphBackdrop: android.graphics.drawable.Drawable? = null

    internal var morphRadius = 0f

    /** Corner radius the portrait card has at rest; the drag starts from it. */
    internal var cardRadiusPx = 0f

    internal var morphClipInstalled = false

    internal var minimizeAnnounced = false

    // A live stream has no timeline: show LIVE instead of a position and hide
    // the seek bar. Also read when saving progress so a live channel never
    // leaves a resume point (which would start it mid-window next time).
    internal var liveStream = false

    /** Tap the time chip to flip the total into a "-remaining" countdown, like the MPV player. */
    internal var showRemaining = false

    internal var defaultDecoderMode = "auto"

    internal var decoderOverride: String? = null

    // A phone gets interrupted by calls and notifications; the TV player never
    // had to handle this. Pause on the way out and leave resuming to the user.
    override fun onPause() {
        resetRotationPull(animate = false)
        if (subtitleStyleDialog?.isShowing == true) PhonePlayerBridge.setSubtitleOverlayResumed(false)
        restoreSpeedAfterHold()
        orientationObserver?.disable()
        super.onPause()
        sendProgress()
        // PiP is still "paused" as an Activity but must keep playing.
        if (!isInPictureInPictureMode && !docked) player?.pause()
        updateKeepScreenOn()
        if (!docked) handler.removeCallbacks(ticker)
        if (segmentTimer.isRunning) segmentTimer.pause()
    }

    // The ticker is stopped in onPause so it doesn't keep polling a paused
    // player and writing to invisible views while backgrounded; restart it
    // here rather than in onCreate.
    override fun onResume() {
        super.onResume()
        pip.onResumed()
        pausedFromPip = false
        if (docked) {
            val openOut = restoringDock && minimizeP > 0f
            docked = false
            restoringDock = false
            if (openOut) window.decorView.post { settleMinimize(false) }
            PhonePlayerBridge.dockHost()?.clearPhoneDockPip()
            dockView?.let(::detachDockView)
            pip.autoEnter = autoPipEnabled
            pip.applyParams()
            PhonePlayerBridge.channel?.invokeMethod("playerUndocked", mapOf("sessionId" to sessionId))
        }
        if (subtitleStyleDialog?.isShowing == true) PhonePlayerBridge.setSubtitleOverlayResumed(true)
        orientationObserver?.enable()
        updateKeepScreenOn()
        handler.removeCallbacks(ticker)
        handler.post(ticker)
    }

    // Android 8.0–11 have no auto-enter API, so arm PiP on Home; 12+ uses
    // setAutoEnterEnabled and would double-trigger.
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (!docked && autoPipEnabled &&
            Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            Build.VERSION.SDK_INT < Build.VERSION_CODES.S &&
            playbackStarted &&
            !isInPictureInPictureMode
        ) {
            pip.enter(null)
        }
    }

    override fun onPictureInPictureModeChanged(
        isInPictureInPictureMode: Boolean,
        newConfig: Configuration,
    ) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        scheduleSoftwareSurfaceRefresh()
        // The app behind a PiP window is live and visible; it must not stay frozen.
        PhonePlayerBridge.channel?.invokeMethod(
            "playerPip",
            mapOf("sessionId" to sessionId, "inPip" to isInPictureInPictureMode),
        )
        if (isInPictureInPictureMode) {
            pip.onEntered()
            pip.applyParams()
            // Only the system window chrome should be visible in PiP.
            updateSegmentButton(null)
            hideNextUpCard()
            parentalGuide.hideNow()
            controls.visibility = View.GONE
        } else {
            bumpControls()
            updateNextUpPlacement(animate = false)
        }
    }

    override fun onStop() {
        super.onStop()
        // Out of sight now; the next visit starts from the full page.
        if (minimizeP > 0f) resetMinimize()
        if (pip.consumeDismissal()) {
            pausedFromPip = true
            player?.pause()
            sendProgress()
        }
    }

    override fun onDestroy() {
        NextEpisodePrecache.cancel()
        sleepRunnable?.let(handler::removeCallbacks)
        guideShift?.cancel()
        handler.removeCallbacks(speedTick)
        handler.removeCallbacks(nextUpTick)
        if (::nextUpImages.isInitialized) nextUpImages.close()
        cancelDockHandoff()
        if (::seekPreview.isInitialized) seekPreview.close()
        segmentTimer.cancel()
        episodePanel?.setOnDismissListener(null)
        episodePanel?.dismiss()
        episodePanel = null
        subtitleStyleDialog?.dismiss()
        subtitleStyleDialog = null
        pip.unregister()
        watchDownloadSheet?.dismiss()
        watchDownloadSheet = null
        orientationObserver?.disable()
        orientationObserver = null
        watchPanel?.close()
        stopAmbient()
        PhonePlayerBridge.clearWatchData(sessionId)
        val finalPosition = player?.currentPosition ?: 0L
        val finalDuration = (player?.duration ?: 0L).coerceAtLeast(0L)
        if (!engineFallbackRequested) reportClosed()
        handler.removeCallbacksAndMessages(null)
        moreDialog?.setOnDismissListener(null)
        moreDialog?.dismiss()
        moreDialog = null
        if (active === this) {
            if (docked) PhonePlayerBridge.dockHost()?.clearPhoneDockPip()
            active = null
        }
        dockView?.player = null
        dockView = null
        castManager?.release()
        castManager = null
        player?.release()
        player = null
        if (engineFallbackRequested) reportClosed(finalPosition, finalDuration)
        if (playbackDiskCache != null) {
            PhonePlaybackCache.release()
            playbackDiskCache = null
        }
        super.onDestroy()
    }

    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        if (pendingHostFront != null) return // already minimizing
        if (controlsLocked) { setControlsLocked(false); return }
        if (portraitFullscreen && showWatchPage()) return
        if (loadingActions.visibility == View.VISIBLE) { finish(); return }
        if (inAppMiniPlayerEnabled && (showWatchPage() || minimizeWithMorph())) return
        if (controls.visibility == View.VISIBLE) { hideControls(); return }
        if (showWatchPage()) return
        @Suppress("DEPRECATION")
        super.onBackPressed()
    }

    // Backing-field access (::x.isInitialized) is class-only, so the
    // extracted extension functions go through these helpers.
    internal fun isNextUpCardInitialized() = ::nextUpCard.isInitialized
    internal fun isParentalGuideInitialized() = ::parentalGuide.isInitialized
    internal fun isRotationPullHintInitialized() = ::rotationPullHint.isInitialized
    internal fun isSeekPreviewInitialized() = ::seekPreview.isInitialized
}

internal data class PhoneSkipSegment(val start: Long, val end: Long, val label: Int, val auto: Boolean)
