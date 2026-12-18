package com.hutatsu.app

import android.animation.ValueAnimator
import android.view.View
import android.view.ViewGroup
import android.view.ViewStub
import android.widget.CheckBox
import android.widget.TextView
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.AspectRatioFrameLayout

// Extracted from PhonePlayerActivity (god file ronde 5): extension functions
// on PhonePlayerActivity, same package. Pure mechanical move, no behavior change.

/** Late enrichment from Dart; session-checked in [PhonePlayerBridge]. */
@UnstableApi
fun PhonePlayerActivity.onMetadataUpdate(description: String?) {
    pendingDesc = description
    applyPendingDesc()
}

@UnstableApi
internal fun PhonePlayerActivity.applyPendingDesc() {
    val info = watchPanel?.header ?: return
    val desc = watchPanel?.row(currentIndex)?.description?.ifBlank { null } ?: pendingDesc?.trim().orEmpty()
    info.findViewById<TextView>(R.id.watch_description)?.apply {
        visibility = if (desc.isEmpty()) View.GONE else View.VISIBLE
        PhoneWatchMotion.text(this, desc)
    }
    info.findViewById<TextView>(R.id.watch_see_more)?.apply {
        visibility = if (desc.isEmpty()) View.GONE else View.VISIBLE
        text = getString(R.string.phone_player_watch_see_more)
    }
    info.findViewById<View>(R.id.watch_description_card).visibility = if (desc.isEmpty()) View.GONE else View.VISIBLE
    descExpanded = false
}

@UnstableApi
internal fun PhonePlayerActivity.bindWatchInfo() {
    // Panel content refreshes from player state; this only wires static
    // structure once the stub exists (see updateOrientationLayout).
    refreshWatchInfo()
}

@UnstableApi
internal fun PhonePlayerActivity.ambientRunnableRun(runnable: Runnable) {
    if (!uiAlive() || watchInfo == null) return
    // A paused picture never changes — resampling it only burns
    // battery for identical colors (mpv's sampler does the same).
    if (player?.isPlaying != true && ambientReady) {
        ambientHandler?.postDelayed(runnable, 6_000L)
        return
    }
    // A tiny grab is enough to average a color from — no need for a
    // full-resolution frame just to collapse it to one swatch. The
    // crop drops letterbox bars so the average is the picture, not
    // the black around it (mpv screenshots the frame, not the view).
    val view = textureView()
    val vw = view?.width ?: 0
    val vh = view?.height ?: 0
    val frame = if (view != null && vw > 0 && vh > 0) {
        runCatching { view.getBitmap(32, (32 * vh / vw).coerceAtLeast(1)) }.getOrNull()
    } else null
    if (frame != null) {
        // Letterbox bars only exist in FIT mode — in FILL/ZOOM the
        // video already covers the view, so cropping as if there
        // were bars would sample the wrong sub-rect.
        val vs = if (playerView.resizeMode == AspectRatioFrameLayout.RESIZE_MODE_FIT) {
            player?.videoSize
        } else null
        val r = videoSampleRect(frame.width, frame.height, vs?.width ?: 0, vs?.height ?: 0)
        val cropped = if (r[0] != 0 || r[1] != 0 || r[2] != frame.width || r[3] != frame.height) {
            runCatching { android.graphics.Bitmap.createBitmap(frame, r[0], r[1], r[2], r[3]) }.getOrNull()
        } else null
        val (top, bottom) = ambientGlowColor(cropped ?: frame)
        cropped?.recycle()
        frame.recycle()
        val lum = (((top shr 16) and 0xFF) + ((top shr 8) and 0xFF) + (top and 0xFF) +
            ((bottom shr 16) and 0xFF) + ((bottom shr 8) and 0xFF) + (bottom and 0xFF)) / 6
        // A fully unreadable grab must not paint an existing glow away.
        if (lum >= 28 || !ambientReady) applyAmbientColors(top, bottom)
    }
    ambientHandler?.postDelayed(runnable, 6_000L)
}

/**
 * mpv's two pieces: a radial glow bounded to just the top strip
 * (status bar through the end of the video card), plus a linear
 * wash on the header row below it. The strip is hard-bounded via a
 * LayerDrawable inset over a black base, same as mpv's own Positioned
 * box — nothing paints past it, so a corner like the card's rounded
 * bottom never picks up a residual tint (a GradientDrawable paints its
 * edge color flat everywhere past its radius; unbounded, that leaked
 * into the card's corners and made their curve visible). The hot
 * center sits inside the video card so the brightest ring is hidden
 * behind the opaque video, and the header's starting alpha is
 * computed to exactly continue the radial's tail at the boundary.
 * Colors crossfade over 900ms, same pace as mpv's AnimatedSwitcher.
 */
@UnstableApi
internal fun PhonePlayerActivity.applyAmbientColors(newTop: Int, newBottom: Int) {
    val root = findViewById<View>(R.id.watch_root)
    val card = findViewById<View>(R.id.player_root)
    if (root.height <= 0 || card.height <= 0) return
    val stripHeight = (card.bottom + dp(4)).coerceAtMost(root.height)
    val radius = 1.4f * minOf(root.width, stripHeight).toFloat()
    val centerYPx = card.top + card.height * 0.8f
    val drawable = ambientDrawable ?: android.graphics.drawable.GradientDrawable().also {
        it.gradientType = android.graphics.drawable.GradientDrawable.RADIAL_GRADIENT
        ambientDrawable = it
    }
    val layer = ambientLayer ?: android.graphics.drawable.LayerDrawable(arrayOf(
        android.graphics.drawable.ColorDrawable(android.graphics.Color.BLACK), drawable,
    )).also { ambientLayer = it }
    layer.setLayerInset(1, 0, 0, 0, (root.height - stripHeight).coerceAtLeast(0))
    // updateOrientationLayout may have replaced the background with a
    // flat color; reattach so the glow survives rotation.
    root.background = layer
    // The inset shrinks the radial's own bounds to the strip, so its
    // center fraction has to be measured against stripHeight, not
    // root.height — otherwise it lands in the wrong place.
    drawable.setGradientCenter(0.5f, (centerYPx / stripHeight).coerceIn(0f, 1f))
    drawable.gradientRadius = radius
    // GradientDrawable interpolates linearly from the center color to
    // the edge color over [0, radius] — same math here, so this is
    // exactly what the radial itself renders at the boundary, not a
    // guess.
    val edgeFraction = ((stripHeight - centerYPx).coerceAtLeast(0f) / radius).coerceIn(0f, 1f)
    val headerStartAlpha = (166 + (64 - 166) * edgeFraction + 0.5f).toInt().coerceIn(0, 255)
    val info = ambientInfoDrawable ?: android.graphics.drawable.GradientDrawable(
        android.graphics.drawable.GradientDrawable.Orientation.TOP_BOTTOM,
        intArrayOf(0, 0, 0),
    ).also { ambientInfoDrawable = it }
    watchPanel?.header?.background = info
    val fromTop = ambientTopColor
    val fromBottom = ambientBottomColor
    val evaluator = android.animation.ArgbEvaluator()
    ambientAnimator?.cancel()
    ambientAnimator = android.animation.ValueAnimator.ofFloat(0f, 1f).apply {
        duration = 900L
        addUpdateListener { anim ->
            val f = anim.animatedValue as Float
            val t = evaluator.evaluate(f, fromTop, newTop) as Int
            val b = evaluator.evaluate(f, fromBottom, newBottom) as Int
            drawable.setColors(intArrayOf(withAlpha(b, 166), withAlpha(t, 64)))
            info.setColors(intArrayOf(
                withAlpha(b, headerStartAlpha),
                withAlpha(b, headerStartAlpha / 2),
                withAlpha(b, 0),
            ))
            // Track what's actually on screen, not the target — a tick
            // landing mid-crossfade must resume from here, not snap.
            ambientTopColor = t
            ambientBottomColor = b
        }
        start()
    }
    ambientReady = true
}

/** Fades the glow out over the same 180dp of scroll mpv's watch page
 * uses, so it reads as a smooth dissolve into the list instead of an
 * episode row abruptly scrolling over a still-fully-lit background. */
@UnstableApi
internal fun PhonePlayerActivity.installAmbientScrollFade(rv: androidx.recyclerview.widget.RecyclerView) {
    val fadeDistance = dp(180)
    rv.addOnScrollListener(object : androidx.recyclerview.widget.RecyclerView.OnScrollListener() {
        override fun onScrolled(recyclerView: androidx.recyclerview.widget.RecyclerView, dx: Int, dy: Int) {
            val offset = recyclerView.computeVerticalScrollOffset()
            val fraction = (1f - offset.toFloat() / fadeDistance).coerceIn(0f, 1f)
            ambientDrawable?.alpha = (fraction * 255).toInt()
            ambientInfoDrawable?.alpha = (fraction * 255).toInt()
        }
    })
}

@UnstableApi
internal fun PhonePlayerActivity.startAmbient() {
    if (ambientHandler != null) return
    ambientHandler = handler
    handler.post(ambientRunnable)
}

@UnstableApi
internal fun PhonePlayerActivity.stopAmbient() {
    ambientHandler?.removeCallbacks(ambientRunnable)
    ambientHandler = null
    ambientAnimator?.cancel()
    ambientAnimator = null
}

@UnstableApi
internal fun PhonePlayerActivity.ensureWatchInfo(): ViewGroup? {
    watchInfo?.let { return it }
    val stub = findViewById<ViewStub>(R.id.watch_info_stub) ?: return null
    val inflated = stub.inflate() as? androidx.recyclerview.widget.RecyclerView ?: return null
    watchInfo = inflated
    installAmbientScrollFade(inflated)
    val panel = PhoneWatchPage(inflated, PhonePlayerBridge.watchDataFor(sessionId), episodeLabels,
        intent.getIntExtra(PhonePlayerIntent.EXTRA_ACCENT, getColor(R.color.phone_player_accent)),
        { fullscreenIcon(it)?.constantState?.newDrawable(resources)?.mutate() }) { index ->
            bumpControls()
            if (index != currentIndex) loadEpisode(index)
        }
    watchPanel = panel
    panel.onEpisodeMenu = { showWatchEpisodeMenu(it) }
    panel.onEpisodeDownload = { showWatchDownload(it) }
    val header = panel.header
    header.findViewById<View>(R.id.watch_action_server)?.setOnClickListener {
        bumpControls(); showSourceMenu()
    }
    header.findViewById<View>(R.id.watch_action_audio)?.setOnClickListener {
        bumpControls(); showTracksMenu()
    }
    header.findViewById<View>(R.id.watch_action_subtitles)?.setOnClickListener {
        bumpControls(); showTracksMenu()
    }
    header.findViewById<View>(R.id.watch_action_more)?.setOnClickListener {
        bumpControls(); showMoreMenu()
    }
    header.findViewById<View>(R.id.watch_comments)?.setOnClickListener {
        showComingSoon()
    }
    val desc = header.findViewById<TextView>(R.id.watch_description)
    val seeMore = header.findViewById<TextView>(R.id.watch_see_more)
    val toggle: () -> Unit = {
        PhoneWatchMotion.resize(header.findViewById<ViewGroup>(R.id.watch_description_card)) {
        descExpanded = !descExpanded
        desc?.maxLines = if (descExpanded) Int.MAX_VALUE else 3
        seeMore?.text = getString(
            if (descExpanded) R.string.phone_player_watch_see_less
            else R.string.phone_player_watch_see_more,
        )
        }
    }
    desc?.setOnClickListener { toggle() }
    seeMore?.setOnClickListener { toggle() }
    header.findViewById<CheckBox>(R.id.watch_autoplay)?.apply {
        isChecked = autoplayNext
        setOnCheckedChangeListener { _, checked ->
            autoplayNext = checked
            PhonePlayerBridge.channel?.invokeMethod(
                "setAutoplayNext",
                mapOf("value" to checked),
            )
            bumpControls()
        }
    }
    applyPendingDesc()
    refreshWatchInfo()
    return inflated
}

@UnstableApi
internal fun PhonePlayerActivity.refreshWatchInfo() {
    val panel = watchPanel ?: return
    val row = panel.row(currentIndex)
    PhoneWatchMotion.text(panel.header.findViewById(R.id.watch_title), row?.title?.ifBlank { null } ?: titleText.text)
    PhoneWatchMotion.text(panel.header.findViewById(R.id.watch_episode_label), row?.subtitle?.ifBlank { null } ?: episodeText.text)
    val description = row?.description?.ifBlank { null } ?: pendingDesc.orEmpty()
    panel.header.findViewById<View>(R.id.watch_description_card).visibility = if (description.isEmpty()) View.GONE else View.VISIBLE
    PhoneWatchMotion.text(panel.header.findViewById(R.id.watch_description), description)
    panel.update(currentIndex)
}

@UnstableApi
internal fun PhonePlayerActivity.showWatchDownload(index: Int) {
    if (!isPortraitCard() || index !in episodeLabels.indices) return
    val channel = PhonePlayerBridge.channel ?: return
    watchDownloadSheet?.dismiss()
    watchDownloadSheet = PhoneWatchDownloadSheet(this, channel, sessionId, index,
        watchPanel?.row(index)?.heading ?: episodeLabels[index],
        intent.getIntExtra(PhonePlayerIntent.EXTRA_ACCENT, getColor(R.color.phone_player_accent)),
        PhonePlayerBridge.watchDataFor(sessionId), fullscreenIcon("download")).also { it.show() }
}

@UnstableApi
internal fun PhonePlayerActivity.showWatchEpisodeMenu(index: Int) {
    if (!isPortraitCard() || index !in episodeLabels.indices) return
    val channel = PhonePlayerBridge.channel ?: return
    val session = sessionId
    channel.invokeMethod("watchEpisodeState", mapOf("sessionId" to session, "index" to index), object : io.flutter.plugin.common.MethodChannel.Result {
        override fun success(result: Any?) {
            if (!uiAlive() || session != sessionId || !isPortraitCard()) return
            val state = result as? Map<*, *> ?: return
            val watched = state["watched"] == true
            watchPanel?.setWatched(index, watched)
            val canPlay = watchPanel?.row(index)?.unavailable.isNullOrEmpty()
            val labels = mutableListOf(getString(if (watched) R.string.phone_player_watch_mark_unwatched else R.string.phone_player_watch_mark_watched))
            if (canPlay) labels.add(getString(R.string.phone_player_watch_play_mirror))
            PhonePlayerSheet(this@showWatchEpisodeMenu)
                .setTitle(watchPanel?.row(index)?.heading ?: episodeLabels[index])
                .setItems(labels.toTypedArray()) { _, action ->
                    if (action == 0) setWatchEpisodeWatched(index, !watched) else chooseWatchEpisodeMirror(index)
                }.showForPlayer()
        }
        override fun error(code: String, message: String?, details: Any?) { if (uiAlive()) toast(getString(R.string.phone_player_watch_update_failed)) }
        override fun notImplemented() {}
    })
}

@UnstableApi
internal fun PhonePlayerActivity.setWatchEpisodeWatched(index: Int, watched: Boolean) {
    PhonePlayerBridge.channel?.invokeMethod("setWatchEpisodeWatched", mapOf("sessionId" to sessionId, "index" to index, "watched" to watched), object : io.flutter.plugin.common.MethodChannel.Result {
        override fun success(result: Any?) {
            if (!uiAlive()) return
            if (result == true) watchPanel?.setWatched(index, watched)
            else toast(getString(R.string.phone_player_watch_update_failed))
        }
        override fun error(code: String, message: String?, details: Any?) { if (uiAlive()) toast(getString(R.string.phone_player_watch_update_failed)) }
        override fun notImplemented() {}
    })
}

@UnstableApi
internal fun PhonePlayerActivity.chooseWatchEpisodeMirror(index: Int) {
    val channel = PhonePlayerBridge.channel ?: return
    val generation = mediaGeneration
    val waiting = android.app.AlertDialog.Builder(this, R.style.PhonePlayerDialog)
        .setMessage(R.string.phone_player_watch_loading_mirrors).create()
    var canceled = false
    waiting.setOnCancelListener { canceled = true }
    waiting.show()
    PhoneWatchMotion.enter(waiting)
    channel.invokeMethod("watchEpisodeMirrors", mapOf("sessionId" to sessionId, "index" to index), object : io.flutter.plugin.common.MethodChannel.Result {
        override fun success(result: Any?) {
            waiting.dismiss()
            if (canceled || !uiAlive() || generation != mediaGeneration || !isPortraitCard()) return
            val choices = mapList(result)
            if (choices.isEmpty()) { toast(getString(R.string.phone_player_error_load)); return }
            val labels = choices.mapIndexed { i, source -> (source["label"] as? String).orEmpty().ifBlank { "Server ${i + 1}" } }
            PhonePlayerSheet(this@chooseWatchEpisodeMirror)
                .setTitle(R.string.phone_player_watch_play_mirror)
                .setItems(labels.toTypedArray()) { _, which ->
                    if (!uiAlive() || generation != mediaGeneration) return@setItems
                    val selected = choices[which].toMutableMap()
                    if (index == loadedEpisodeIndex && playbackStarted) selected["positionMs"] = player?.currentPosition ?: 0L
                    sendProgress()
                    player?.pause()
                    if (index != loadedEpisodeIndex) resetZoom()
                    mirrors = choices
                    val nextGeneration = ++mediaGeneration
                    handler.removeCallbacks(resolveTimeout)
                    attemptedUrls.clear()
                    switching = true
                    applyResolved(index, selected, nextGeneration)
                    refreshWatchInfo()
                }.showForPlayer()
        }
        override fun error(code: String, message: String?, details: Any?) { waiting.dismiss(); if (!canceled && uiAlive()) toast(getString(R.string.phone_player_error_load)) }
        override fun notImplemented() { waiting.dismiss() }
    })
}

@UnstableApi
internal fun PhonePlayerActivity.showComingSoon() {
    handler.removeCallbacks(hideRunnable)
    PhonePlayerSheet(this)
        .setTitle(getString(R.string.phone_player_watch_comments))
        .setMessage(getString(R.string.phone_player_watch_coming_soon))
        .setPositiveButton(android.R.string.ok, null)
        .setOnDismissListener { bumpControls() }
        .showForPlayer()
}
