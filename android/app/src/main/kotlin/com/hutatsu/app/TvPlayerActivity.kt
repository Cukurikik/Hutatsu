package com.hutatsu.app

import android.app.Activity
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.view.KeyEvent
import android.view.MotionEvent
import android.view.SoundEffectConstants
import android.view.View
import android.widget.ImageView
import android.widget.TextView
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.AspectRatioFrameLayout
import androidx.media3.ui.CaptionStyleCompat
import androidx.media3.ui.PlayerView

/**
 * Fully-native TV video player. The SAME ExoPlayer + [PlayerView] as the legacy
 * [ExoPlayerView], but hosted directly in a real Activity window (SurfaceView →
 * straight to the display, no Flutter compositing layer that can black out the
 * picture). This is the CloudStream model.
 *
 * The control overlay ([R.layout.tv_player]) is fully custom and key-driven:
 *  - OK (tap)      → play / pause
 *  - OK (hold)     → 2× fast-forward while held
 *  - ◀ / ▶         → seek ∓10 s
 *  - ▼             → focus the button row (Episodes / Audio & Subs / Next);
 *                    ◀ ▶ then move along it, OK activates, ▲ / Back leaves it
 *  - Back          → leave the row, else exit (returning the position to Flutter)
 *
 * Phase 1 features (resume, Continue-Watching) are preserved; the button-row
 * actions are wired in later phases via a native→Dart resolution bridge.
 */
@UnstableApi
class TvPlayerActivity : Activity() {

    companion object {
        const val EXTRA_RESOLVE_ON_OPEN = "resolveOnOpen"
        const val EXTRA_URL = "url"
        const val EXTRA_HEADERS = "headers"        // flat String[]: k,v,k,v
        const val EXTRA_TITLE = "title"
        const val EXTRA_EP_LABEL = "episodeLabel"
        const val EXTRA_SYNOPSIS = "synopsis"      // pause sheet
        const val EXTRA_YEAR = "year"
        const val EXTRA_CAST = "cast"              // String[]
        const val EXTRA_POSITION = "positionMs"    // start (resume) position
        const val EXTRA_MIME = "mimeType"
        const val EXTRA_DRM_KID = "drmKid"          // clearkey key id (base64url)
        const val EXTRA_DRM_KEY = "drmKey"          // clearkey key (base64url)
        const val EXTRA_SUB_URLS = "subUrls"
        const val EXTRA_SUB_LANGS = "subLangs"
        const val EXTRA_SUB_LABELS = "subLabels"
        const val EXTRA_DECODER_MODE = "decoderMode"
        const val DECODER_MODE_HARDWARE_ONLY = 0
        const val DECODER_MODE_HARDWARE_FIRST = 1
        const val DECODER_MODE_SOFTWARE_FIRST = 2
        const val EXTRA_ACCENT = "accentColor"
        // Buffer presets from Settings, bounded to the device heap in loadControl().
        const val EXTRA_BUF_MIN_MS = "minBufferMs"
        const val EXTRA_BUF_MAX_MS = "maxBufferMs"
        const val EXTRA_BUF_BYTES = "targetBufferBytes"
        const val EXTRA_BUF_BACK_MS = "backBufferMs"
        const val EXTRA_BUF_START_MS = "startBufferMs"
        const val EXTRA_BUF_REBUFFER_MS = "rebufferMs"
        const val EXTRA_SPEED = "defaultSpeed"
        const val EXTRA_VOLUME = "volumeBoost"
        const val EXTRA_SUB_SCALE = "subtitleScale"
        const val EXTRA_SUB_FG = "subtitleFgColor"
        const val EXTRA_SUB_BG_COLOR = "subtitleBgColor"
        const val EXTRA_SUB_EDGE = "subtitleEdge"
        const val EXTRA_SUB_EDGE_TYPE = "subtitleEdgeType"
        const val EXTRA_SUB_COLOR_HEX = "subtitleColorHex"
        const val EXTRA_SUB_OUTLINE_TYPE = "subtitleOutlineType"
        const val EXTRA_SUB_FONT_FAMILY = "subtitleFontFamily"
        const val EXTRA_SUB_POS_PREF = "subtitlePositionPref"
        const val EXTRA_SUB_BG_OPACITY = "subtitleBgOpacity"
        const val EXTRA_SUB_FONT = "subtitleFontPath"
        const val EXTRA_SUB_HAS_KEY = "subtitleApiKeySet"
        const val EXTRA_EP_LABELS = "episodeLabels"
        const val EXTRA_EP_THUMBS = "episodeThumbs"  // up-next card pictures ("" = none)
        const val EXTRA_EP_COUNT = "episodeCount"
        const val EXTRA_START_INDEX = "startIndex"
        const val EXTRA_CATEGORY = "category"
        const val EXTRA_AVAIL_CATS = "availableCategories"
        const val EXTRA_MEGASKIP = "megaSkip"
        const val EXTRA_MEGASKIP_SECS = "megaSkipSeconds"
        const val EXTRA_SKIP_INTRO = "skipIntro"
        const val EXTRA_AUTO_SKIP_OP = "autoSkipOp"
        const val EXTRA_AUTO_SKIP_ED = "autoSkipEd"
        const val EXTRA_AUTO_SKIP_RECAP = "autoSkipRecap"
        const val EXTRA_AUTO_SKIP_FILLER = "autoSkipFiller"
        const val EXTRA_FILLER_FLAGS = "fillerFlags"
        const val EXTRA_DANMAKU_ENABLED = "danmakuEnabled"
        const val EXTRA_DANMAKU_CAN_ENABLE = "danmakuCanEnable"
        const val EXTRA_DANMAKU_DISPLAY = "danmakuDisplayAllowed"
        const val ENABLE_SEEK_BUTTONS = "enableSeekButtons"
        const val SEEK_BUTTON_DURATION = "seekButtonDuration"
        // Result extras read back in MainActivity.onActivityResult.
        const val RESULT_POSITION = "positionMs"
        const val RESULT_DURATION = "durationMs"
        const val RESULT_EP_INDEX = "episodeIndex"
        const val RESULT_PLAYBACK_ERROR = "playbackError"
        const val RESULT_SOURCE_LOOKUP_FAILED = "sourceLookupFailed"
        internal const val TAG = "TvPlayer"
        internal const val SEEK_MS = 10_000L
        internal const val AUTO_HIDE_MS = 4_000L
        internal const val HOLD_MS = 500L
        internal const val PAUSE_SHEET_MS = 20_000L // paused this long → show the pause sheet; 3 s felt instant
        internal const val SCRUB_HIDE_MS = 700L    // scrub preview lingers after the last press
        internal const val UP_NEXT_SECS = 12L      // "Up next" card lead time
        internal const val DEFAULT_ACCENT = 0xFFFF4D5E.toInt()
        internal const val GLASS_FILL = 0x33FFFFFF       // idle round button
        internal const val GLASS_STROKE = 0x2EFFFFFF
        internal const val POPOVER_FILL = 0xE61E1E24.toInt()
        internal const val ROW_FILL = 0x12FFFFFF
        internal const val ROW_SELECTED = 0x2EFFFFFF   // current choice (no checkmark)
        /** CloudStream-style chunk size — matches Dart [kEpisodeRangeChunk]. */
        internal const val EPISODE_RANGE_CHUNK = 50

        /** Foreground native player, so Dart can push late filler info. */
        @JvmStatic
        @Volatile
        var active: TvPlayerActivity? = null
    }

    // Aspect Ratio Stuffs
    internal val aspectRatios = listOf(
        Triple("Fit", R.drawable.ic_aspect_ratio_fit, AspectRatioFrameLayout.RESIZE_MODE_FIT),
        Triple("Fill", R.drawable.ic_aspect_ratio_fill, AspectRatioFrameLayout.RESIZE_MODE_FILL),
        Triple("Zoom", R.drawable.ic_aspect_ratio_zoom, AspectRatioFrameLayout.RESIZE_MODE_ZOOM),
    )

    internal var currentAspectRatio = 0

    internal var lastVideoRatio: Float? = null

    internal var player: ExoPlayer? = null

    /** Elapsed-realtime moment the remote's sleep timer pauses playback; 0 when no timed sleep is set. */
    internal var sleepEndsAt = 0L

    /** True when the remote asked to pause at the end of the current episode instead of autoplaying the next. */
    internal var sleepEndOfEpisode = false

    /** Pauses playback when the remote's sleep timer runs out. */
    internal val sleepRunnable = Runnable {
        sleepEndsAt = 0L
        player?.pause()
        userPaused = true
        reportTiming(playing = false)
    }

    internal var reported = false

    internal var accent = DEFAULT_ACCENT

    internal var currentIndex = 0

    internal var episodeCount = 1

    internal var episodeLabels: Array<String> = emptyArray()

    internal var episodeThumbs: Array<String> = emptyArray()

    // Pause-sheet info: from the launch extras, topped up later by setPauseInfo.
    internal var pauseSynopsis = ""

    internal var pauseYear = ""

    internal var pauseCast: List<String> = emptyList()

    internal var pauseInfoAsked = false

    internal var category = "sub"

    internal var availableCategories: List<String> = emptyList()

    internal var episodeSources: List<Map<String, Any?>> = emptyList() // mirrors for the Server picker

    internal var currentUrl: String? = null

    /** The playing source entry's own url (a torrent's magnet, not its local
     *  stream address), set only once that source actually starts loading. */
    internal var currentSourceUrl: String? = null

    /** The source map (episode payload or Server-picker mirror) now playing; read by the Info panel. */
    internal var currentSourceInfo: Map<String, Any?> = emptyMap()

    /** Provider that served the current episode (Dart `providerName`); shown in the Info panel. */
    internal var providerName = ""

    // Cached loadStream args so an online-searched subtitle can be added by
    // reloading the SAME stream at the current position (reuses loadStream, the
    // proven episode-switch path). Only the new search feature reads these.
    internal var currentHeaders: Map<String, String>? = null

    internal var currentMime: String? = null

    internal var currentDrmKid: String? = null

    internal var currentDrmKey: String? = null

    internal val currentSubs = mutableListOf<MediaItem.SubtitleConfiguration>()

    internal var subtitleApiKeySet = false

    internal var seekButtonsEnabled = true

    internal var seekButtonDurationMs = 10_000L

    internal val failedMirrors = mutableSetOf<String>()

    // Fresh links after an HTTP 403 are asked for at most once per episode/cut;
    // forbiddenSeen remembers a 403 on any mirror of this episode.
    internal var refreshedForbidden = false

    internal var forbiddenSeen = false

    // Active decoder mode. Starts as the user's pick (EXTRA_DECODER_MODE) and
    // switches to software once per URL after a decoder error, like the phone.
    internal var decoderMode = DECODER_MODE_HARDWARE_FIRST

    internal var swRetriedUrl: String? = null

    internal var switching = false // guards against overlapping episode switches

    internal var skipIntervals: List<TvSkipSegment> = emptyList()

    internal var skipsFetchedFor = -1 // episode index skips were fetched for

    internal var timingReportedFor = -1 // episode index Dart was told duration for

    internal var userPaused = false // true only after an explicit pause press

    internal var activeSkipEnd = -1L  // end of the interval currently offered

    internal lateinit var root: View

    internal lateinit var playerView: PlayerView

    internal lateinit var loading: View

    internal lateinit var startupArtwork: View

    internal lateinit var controls: View

    internal lateinit var timeBar: RoundedTimeBar

    internal lateinit var positionText: TextView

    internal lateinit var durationText: TextView

    internal lateinit var speedBadge: TextView

    internal lateinit var skipButton: android.widget.LinearLayout

    internal lateinit var skipIcon: ImageView

    internal lateinit var skipTitle: TextView

    internal lateinit var skipSub: TextView

    internal lateinit var buttonRow: View

    internal lateinit var btnEpisodes: ImageView

    internal lateinit var btnQuality: ImageView

    internal lateinit var btnSources: ImageView

    internal lateinit var btnAudioSubs: ImageView

    internal lateinit var btnNext: TextView

    internal lateinit var btnAspectRatio: TextView

    internal lateinit var btnMegaskip: TextView

    internal lateinit var btnSpeed: ImageView

    internal lateinit var btnMore: ImageView

    internal lateinit var btnInfo: ImageView

    internal lateinit var btnHint: TextView

    internal lateinit var actionRow: View

    internal lateinit var bottomBlock: View

    internal lateinit var pauseSheet: View

    internal lateinit var nextCard: android.widget.LinearLayout

    internal lateinit var nextIcon: ImageView

    internal lateinit var nextThumb: ImageView

    internal lateinit var nextTitle: TextView

    internal lateinit var nextSub: TextView

    internal var seekPreview: TvSeekPreview? = null

    internal val circleButtons by lazy { listOf(btnEpisodes, btnSources, btnQuality, btnAudioSubs, btnSpeed, btnInfo, btnMore) }

    // ±N s seek pills on the bottom row (Settings toggle + duration).
    internal lateinit var btnSeekBackward: TextView

    internal lateinit var btnSeekForward: TextView

    // MegaSkip jump size in seconds (read from the launch extras).
    internal var megaSkipSecs = 85

    // Whether the AniSkip "Skip intro/ending" pill may show (Settings toggle).
    internal var skipIntroEnabled = true

    // Jump past the OP/ED without a press (Settings toggles, both off by default).
    internal var autoSkipOp = false

    internal var autoSkipEd = false

    internal var autoSkipRecap = false

    // Auto-skip filler episodes on binge advance (Settings toggle).
    internal var autoSkipFiller = false

    // Per-index filler flags from Jikan (via Dart). Empty until launch / update.
    internal var fillerFlags: BooleanArray = BooleanArray(0)
    // Danmaku state from Dart (the gate authority). All default closed:
    // an older Dart caller that sends nothing keeps danmaku off.
    internal var danmakuEnabled = false
    internal var danmakuCanEnable = false
    internal var danmakuDisplayAllowed = false
    internal var danmakuToggleInFlight = false
    internal var danmakuOverlay: DanmakuOverlayView? = null

    // Interval starts already auto-skipped for the current episode, so seeking
    // back into an opening you meant to watch doesn't bounce you out again.
    internal val autoSkipped = HashSet<Long>()

    // Live subtitle size multiplier (seeded from prefs; changeable in-player).
    internal var subScale = 1f

    internal var subFg = android.graphics.Color.WHITE

    internal var subBgColor = android.graphics.Color.TRANSPARENT

    internal var subEdgeType = CaptionStyleCompat.EDGE_TYPE_OUTLINE

    internal var subFontPath: String? = null

    internal var subTypeface = android.graphics.Typeface.DEFAULT

    internal var subFontFamily = ""

    internal var subBgOpacity = 0f

    internal var subOutlineId = "outline"

    internal var subColorHex = "#FFFFFFFF"

    internal var subPositionPref = 95

    internal lateinit var fillerBadge: TextView

    internal lateinit var menuPanel: View

    internal lateinit var menuContent: android.widget.LinearLayout

    internal val avStack = ArrayDeque<TvAvPage>()

    internal var avMenuActive = false

    /**
     * Optimistic subtitle selection for the Settings UI. ExoPlayer's
     * [Tracks.Group.isTrackSelected] often lags one interaction behind when we
     * rebuild the menu, so the checkmark would land on the *previous* pick.
     * [textUiForcedOff] = Off; [textUiLabel] non-null = that track; both clear → trust Exo.
     */
    internal var textUiForcedOff = false

    internal var textUiLabel: String? = null

    internal var controlsVisible = false

    internal var focusZone = 0 // 0 = none (OK=play/pause, ◀▶=seek), 1 = top actions, 2 = bottom

    internal val rowFocused get() = focusZone != 0

    /** True while the user is dragging the time bar — blocks auto-hide + progress fight. */
    internal var scrubbing = false

    internal var speedEngaged = false

    internal var menuOpen = false

    internal var episodeRangeIndex = 0 // 50-ep chunk in the Episodes panel

    internal var menuOpener: View? = null // the row button that opened the panel

    // Land focus on the option the user last picked (else the current selection,
    // else the first row) when a menu (re)opens — not always the first row.
    internal var firstSelectedRow: View? = null

    internal var focusTarget: View? = null

    internal var lastFocusLabel: String? = null

    internal var speed = 1f

    internal var volumePercent = 100

    internal var loudness: android.media.audiofx.LoudnessEnhancer? = null

    // While seeking, the accumulating target position (−1 = not seeking). Lets a
    // burst of ◀▶ presses add up (and the bar/preview jump instantly) instead of
    // each press re-reading the not-yet-updated player position.
    internal var seekTarget = -1L

    internal val handler = Handler(Looper.getMainLooper())

    internal val startupTimeout = Runnable {
        if (!isFinishing && !isDestroyed && !switching) {
            player?.pause()
            recoverPlaybackError("ERROR_CODE_TIMEOUT", getString(R.string.phone_player_error_timeout))
        }
    }

    internal val hideRunnable = Runnable { hideControls() }

    internal val engage2x = Runnable { engageSpeed() }

    // The scrub preview + faded-out button row come back a moment after the last ◀▶.
    internal val endScrubUi = Runnable {
        if (scrubbing) return@Runnable
        seekPreview?.hide()
        actionRow.animate().alpha(1f).setDuration(140).start()
        updateHint(currentFocus?.takeIf { it in circleButtons })
    }

    internal val showPauseSheetRunnable = Runnable { showPauseSheet() }

    // Commit the accumulated seek once the user stops pressing (debounced), so a
    // fast burst becomes one seek instead of a storm.
    internal val commitSeek = Runnable {
        val t = seekTarget
        seekTarget = -1L
        if (t >= 0) {
            player?.seekTo(t)
            reportTiming(positionMs = t)
        }
    }

    internal var lastTrackingAt = 0L

    internal val ticker = object : Runnable {
        override fun run() { tickerRun(this) }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        onCreateBody(savedInstanceState)
    }

    /** Loads a resolved stream into the current player and starts it. Reused for
     *  the first episode and every switch. */
    // Live download speed on the startup loader: the app's received-bytes
    // counter, sampled once a second (same approach as the phone player).
    internal var lastRxBytes = -1L

    internal var lastRxAt = 0L

    internal val speedTick = object : Runnable {
        override fun run() {
            val view = startupArtwork.findViewById<TextView>(R.id.loading_speed)
            if (startupArtwork.visibility == View.VISIBLE) {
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
                handler.postDelayed(this, 1000)
            } else {
                view.visibility = View.GONE
            }
        }
    }

    /**
     * focusableInTouchMode + OnClickListener normally needs two taps on a
     * touchscreen (1st focuses, 2nd clicks). Consume the touch and on UP both
     * request focus (pill highlight) and performClick so one tap does both.
     * D-pad OK still goes through the normal click / key path.
     */
    internal fun View.bindSingleTapActivate(onActivate: () -> Unit) {
        isClickable = true
        isFocusable = true
        isFocusableInTouchMode = true
        setOnClickListener { onActivate() }
        setOnTouchListener { v, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> true
                MotionEvent.ACTION_CANCEL -> true
                MotionEvent.ACTION_UP -> {
                    if (event.x >= 0f && event.x < v.width &&
                        event.y >= 0f && event.y < v.height
                    ) {
                        v.requestFocus()
                        v.playSoundEffect(SoundEffectConstants.CLICK)
                        v.performClick()
                    }
                    true
                }
                else -> false
            }
        }
    }

    // ── Key handling ─────────────────────────────────────────────────────────
    /**
     * Media transport keys. Returns true when consumed. Toggle/stop fire
     * once per press (auto-repeat of a held play/pause must not flap
     * playback); seek keys repeat while held. Stop pauses and shows the
     * controls, never exits on a stray press.
     */
    private fun handleMediaTransport(event: KeyEvent): Boolean {
        val down = event.action == KeyEvent.ACTION_DOWN
        val firstDown = down && event.repeatCount == 0
        return when (event.keyCode) {
            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_HEADSETHOOK -> {
                if (firstDown) togglePlayPause()
                true
            }
            KeyEvent.KEYCODE_MEDIA_PLAY -> {
                if (down) { player?.play(); bumpControls() }
                true
            }
            KeyEvent.KEYCODE_MEDIA_PAUSE -> {
                if (down) { player?.pause(); bumpControls() }
                true
            }
            KeyEvent.KEYCODE_MEDIA_STOP -> {
                if (firstDown) { player?.pause(); showControls() }
                true
            }
            KeyEvent.KEYCODE_MEDIA_FAST_FORWARD -> {
                if (down) seekBy(SEEK_MS)
                true
            }
            KeyEvent.KEYCODE_MEDIA_REWIND -> {
                if (down) seekBy(-SEEK_MS)
                true
            }
            else -> false
        }
    }

    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        // Pause sheet up: Back dismisses it; any other key drops it and acts normally.
        if (pauseSheet.visibility == View.VISIBLE) {
            if (isBack(event.keyCode)) {
                if (event.action == KeyEvent.ACTION_UP) handleBack()
                return true
            }
            if (event.action == KeyEvent.ACTION_DOWN) {
                hidePauseSheet()
                showControls()
            }
        }
        // Options menu open → native focus drives the D-pad. Back closes the menu
        // RIGHT HERE (consuming it).
        if (menuOpen) {
            if (isBack(event.keyCode)) {
                if (event.action == KeyEvent.ACTION_UP) handleBack()
                return true
            }
            if (handleMediaTransport(event)) return true
            return super.dispatchKeyEvent(event)
        }
        // Skip pill focused: OK jumps past the interval; anything else leaves it
        // and is handled normally (so seeking/controls still work).
        if (skipButton.isFocused || nextCard.isFocused) {
            val a = event.action
            when (event.keyCode) {
                KeyEvent.KEYCODE_DPAD_CENTER, KeyEvent.KEYCODE_ENTER,
                KeyEvent.KEYCODE_NUMPAD_ENTER, KeyEvent.KEYCODE_BUTTON_A ->
                    return super.dispatchKeyEvent(event) // OK performs the skip
                KeyEvent.KEYCODE_BACK, KeyEvent.KEYCODE_ESCAPE -> {
                    if (a == KeyEvent.ACTION_UP) root.requestFocus()
                    return true
                }
                // Navigate OFF the pill (no focus-stealing): ▼ → button row,
                // ▲ → video, ◀ ▶ → seek. The pill stays reachable via ▼/▲ below.
                KeyEvent.KEYCODE_DPAD_DOWN -> { if (a == KeyEvent.ACTION_DOWN) enterZone(2); return true }
                KeyEvent.KEYCODE_DPAD_UP -> { if (a == KeyEvent.ACTION_DOWN) { focusZone = 0; root.requestFocus(); bumpControls() }; return true }
                KeyEvent.KEYCODE_DPAD_LEFT -> { if (a == KeyEvent.ACTION_DOWN) { focusZone = 0; root.requestFocus(); seekBy(-seekStep(event.repeatCount)) }; return true }
                KeyEvent.KEYCODE_DPAD_RIGHT -> { if (a == KeyEvent.ACTION_DOWN) { focusZone = 0; root.requestFocus(); seekBy(seekStep(event.repeatCount)) }; return true }
                else -> if (a == KeyEvent.ACTION_DOWN) root.requestFocus()
            }
        }
        val down = event.action == KeyEvent.ACTION_DOWN
        when (event.keyCode) {
            KeyEvent.KEYCODE_DPAD_CENTER,
            KeyEvent.KEYCODE_ENTER,
            KeyEvent.KEYCODE_NUMPAD_ENTER,
            KeyEvent.KEYCODE_BUTTON_A -> {
                if (rowFocused) return super.dispatchKeyEvent(event) // let the button fire
                if (down) {
                    if (event.repeatCount == 0) {
                        bumpControls()
                        handler.postDelayed(engage2x, HOLD_MS) // hold → 2×
                    }
                    return true
                }
                // ACTION_UP
                handler.removeCallbacks(engage2x)
                if (speedEngaged) disengageSpeed() else togglePlayPause()
                return true
            }

            KeyEvent.KEYCODE_DPAD_LEFT ->
                if (!rowFocused) { if (down) seekBy(-seekStep(event.repeatCount)); return true }

            KeyEvent.KEYCODE_DPAD_RIGHT ->
                if (!rowFocused) { if (down) seekBy(seekStep(event.repeatCount)); return true }

            // ▼ : video → Skip pill (if up) else bottom row · top row → video.
            KeyEvent.KEYCODE_DPAD_DOWN -> {
                if (down && focusZone == 0) {
                    if (skipButton.visibility == View.VISIBLE) skipButton.requestFocus()
                    else if (nextCard.visibility == View.VISIBLE) nextCard.requestFocus()
                    else enterZone(2)
                }
                return true
            }
            // ▲ : video → top row · bottom row → Skip pill (if up) else video.
            KeyEvent.KEYCODE_DPAD_UP -> {
                if (down) {
                    if (focusZone == 0) bumpControls()
                    else if (skipButton.visibility == View.VISIBLE) { focusZone = 0; skipButton.requestFocus() }
                    else if (nextCard.visibility == View.VISIBLE) { focusZone = 0; nextCard.requestFocus() }
                    else exitRow()
                }
                return true
            }

            KeyEvent.KEYCODE_MEDIA_PLAY_PAUSE, KeyEvent.KEYCODE_HEADSETHOOK,
            KeyEvent.KEYCODE_MEDIA_PLAY, KeyEvent.KEYCODE_MEDIA_PAUSE,
            KeyEvent.KEYCODE_MEDIA_STOP,
            KeyEvent.KEYCODE_MEDIA_FAST_FORWARD, KeyEvent.KEYCODE_MEDIA_REWIND ->
                if (handleMediaTransport(event)) return true

            // Back: handled HERE (the path proven on the tester's TV), consumed so
            // the framework never exits on its own. One press hides the controls —
            // whatever button is focused — by reading the ACTUAL view visibility;
            // with nothing on screen it exits.
            KeyEvent.KEYCODE_BACK, KeyEvent.KEYCODE_ESCAPE -> {
                if (event.action == KeyEvent.ACTION_UP) handleBack()
                return true
            }
        }
        return super.dispatchKeyEvent(event)
    }

    // Single source of truth for Back. The framework routes every Back press
    // here, so ALL of it is handled here — dispatchKeyEvent no longer intercepts
    // Back (its ACTION_UP gate lost the race to this callback on the tester's TV,
    // so Back exited even with a menu/controls open). Dismiss in priority order;
    // only the bare player (nothing on screen) actually exits.
    @Deprecated("Deprecated in Java")
    override fun onBackPressed() {
        // Legacy (< API 33) path; on Android 13+ the predictive-back callback runs
        // instead. Both funnel into handleBack().
        handleBack()
    }

    override fun onStop() {
        super.onStop()
        if (!isChangingConfigurations && !isFinishing) reportAndFinish()
        player?.pause()
    }

    override fun onDestroy() {
        if (active === this) active = null
        super.onDestroy()
        handler.removeCallbacksAndMessages(null)
        danmakuOverlay?.clearForSwitch()
        danmakuOverlay = null
        seekPreview?.close()
        seekPreview = null
        try { loudness?.release() } catch (_: Exception) {}
        loudness = null
        player?.release()
        player = null
    }

    // Backing-field access (::x.isInitialized) is class-only, so the
    // extracted extension functions go through these helpers.
    internal fun isBtnMegaskipInitialized() = ::btnMegaskip.isInitialized
    internal fun isBtnSpeedInitialized() = ::btnSpeed.isInitialized
    internal fun isSkipButtonInitialized() = ::skipButton.isInitialized
    internal fun isSkipTitleInitialized() = ::skipTitle.isInitialized
}

internal data class TvSkipSegment(val start: Long, val end: Long, val type: String)

/** Drill-in pages for the Audio & Subs Settings panel. */
internal enum class TvAvPage {
    ROOT, AUDIO, SUBS, CAPTION_STYLE, SIZE, COLOR, EDGE, BG, FONT, POS, VOLUME
}
