package com.hutatsu.app

import android.view.View
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.util.UnstableApi
import androidx.media3.datasource.DefaultDataSource
import androidx.media3.datasource.DefaultHttpDataSource
import androidx.media3.exoplayer.source.DefaultMediaSourceFactory

// Extracted from PhonePlayerActivity (god file ronde 5): extension functions
// on PhonePlayerActivity, same package. Pure mechanical move, no behavior change.

@UnstableApi
internal fun PhonePlayerActivity.loadStream(
    url: String,
    headers: Map<String, String>,
    subs: List<MediaItem.SubtitleConfiguration>,
    mime: String?,
    positionMs: Long,
    drmKid: String? = null,
    drmKey: String? = null,
) {
    if (loadedEpisodeIndex != currentIndex) {
        autoSkipped.clear()
        nextUpDismissedForEpisode = false
        if (decoderOverride != null) {
            if (decoderOverride != defaultDecoderMode) replaceDecoderPlayer(defaultDecoderMode)
            decoderOverride = null
        }
    }
    val p = player ?: return
    p.pause()
    skipsRequested = false
    parentalGuide.hideNow()
    resetSubtitleDelay()
    skipSegments = emptyList()
    updateSegmentButton(null)
    playbackStarted = false
    subtitlePreferenceApplied = false
    pendingAddonSubtitleId = null
    currentUrl = url
    seekPreview.setSource(url, headers)
    attemptedUrls.add(url)
    val httpFactory = DefaultHttpDataSource.Factory()
        .setAllowCrossProtocolRedirects(true)
    if (headers.isNotEmpty()) httpFactory.setDefaultRequestProperties(headers)
    val builder = MediaItem.Builder().setUri(url)
    if (!mime.isNullOrEmpty()) builder.setMimeType(mime)
    if (subs.isNotEmpty()) builder.setSubtitleConfigurations(subs)
    // DefaultDataSource picks the reader off the scheme, so a downloaded
    // file:// or content:// plays through the local readers while streams
    // keep the headers and redirect handling above.
    val upstream = DefaultDataSource.Factory(this, httpFactory)
    var dataSource: androidx.media3.datasource.DataSource.Factory = upstream
    if (PhonePlaybackCache.supports(url, mime)) {
        if (playbackDiskCache == null && intent.getBooleanExtra(PhonePlayerIntent.EXTRA_DISK_CACHE, false)) {
            playbackDiskCache = try {
                val bytes = intent.getIntExtra(PhonePlayerIntent.EXTRA_DISK_CACHE_GB, 2)
                    .coerceIn(1, 20) * 1024L * 1024 * 1024
                PhonePlaybackCache.acquire(this, bytes)
            } catch (_: Exception) { null }
        }
        val nativeMb = if (intent.getBooleanExtra(PhonePlayerIntent.EXTRA_NATIVE_CACHE, false)) {
            // 0 means automatic: half of the safe limit. Custom buffer sends
            // its own target, which still never goes past that limit.
            val limit = PhonePlaybackCache.nativeLimitMb(this)
            val asked = intent.getIntExtra(PhonePlayerIntent.EXTRA_NATIVE_CACHE_MB, 0)
            if (asked > 0) minOf(asked.coerceIn(32, 2000), limit) else limit / 2
        } else 0
        dataSource = PhonePlaybackCache.factory(upstream, url, headers, playbackDiskCache, nativeMb * 1024 * 1024)
    }
    dataSource = NextEpisodePrecache.wrap(this, url, dataSource)
    val sourceFactory = DefaultMediaSourceFactory(dataSource)
    // ClearKey DRM (CENC/DASH live channels). Same setup the TV player uses;
    // streams without keys skip this and play exactly as before.
    if (!drmKid.isNullOrEmpty() && !drmKey.isNullOrEmpty()) {
        val json = "{\"keys\":[{\"kty\":\"oct\",\"k\":\"$drmKey\",\"kid\":\"$drmKid\"}]," +
            "\"type\":\"temporary\"}"
        val drmManager = androidx.media3.exoplayer.drm.DefaultDrmSessionManager.Builder()
            .setUuidAndExoMediaDrmProvider(C.CLEARKEY_UUID, androidx.media3.exoplayer.drm.FrameworkMediaDrm.DEFAULT_PROVIDER)
            .setMultiSession(false)
            .build(androidx.media3.exoplayer.drm.LocalMediaDrmCallback(json.toByteArray(Charsets.UTF_8)))
        sourceFactory.setDrmSessionManagerProvider { drmManager }
    }
    currentSourceFactory = sourceFactory
    p.setMediaSource(sourceFactory.createMediaSource(builder.build()))
    loadedEpisodeIndex = currentIndex
    if (positionMs > 0) p.seekTo(positionMs)
    p.prepare()
    p.playWhenReady = true
    handler.removeCallbacks(startTimeout)
    handler.postDelayed(startTimeout, 30_000L)
    if (intent.getBooleanExtra(PhonePlayerIntent.EXTRA_STREMIO_SUBTITLES, false)) {
        PhonePlayerBridge.channel?.invokeMethod("rememberStremioLink", mapOf(
            "sessionId" to sessionId, "index" to currentIndex, "url" to url,
        ))
    }
}

@UnstableApi
internal fun PhonePlayerActivity.showEpisodeMenu() {
    if (isMovie || episodeLabels.isEmpty() || episodePanel?.isShowing == true) return
    handler.removeCallbacks(hideRunnable)
    val episodes = watchPanel?.episodes
        ?: PhoneWatchEpisode.from(PhonePlayerBridge.watchDataFor(sessionId), episodeLabels)
    episodePanel = PhoneEpisodePanel(
        this, episodes, currentIndex,
        intent.getStringExtra(PhonePlayerIntent.EXTRA_COVER).orEmpty(),
        PhonePlayerIntent.headersFromArray(intent.getStringArrayExtra(PhonePlayerIntent.EXTRA_COVER_HEADERS)),
        intent.getIntExtra(PhonePlayerIntent.EXTRA_ACCENT, getColor(R.color.phone_player_accent)),
        ::loadEpisode,
    ).apply {
        setOnDismissListener {
            episodePanel = null
            bumpControls()
        }
        show()
        if (!isPortraitCard()) {
            window?.decorView?.systemUiVisibility =
                this@showEpisodeMenu.window.decorView.systemUiVisibility
        }
    }
}

/** Ask Dart for [index]'s stream, then play it. */
@UnstableApi
internal fun PhonePlayerActivity.loadEpisode(index: Int) {
    if (index < 0 || index >= episodeCount || switching) return
    hideNextUpCard()
    resetZoom()
    val generation = ++mediaGeneration
    attemptedUrls.clear()
    refreshedForbiddenLinks = false
    val ch = PhonePlayerBridge.channel ?: return
    val p = player
    sendProgress()
    p?.pause() // don't leave the old episode running under the spinner
    playbackStarted = false
    updateSegmentButton(null)
    handler.removeCallbacks(startTimeout)
    switching = true
    if (!everPlayed) {
        showLoading(episodeLabels.getOrNull(index))
    } else {
        // Miniplayer-contained switch (MPV watch-page parity): the page and
        // chrome stay up with the new episode's header while the source
        // resolves — no fullscreen backdrop. The index moves first so a
        // retry/failover during the switch targets the new episode
        // (progress for the old one was already saved above).
        currentIndex = index
        episodeText.text = episodeLabels.getOrNull(index) ?: ""
        loadingEpisode.text = episodeText.text
        updateEpisodeNavigation()
        refreshWatchInfo()
        bumpControls()
        setBuffering(true)
    }
    // Just past Dart's 60s wait for a source the viewer picked (a slow one like
    // XD Movies needs ~30s); Dart answers sooner for everything else.
    handler.postDelayed(resolveTimeout, 65_000L)
    ch.invokeMethod(
        "resolveEpisode",
        mapOf("index" to index),
        object : io.flutter.plugin.common.MethodChannel.Result {
            override fun success(result: Any?) {
                @Suppress("UNCHECKED_CAST")
                val m = result as? Map<String, Any?>
                if (generation != mediaGeneration) return
                if (m == null) failSwitch() else applyResolved(index, m, generation)
            }
            override fun error(code: String, msg: String?, details: Any?) {
                if (generation == mediaGeneration) failSwitch()
            }
            override fun notImplemented() {
                if (generation == mediaGeneration) failSwitch()
            }
        },
    )
}

@UnstableApi
internal fun PhonePlayerActivity.failSwitch(message: String? = null) {
    switching = false
    handler.removeCallbacks(resolveTimeout)
    showLoadError(message ?: getString(R.string.phone_player_error_load))
}

@UnstableApi
internal fun PhonePlayerActivity.headersFrom(raw: Any?): Map<String, String> {
    val map = raw as? Map<*, *> ?: return emptyMap()
    val out = LinkedHashMap<String, String>()
    for ((key, value) in map) {
        if (key is String && value is String) out[key] = value
    }
    return out
}

@Suppress("UNCHECKED_CAST")
@UnstableApi
internal fun PhonePlayerActivity.applyResolved(index: Int, m: Map<String, Any?>, generation: Int) {
    if (generation != mediaGeneration) return
    val url = m["url"] as? String
    if (url.isNullOrEmpty()) { failSwitch(); return }
    handler.removeCallbacks(resolveTimeout)
    currentIndex = index
    episodeText.text = m["episodeLabel"] as? String ?: episodeLabels.getOrNull(index) ?: ""
    loadingEpisode.text = episodeText.text
    setLoadingStatus(getString(R.string.phone_player_status_starting))
    updateEpisodeNavigation()
    loadStream(
        url = url,
        headers = headersFrom(m["headers"]),
        subs = subtitlesFrom(
            (m["subUrls"] as? List<String>) ?: emptyList(),
            (m["subLangs"] as? List<String>) ?: emptyList(),
            (m["subLabels"] as? List<String>) ?: emptyList(),
            (m["subFormats"] as? List<String>) ?: emptyList(),
            (m["subDefaults"] as? List<Boolean>) ?: emptyList(),
        ),
        mime = m["mimeType"] as? String,
        positionMs = (m["positionMs"] as? Number)?.toLong() ?: 0L,
        drmKid = m["drmKid"] as? String,
        drmKey = m["drmKey"] as? String,
    )
    switching = false // the new media's buffering drives the spinner now
    bumpControls()
}

@UnstableApi
internal fun PhonePlayerActivity.showSourceMenu() {
    val ch = PhonePlayerBridge.channel ?: return
    handler.removeCallbacks(hideRunnable)
    // A tap mid-load otherwise showed nothing until the stream itself
    // started — this request queues behind that same in-flight resolve
    // on the JS engine's one-at-a-time lane (see sourcesFor on the Dart
    // side), so a plain spinner-only wait looked like the tap did
    // nothing. Open feedback immediately instead of waiting on it.
    val index = currentIndex
    val generation = mediaGeneration
    var canceled = false
    val waiting = android.app.AlertDialog.Builder(this, R.style.PhonePlayerDialog)
        .setMessage(R.string.phone_player_watch_loading_mirrors).create()
    waiting.setOnCancelListener { canceled = true }
    waiting.show()
    PhoneWatchMotion.enter(waiting)
    ch.invokeMethod(
        "sourcesFor",
        mapOf("index" to index, "sessionId" to sessionId),
        object : io.flutter.plugin.common.MethodChannel.Result {
            override fun success(result: Any?) {
                waiting.dismiss()
                if (canceled || !uiAlive() || currentIndex != index || mediaGeneration != generation) return
                val choices = mapList(result)
                if (choices.isEmpty()) {
                    toast("Couldn't load sources")
                    bumpControls()
                    return
                }
                val labels = choices.mapIndexed { i, source ->
                    val label = (source["label"] as? String).orEmpty()
                        .ifBlank { "Server ${i + 1}" }
                    val quality = (source["quality"] as? String).orEmpty()
                    if (quality.isEmpty() || label.contains(quality)) label
                    else "$label · $quality"
                }.toTypedArray()
                val selected = choices.indexOfFirst { it["url"] == currentUrl }
                PhonePlayerSheet(this@showSourceMenu)
                    .setTitle(getString(R.string.phone_player_title_sources))
                    .setSingleChoiceItems(labels, selected) { dialog, which ->
                        dialog.dismiss()
                        if (which != selected && currentIndex == index && mediaGeneration == generation) {
                            playMirror(choices[which])
                        }
                    }
                    .setOnDismissListener { bumpControls() }
                    .showForPlayer().listView.setOnItemLongClickListener { _, _, which, _ ->
                        val url = choices.getOrNull(which)?.get("url") as? String
                        if (!url.isNullOrEmpty()) {
                            val clipboard = getSystemService(android.content.Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
                            clipboard.setPrimaryClip(android.content.ClipData.newPlainText("Video link", url))
                            toast("Link copied")
                        }
                        true
                    }
            }

            override fun error(code: String, msg: String?, details: Any?) {
                waiting.dismiss()
                if (canceled || !uiAlive() || currentIndex != index || mediaGeneration != generation) return
                toast("Couldn't load sources")
                bumpControls()
            }

            override fun notImplemented() {
                waiting.dismiss()
                if (canceled || !uiAlive() || currentIndex != index || mediaGeneration != generation) return
                toast("Couldn't load sources")
                bumpControls()
            }
        },
    )
}

@UnstableApi
internal fun PhonePlayerActivity.failover(forbidden: Boolean = false) {
    if (failoverInFlight || engineFallbackRequested) return
    val channel = PhonePlayerBridge.channel
    // A torrent can never play in ExoPlayer — yield to mpv even when the
    // auto-switch toggle is off. Mirrors Dart isTorrentUrl (magnet: / .torrent).
    val u = currentUrl.trim().lowercase()
    val unplayableTorrent = u.startsWith("magnet:") || u.endsWith(".torrent")
    if ((!intent.getBooleanExtra(PhonePlayerIntent.EXTRA_AUTO_ENGINE_FALLBACK, false) && !unplayableTorrent) || channel == null) {
        failoverMirrors(forbidden)
        return
    }
    failoverInFlight = true
    val generation = mediaGeneration
    val index = currentIndex
    val url = currentUrl
    fun complete(switchEngine: Boolean) {
        if (!uiAlive()) return
        failoverInFlight = false
        if (generation != mediaGeneration || index != currentIndex || url != currentUrl) return
        if (switchEngine) {
            engineFallbackRequested = true
            finish()
        } else {
            failoverMirrors(forbidden)
        }
    }
    channel.invokeMethod("tryOtherPlayer", mapOf(
        "sessionId" to sessionId, "index" to index, "url" to url,
        "positionMs" to (player?.currentPosition ?: 0L),
    ), object : io.flutter.plugin.common.MethodChannel.Result {
        override fun success(result: Any?) = complete(result == true)
        override fun error(code: String, message: String?, details: Any?) = complete(false)
        override fun notImplemented() = complete(false)
    })
}

@UnstableApi
internal fun PhonePlayerActivity.failoverMirrors(forbidden: Boolean, refresh: Boolean = false) {
    if (failoverInFlight) return
    val ch = PhonePlayerBridge.channel ?: run { finish(); return }
    failoverInFlight = true
    if (loadingOverlay.visibility == View.VISIBLE) {
        setLoadingStatus(getString(R.string.phone_player_status_retrying))
    } else {
        setBuffering(true)
    }
    val requestedIndex = currentIndex
    val requestedUrl = currentUrl
    val generation = mediaGeneration
    val position = player?.currentPosition ?: 0L
    ch.invokeMethod(
        "sourcesFor",
        mapOf("index" to requestedIndex, "sessionId" to sessionId, "refresh" to refresh),
        object : io.flutter.plugin.common.MethodChannel.Result {
            override fun success(result: Any?) {
                if (!uiAlive()) return
                if (generation != mediaGeneration ||
                    requestedIndex != currentIndex ||
                    requestedUrl != currentUrl
                ) {
                    failoverInFlight = false
                    return
                }
                failoverInFlight = false
                mirrors = mapList(result)
                val next = mirrors.firstOrNull { source ->
                    val url = source["url"] as? String
                    url != null && url !in attemptedUrls
                }
                if (next == null && forbidden && !refreshedForbiddenLinks) {
                    refreshedForbiddenLinks = true
                    failoverMirrors(forbidden, refresh = true)
                } else if (next == null) {
                    failoverFailed()
                } else {
                    playMirror(next, position, generation)
                }
            }

            override fun error(code: String, msg: String?, details: Any?) {
                if (!uiAlive()) return
                if (generation != mediaGeneration) return
                failoverFailed()
            }

            override fun notImplemented() {
                if (!uiAlive()) return
                if (generation != mediaGeneration) return
                failoverFailed()
            }
        },
    )
}

@UnstableApi
internal fun PhonePlayerActivity.failoverFailed() {
    failoverInFlight = false
    if (playbackStarted) {
        toast("All sources failed")
        finish()
    } else {
        failSwitch(getString(R.string.phone_player_error_load))
    }
}

@UnstableApi
internal fun PhonePlayerActivity.mapList(result: Any?): List<Map<String, Any?>> {
    val list = result as? List<*> ?: return emptyList()
    return list.mapNotNull { item ->
        val map = item as? Map<*, *> ?: return@mapNotNull null
        map.entries.associate { (key, value) -> key.toString() to value }
    }
}

@UnstableApi
internal fun PhonePlayerActivity.uiAlive(): Boolean = !isFinishing && !isDestroyed

/** Dart reporting progress (translation) on the player's own screen. */
@UnstableApi
internal fun PhonePlayerActivity.showToast(message: String) = runOnUiThread { toast(message) }

@UnstableApi
internal fun PhonePlayerActivity.toast(message: String) {
    android.widget.Toast.makeText(this, message, android.widget.Toast.LENGTH_SHORT).show()
}

@Suppress("UNCHECKED_CAST")
@UnstableApi
internal fun PhonePlayerActivity.playMirror(
    m: Map<String, Any?>,
    positionMs: Long? = null,
    generation: Int? = null,
) {
    val url = m["url"] as? String ?: return
    if (generation == null) mediaGeneration++
    val keep = positionMs ?: (player?.currentPosition ?: 0L)
    loadStream(
        url = url,
        headers = headersFrom(m["headers"]),
        subs = subtitlesFrom(
            (m["subUrls"] as? List<String>) ?: emptyList(),
            (m["subLangs"] as? List<String>) ?: emptyList(),
            (m["subLabels"] as? List<String>) ?: emptyList(),
            (m["subFormats"] as? List<String>) ?: emptyList(),
            (m["subDefaults"] as? List<Boolean>) ?: emptyList(),
        ),
        mime = m["mimeType"] as? String,
        positionMs = keep,
        drmKid = m["drmKid"] as? String,
        drmKey = m["drmKey"] as? String,
    )
    if (loadingOverlay.visibility == View.VISIBLE) {
        setLoadingStatus(getString(R.string.phone_player_status_starting))
    }
}
