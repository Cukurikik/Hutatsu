package com.hutatsu.app

import android.view.View
import android.widget.TextView
import androidx.core.content.ContextCompat
import androidx.core.view.isVisible
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.MimeTypes
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.exoplayer.drm.DefaultDrmSessionManager
import androidx.media3.exoplayer.drm.FrameworkMediaDrm
import androidx.media3.exoplayer.drm.LocalMediaDrmCallback
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory
import io.flutter.plugin.common.MethodChannel

// Extracted from TvPlayerActivity (god file ronde 5): extension functions
// on TvPlayerActivity, same package. Pure mechanical move, no behavior change.

@UnstableApi
internal fun TvPlayerActivity.loadStream(
    url: String,
    headers: Map<String, String>?,
    subs: List<MediaItem.SubtitleConfiguration>?,
    mime: String?,
    positionMs: Long,
    drmKid: String? = null,
    drmKey: String? = null,
) {
    val p = player ?: return
    userPaused = false
    clearTextUiOverride() // new stream → trust Exo again
    currentUrl = url
    currentHeaders = headers
    currentMime = mime
    currentDrmKid = drmKid
    currentDrmKey = drmKey
    // Scrub thumbnails: plain http(s)/local files only (not DRM, not torrents).
    seekPreview?.setSource(
        if (drmKid.isNullOrEmpty() && !isTorrentUrl(url)) url else null,
        headers,
    )
    currentSubs.clear()
    if (subs != null) currentSubs.addAll(subs)
    val httpFactory = DefaultHttpDataSource.Factory()
        .setAllowCrossProtocolRedirects(true)
    if (!headers.isNullOrEmpty()) httpFactory.setDefaultRequestProperties(headers)
    val builder = MediaItem.Builder().setUri(url)
    if (!mime.isNullOrEmpty()) builder.setMimeType(mime)
    if (subs != null) builder.setSubtitleConfigurations(subs)
    seekTarget = -1L
    // DefaultDataSource picks the reader off the URI scheme: file paths and
    // content:// (downloads, incl. a custom SAF folder) go to the local
    // readers, everything else falls through to httpFactory — so streaming
    // keeps the same headers and redirect handling it always had.
    val sourceFactory =
        DefaultMediaSourceFactory(DefaultDataSource.Factory(this, httpFactory))
    // ClearKey DRM (CENC/DASH — CNC/PlayzTV live channels). Non-DRM streams
    // pass null keys → this block is skipped and playback is unchanged.
    if (!drmKid.isNullOrEmpty() && !drmKey.isNullOrEmpty()) {
        val json =
            "{\"keys\":[{\"kty\":\"oct\",\"k\":\"$drmKey\",\"kid\":\"$drmKid\"}]," +
                    "\"type\":\"temporary\"}"
        val drmManager = DefaultDrmSessionManager.Builder()
            .setUuidAndExoMediaDrmProvider(C.CLEARKEY_UUID, FrameworkMediaDrm.DEFAULT_PROVIDER)
            .setMultiSession(false)
            .build(LocalMediaDrmCallback(json.toByteArray(Charsets.UTF_8)))
        sourceFactory.setDrmSessionManagerProvider { drmManager }
    }
    handler.removeCallbacks(startupTimeout)
    handler.postDelayed(startupTimeout, 30_000L)
    p.setMediaSource(sourceFactory.createMediaSource(builder.build()))
    if (positionMs > 0) p.seekTo(positionMs)
    p.prepare()
    p.playWhenReady = true
}

// ── Episode switching (via the native→Dart bridge) ───────────────────────
@UnstableApi
internal fun TvPlayerActivity.loadEpisode(index: Int, opening: Boolean = false) {
    if (index < 0 || index >= episodeCount || switching) return
    val bridge = MainActivity.tvBridge ?: run {
        if (opening) reportAndFinish(sourceLookupFailed = true)
        return
    }
    // Persist the outgoing episode before leaving it.
    val p = player
    if (p != null && p.duration > 0) {
        bridge.invokeMethod(
            "saveProgress",
            mapOf(
                "index" to currentIndex,
                "positionMs" to p.currentPosition,
                "durationMs" to p.duration,
            ),
        )
    }
    p?.pause() // don't keep the old episode running under the spinner
    danmakuOverlay?.clearForSwitch()
    switching = true
    if (opening) {
        startupArtwork.findViewById<TextView>(R.id.loading_status)
            .setText(R.string.phone_player_status_finding)
    } else {
        loading.visibility = View.VISIBLE
    }

    handler.removeCallbacks(startupTimeout)
    requestEpisode(index, category, opening)
}

@UnstableApi
internal fun TvPlayerActivity.requestEpisode(index: Int, requestedCategory: String, opening: Boolean = false) {
    fun fail(timedOut: Boolean) {
        switching = false
        loading.visibility = View.GONE
        when {
            opening -> reportAndFinish(sourceLookupFailed = true)
            timedOut -> android.widget.Toast.makeText(
                this, R.string.phone_player_error_timeout, android.widget.Toast.LENGTH_SHORT,
            ).show()
            else -> toastFail()
        }
    }

    val bridge = MainActivity.tvBridge ?: run {
        fail(false)
        return
    }
    var completed = false
    val timeout = Runnable {
        completed = true
        if (!isFinishing && !isDestroyed) fail(true)
    }

    fun complete(): Boolean {
        if (completed || isFinishing || isDestroyed) return false
        completed = true
        handler.removeCallbacks(timeout)
        return true
    }

    // Just past Dart's 60s wait for a source the viewer picked; Dart answers
    // sooner for everything else.
    handler.postDelayed(timeout, 65_000L)
    bridge.invokeMethod(
        "resolveEpisode",
        mapOf("index" to index, "category" to requestedCategory, "opening" to opening),
        object : MethodChannel.Result {
            override fun success(result: Any?) {
                if (!complete()) return
                @Suppress("UNCHECKED_CAST")
                val resolved = result as? Map<String, Any?>
                if (resolved == null || (resolved["url"] as? String).isNullOrEmpty()) {
                    fail(false)
                    return
                }
                if (opening) {
                    startupArtwork.findViewById<TextView>(R.id.loading_status)
                        .setText(R.string.phone_player_status_starting)
                }
                applyResolved(index, resolved)
            }

            override fun error(code: String, msg: String?, details: Any?) {
                if (complete()) fail(false)
            }

            override fun notImplemented() {
                if (complete()) fail(false)
            }
        },
    )
}

@UnstableApi
internal fun TvPlayerActivity.updateAspectRatioButtonVisibility() {
    val videoRatio = lastVideoRatio ?: run {
        btnAspectRatio.isVisible = false // no video size known yet
        return
    }

    val containerWidth = playerView.width
    val containerHeight = playerView.height
    if (containerWidth == 0 || containerHeight == 0) return // not laid out yet

    val containerRatio = containerWidth.toFloat() / containerHeight
    val ratiosMatch = kotlin.math.abs(videoRatio - containerRatio) < 0.01f

    btnAspectRatio.isVisible = !ratiosMatch
}

@UnstableApi
internal fun TvPlayerActivity.changeAspectRatio() {
    currentAspectRatio = (++currentAspectRatio) % aspectRatios.size

    val currentValue = aspectRatios[currentAspectRatio]
    playerView.resizeMode = currentValue.third
    btnAspectRatio.text = currentValue.first
    val drawable = ContextCompat.getDrawable(this, currentValue.second)
    btnAspectRatio.setCompoundDrawablesWithIntrinsicBounds(drawable, null, null, null)
}

@UnstableApi
internal fun TvPlayerActivity.applyResolved(index: Int, m: Map<String, Any?>) {
    val url = m["url"] as? String
    if (url.isNullOrEmpty()) { switching = false; loading.visibility = View.GONE; toastFail(); return }
    @Suppress("UNCHECKED_CAST")
    val headers = m["headers"] as? Map<String, String>
    val mime = m["mimeType"] as? String
    val positionMs = (m["positionMs"] as? Number)?.toLong() ?: 0L
    currentIndex = index
    danmakuOverlay?.setEpisode(index)
    requestDanmakuItems()
    currentSourceInfo = m
    currentSourceUrl = url
    providerName = (m["providerName"] as? String).orEmpty()
    failedMirrors.clear()
    refreshedForbidden = false
    forbiddenSeen = false
    // New episode / cut: back to the user's decoder pick (phone 1934-1939).
    swRetriedUrl = null
    val startMode = startDecoderMode()
    if (decoderMode != startMode) {
        decoderMode = startMode
        rebuildPlayer(startMode)
    }
    episodeSources = emptyList()
    skipIntervals = emptyList()
    timeBar.setSegments(emptyList())
    skipsFetchedFor = -1
    timingReportedFor = -1
    autoSkipped.clear() // new episode → its OP/ED may auto-skip again
    hideSkip()
    loadStream(
        url, headers, subsFromMap(m["subtitles"]), mime, positionMs,
        m["drmKid"] as? String, m["drmKey"] as? String,
    )
    updateEpisodeUi()
    fetchSources() // refresh the Server picker for the new episode/category
    bumpControls()
    switching = false // new media's buffering now drives the spinner
    // Refresh Audio/Subs checkmarks for the newly loaded cut.
    if (avMenuActive) rebuildAvMenuDeferred()
}

@UnstableApi
internal fun TvPlayerActivity.subsFromMap(raw: Any?): List<MediaItem.SubtitleConfiguration>? {
    @Suppress("UNCHECKED_CAST")
    val list = raw as? List<Map<String, Any?>> ?: return null
    if (list.isEmpty()) return null
    return list.mapNotNull { s ->
        val u = s["url"] as? String ?: return@mapNotNull null
        MediaItem.SubtitleConfiguration.Builder(android.net.Uri.parse(u))
            .setMimeType(if (u.lowercase().contains(".srt")) MimeTypes.APPLICATION_SUBRIP else MimeTypes.TEXT_VTT)
            .setLanguage(s["lang"] as? String)
            .setLabel(s["label"] as? String)
            .build()
    }
}

@UnstableApi
internal fun TvPlayerActivity.updateEpisodeUi() {
    val label = episodeLabels.getOrNull(currentIndex) ?: ""
    findViewById<TextView>(R.id.episode_label).apply {
        text = label
        visibility = if (label.isBlank()) View.GONE else View.VISIBLE
    }
    val isFiller = currentIndex < fillerFlags.size && fillerFlags[currentIndex]
    fillerBadge.visibility = if (isFiller) View.VISIBLE else View.GONE
    val hasNext = currentIndex < episodeCount - 1
    btnNext.isEnabled = hasNext
    btnNext.isFocusable = hasNext
    btnNext.alpha = if (hasNext) 1f else 0.35f
}

/** Synopsis / year / cast aren't known on Home launches: ask Dart once, the first time the sheet is due. */
@UnstableApi
internal fun TvPlayerActivity.requestPauseInfo() {
    if (pauseInfoAsked || pauseSynopsis.isNotBlank() || pauseCast.isNotEmpty()) return
    pauseInfoAsked = true
    MainActivity.tvBridge?.invokeMethod("pauseInfo", null, object : MethodChannel.Result {
        override fun success(result: Any?) {
            val m = result as? Map<*, *> ?: return
            (m["synopsis"] as? String)?.takeIf { it.isNotBlank() }?.let { pauseSynopsis = it }
            (m["year"] as? String)?.takeIf { it.isNotBlank() }?.let { pauseYear = it }
            @Suppress("UNCHECKED_CAST")
            (m["cast"] as? List<String>)?.takeIf { it.isNotEmpty() }?.let { pauseCast = it }
            if (pauseSheet.visibility == View.VISIBLE) fillPauseSheet()
        }
        override fun error(code: String, msg: String?, details: Any?) {}
        override fun notImplemented() {}
    })
}

/** Late filler info from Dart (Jikan fetch finished after launch). */
@UnstableApi
fun TvPlayerActivity.applyFillerInfo(flags: BooleanArray?, autoSkip: Boolean?) {
    runOnUiThread {
        if (flags != null) fillerFlags = flags
        if (autoSkip != null) autoSkipFiller = autoSkip
        updateEpisodeUi()
    }
}

/**
 * Next index when advancing (autoplay or Next button). When
 * [autoSkipFiller] is on, jumps past consecutive fillers — but never
 * strands the user (if everything left is filler, returns immediate next).
 * Mirrors Dart [nextAutoplayIndex].
 */
@UnstableApi
internal fun TvPlayerActivity.nextAutoplayIndex(): Int {
    val immediate = currentIndex + 1
    if (immediate >= episodeCount) return immediate
    if (!autoSkipFiller || fillerFlags.isEmpty()) return immediate
    var target = immediate
    while (target < episodeCount &&
        target < fillerFlags.size &&
        fillerFlags[target]
    ) {
        target++
    }
    if (target >= episodeCount) return immediate
    return target
}

/** Push position+duration to Dart (Discord bar + resume). */
@UnstableApi
internal fun TvPlayerActivity.reportTiming(
    positionMs: Long? = null,
    playing: Boolean? = null,
    onlyOncePerEpisode: Boolean = false,
) {
    val p = player ?: return
    if (p.duration <= 0) return
    if (onlyOncePerEpisode && timingReportedFor == currentIndex) return
    timingReportedFor = currentIndex
    MainActivity.tvBridge?.invokeMethod(
        "saveProgress",
        mapOf(
            "index" to currentIndex,
            "positionMs" to (positionMs ?: p.currentPosition).coerceAtLeast(0L),
            "durationMs" to p.duration,
            "playing" to (playing ?: !userPaused),
        ),
    )
}

/** First time this episode is ready — Discord needs an end timestamp. */
@UnstableApi
internal fun TvPlayerActivity.reportTimingIfNeeded() = reportTiming(onlyOncePerEpisode = true)

@UnstableApi
internal fun TvPlayerActivity.toastFail() = android.widget.Toast.makeText(
    this, "Couldn't load that episode", android.widget.Toast.LENGTH_SHORT,
).show()

/** Cache the current episode's mirror list for the Server picker. */
/** [refresh] asks Dart for a full fresh resolve (expired links after a 403). */
@UnstableApi
internal fun TvPlayerActivity.fetchSources(refresh: Boolean = false, onReady: (() -> Unit)? = null) {
    val bridge = MainActivity.tvBridge ?: run { onReady?.invoke(); return }
    val index = currentIndex
    val requestedCategory = category
    bridge.invokeMethod(
        "sourcesFor",
        mapOf("index" to index, "category" to requestedCategory, "refresh" to refresh),
        object : MethodChannel.Result {
            override fun success(result: Any?) {
                if (isFinishing || isDestroyed) return
                // Stale reply (episode or cut changed): keep the current
                // list but still release the waiter instead of letting it
                // sit out its 30 s timeout.
                if (currentIndex == index && category == requestedCategory) {
                    @Suppress("UNCHECKED_CAST")
                    episodeSources = (result as? List<Map<String, Any?>>) ?: emptyList()
                }
                onReady?.invoke()
            }
            override fun error(code: String, msg: String?, details: Any?) { onReady?.invoke() }
            override fun notImplemented() { onReady?.invoke() }
        },
    )
}

/** Fetch skip intervals for the current episode. */
@UnstableApi
internal fun TvPlayerActivity.fetchSkips() {
    val bridge = MainActivity.tvBridge ?: return
    val p = player ?: return
    val index = currentIndex
    skipsFetchedFor = index
    bridge.invokeMethod(
        "skipsFor",
        mapOf("index" to index, "durationMs" to p.duration.coerceAtLeast(0)),
        object : MethodChannel.Result {
            override fun success(result: Any?) {
                if (currentIndex != index || player !== p) return
                @Suppress("UNCHECKED_CAST")
                val list = result as? List<Map<String, Any?>> ?: emptyList()
                skipIntervals = list.mapNotNull {
                    val s = (it["start"] as? Number)?.toLong() ?: return@mapNotNull null
                    val e = (it["end"] as? Number)?.toLong() ?: return@mapNotNull null
                    TvSkipSegment(s, e, (it["type"] as? String) ?: "op")
                }
                timeBar.setSegments(skipIntervals.map { it.start to it.end })
            }
            override fun error(code: String, msg: String?, details: Any?) {}
            override fun notImplemented() {}
        },
    )
}

/** Show/hide the Skip pill based on the current position (called each tick). */
/**
 * Jump past the opening / ending without a press, when the user opted in.
 * Returns true when a skip fired, so the caller stops before flashing the
 * pill for the interval we just left.
 */
@UnstableApi
internal fun TvPlayerActivity.maybeAutoSkip(p: ExoPlayer): Boolean {
    if (skipIntervals.isEmpty() || switching) return false
    if (!autoSkipOp && !autoSkipEd && !autoSkipRecap) return false
    val pos = p.currentPosition
    val iv = skipIntervals.firstOrNull {
        // "recap" is checked first: it doesn't end in "ed", so without its
        // own branch it would ride on the opening toggle.
        val on = when {
            it.type == "recap" -> autoSkipRecap
            it.type.endsWith("ed") -> autoSkipEd
            else -> autoSkipOp
        }
        // Leave the last second alone — skipping there saves nothing.
        on && it.start !in autoSkipped && pos >= it.start && pos < it.end - 1000L
    } ?: return false
    autoSkipped.add(iv.start)
    hideSkip()
    p.seekTo(iv.end)
    reportTiming(positionMs = iv.end)
    return true
}

@UnstableApi
internal fun TvPlayerActivity.updateSkip() {
    val p = player ?: return
    // Auto-skip is its own feature — it runs even with the pill toggled off.
    if (maybeAutoSkip(p)) return
    // Respect the Settings "Skip intro button" toggle.
    if (!skipIntroEnabled) {
        if (skipButton.visibility == View.VISIBLE) hideSkip()
        return
    }
    if (menuOpen || switching) {
        if (skipButton.visibility == View.VISIBLE) skipButton.visibility = View.GONE
        return
    }
    val pos = p.currentPosition
    val iv = skipIntervals.firstOrNull { pos >= it.start && pos < it.end }
    if (iv == null) {
        if (skipButton.visibility == View.VISIBLE) hideSkip()
        return
    }
    activeSkipEnd = iv.end
    skipTitle.text = getString(
        when {
            iv.type == "recap" -> R.string.tv_skip_recap
            iv.type.endsWith("ed") -> R.string.tv_skip_ending
            else -> R.string.tv_skip_intro
        },
    )
    skipSub.text = getString(R.string.tv_ends_at, fmt(iv.end))
    if (skipButton.visibility != View.VISIBLE) {
        skipButton.visibility = View.VISIBLE
        // Auto-focus once so OK skips immediately. The D-pad can then move off it
        // and back — ▼ from the video reaches it, ▲ from the button row too.
        if (!rowFocused && !menuOpen) skipButton.requestFocus()
    }
}

/**
 * Applies the shared skip settings so player and remote buttons have one configuration.
 * [settings] holds `skipIntro`, `megaSkip` and `megaSkipSeconds` (clamped
 * to 5..180); pushed from Dart via [RemoteCompanionBridge] (`receiverSkipPrefs`).
 */
@UnstableApi
fun TvPlayerActivity.companionSkipPrefs(settings: org.json.JSONObject) {
    skipIntroEnabled = settings.optBoolean("skipIntro", true)
    megaSkipSecs = settings.optInt("megaSkipSeconds", 85).coerceIn(5, 180)
    intent.putExtra(TvPlayerActivity.EXTRA_MEGASKIP, settings.optBoolean("megaSkip", true))
    if (isBtnMegaskipInitialized()) {
        btnMegaskip.text = "+${megaSkipSecs}s"
        btnMegaskip.visibility = if (intent.getBooleanExtra(TvPlayerActivity.EXTRA_MEGASKIP, true)) View.VISIBLE else View.GONE
    }
    if (isSkipButtonInitialized()) updateSkip()
}

/** Seeks past the skip interval under the playhead; used by the phone remote's Skip Intro. */
@UnstableApi
internal fun TvPlayerActivity.performIntroSkip() {
    val p = player ?: return
    val interval = skipIntervals.firstOrNull { p.currentPosition >= it.start && p.currentPosition < it.end } ?: return
    p.seekTo(interval.end); seekTarget = -1L; reportTiming(positionMs = interval.end); hideSkip()
}

@UnstableApi
internal fun TvPlayerActivity.hideSkip() {
    val wasFocused = skipButton.isFocused
    skipButton.visibility = View.GONE
    activeSkipEnd = -1L
    if (wasFocused) root.requestFocus()
}

@UnstableApi
internal fun TvPlayerActivity.isTorrentUrl(url: String): Boolean {
    val u = url.lowercase()
    return u.startsWith("magnet:") || u.endsWith(".torrent") || u.contains(".torrent?")
}

/**
 * Phone parity: walk EVERY untried mirror of this episode (no cap). When
 * none is left and a mirror answered HTTP 403, ask Dart once for fresh
 * links (`sourcesFor` with refresh:true) and try again. Ends only when no
 * untried mirror remains or a 30 s wait for the list runs out.
 */
@UnstableApi
internal fun TvPlayerActivity.recoverPlaybackError(code: String, message: String?, forbidden: Boolean = false) {
    val failedUrl = currentUrl ?: return finishPlaybackError(code, message)
    failedMirrors.add(failedUrl)
    if (forbidden) forbiddenSeen = true
    val index = currentIndex
    switching = true
    loading.visibility = View.VISIBLE
    var completed = false
    val timeout = Runnable {
        completed = true
        if (!isFinishing && !isDestroyed) finishPlaybackError(code, message)
    }
    handler.postDelayed(timeout, 30_000L)

    fun nextUntried(): Int = episodeSources.indexOfFirst { source ->
        val url = source["url"] as? String
        url != null && url.isNotBlank() && url !in failedMirrors && !isTorrentUrl(url)
    }

    /** Returns false when the wait is over or no longer ours. */
    fun stillWaiting(): Boolean {
        if (completed || isFinishing || isDestroyed) return false
        if (currentIndex != index) {
            // The episode moved on underneath us: just let go.
            completed = true
            handler.removeCallbacks(timeout)
            switching = false
            return false
        }
        return true
    }

    fun settle(next: Int) {
        completed = true
        handler.removeCallbacks(timeout)
        switching = false
        if (next >= 0) loadSource(next) else finishPlaybackError(code, message)
    }

    fetchSources {
        if (!stillWaiting()) return@fetchSources
        val next = nextUntried()
        if (next < 0 && forbiddenSeen && !refreshedForbidden) {
            refreshedForbidden = true
            // Re-arm the 30 s wait for the slower full resolve.
            handler.removeCallbacks(timeout)
            handler.postDelayed(timeout, 30_000L)
            fetchSources(refresh = true) {
                if (!stillWaiting()) return@fetchSources
                settle(nextUntried())
            }
            return@fetchSources
        }
        settle(next)
    }
}

@UnstableApi
internal fun TvPlayerActivity.finishPlaybackError(code: String, message: String?) {
    MainActivity.tvBridge?.invokeMethod(
        "playbackError",
        mapOf("errorCode" to code, "message" to message, "index" to currentIndex),
    )
    reportAndFinish(playbackError = true)
}

/** Switch to a different mirror for the current episode, keeping position. A
 *  magnet/.torrent is streamed via Dart (TorrentService → local URL) first. */
@UnstableApi
internal fun TvPlayerActivity.loadSource(i: Int) {
    val s = episodeSources.getOrNull(i) ?: return
    val url = s["url"] as? String ?: return
    @Suppress("UNCHECKED_CAST")
    val headers = s["headers"] as? Map<String, String>
    val subs = subsFromMap(s["subtitles"])
    val mime = s["mimeType"] as? String
    val pos = player?.currentPosition ?: 0L
    val kid = s["drmKid"] as? String
    val key = s["drmKey"] as? String
    if (!isTorrentUrl(url)) {
        currentSourceInfo = s
        currentSourceUrl = url
        loadStream(url, headers, subs, mime, pos, kid, key)
        return
    }
    loading.visibility = View.VISIBLE
    MainActivity.tvBridge?.invokeMethod(
        "resolveTorrent",
        mapOf("url" to url),
        object : MethodChannel.Result {
            override fun success(result: Any?) {
                val local = result as? String
                if (local == null) { loading.visibility = View.GONE; toastFail() }
                else {
                    // Only now is this the source playing (a failed torrent
                    // keeps the previous one on screen and in Info).
                    currentSourceInfo = s
                    currentSourceUrl = url
                    loadStream(local, headers, subs, mime, pos)
                }
            }
            override fun error(code: String, msg: String?, details: Any?) {
                loading.visibility = View.GONE; toastFail()
            }
            override fun notImplemented() {
                loading.visibility = View.GONE; toastFail()
            }
        },
    )
}

/** Sub ⇄ Dub: re-resolve the current episode in the other category. */
@UnstableApi
internal fun TvPlayerActivity.switchCategory(cat: String) {
    if (cat == category || switching) return
    val bridge = MainActivity.tvBridge ?: return
    val p = player
    if (p != null && p.duration > 0) {
        bridge.invokeMethod(
            "saveProgress",
            mapOf("index" to currentIndex, "positionMs" to p.currentPosition, "durationMs" to p.duration),
        )
    }
    p?.pause()
    handler.removeCallbacks(startupTimeout)
    switching = true
    loading.visibility = View.VISIBLE
    category = cat
    // Optimistic checkmark — menu used to stay on the previous pick until
    // a full rebuild happened for another reason (looked like Sub never
    // selected / Dub kept the tick).
    lastFocusLabel = if (cat == "dub") "Dub" else "Sub"
    if (avMenuActive) rebuildAvMenuDeferred()
    // Persist cut, then resolve. Chaining avoids racing setCategory's
    // episode-list refresh against resolveEpisode (opaque Sub/Dub urls).
    bridge.invokeMethod(
        "setCategory",
        mapOf("category" to cat),
        object : MethodChannel.Result {
            override fun success(result: Any?) = resolveAfterCategory(cat)
            override fun error(code: String, msg: String?, details: Any?) =
                resolveAfterCategory(cat)
            override fun notImplemented() = resolveAfterCategory(cat)
        },
    )
}

@UnstableApi
internal fun TvPlayerActivity.resolveAfterCategory(cat: String) {
    if (!isFinishing && !isDestroyed) requestEpisode(currentIndex, cat)
}
