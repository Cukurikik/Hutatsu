package com.hutatsu.app

import androidx.media3.common.C
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.Player
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.CaptionStyleCompat

// Extracted from TvPlayerActivity (god file ronde 5): extension functions
// on TvPlayerActivity, same package. Pure mechanical move, no behavior change.

/**
 * Fingerprint of the options the phone remote last saw (player instance,
 * episode, url, track list). Source/track commands carry it back so a pick
 * made from a stale list is rejected instead of selecting the wrong item.
 */
@UnstableApi
internal fun TvPlayerActivity.companionOptionsVersion() = "${System.identityHashCode(this)}:$currentIndex:${currentUrl?.hashCode()}:${player?.currentTracks?.hashCode()}"

/**
 * Snapshots player capabilities, options and progress for contextual remote
 * controls. [CompanionReceiver] sends this JSON to the phone as the reply to
 * a state poll and after every command: title/episode, position/duration,
 * playing/buffering, volume, skip availability, tracks, sources and the
 * `optionsVersion` the phone must echo back. `player` and `settingsVersion`
 * tell the phone which TV settings it can offer. Each source also carries
 * optional `selected` (the one playing) and `kind` (sub/dub/raw, or null)
 * that older phones ignore. Main thread only.
 */
@UnstableApi
fun TvPlayerActivity.companionState(): org.json.JSONObject {
    val p = player
    val tracks = org.json.JSONArray()
    p?.currentTracks?.groups?.forEachIndexed { groupIndex, group ->
        for (i in 0 until group.length) {
            if (!group.isTrackSupported(i)) continue
            val format = group.getTrackFormat(i)
            val label = if (group.type == C.TRACK_TYPE_VIDEO && format.height > 0) "${format.height}p"
                else format.label ?: format.language ?: "Track ${i + 1}"
            tracks.put(org.json.JSONObject().put("group", groupIndex).put("track", i)
                .put("type", group.type).put("label", label).put("selected", group.isTrackSelected(i)))
        }
    }
    return org.json.JSONObject().put("active", p != null)
        .put("player", "native").put("settingsVersion", 1)
        .put("appForeground", CompanionVisibility.foreground).put("playerForeground", CompanionVisibility.playerForeground)
        .put("megaSkipEnabled", intent.getBooleanExtra(TvPlayerActivity.EXTRA_MEGASKIP, true)).put("megaSkipSeconds", megaSkipSecs)
        .put("canSkipIntro", skipIntroEnabled && skipIntervals.any { (p?.currentPosition ?: -1) >= it.start && (p?.currentPosition ?: -1) < it.end })
        .put("skipLabel", if (isSkipTitleInitialized()) skipTitle.text.toString() else getString(R.string.tv_skip_intro))
        .put("title", intent.getStringExtra(TvPlayerActivity.EXTRA_TITLE) ?: "Hutatsu")
        .put("episodeLabel", episodeLabels.getOrNull(currentIndex) ?: intent.getStringExtra(TvPlayerActivity.EXTRA_EP_LABEL) ?: "")
        .put("episodeIndex", currentIndex).put("episodes", org.json.JSONArray(episodeLabels.toList()))
        .put("optionsVersion", companionOptionsVersion())
        .put("positionMs", p?.currentPosition ?: 0).put("durationMs", (p?.duration ?: 0).coerceAtLeast(0))
        .put("bufferedMs", (p?.bufferedPosition ?: 0).coerceAtLeast(0)) // remote draws it behind the seek bar
        .put("playing", p?.playWhenReady == true).put("buffering", switching || p?.playbackState == Player.STATE_BUFFERING)
        .put("volume", ((p?.volume ?: 1f) * 100).toInt())
        .put("playbackError", p?.playerError?.message ?: org.json.JSONObject.NULL)
        .put("tracks", tracks).put("sources", org.json.JSONArray(episodeSources.mapIndexed { index, source ->
            org.json.JSONObject().put("index", index).put("label", source["label"] ?: "Source ${index + 1}")
                .put("selected", source["url"] == (currentSourceUrl ?: currentUrl))
                .put("kind", (source["kind"] as? String)?.takeIf { it == "sub" || it == "dub" || it == "raw" }
                    ?: if (availableCategories.size > 1) category else org.json.JSONObject.NULL)
        }))
        // The Info popover's rows, for the phone's quick Info sheet.
        .put("info", org.json.JSONArray(infoEntries().mapNotNull { (label, value) ->
            value?.takeIf { it.isNotBlank() }?.let {
                org.json.JSONObject().put("label", getString(label)).put("value", it)
            }
        }))
}

/**
 * Applies allowlisted playback commands and rejects stale source/track selections.
 * [command] is the phone's JSON with an `action` (toggle, seek, episode,
 * source, track, ...) plus its fields. Called by
 * [CompanionReceiver] on the main thread; invalid or stale requests throw,
 * and the receiver turns the exception message into the phone's error text.
 */
@UnstableApi
fun TvPlayerActivity.companionCommand(command: org.json.JSONObject) {
    val p = player ?: error("Player is not ready")
    when (command.getString("action")) {
        "toggle" -> { userPaused = p.playWhenReady; if (userPaused) p.pause() else p.play(); reportTiming(playing = !userPaused) }
        "rewind", "forward" -> seekBy(if (command.getString("action") == "rewind") -10000 else 10000)
        "previous", "next" -> {
            check(!switching) { "An episode is already loading" }
            val index = currentIndex + if(command.getString("action") == "previous") -1 else 1
            require(index in 0 until episodeCount) { "No episode in that direction" }; loadEpisode(index)
        }
        "skipIntro" -> { check(skipIntroEnabled) { "Skip Intro is disabled in settings." }; performIntroSkip() }
        "megaSkip" -> { check(intent.getBooleanExtra(TvPlayerActivity.EXTRA_MEGASKIP, true)) { "Mega Skip is disabled in settings." }; seekBy(megaSkipSecs * 1000L) }
        "playing" -> {
            val playing = command.getBoolean("value")
            userPaused = !playing
            if (playing) p.play() else p.pause()
            reportTiming(playing = playing)
        }
        "seek", "seekBy" -> {
            check(p.isCurrentMediaItemSeekable) { "This stream cannot seek" }
            val target = if (command.getString("action") == "seek") command.getLong("positionMs")
                else p.currentPosition + command.getLong("deltaMs").coerceIn(-60000, 60000)
            p.seekTo(target.coerceIn(0, p.duration.coerceAtLeast(0)))
        }
        "volume" -> p.volume = command.getInt("value").coerceIn(0, 100) / 100f
        // The phone's Info button: show the same Info popover on the TV.
        "info" -> { showControls(); openInfoPanel() }
        // The phone's Info sheet scrolled: move the TV's Info panel to the same spot
        // (`fraction` 0 = top, 1 = bottom).
        "infoScroll" -> if (menuOpen && menuOpener === btnInfo) {
            val scroll = menuPanel as android.widget.ScrollView
            val range = (menuContent.height - scroll.height + scroll.paddingTop + scroll.paddingBottom).coerceAtLeast(0)
            scroll.smoothScrollTo(0, (command.optDouble("fraction", 0.0).coerceIn(0.0, 1.0) * range).toInt())
        }
        // The phone's Info sheet closed: close the TV's Info panel too, and leave the
        // button row so the controls fade away again like after any other phone tap.
        "infoClose" -> if (menuOpen && menuOpener === btnInfo) { closeMenu(); exitRow() }
        "episode" -> {
            val index = command.getInt("index")
            require(index in 0 until episodeCount) { "No episode in that direction" }
            check(!switching) { "An episode is already loading" }
            loadEpisode(index)
        }
        "source" -> {
            check(command.optString("optionsVersion") == companionOptionsVersion()) { "Player options changed. Open the source list again." }
            check(command.getInt("episodeIndex") == currentIndex && !switching) { "Episode changed. Refresh and try again." }
            val index = command.getInt("index")
            require(index in episodeSources.indices) { "Source unavailable" }
            loadSource(index)
        }
        "track" -> {
            check(command.optString("optionsVersion") == companionOptionsVersion()) { "Player options changed. Open the track list again." }
            check(command.getInt("episodeIndex") == currentIndex && !switching) { "Episode changed. Refresh and try again." }
            val type = command.getInt("type")
            require(type in listOf(C.TRACK_TYPE_AUDIO, C.TRACK_TYPE_VIDEO, C.TRACK_TYPE_TEXT))
            val index = command.getInt("group")
            if (index < 0) {
                p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
                    .clearOverridesOfType(type).setTrackTypeDisabled(type, type == C.TRACK_TYPE_TEXT).build()
            } else {
                val group = p.currentTracks.groups.getOrNull(index) ?: error("Track list changed")
                val track = command.getInt("track")
                require(group.type == type && track in 0 until group.length && group.isTrackSupported(track))
                applyOverride(type, group, track)
            }
        }
        else -> error("Unknown playback command")
    }
}

/**
 * Applies TV player settings sent from the phone remote (via Dart's
 * `receiverPlayerSettings`). Only the keys present in [settings] change:
 * subtitleScale, subtitlePosition, subtitleColorHex, subtitleBgOpacity,
 * subtitleOutlineType (+ subtitleEdgeType), speed, sleepMinutes and
 * subtitleFont. Dart has already saved the prefs, so nothing is echoed back
 * except the font, which [applyCaptionFont] stages through Dart. Main thread only.
 */
@UnstableApi
fun TvPlayerActivity.companionSettings(settings: org.json.JSONObject) {
    var style = false
    if (settings.has("subtitleScale")) {
        subScale = settings.getDouble("subtitleScale").toFloat(); style = true
    }
    if (settings.has("subtitlePosition")) {
        subPositionPref = settings.getInt("subtitlePosition").coerceIn(0, 100); style = true
    }
    if (settings.has("subtitleColorHex")) {
        val hex = settings.getString("subtitleColorHex")
        subColorHex = hex; subFg = parseColorHex(hex); style = true
    }
    if (settings.has("subtitleBgOpacity")) {
        subBgOpacity = settings.getDouble("subtitleBgOpacity").toFloat().coerceIn(0f, 1f)
        subBgColor = ((subBgOpacity * 255).toInt() shl 24); style = true
    }
    if (settings.has("subtitleOutlineType")) {
        subOutlineId = settings.getString("subtitleOutlineType")
        subEdgeType = settings.optInt("subtitleEdgeType", CaptionStyleCompat.EDGE_TYPE_OUTLINE); style = true
    }
    if (settings.has("speed")) {
        speed = settings.getDouble("speed").toFloat().coerceIn(0.25f, 4f)
        if (!speedEngaged) player?.playbackParameters = PlaybackParameters(speed)
        if (isBtnSpeedInitialized()) updateSpeedPillLabel()
    }
    if (settings.has("sleepMinutes")) companionSleep(settings.getInt("sleepMinutes"))
    if (style) applySubtitleStyleLive()
    if (settings.has("subtitleFont")) {
        val font = settings.getString("subtitleFont")
        if (font != subFontFamily) applyCaptionFont(font)
    }
}

/**
 * Sets the remote's sleep timer: [minutes] 0 = off, -1 = stop at the end of
 * this episode, 1..600 = pause after that many minutes. Replaces any timer
 * already running. Main thread only.
 */
@UnstableApi
fun TvPlayerActivity.companionSleep(minutes: Int) {
    handler.removeCallbacks(sleepRunnable)
    sleepEndsAt = 0L
    sleepEndOfEpisode = minutes == -1
    if (minutes > 0) {
        val delay = minutes.coerceAtMost(600) * 60_000L
        sleepEndsAt = android.os.SystemClock.elapsedRealtime() + delay
        handler.postDelayed(sleepRunnable, delay)
    }
}

/**
 * Live values the TV settings snapshot reads from this player: `speed` and
 * `sleepMinutes` (0 = off, -1 = end of episode, otherwise minutes left,
 * rounded up). Main thread only; read via `receiverPlayerLive`.
 */
@UnstableApi
fun TvPlayerActivity.companionLive(): Map<String, Any?> = mapOf(
    "speed" to speed.toDouble(),
    "sleepMinutes" to when {
        sleepEndOfEpisode -> -1
        sleepEndsAt > 0L -> kotlin.math.ceil((sleepEndsAt - android.os.SystemClock.elapsedRealtime()).coerceAtLeast(0) / 60000.0).toInt().coerceAtLeast(1)
        else -> 0
    },
)
