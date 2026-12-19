package com.hutatsu.app

import android.app.Activity
import android.content.Intent
import android.os.Bundle
import android.util.Log
import android.view.View
import android.view.WindowManager
import android.widget.ImageView
import android.widget.TextView
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.PlaybackException
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.VideoSize
import androidx.media3.common.text.CueGroup
import androidx.media3.common.util.UnstableApi
import androidx.media3.exoplayer.DefaultRenderersFactory
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.RenderersFactory
import androidx.media3.ui.CaptionStyleCompat
import io.github.anilbeesetti.nextlib.media3ext.ffdecoder.NextRenderersFactory

// Extracted from TvPlayerActivity (god file ronde 5): extension functions
// on TvPlayerActivity, same package. Pure mechanical move, no behavior change.

@UnstableApi
internal fun TvPlayerActivity.onCreateBody(savedInstanceState: Bundle?) {
    window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
    goImmersive()

    val url = intent.getStringExtra(TvPlayerActivity.EXTRA_URL)
    if (url.isNullOrEmpty() && !intent.getBooleanExtra(TvPlayerActivity.EXTRA_RESOLVE_ON_OPEN, false)) { finish(); return }
    accent = intent.getIntExtra(TvPlayerActivity.EXTRA_ACCENT, TvPlayerActivity.DEFAULT_ACCENT)
    episodeCount = intent.getIntExtra(TvPlayerActivity.EXTRA_EP_COUNT, 1)
    currentIndex = intent.getIntExtra(TvPlayerActivity.EXTRA_START_INDEX, 0)
    episodeLabels = intent.getStringArrayExtra(TvPlayerActivity.EXTRA_EP_LABELS) ?: emptyArray()
    episodeThumbs = intent.getStringArrayExtra(TvPlayerActivity.EXTRA_EP_THUMBS) ?: emptyArray()
    pauseSynopsis = intent.getStringExtra(TvPlayerActivity.EXTRA_SYNOPSIS).orEmpty()
    pauseYear = intent.getStringExtra(TvPlayerActivity.EXTRA_YEAR).orEmpty()
    pauseCast = intent.getStringArrayExtra(TvPlayerActivity.EXTRA_CAST)?.toList().orEmpty()
    category = intent.getStringExtra(TvPlayerActivity.EXTRA_CATEGORY) ?: "sub"
    availableCategories = intent.getStringArrayExtra(TvPlayerActivity.EXTRA_AVAIL_CATS)?.toList() ?: emptyList()
    skipIntroEnabled = intent.getBooleanExtra(TvPlayerActivity.EXTRA_SKIP_INTRO, true)
    autoSkipOp = intent.getBooleanExtra(TvPlayerActivity.EXTRA_AUTO_SKIP_OP, false)
    autoSkipEd = intent.getBooleanExtra(TvPlayerActivity.EXTRA_AUTO_SKIP_ED, false)
    autoSkipRecap = intent.getBooleanExtra(TvPlayerActivity.EXTRA_AUTO_SKIP_RECAP, false)
    autoSkipFiller = intent.getBooleanExtra(TvPlayerActivity.EXTRA_AUTO_SKIP_FILLER, false)
    fillerFlags = intent.getBooleanArrayExtra(TvPlayerActivity.EXTRA_FILLER_FLAGS) ?: BooleanArray(0)
    danmakuEnabled = intent.getBooleanExtra(TvPlayerActivity.EXTRA_DANMAKU_ENABLED, false)
    danmakuCanEnable = intent.getBooleanExtra(TvPlayerActivity.EXTRA_DANMAKU_CAN_ENABLE, false)
    danmakuDisplayAllowed = intent.getBooleanExtra(TvPlayerActivity.EXTRA_DANMAKU_DISPLAY, false)
    seekButtonsEnabled = intent.getBooleanExtra(TvPlayerActivity.ENABLE_SEEK_BUTTONS, true)
    seekButtonDurationMs = intent.getLongExtra(TvPlayerActivity.SEEK_BUTTON_DURATION, 10L) * 1000L
        .coerceAtLeast(1_000L)
    subScale = intent.getFloatExtra(TvPlayerActivity.EXTRA_SUB_SCALE, 1f)
    subFg = intent.getIntExtra(TvPlayerActivity.EXTRA_SUB_FG, android.graphics.Color.WHITE)
    subBgColor = intent.getIntExtra(TvPlayerActivity.EXTRA_SUB_BG_COLOR, android.graphics.Color.TRANSPARENT)
    subEdgeType = intent.getIntExtra(
        TvPlayerActivity.EXTRA_SUB_EDGE_TYPE,
        if (intent.getBooleanExtra(TvPlayerActivity.EXTRA_SUB_EDGE, true)) {
            CaptionStyleCompat.EDGE_TYPE_OUTLINE
        } else {
            CaptionStyleCompat.EDGE_TYPE_NONE
        },
    )
    subOutlineId = intent.getStringExtra(TvPlayerActivity.EXTRA_SUB_OUTLINE_TYPE) ?: when (subEdgeType) {
        CaptionStyleCompat.EDGE_TYPE_NONE -> "none"
        CaptionStyleCompat.EDGE_TYPE_DROP_SHADOW -> "shadow"
        CaptionStyleCompat.EDGE_TYPE_RAISED -> "raised"
        CaptionStyleCompat.EDGE_TYPE_DEPRESSED -> "depressed"
        else -> "outline"
    }
    subPositionPref = intent.getIntExtra(TvPlayerActivity.EXTRA_SUB_POS_PREF, 95).coerceIn(0, 100)
    subBgOpacity = intent.getFloatExtra(TvPlayerActivity.EXTRA_SUB_BG_OPACITY, ((subBgColor ushr 24) and 0xFF) / 255f)
    subColorHex = intent.getStringExtra(TvPlayerActivity.EXTRA_SUB_COLOR_HEX) ?: "#FFFFFFFF"
    subFontPath = intent.getStringExtra(TvPlayerActivity.EXTRA_SUB_FONT)
    subFontFamily = intent.getStringExtra(TvPlayerActivity.EXTRA_SUB_FONT_FAMILY) ?: ""
    subtitleApiKeySet = intent.getBooleanExtra(TvPlayerActivity.EXTRA_SUB_HAS_KEY, false)

    setContentView(R.layout.tv_player)
    bindViews()
    installDanmakuOverlay()
    installStartupArtwork()
    styleControls()
    TvPlayerActivity.active = this
    // Android 13+ (the tester's Bravia) routes Back through the predictive-back
    // dispatcher — the app opts in app-wide via enableOnBackInvokedCallback=true
    // — which finishes this Activity WITHOUT ever calling dispatchKeyEvent or
    // onBackPressed. Register a callback so Back runs our own hierarchy
    // (close menu → hide controls → exit) instead of blindly exiting.
    if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.TIRAMISU) {
        onBackInvokedDispatcher.registerOnBackInvokedCallback(
            android.window.OnBackInvokedDispatcher.PRIORITY_DEFAULT,
            android.window.OnBackInvokedCallback { handleBack() },
        )
    }
    updateEpisodeUi()

    playerView.useController = false
    // keepScreenOn is managed by syncKeepScreenOn() — on while playing or
    // buffering, released on pause — not pinned on for the whole session.

    // Apply saved defaults: playback speed, volume boost, subtitle style
    // (createPlayer applies them to every player it builds).
    speed = intent.getFloatExtra(TvPlayerActivity.EXTRA_SPEED, 1f)
    volumePercent = intent.getIntExtra(TvPlayerActivity.EXTRA_VOLUME, 100)
    decoderMode = startDecoderMode()
    createPlayer(decoderMode)

    playerView.addOnLayoutChangeListener { _, left, top, right, bottom, oldLeft, oldTop, oldRight, oldBottom ->
        if (right - left != oldRight - oldLeft || bottom - top != oldBottom - oldTop) {
            updateAspectRatioButtonVisibility()
            player?.currentCues?.let { playerView.subtitleView?.setCues(repositionCues(it.cues)) }
        }
    }

    if (url.isNullOrEmpty()) {
        loadEpisode(currentIndex, opening = true)
    } else {
        loadStream(
            url,
            headersFromIntent(),
            subtitleConfigs(),
            intent.getStringExtra(TvPlayerActivity.EXTRA_MIME),
            intent.getLongExtra(TvPlayerActivity.EXTRA_POSITION, 0L),
            intent.getStringExtra(TvPlayerActivity.EXTRA_DRM_KID),
            intent.getStringExtra(TvPlayerActivity.EXTRA_DRM_KEY),
        )
        fetchSources()
        danmakuOverlay?.setEpisode(currentIndex)
        requestDanmakuItems()
    }

    handler.post(ticker)
    bumpControls()
}

@UnstableApi
internal fun TvPlayerActivity.startDecoderMode(): Int =
    intent.getIntExtra(TvPlayerActivity.EXTRA_DECODER_MODE, TvPlayerActivity.DECODER_MODE_HARDWARE_FIRST)

/**
 * Builds a player for [mode], makes it the active one and attaches it to
 * [playerView]. Every listener callback ignores events from a player that
 * has since been replaced (software-decoder retry).
 */
@UnstableApi
internal fun TvPlayerActivity.createPlayer(mode: Int): ExoPlayer {
    val exo = ExoPlayer.Builder(this, renderersFactory(mode))
        .setLoadControl(loadControl())
        .build()
    player = exo
    playerView.player = exo

    exo.playbackParameters = PlaybackParameters(speed)
    applyVolume(volumePercent)
    applySubtitleStyleLive()

    exo.addListener(object : Player.Listener {
        override fun onVideoSizeChanged(videoSize: VideoSize) {
            if (player !== exo) return
            lastVideoRatio = (videoSize.width * videoSize.pixelWidthHeightRatio) / videoSize.height
            updateAspectRatioButtonVisibility()
        }

        override fun onRenderedFirstFrame() {
            if (player !== exo) return
            handler.removeCallbacks(startupTimeout)
            dismissStartupArtwork()
            Log.i(TvPlayerActivity.TAG, "onRenderedFirstFrame — native surface is showing video")
        }
        override fun onPlayerError(error: PlaybackException) {
            if (player !== exo) return
            Log.e(TvPlayerActivity.TAG, "onPlayerError: ${error.errorCodeName} — ${error.message}", error)
            handler.removeCallbacks(startupTimeout)
            if (switching) return
            val failedUrl = currentUrl
            if (PlaybackErrors.shouldRetryInSoftware(
                    error.errorCode, decoderMode, switching, swRetriedUrl, failedUrl,
                )
            ) {
                swRetriedUrl = failedUrl
                handler.post {
                    if (player !== exo || isFinishing || isDestroyed) return@post
                    if (switching || currentUrl != failedUrl) return@post
                    retryInSoftware()
                }
                return
            }
            recoverPlaybackError(
                error.errorCodeName, error.message, PlaybackErrors.isForbidden(error),
            )
        }
        override fun onIsPlayingChanged(isPlaying: Boolean) {
            if (player !== exo) return
            syncKeepScreenOn()
            updatePlayPauseIcon()
            // Keep the controls (and the pause glyph) on screen while paused so
            // it's obvious playback is stopped; resume re-arms the auto-hide.
            if (isPlaying) bumpControls() else { showControls(); cancelAutoHide() }
        }
        override fun onPlaybackStateChanged(state: Int) {
            if (player !== exo) return
            syncKeepScreenOn()
            updatePlayPauseIcon()
            if (state == Player.STATE_READY &&
                !exo.currentTracks.containsType(C.TRACK_TYPE_VIDEO) &&
                exo.currentTracks.containsType(C.TRACK_TYPE_AUDIO)
            ) {
                handler.removeCallbacks(startupTimeout)
                dismissStartupArtwork()
            }
            if (!switching) {
                loading.visibility =
                    if (state == Player.STATE_BUFFERING && startupArtwork.visibility != View.VISIBLE) View.VISIBLE else View.GONE
            }
            // Duration is known once ready → fetch AniSkip for this episode.
            if (state == Player.STATE_READY && skipsFetchedFor != currentIndex) fetchSkips()
            if (state == Player.STATE_READY) reportTimingIfNeeded()
            // Autoplay the next episode when this one finishes. Honour
            // auto-skip filler the same way the Flutter player does.
            // A remote "end of episode" sleep timer stops here instead of autoplaying.
            if (state == Player.STATE_ENDED && sleepEndOfEpisode) {
                sleepEndOfEpisode = false
            } else if (state == Player.STATE_ENDED && !switching && currentIndex < episodeCount - 1) {
                loadEpisode(nextAutoplayIndex())
            }
        }
        // PlayerView also writes cues; we register after it so this wins and
        // can force vertical position (embedded cue lines ignore bottom pad).
        override fun onCues(cueGroup: CueGroup) {
            if (player !== exo) return
            playerView.subtitleView?.setCues(repositionCues(cueGroup.cues))
        }
    })
    return exo
}

/**
 * Swaps the active player for a fresh one built with [mode], carrying the
 * track picks, speed and volume over. The old player and its loudness
 * effect are released first so nothing is attached twice.
 */
@UnstableApi
internal fun TvPlayerActivity.rebuildPlayer(mode: Int): ExoPlayer? {
    val previous = player ?: return null
    val trackParams = previous.trackSelectionParameters
    val volume = previous.volume
    playerView.player = null
    try { loudness?.release() } catch (_: Exception) {}
    loudness = null
    previous.release()
    val replacement = createPlayer(mode)
    replacement.trackSelectionParameters = trackParams
    replacement.volume = volume
    return replacement
}

/**
 * Phone parity (d1cdf4ea): a decoder error on a hardware mode replays the
 * SAME url at the same position with software decoders before any mirror
 * hop. If the software player fails too, the normal recovery path runs.
 */
@UnstableApi
internal fun TvPlayerActivity.retryInSoftware() {
    val p = player ?: return
    val url = currentUrl ?: return
    val position = p.currentPosition.coerceAtLeast(0L)
    val headers = currentHeaders
    val mime = currentMime
    val kid = currentDrmKid
    val key = currentDrmKey
    // Copy: loadStream clears currentSubs before re-adding the list.
    val subs = currentSubs.toList().ifEmpty { null }
    decoderMode = TvPlayerActivity.DECODER_MODE_SOFTWARE_FIRST
    rebuildPlayer(decoderMode) ?: return
    loadStream(url, headers, subs, mime, position, kid, key) // re-arms startupTimeout
    toast(getString(R.string.phone_player_decoder_fallback))
}

@UnstableApi
internal fun TvPlayerActivity.dismissStartupArtwork() {
    if (startupArtwork.visibility != View.VISIBLE) return
    startupArtwork.visibility = View.GONE
    startupArtwork.findViewById<PlaybackTitlePulse>(R.id.loading_title_pulse).stopPulse()
    for (id in listOf(R.id.loading_backdrop, R.id.loading_logo)) {
        startupArtwork.findViewById<android.widget.ImageView>(id).apply {
            tag = null
            setImageDrawable(null)
        }
    }
}

@UnstableApi
internal fun TvPlayerActivity.installStartupArtwork() {
    val root = findViewById<android.widget.FrameLayout>(R.id.player_root)
    startupArtwork = layoutInflater.inflate(R.layout.phone_player_loading_overlay, root, false)
    root.addView(startupArtwork, root.indexOfChild(loading))
    val title = startupArtwork.findViewById<TextView>(R.id.loading_title)
    title.text = intent.getStringExtra(TvPlayerActivity.EXTRA_TITLE)
    // Logo / show name + status only; the episode line stays off the loader.
    startupArtwork.findViewById<TextView>(R.id.loading_episode).visibility = View.GONE
    startupArtwork.findViewById<TextView>(R.id.loading_status)
        .setText(R.string.phone_player_status_starting)
    val headers = PhonePlayerIntent.headersFromArray(
        intent.getStringArrayExtra("loadingArtworkHeaders"),
    ).orEmpty()
    startupArtwork.findViewById<android.widget.ImageView>(R.id.loading_backdrop)
        .loadPlaybackArtwork(intent.getStringExtra("loadingArtwork"), headers)
    val logo = startupArtwork.findViewById<android.widget.ImageView>(R.id.loading_logo)
    val pulse = startupArtwork.findViewById<PlaybackTitlePulse>(R.id.loading_title_pulse)
    val loadingLogoUrl = intent.getStringExtra("loadingLogo")
    pulse.startPulse()
    handler.postDelayed(speedTick, 1000)
    logo.loadPlaybackArtwork(loadingLogoUrl) {
        logo.contentDescription = title.text
        logo.importantForAccessibility = View.IMPORTANT_FOR_ACCESSIBILITY_YES
        logo.visibility = View.VISIBLE
        title.visibility = View.GONE
    }
}

/** Flat k,v,k,v String[] → header map (same encoding MainActivity uses). */
@UnstableApi
internal fun TvPlayerActivity.headersFromIntent(): Map<String, String>? {
    val flat = intent.getStringArrayExtra(TvPlayerActivity.EXTRA_HEADERS) ?: return null
    if (flat.size < 2) return null
    val map = HashMap<String, String>()
    var i = 0
    while (i + 1 < flat.size) { map[flat[i]] = flat[i + 1]; i += 2 }
    return map.ifEmpty { null }
}

@UnstableApi
internal fun TvPlayerActivity.subtitleConfigs(): List<MediaItem.SubtitleConfiguration>? {
    val urls = intent.getStringArrayExtra(TvPlayerActivity.EXTRA_SUB_URLS) ?: return null
    val langs = intent.getStringArrayExtra(TvPlayerActivity.EXTRA_SUB_LANGS)
    val labels = intent.getStringArrayExtra(TvPlayerActivity.EXTRA_SUB_LABELS)
    if (urls.isEmpty()) return null
    return urls.mapIndexed { i, u ->
        MediaItem.SubtitleConfiguration.Builder(android.net.Uri.parse(u))
            .setMimeType(if (u.lowercase().contains(".srt")) MimeTypes.APPLICATION_SUBRIP else MimeTypes.TEXT_VTT)
            .setLanguage(langs?.getOrNull(i))
            .setLabel(labels?.getOrNull(i))
            .build()
    }
}

@UnstableApi
internal fun TvPlayerActivity.loadControl() = BufferPresets.loadControl(
    intent.getIntExtra(TvPlayerActivity.EXTRA_BUF_MIN_MS, 0),
    intent.getIntExtra(TvPlayerActivity.EXTRA_BUF_MAX_MS, 0),
    intent.getIntExtra(TvPlayerActivity.EXTRA_BUF_BYTES, 0),
    intent.getIntExtra(TvPlayerActivity.EXTRA_BUF_BACK_MS, 0),
    maxHeapBytes = Runtime.getRuntime().maxMemory(),
    startBufferMs = intent.getIntExtra(TvPlayerActivity.EXTRA_BUF_START_MS, 0),
    rebufferMs = intent.getIntExtra(TvPlayerActivity.EXTRA_BUF_REBUFFER_MS, 0),
)

/** Hardware-first by default; explicit TV decoder choices keep their priority. */
// No-arg form kept for TvPlayerDecoderTest (reads the user's start mode).
@Suppress("unused")
@UnstableApi
internal fun TvPlayerActivity.renderersFactory(): RenderersFactory = renderersFactory(startDecoderMode())

@UnstableApi
internal fun TvPlayerActivity.renderersFactory(mode: Int): RenderersFactory =
    when (mode) {
        TvPlayerActivity.DECODER_MODE_HARDWARE_FIRST -> NextRenderersFactory(this)
            .setExtensionRendererMode(DefaultRenderersFactory.EXTENSION_RENDERER_MODE_ON)
            .setEnableDecoderFallback(true)

        TvPlayerActivity.DECODER_MODE_SOFTWARE_FIRST -> NextRenderersFactory(this)
            .setExtensionRendererMode(DefaultRenderersFactory.EXTENSION_RENDERER_MODE_PREFER)
            .setEnableDecoderFallback(true)

        else -> DefaultRenderersFactory(this)
            .setEnableDecoderFallback(true)
    }

@UnstableApi
internal fun TvPlayerActivity.fmt(ms: Long): String {
    if (ms <= 0) return "0:00"
    val total = ms / 1000
    val s = total % 60
    val m = (total / 60) % 60
    val h = total / 3600
    return if (h > 0) String.format("%d:%02d:%02d", h, m, s)
    else String.format("%d:%02d", m, s)
}

@UnstableApi
internal fun TvPlayerActivity.goImmersive() {
    @Suppress("DEPRECATION")
    window.decorView.systemUiVisibility = (
            View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                    or View.SYSTEM_UI_FLAG_FULLSCREEN
                    or View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                    or View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                    or View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
            )
}

/** Hand the final position back so Flutter saves resume + Continue Watching. */
@UnstableApi
internal fun TvPlayerActivity.reportAndFinish(playbackError: Boolean = false, sourceLookupFailed: Boolean = false) {
    if (!reported) {
        reported = true
        val p = player
        val data = Intent()
            .putExtra(TvPlayerActivity.RESULT_POSITION, p?.currentPosition ?: 0L)
            .putExtra(TvPlayerActivity.RESULT_DURATION, (p?.duration ?: 0L).coerceAtLeast(0L))
            .putExtra(TvPlayerActivity.RESULT_EP_INDEX, currentIndex)
            .putExtra(TvPlayerActivity.RESULT_PLAYBACK_ERROR, playbackError)
            .putExtra(TvPlayerActivity.RESULT_SOURCE_LOOKUP_FAILED, sourceLookupFailed)
        setResult(android.app.Activity.RESULT_OK, data)
    }
    finish()
}

// Single Back hierarchy — shared by the predictive-back callback (API 33+),
// onBackPressed (legacy), and the Back-key path. One invocation = one step:
// close an open menu, else hide the controls, else exit the player.
@UnstableApi
internal fun TvPlayerActivity.handleBack() {
    when {
        pauseSheet.visibility == View.VISIBLE -> { hidePauseSheet(); bumpControls() }
        switching && currentUrl == null -> reportAndFinish()
        menuPanel.visibility == View.VISIBLE && avMenuActive && avStack.isNotEmpty() -> popAvOrClose()
        menuPanel.visibility == View.VISIBLE -> closeMenu()
        controls.visibility == View.VISIBLE -> {
            cancelAutoHide()
            focusZone = 0
            root.requestFocus()
            controls.visibility = View.GONE
            controlsVisible = false
        }
        else -> reportAndFinish()
    }
}
