package com.hutatsu.app

import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.os.Bundle
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.TextView
import androidx.media3.common.C
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.VideoSize
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.ExoPlayer
import com.hutatsu.app.cast.CastManager

// Extracted from PhonePlayerActivity (god file ronde 5): extension functions
// on PhonePlayerActivity, same package. Pure mechanical move, no behavior change.

@UnstableApi
internal fun PhonePlayerActivity.onCreateBody(savedInstanceState: Bundle?) {
    controlLayout = PhonePlayerControlLayout.fromJson(intent.getStringExtra(PhonePlayerIntent.EXTRA_CONTROLS))
    megaSkipEnabled = intent.getBooleanExtra(PhonePlayerIntent.EXTRA_MEGA_SKIP, true)
    megaSkipSeconds = intent.getIntExtra(PhonePlayerIntent.EXTRA_MEGA_SKIP_SECONDS, 85).coerceIn(5, 180)
    keepScreenOn = intent.getBooleanExtra(PhonePlayerIntent.EXTRA_KEEP_SCREEN_ON, true)
    autoPipEnabled = intent.getBooleanExtra(PhonePlayerIntent.EXTRA_AUTO_PIP, false)
    inAppMiniPlayerEnabled = intent.getBooleanExtra(PhonePlayerIntent.EXTRA_IN_APP_MINI_PLAYER, true)
    pip.onControl = { control ->
        when (control) {
            PipController.PLAY_PAUSE -> togglePlay()
            PipController.REWIND -> player?.seekTo(((player?.currentPosition ?: 0L) - 10_000L).coerceAtLeast(0L))
            PipController.FORWARD -> player?.seekTo((player?.currentPosition ?: 0L) + 10_000L)
        }
    }
    pip.autoEnter = autoPipEnabled
    pip.register()
    sessionId = intent.getLongExtra(PhonePlayerIntent.EXTRA_SESSION, 0L)
    playerOrientation = when (intent.getStringExtra(PhonePlayerIntent.EXTRA_ORIENTATION)) {
        "portrait" -> "portrait"
        "system" -> "system"
        else -> "landscape"
    }
    watchPage = playerOrientation == "portrait" ||
        (playerOrientation == "system" &&
            resources.configuration.orientation == Configuration.ORIENTATION_PORTRAIT)
    categories = intent.getStringArrayExtra(PhonePlayerIntent.EXTRA_CATEGORIES)?.toList() ?: emptyList()
    currentCategory = intent.getStringExtra(PhonePlayerIntent.EXTRA_CATEGORY) ?: "sub"
    pendingDesc = intent.getStringExtra(PhonePlayerIntent.EXTRA_SHOW_DESC)
    // Set before inflation so the activity starts in the selected phone orientation.
    requestedOrientation = when (playerOrientation) {
        "portrait" -> ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        "system" -> ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
        // Both landscape sides; plain LANDSCAPE pins one side only.
        else -> ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
    }
    if (playerOrientation == "system") {
        // The observer only reports a turn once the phone is clearly upright
        // or clearly on its side (dead zone between), so a small tilt never
        // flips the player. Hold the settled posture until the next turn.
        orientationObserver = PhoneOrientationObserver(this) {
            if (portraitFullscreen) return@PhoneOrientationObserver
            requestedOrientation = if (it == Configuration.ORIENTATION_LANDSCAPE)
                ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
            else ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        }
    }
    if (keepScreenOn) {
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    } else {
        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    }
    goImmersive()

    val url = intent.getStringExtra(PhonePlayerIntent.EXTRA_URL).orEmpty()

    setContentView(R.layout.phone_player)
    playerView = findViewById(R.id.player_view)
    playerView.keepSubtitlesInViewport()
    fun label(color: Int) = TextView(this).apply {
        gravity = Gravity.CENTER
        minHeight = dp(44)
        setPadding(dp(14), 0, dp(14), 0)
        textSize = 13f
        setTextColor(color)
        importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_NO
    }
    segmentLabel = label(android.graphics.Color.WHITE)
    segmentFill = label(android.graphics.Color.BLACK).apply {
        setBackgroundColor(android.graphics.Color.WHITE)
        addOnLayoutChangeListener { _, _, _, _, _, _, _, _, _ -> updateSegmentFill() }
    }
    segmentButton = FrameLayout(this).apply {
        visibility = View.GONE
        background = android.graphics.drawable.GradientDrawable().apply {
            setColor(0xC2000000.toInt())
            cornerRadius = dp(22).toFloat()
        }
        clipToOutline = true
        isFocusable = true
        addView(segmentLabel, FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT,
        ))
        addView(segmentFill, FrameLayout.LayoutParams(
            ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT,
        ))
        setOnClickListener {
            val segment = activeSegment ?: return@setOnClickListener
            autoSkipped.add(segment.start)
            player?.seekTo(segment.end)
            updateSegmentButton(null)
        }
    }
    val stage = findViewById<FrameLayout>(R.id.player_root)
    parentalGuide = ParentalGuideOverlay(this)
    stage.addView(parentalGuide, stage.indexOfChild(findViewById<View>(R.id.loading)), FrameLayout.LayoutParams(
        ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT,
    ).apply {
        gravity = Gravity.TOP or Gravity.START
    })
    applyGuideMargins()
    stage.addView(segmentButton, stage.indexOfChild(findViewById<View>(R.id.loading)), FrameLayout.LayoutParams(
        ViewGroup.LayoutParams.WRAP_CONTENT, ViewGroup.LayoutParams.WRAP_CONTENT,
        Gravity.BOTTOM or Gravity.END,
    ).apply {
        marginEnd = dp(16)
        bottomMargin = dp(56)
    })
    initNextUpCard(stage)
    loading = findViewById(R.id.loading)
    loadingOverlay = findViewById(R.id.loading_overlay)
    loadingBackdrop = findViewById(R.id.loading_backdrop)
    loadingTitle = findViewById(R.id.loading_title)
    loadingEpisode = findViewById(R.id.loading_episode)
    // The loader carries only the logo / show name + status; the episode line
    // ("Episode 1 · S1 · E1") stays off it. Text is still set, just never shown.
    loadingEpisode.visibility = View.GONE
    loadingStatus = findViewById(R.id.loading_status)
    loadingSpeed = findViewById(R.id.loading_speed)
    loadingActions = findViewById(R.id.loading_actions)
    findViewById<View>(R.id.btn_loading_retry).setOnClickListener {
        switching = false
        loadEpisode(currentIndex)
    }
    findViewById<View>(R.id.btn_loading_back).setOnClickListener { finish() }
    loadingTitle.text = intent.getStringExtra(PhonePlayerIntent.EXTRA_TITLE) ?: ""
    loadingEpisode.text = intent.getStringExtra(PhonePlayerIntent.EXTRA_EP_LABEL) ?: ""
    loadingTitlePulse = findViewById(R.id.loading_title_pulse)
    val loadingLogoUrl = intent.getStringExtra("loadingLogo")
    loadingTitlePulse.startPulse()
    val artworkHeaders = PhonePlayerIntent.headersFromArray(
        intent.getStringArrayExtra("loadingArtworkHeaders"),
    ).orEmpty()
    loadingBackdrop.loadPlaybackArtwork(
        intent.getStringExtra("loadingArtwork"),
        artworkHeaders,
    )
    val logo = findViewById<android.widget.ImageView>(R.id.loading_logo)
    logo.loadPlaybackArtwork(loadingLogoUrl) {
        if (loadingOverlay.visibility != View.VISIBLE || loadingActions.visibility == View.VISIBLE) return@loadPlaybackArtwork
        logo.contentDescription = loadingTitle.text
        logo.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES
        logo.visibility = View.VISIBLE
        loadingTitle.visibility = View.GONE
    }
    controls = findViewById(R.id.controls)
    // No horizontal cutout inset on the controls, same as the mpv player.
    // The camera sits mid-edge, well clear of the top and bottom bars, and
    // honouring its inset only shunted the whole control set sideways: a
    // wide gap on the camera side, a thin one opposite, and the play button
    // off the screen centre. The shadows and the controls now both run
    // edge to edge with equal margins.
    quickActions = findViewById(R.id.quick_actions)
    btnPlay = findViewById(R.id.btn_play)
    seek = findViewById(R.id.seek)
    timeText = findViewById(R.id.time_chip)
    timeText.setOnClickListener {
        showRemaining = !showRemaining
        player?.let { p -> if (p.duration > 0) timeText.text = timeLabel(p.currentPosition, p.duration) }
        bumpControls()
    }
    titleText = findViewById(R.id.title)
    episodeText = findViewById(R.id.episode_label)
    isMovie = intent.getBooleanExtra(PhonePlayerIntent.EXTRA_IS_MOVIE, false)

    titleText.text = intent.getStringExtra(PhonePlayerIntent.EXTRA_TITLE) ?: ""
    episodeText.text = if (isMovie) "" else (intent.getStringExtra(PhonePlayerIntent.EXTRA_EP_LABEL) ?: "")
    episodeText.visibility = if (isMovie) View.GONE else View.VISIBLE
    currentIndex = intent.getIntExtra(PhonePlayerIntent.EXTRA_START_INDEX, 0)
    loadedEpisodeIndex = currentIndex
    episodeCount = intent.getIntExtra(PhonePlayerIntent.EXTRA_EP_COUNT, 1)
    episodeLabels = intent.getStringArrayExtra(PhonePlayerIntent.EXTRA_EP_LABELS) ?: emptyArray()
    autoplayNext = intent.getBooleanExtra(PhonePlayerIntent.EXTRA_AUTOPLAY_NEXT, true)
    showNextPopup = intent.getBooleanExtra(PhonePlayerIntent.EXTRA_SHOW_NEXT_POPUP, true)
    nextCountdownSecs = intent.getIntExtra(PhonePlayerIntent.EXTRA_NEXT_COUNTDOWN_SECS, 6).coerceIn(3, 30)
    episodeThumbs = intent.getStringArrayExtra(PhonePlayerIntent.EXTRA_EP_THUMBS) ?: emptyArray()
    coverUrl = intent.getStringExtra(PhonePlayerIntent.EXTRA_COVER).orEmpty()
    episodeNumbers = intent.getIntArrayExtra(PhonePlayerIntent.EXTRA_EP_NUMBERS) ?: IntArray(0)
    episodeCleanTitles = intent.getStringArrayExtra(PhonePlayerIntent.EXTRA_EP_CLEAN_TITLES) ?: emptyArray()
    nextUpTheme = PhoneNextUpTheme.fromIntent(
        intent,
        intent.getIntExtra(PhonePlayerIntent.EXTRA_ACCENT, getColor(R.color.phone_player_accent)),
    )
    nextUpStrings = PhoneNextUpStrings.fromIntent(intent)
    nextUpImages = PhoneWatchImages(
        this,
        PhonePlayerIntent.headersFromArray(intent.getStringArrayExtra(PhonePlayerIntent.EXTRA_COVER_HEADERS)),
    )
    styleNextUpCard()
    ambientEnabled = intent.getBooleanExtra(PhonePlayerIntent.EXTRA_AMBIENT_ENABLED, true)
    seekMs = (intent.getIntExtra(PhonePlayerIntent.EXTRA_SEEK_SECONDS, 10) * 1000L)
        .coerceAtLeast(1_000L)
    subtitlePreference = intent.getStringExtra(PhonePlayerIntent.EXTRA_SUB_PREFERENCE).orEmpty()
    subtitleScale = intent.getFloatExtra(PhonePlayerIntent.EXTRA_SUB_SCALE, 1f)
    subtitlePosition = intent.getIntExtra(PhonePlayerIntent.EXTRA_SUB_POSITION, 95)
    subtitleBackground = intent.getIntExtra(
        PhonePlayerIntent.EXTRA_SUB_BG_COLOR, android.graphics.Color.TRANSPARENT,
    )
    subtitleForeground = intent.getIntExtra(PhonePlayerIntent.EXTRA_SUB_FG, android.graphics.Color.WHITE)
    subtitleOutlineType = intent.getStringExtra(PhonePlayerIntent.EXTRA_SUB_OUTLINE_TYPE) ?: "soft"
    subtitleOutlineWidth = intent.getFloatExtra(PhonePlayerIntent.EXTRA_SUB_OUTLINE_WIDTH, 2f)
    subtitleEdgeColor = intent.getIntExtra(PhonePlayerIntent.EXTRA_SUB_EDGE_COLOR, android.graphics.Color.BLACK)
    updateSubtitleFont(intent.getStringExtra(PhonePlayerIntent.EXTRA_SUB_FONT))

    bindWatchInfo()
    updateOrientationLayout()

    findViewById<View>(R.id.btn_back).setOnClickListener {
        if (pendingHostFront != null) return@setOnClickListener
        if (!showWatchPage() && !minimizeWithMorph()) finish()
    }
    btnPlay.setOnClickListener { togglePlay() }
    findViewById<View>(R.id.btn_previous).setOnClickListener {
        bumpControls()
        if (currentIndex > 0) loadEpisode(currentIndex - 1)
    }
    findViewById<View>(R.id.btn_next).setOnClickListener {
        bumpControls()
        onNextTapped()
    }
    findViewById<View>(R.id.btn_more).setOnClickListener {
        bumpControls()
        showMoreMenu(fullList = true)
    }
    // The XML inflates the two-row actions; the portrait mini-card swaps
    // in its single-row variant before anything binds to it.
    if (isPortraitCard()) inflateQuickActions() else bindQuickActions()
    val cast = CastManager(this)
    castManager = cast
    castSupported = runCatching { cast.init() }.getOrDefault(false)
    if (!isPortraitCard()) applyFullscreenControls()
    updateEpisodeNavigation()

    seekPreview = PhoneSeekPreview(stage, seek)
    seek.setOnSeekBarChangeListener(object : android.widget.SeekBar.OnSeekBarChangeListener {
        override fun onProgressChanged(sb: android.widget.SeekBar, value: Int, fromUser: Boolean) {
            if (!fromUser) return
            val d = player?.duration ?: 0L
            if (d > 0) {
                val pos = d * value / 1000
                timeText.text = timeLabel(pos, d)
                sb.contentDescription = getString(R.string.phone_player_desc_seek) + ", " + fmt(pos) + " of " + fmt(d)
                if (scrubbing) seekPreview.show(pos, fmt(pos))
            }
        }

        override fun onStartTrackingTouch(sb: android.widget.SeekBar) {
            scrubbing = true
            // Cancel the auto-hide: a slow scrub must not lose the bar.
            restoreControls()
            handler.removeCallbacks(hideRunnable)
            val duration = player?.duration ?: 0L
            if (duration > 0) {
                val position = duration * sb.progress / 1000
                seekPreview.show(position, fmt(position))
            }
        }

        override fun onStopTrackingTouch(sb: android.widget.SeekBar) {
            scrubbing = false
            seekPreview.hide()
            val d = player?.duration ?: 0L
            if (d > 0) player?.seekTo(d * sb.progress / 1000)
            bumpControls()
        }
    })

    val taps = android.view.GestureDetector(
        this,
        object : android.view.GestureDetector.SimpleOnGestureListener() {
            override fun onLongPress(e: MotionEvent) {
                if (controlsLocked || gestureMode != 0 || pinchActive ||
                    !intent.getBooleanExtra(PhonePlayerIntent.EXTRA_HOLD_SPEED, true)
                ) return
                val p = player ?: return
                if (!p.playWhenReady) return
                val previous = p.playbackParameters
                speedBeforeHold = previous
                p.playbackParameters = PlaybackParameters(2f, previous.pitch)
                holdSpeedBadge.visibility = View.VISIBLE
            }

            override fun onSingleTapConfirmed(e: android.view.MotionEvent): Boolean {
                if (controls.visibility == View.VISIBLE) hideControls() else showControls()
                return true
            }

            override fun onDoubleTap(e: android.view.MotionEvent): Boolean {
                // Left third back, right third forward; the middle is the
                // play button's territory and is left alone.
                val third = playerView.width / 3f
                when {
                    e.x < third -> {
                        seekBy(-seekMs)
                        flashSeekLabel(-1)
                    }
                    e.x > third * 2 -> {
                        seekBy(seekMs)
                        flashSeekLabel(1)
                    }
                    else -> togglePlay()
                }
                return true
            }
        },
    )
    createGestureOverlays()
    findViewById<View>(R.id.player_root).setOnTouchListener { v, ev ->
        if (controlsLocked) {
            if (ev.actionMasked == MotionEvent.ACTION_UP) {
                setUnlockHintVisible(unlockControl?.visibility != View.VISIBLE)
            }
        } else handlePlayerTouch(v, ev, taps)
        true
    }

    showControls()
    // onResume (always called right after onCreate) starts the ticker;
    // starting it here too would double-post it.

    playerView.useController = false
    PhonePlayerActivity.active = this

    defaultDecoderMode = initialDecoderMode()
    val exo = createPlayer(defaultDecoderMode)
    player = exo
    handler.postDelayed(speedTick, 1000)
    playerView.player = exo
    playerView.subtitleView?.apply {
        // Styles stay on so the outline spans survive; our cues carry only
        // plain text plus those spans, so nothing from the file leaks in.
        setApplyEmbeddedStyles(true)
        setApplyEmbeddedFontSizes(false)
    }
    applySubtitleStyle()
    exo.playbackParameters =
        PlaybackParameters(intent.getFloatExtra(PhonePlayerIntent.EXTRA_SPEED, 1f))

    if (url.isEmpty()) {
        // No pre-resolved stream: the loading screen is already up and the
        // first resolve happens over the channel, like an episode switch.
        loadEpisode(currentIndex)
    } else {
        setLoadingStatus(getString(R.string.phone_player_status_starting))
        loadStream(
            url = url,
            headers = PhonePlayerIntent.headersFromArray(
                intent.getStringArrayExtra(PhonePlayerIntent.EXTRA_HEADERS),
            ),
            subs = subtitlesFromIntent(),
            mime = intent.getStringExtra(PhonePlayerIntent.EXTRA_MIME),
            positionMs = intent.getLongExtra(PhonePlayerIntent.EXTRA_POSITION, 0L),
            drmKid = intent.getStringExtra(PhonePlayerIntent.EXTRA_DRM_KID),
            drmKey = intent.getStringExtra(PhonePlayerIntent.EXTRA_DRM_KEY),
        )
    }
}

@UnstableApi
internal fun PhonePlayerActivity.createPlayer(mode: String): ExoPlayer {
    val exo = ExoPlayer.Builder(this, renderersFactory(mode))
        .setLoadControl(
            BufferPresets.loadControl(
                intent.getIntExtra(PhonePlayerIntent.EXTRA_BUF_MIN_MS, 0),
                intent.getIntExtra(PhonePlayerIntent.EXTRA_BUF_MAX_MS, 0),
                intent.getIntExtra(PhonePlayerIntent.EXTRA_BUF_BYTES, 0),
                intent.getIntExtra(PhonePlayerIntent.EXTRA_BUF_BACK_MS, 0),
                maxHeapBytes = Runtime.getRuntime().maxMemory(),
                startBufferMs = intent.getIntExtra(PhonePlayerIntent.EXTRA_BUF_START_MS, 0),
                rebufferMs = intent.getIntExtra(PhonePlayerIntent.EXTRA_BUF_REBUFFER_MS, 0),
            ),
        )
        .build()
    exo.addListener(object : Player.Listener {
        override fun onRenderedFirstFrame() {
            playbackStarted = true
            sendDiscordPresence()
            PhonePlayerBridge.channel?.invokeMethod(
                "playbackStarted",
                mapOf(
                    "index" to currentIndex,
                    "sessionId" to sessionId,
                    "docked" to (docked && dockView != null),
                ),
            )
            hideLoading()
            showParentalGuide()
        }

        // Force cues onto the user's vertical Position (0=top … 100=bottom).
        // Bottom padding alone can't do this: most VTT/SRT cues set their
        // own line and ignore it. Same helper the TV player uses.
        override fun onEvents(source: Player, events: Player.Events) {
            // PlayerView writes the raw cues in onCues, including after a
            // seek. Apply styling after all individual callbacks finish.
            if (player === source && events.contains(Player.EVENT_CUES)) {
                renderSubtitleCues(source.currentCues.cues)
            }
        }

        override fun onPlaybackStateChanged(state: Int) {
            NextEpisodePrecache.setYield(state == Player.STATE_BUFFERING)
            // Natural end: report it so the episode counts as watched even
            // when the stream never told us its length.
            if (state == Player.STATE_ENDED) sendProgress()
            syncPlayIcon()
            sendDiscordPresence()
            updateKeepScreenOn()
            setBuffering(
                state == Player.STATE_BUFFERING &&
                    loadingOverlay.visibility != View.VISIBLE,
            )
            if (state == Player.STATE_READY) {
                playbackError = false
            }
            // "End of episode" sleep timer stops here instead of moving on.
            if (state == Player.STATE_ENDED && sleepEndOfEpisode) {
                fireSleepTimer()
            } else if (state == Player.STATE_ENDED &&
                autoplayNext &&
                !switching &&
                currentIndex + 1 < episodeCount
            ) {
                loadEpisode(currentIndex + 1)
            }
        }

        override fun onPlayWhenReadyChanged(playWhenReady: Boolean, reason: Int) {
            syncPlayIcon()
            sendDiscordPresence()
        }

        override fun onPositionDiscontinuity(oldPosition: Player.PositionInfo, newPosition: Player.PositionInfo, reason: Int) {
            sendDiscordPresence()
        }

        override fun onTracksChanged(tracks: Tracks) {
            val pending = pendingAddonSubtitleId
            if (pending != null) {
                for (group in tracks.groups.filter { it.type == C.TRACK_TYPE_TEXT }) {
                    for (index in 0 until group.length) {
                        if (group.getTrackFormat(index).id == pending) {
                            pendingAddonSubtitleId = null
                            selectTextTrack(TrackSelectionOverride(group.mediaTrackGroup, index))
                            return
                        }
                    }
                }
                return
            }
            applySubtitlePreference(tracks)
        }

        override fun onPlayerError(error: PlaybackException) {
            if (player !== exo) return
            if (mode != "sw" &&
                error.errorCode in PlaybackException.ERROR_CODE_DECODER_INIT_FAILED..
                    PlaybackException.ERROR_CODE_DECODING_FORMAT_UNSUPPORTED &&
                !switching && !failoverInFlight && !engineFallbackRequested
            ) {
                val item = exo.currentMediaItem
                handler.post {
                    if (player !== exo || !uiAlive()) return@post
                    if (exo.currentMediaItem !== item) return@post
                    if (switchDecoder("sw")) {
                        toast(getString(R.string.phone_player_decoder_fallback))
                    } else {
                        playbackError = true
                        setBuffering(false)
                        failover()
                    }
                }
                return
            }
            playbackError = true
            setBuffering(false)
            val forbidden = generateSequence<Throwable>(error) { it.cause }
                .filterIsInstance<androidx.media3.datasource.HttpDataSource.InvalidResponseCodeException>()
                .any { it.responseCode == 403 }
            failover(forbidden)
        }

        override fun onIsPlayingChanged(isPlaying: Boolean) {
            sendDiscordPresence()
            updateKeepScreenOn()
            syncPlayIcon()
            updateDockPip()
            if (docked) PhonePlayerBridge.channel?.invokeMethod(
                "dockPlayingChanged", mapOf("sessionId" to sessionId, "playing" to isPlaying),
            )
            bumpControls()
            pip.setState(isPlaying, player?.videoSize?.width ?: 0, player?.videoSize?.height ?: 0)
        }

        override fun onVideoSizeChanged(videoSize: VideoSize) {
            updateDockPip()
            pip.setState(player?.isPlaying == true, videoSize.width, videoSize.height)
        }
    })

    return exo
}
