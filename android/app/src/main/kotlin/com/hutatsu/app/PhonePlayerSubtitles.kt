package com.hutatsu.app

import android.content.Intent
import androidx.media3.common.C
import androidx.media3.common.MediaItem
import androidx.media3.common.PlaybackParameters
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.text.Cue
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.CaptionStyleCompat
import java.util.Locale

// Extracted from PhonePlayerActivity (god file ronde 5): extension functions
// on PhonePlayerActivity, same package. Pure mechanical move, no behavior change.

/** Built from the player's own tracks: by now it knows about embedded
 *  text tracks Dart never saw. */
@UnstableApi
internal fun PhonePlayerActivity.applySubtitlePreference(tracks: Tracks) {
    if (subtitlePreferenceApplied) return
    val p = player ?: return
    if (subtitlePreference.isEmpty()) {
        subtitlePreferenceApplied = true
        return
    }
    if (subtitlePreference == "off") {
        p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
            .clearOverridesOfType(C.TRACK_TYPE_TEXT)
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true)
            .build()
        subtitlePreferenceApplied = true
        return
    }
    for (group in tracks.groups.filter { it.type == C.TRACK_TYPE_TEXT }) {
        for (index in 0 until group.length) {
            val language = group.getTrackFormat(index).language
            if (languageMatches(language)) {
                p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
                    .clearOverridesOfType(C.TRACK_TYPE_TEXT)
                    .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
                    .addOverride(TrackSelectionOverride(group.mediaTrackGroup, index))
                    .build()
                subtitlePreferenceApplied = true
                return
            }
        }
    }
}

@UnstableApi
internal fun PhonePlayerActivity.languageMatches(language: String?, preference: String = subtitlePreference): Boolean {
    val candidate = language?.replace('_', '-')?.lowercase() ?: return false
    val wanted = preference.replace('_', '-').lowercase()
    if (candidate == wanted || candidate.startsWith("$wanted-")) return true
    val wantedName = Locale.forLanguageTag(wanted)
        .getDisplayLanguage(Locale.getDefault())
    val candidateName = Locale.forLanguageTag(candidate)
        .getDisplayLanguage(Locale.getDefault())
    return wantedName.isNotEmpty() && candidateName.equals(wantedName, ignoreCase = true)
}

@UnstableApi
internal fun PhonePlayerActivity.showSubtitleMenu() {
    val p = player ?: return
    handler.removeCallbacks(hideRunnable)
    val groups = p.currentTracks.groups.filter { it.type == C.TRACK_TYPE_TEXT }
    val labels = mutableListOf("Off")
    val picks = mutableListOf<TrackSelectionOverride?>(null)
    for (g in groups) {
        for (i in 0 until g.length) {
            val f = g.getTrackFormat(i)
            labels += f.label ?: f.language ?: "Track ${labels.size}"
            picks += TrackSelectionOverride(g.mediaTrackGroup, i)
        }
    }
    if (labels.size == 1) {
        android.widget.Toast
            .makeText(this, "No subtitles in this stream", android.widget.Toast.LENGTH_SHORT)
            .show()
        bumpControls()
        return
    }
    PhonePlayerSheet(this)
        .setTitle(getString(R.string.phone_player_title_subtitles))
        .setItems(labels.toTypedArray()) { _, which ->
            selectTextTrack(picks[which])
        }
        .setOnDismissListener { bumpControls() }
        .showForPlayer()
}

@UnstableApi
internal fun PhonePlayerActivity.showSpeedMenu() {
    val p = player ?: return
    handler.removeCallbacks(hideRunnable)
    val rates = floatArrayOf(0.5f, 0.75f, 1f, 1.25f, 1.5f, 2f, 2.5f, 3f, 4f, 5f)
    val checked = rates.indexOfFirst { kotlin.math.abs(it - p.playbackParameters.speed) < 0.001f }
    val labels = rates.map { "${it}x" }.toTypedArray()
    PhonePlayerSheet(this)
        .setTitle(getString(R.string.phone_player_title_speed))
        .setChips(labels, checked) { dialog, which ->
            dialog.dismiss()
            p.playbackParameters = PlaybackParameters(rates[which])
            bumpControls()
        }
        .setOnDismissListener { bumpControls() }
        .showForPlayer()
}

@UnstableApi
internal fun PhonePlayerActivity.selectAudioTrack(pick: TrackSelectionOverride?) {
    val p = player ?: return
    p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
        .clearOverridesOfType(C.TRACK_TYPE_AUDIO)
        .setTrackTypeDisabled(C.TRACK_TYPE_AUDIO, false)
        .apply { if (pick != null) addOverride(pick) }
        .build()
    bumpControls()
}

@UnstableApi
internal fun PhonePlayerActivity.selectTextTrack(pick: TrackSelectionOverride?) {
    val p = player ?: return
    p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
        .clearOverridesOfType(C.TRACK_TYPE_TEXT)
        .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, pick == null)
        .apply { if (pick != null) addOverride(pick) }
        .build()
    reportSubtitleChoice(pick)
    bumpControls()
}

/** Tell Dart the user's subtitle pick so the show remembers it. 'off'
 * when track selection is disabled, else the track's BCP-47 language. */
@UnstableApi
internal fun PhonePlayerActivity.reportSubtitleChoice(pick: TrackSelectionOverride?) {
    val ch = PhonePlayerBridge.channel ?: return
    var choice = "off"
    val tracks = player?.currentTracks
    val group = tracks?.groups?.find { it.mediaTrackGroup == pick?.mediaTrackGroup }
    val lang = pick?.trackIndices?.firstOrNull()?.let {
        group?.getTrackFormat(it)?.language
    }
    if (pick != null && lang.isNullOrBlank()) return
    if (!lang.isNullOrEmpty()) choice = lang
    ch.invokeMethod(
        "rememberSubtitle",
        mapOf("sessionId" to sessionId, "choice" to choice),
    )
}

@UnstableApi
internal fun PhonePlayerActivity.renderSubtitleCues(cues: List<Cue>) {
    val positioned = SubtitleCuePositioning.position(cues, subtitlePosition, 0.0533f * subtitleScale)
    playerView.subtitleView?.setCues(
        SubtitleOutline.apply(
            positioned,
            SubtitleOutline.look(subtitleOutlineType, subtitleOutlineWidth),
            subtitleEdgeColor,
        ),
    )
}

@UnstableApi
internal fun PhonePlayerActivity.applySubtitleStyle() {
    playerView.subtitleView?.apply {
        setStyle(CaptionStyleCompat(
            subtitleForeground,
            subtitleBackground,
            android.graphics.Color.TRANSPARENT,
            // The outline is drawn per word by SubtitleOutline instead.
            CaptionStyleCompat.EDGE_TYPE_NONE,
            subtitleEdgeColor,
            subtitleTypeface,
        ))
        setFractionalTextSize(0.0533f * subtitleScale)
    }
    player?.currentCues?.let { renderSubtitleCues(it.cues) }
}

@UnstableApi
internal fun PhonePlayerActivity.updateSubtitleFont(path: String?) {
    if (subtitleFontPath == path) return
    subtitleFontPath = path
    subtitleTypeface = path?.let {
        runCatching { android.graphics.Typeface.createFromFile(it) }.getOrNull()
    }
}

@UnstableApi
internal fun PhonePlayerActivity.updateSubtitleStyle(
    scale: Float, position: Int, foreground: Int, background: Int,
    outlineType: String, outlineWidth: Float, edgeColor: Int, fontPath: String?,
) {
    subtitleScale = scale.coerceIn(0.25f, 5f)
    subtitlePosition = position.coerceIn(0, 100)
    subtitleForeground = foreground
    subtitleBackground = background
    subtitleOutlineType = outlineType
    subtitleOutlineWidth = outlineWidth
    subtitleEdgeColor = edgeColor
    updateSubtitleFont(fontPath)
    applySubtitleStyle()
}

@UnstableApi
internal fun PhonePlayerActivity.showSubtitleStyle() {
    if (subtitleStyleDialog?.isShowing != true) {
        subtitleStyleDialog = PhonePlayerBridge.openFlutterSheet(this, "openSubtitleStyle")
    }
}

/** "Arabic" for "ar"; the raw code only when the phone has no name for it. */
@UnstableApi
internal fun PhonePlayerActivity.languageName(code: String?): String? {
    if (code.isNullOrBlank() || code == "und") return null
    val name = Locale.forLanguageTag(code.replace('_', '-')).getDisplayLanguage(Locale.getDefault())
    return name.takeIf { it.isNotBlank() && !it.equals(code, ignoreCase = true) }?.replaceFirstChar { it.titlecase() } ?: code
}

@UnstableApi
internal fun PhonePlayerActivity.trackLabel(f: androidx.media3.common.Format, fallback: String): String =
    f.label?.takeIf { it.isNotBlank() } ?: languageName(f.language) ?: fallback

/** "5.1 · EAC3" the way the MPV sheet shows an audio track's detail. */
@UnstableApi
internal fun PhonePlayerActivity.audioDetail(f: androidx.media3.common.Format): String? {
    val channels = when (f.channelCount) {
        androidx.media3.common.Format.NO_VALUE, 0 -> null
        1 -> "Mono"
        2 -> "Stereo"
        6 -> "5.1"
        8 -> "7.1"
        else -> "${f.channelCount} ch"
    }
    val codec = f.sampleMimeType?.substringAfterLast('/')?.removePrefix("vnd.")
        ?.substringBefore('.')?.uppercase()?.takeIf { it.isNotBlank() }
    return listOfNotNull(channels, codec).joinToString(" · ").ifEmpty { null }
}

@UnstableApi
internal fun PhonePlayerActivity.preferredLanguageLabel(): String {
    val name = when (subtitlePreference) {
        "" -> "Auto"
        "off" -> "Off"
        else -> languageName(subtitlePreference) ?: subtitlePreference.uppercase()
    }
    return "Preferred language: $name"
}

@UnstableApi
internal fun PhonePlayerActivity.showTracksMenu() {
    val p = player ?: return
    handler.removeCallbacks(hideRunnable)
    val tracks = p.currentTracks
    val audioTracks = tracks.groups.filter { it.type == C.TRACK_TYPE_AUDIO }
        .flatMap { g -> (0 until g.length).map { g to it } }
    val textTracks = tracks.groups.filter { it.type == C.TRACK_TYPE_TEXT }
        .flatMap { g -> (0 until g.length).map { g to it } }
    val audioRows = mutableListOf<PhonePlayerSheet.SheetRow>()
    val subtitleRows = mutableListOf<PhonePlayerSheet.SheetRow>()

    // Sub / Dub: the same title in another version, routed back through
    // Dart's catalogue resolution (same episode, position kept).
    if (categories.size > 1) {
        for (cat in categories) {
            val name = when (cat.lowercase()) {
                "dub" -> getString(R.string.phone_player_version_dub)
                else -> getString(R.string.phone_player_version_sub)
            }
            audioRows += PhonePlayerSheet.SheetRow(name.uppercase(), selected = cat == currentCategory) {
                if (cat != currentCategory) switchCategory(cat) else bumpControls()
            }
        }
    }
    val audioOverride = audioTracks.indexOfFirst { (group, index) ->
        group.isTrackSelected(index) && p.trackSelectionParameters.overrides.containsKey(group.mediaTrackGroup)
    }
    audioRows += PhonePlayerSheet.SheetRow("Auto", selected = audioOverride < 0) { selectAudioTrack(null) }
    audioTracks.forEachIndexed { i, (g, idx) ->
        val f = g.getTrackFormat(idx)
        audioRows += PhonePlayerSheet.SheetRow(
            trackLabel(f, "Audio ${i + 1}"), detail = audioDetail(f), selected = audioOverride == i,
        ) { selectAudioTrack(TrackSelectionOverride(g.mediaTrackGroup, idx)) }
    }

    val textOff = p.trackSelectionParameters.disabledTrackTypes.contains(C.TRACK_TYPE_TEXT)
    val textIndex = if (textOff) -1 else textTracks.indexOfFirst { (group, index) -> group.isTrackSelected(index) }
    subtitleRows += PhonePlayerSheet.SheetRow(
        preferredLanguageLabel(), icon = R.drawable.sheet_ic_language,
    ) { requestSubtitleLanguage() }
    subtitleRows += PhonePlayerSheet.SheetRow("Off", selected = textOff || textIndex < 0) { selectTextTrack(null) }
    if (intent.getBooleanExtra(PhonePlayerIntent.EXTRA_STREMIO_SUBTITLES, false)) {
        subtitleRows += PhonePlayerSheet.SheetRow("Addon subtitles…", icon = R.drawable.sheet_ic_addon) {
            showAddonSubtitles()
        }
    }
    textTracks.forEachIndexed { i, (g, idx) ->
        val f = g.getTrackFormat(idx)
        subtitleRows += PhonePlayerSheet.SheetRow(trackLabel(f, "Track ${i + 1}"), selected = textIndex == i) {
            selectTextTrack(TrackSelectionOverride(g.mediaTrackGroup, idx))
        }
    }

    // Always in reach: pinned under the two lists, not buried in them.
    val footer = listOf(
        PhonePlayerSheet.SheetRow("Search online", icon = R.drawable.sheet_ic_search) {
            if (subtitleStyleDialog?.isShowing != true) {
                subtitleStyleDialog = PhonePlayerBridge.openFlutterSheet(this, "openOnlineSubtitles")
            }
        },
        PhonePlayerSheet.SheetRow("Load from file", icon = R.drawable.sheet_ic_file) { pickSubtitleFile() },
        PhonePlayerSheet.SheetRow("Translate", icon = R.drawable.sheet_ic_translate) { translateSubtitle() },
        PhonePlayerSheet.SheetRow("Subtitle delay", icon = R.drawable.sheet_ic_delay) { showSubtitleDelay() },
        PhonePlayerSheet.SheetRow(getString(R.string.phone_player_subtitle_style), icon = R.drawable.sheet_ic_captions) {
            showSubtitleStyle()
        },
    )
    PhonePlayerSheet(this)
        .setAudioSubtitleSheet(audioRows, subtitleRows, footer)
        .setOnDismissListener { bumpControls() }
        .showForPlayer()
}

/** The saved language pick, from the same Flutter picker the MPV sheet uses. */
@UnstableApi
internal fun PhonePlayerActivity.requestSubtitleLanguage() {
    if (subtitleStyleDialog?.isShowing != true) {
        subtitleStyleDialog = PhonePlayerBridge.openFlutterSheet(this, "openSubtitleLanguage")
    }
}

/** Dart saved a new preferred subtitle language; apply it to this stream. */
@UnstableApi
internal fun PhonePlayerActivity.updateSubtitlePreference(value: String) {
    subtitlePreference = value
    subtitlePreferenceApplied = false
    if (value.isEmpty()) return
    player?.currentTracks?.let(::applySubtitlePreference)
}

/**
 * Adds [track] to what is playing and switches to it, keeping the position.
 * The source is rebuilt because Media3 only reads subtitle files when the
 * media item is prepared.
 */
@UnstableApi
internal fun PhonePlayerActivity.attachSubtitle(track: MediaItem.SubtitleConfiguration) {
    val p = player ?: return
    val item = p.currentMediaItem ?: return
    val factory = currentSourceFactory ?: return
    val selected = track.buildUpon()
        .setId(track.uri.toString())
        .setSelectionFlags(C.SELECTION_FLAG_DEFAULT).build()
    // An earlier re-timed copy of the same subtitle is replaced, not stacked.
    val remaining = item.localConfiguration?.subtitleConfigurations.orEmpty()
        .filter { it.uri != selected.uri && it.uri !in shiftedUris }
        .map { it.buildUpon().setSelectionFlags(0).build() }
    val position = p.currentPosition
    val playing = p.playWhenReady
    p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
        .clearOverridesOfType(C.TRACK_TYPE_TEXT)
        .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, false)
        .setPreferredTextLanguage(selected.language)
        .build()
    subtitlePreferenceApplied = true
    pendingAddonSubtitleId = selected.id
    val choice = selected.language
    if (!choice.isNullOrEmpty()) {
        PhonePlayerBridge.channel?.invokeMethod(
            "rememberSubtitle",
            mapOf("sessionId" to sessionId, "choice" to choice),
        )
    }
    val updated = item.buildUpon().setSubtitleConfigurations(remaining + selected).build()
    p.setMediaSource(factory.createMediaSource(updated), position)
    p.prepare()
    p.playWhenReady = playing
}

/**
 * The external subtitle that is playing, or the first one there is (the MPV
 * player does the same). Translate and delay both work on it; subtitles
 * built into the video aren't separate files, so they can't be moved or
 * translated.
 */
@UnstableApi
internal fun PhonePlayerActivity.activeExternalSubtitle(): MediaItem.SubtitleConfiguration? {
    val p = player ?: return null
    val configs = p.currentMediaItem?.localConfiguration?.subtitleConfigurations.orEmpty()
    if (configs.isEmpty()) return null
    val active = p.currentTracks.groups
        .filter { it.type == C.TRACK_TYPE_TEXT }
        .firstNotNullOfOrNull { g -> (0 until g.length).firstOrNull { g.isTrackSelected(it) }?.let { g.getTrackFormat(it) } }
    return configs.firstOrNull { active != null && it.uri.toString() == active.id }
        ?: configs.firstOrNull { active != null && it.label == active.label && it.language == active.language }
        ?: configs.first()
}

@UnstableApi
internal fun PhonePlayerActivity.resetSubtitleDelay() {
    delaySource = null
    delayMs = 0
    shiftedUris.clear()
}

/**
 * Moves the external subtitle that is playing, like the MPV sheet's delay row.
 * Dart re-times a copy of the file and it replaces the previous copy; subtitles
 * built into the video are not separate files and can't be moved this way.
 */
@UnstableApi
internal fun PhonePlayerActivity.showSubtitleDelay() {
    val current = activeExternalSubtitle()
    val source = delaySource ?: current?.takeIf { it.uri !in shiftedUris }
    if (source == null) {
        toast("Delay works on external subtitles. Load one or pick an addon subtitle")
        return
    }
    delaySource = source
    PhonePlayerSheet(this)
        .setTitle("Subtitle delay")
        .setDelayControl(delayMs) { total -> applySubtitleDelay(total) }
        .setOnDismissListener { bumpControls() }
        .showForPlayer()
}

@UnstableApi
internal fun PhonePlayerActivity.applySubtitleDelay(total: Int) {
    val source = delaySource ?: return
    if (total == delayMs) return
    if (total == 0) {
        delayMs = 0
        attachSubtitle(source)
        return
    }
    val ch = PhonePlayerBridge.channel ?: return
    val generation = mediaGeneration
    ch.invokeMethod("shiftSubtitle", mapOf(
        "sessionId" to sessionId, "url" to source.uri.toString(), "deltaMs" to total,
    ), object : io.flutter.plugin.common.MethodChannel.Result {
        override fun success(result: Any?) {
            val path = result as? String
            if (!uiAlive() || generation != mediaGeneration) return
            if (path.isNullOrBlank()) {
                toast("Couldn't move that subtitle")
                return
            }
            val uri = android.net.Uri.fromFile(java.io.File(path))
            shiftedUris += uri
            delayMs = total
            val secs = String.format(java.util.Locale.US, "%+.2f", total / 1000f)
            attachSubtitle(
                MediaItem.SubtitleConfiguration.Builder(uri)
                    .setMimeType(source.mimeType)
                    .setLanguage(source.language)
                    .setLabel("${source.label ?: "Subtitle"} (${secs}s)")
                    .build(),
            )
        }
        override fun error(code: String, message: String?, details: Any?) {
            if (uiAlive()) toast("Couldn't move that subtitle")
        }
        override fun notImplemented() = Unit
    })
}

@UnstableApi
internal fun PhonePlayerActivity.translateSubtitle() {
    val target = activeExternalSubtitle()
    if (target == null) {
        toast("No external subtitle to translate")
        return
    }
    if (subtitleStyleDialog?.isShowing != true) {
        subtitleStyleDialog = PhonePlayerBridge.openFlutterSheet(
            this, "openTranslateSubtitles", mapOf("url" to target.uri.toString()),
        )
    }
}

/** A subtitle file Dart downloaded (online search): attach it and show it. */
@UnstableApi
internal fun PhonePlayerActivity.addLocalSubtitle(path: String, label: String, language: String?) {
    val file = java.io.File(path)
    if (!file.isFile) return
    attachSubtitle(
        MediaItem.SubtitleConfiguration.Builder(android.net.Uri.fromFile(file))
            .setMimeType(subtitleMime("", file.name))
            .setLanguage(language?.takeIf { it.isNotBlank() })
            .setLabel(label)
            .build(),
    )
}

/** "Load from file": the system picker, then the chosen file plays as a track. */
@UnstableApi
internal fun PhonePlayerActivity.pickSubtitleFile() {
    val open = android.content.Intent(android.content.Intent.ACTION_OPEN_DOCUMENT).apply {
        addCategory(android.content.Intent.CATEGORY_OPENABLE)
        type = "*/*"
    }
    try {
        @Suppress("DEPRECATION")
        startActivityForResult(open, PhonePlayerActivity.REQUEST_SUBTITLE_FILE)
    } catch (_: android.content.ActivityNotFoundException) {
        toast("No file picker found on this phone")
    }
}

@UnstableApi
internal fun PhonePlayerActivity.showAddonSubtitles() {
    val ch = PhonePlayerBridge.channel ?: return
    val generation = mediaGeneration
    val url = currentUrl
    val loading = PhonePlayerSheet(this)
        .setMessage("Loading addon subtitles…")
        .setNegativeButton(android.R.string.cancel, null)
        .showForPlayer()
    ch.invokeMethod("addonSubtitles", mapOf(
        "sessionId" to sessionId, "index" to currentIndex, "url" to url,
    ), object : io.flutter.plugin.common.MethodChannel.Result {
        override fun success(result: Any?) {
            val visible = loading.isShowing
            loading.dismiss()
            if (!visible || !uiAlive() || generation != mediaGeneration || currentUrl != url) return
            val data = result as? Map<*, *>
            fun strings(key: String) = (data?.get(key) as? List<*>)?.filterIsInstance<String>() ?: emptyList()
            val tracks = subtitlesFrom(strings("subUrls"), strings("subLangs"), strings("subLabels"), strings("subFormats"), emptyList())
            if (tracks.isEmpty()) {
                toast("No addon subtitles found. Try again.")
                return
            }
            PhonePlayerSheet(this@showAddonSubtitles)
                .setTitle(getString(R.string.phone_player_title_subtitles))
                .setItems(tracks.map { it.label ?: it.language ?: "Subtitle" }.toTypedArray()) { _, which ->
                    if (!uiAlive() || generation != mediaGeneration || currentUrl != url) return@setItems
                    attachSubtitle(tracks[which])
                }
                .setOnDismissListener { bumpControls() }
                .showForPlayer()
        }
        override fun error(code: String, message: String?, details: Any?) {
            loading.dismiss()
            if (uiAlive() && generation == mediaGeneration) toast("Could not load addon subtitles. Try again.")
        }
        override fun notImplemented() { loading.dismiss() }
    })
}
