package com.hutatsu.app

import android.widget.TextView
import androidx.media3.common.C
import androidx.media3.common.MimeTypes
import androidx.media3.common.TrackSelectionOverride
import androidx.media3.common.Tracks
import androidx.media3.common.text.Cue
import androidx.media3.common.util.UnstableApi
import androidx.media3.ui.CaptionStyleCompat
import androidx.media3.ui.SubtitleView
import io.flutter.plugin.common.MethodChannel

// Extracted from TvPlayerActivity (god file ronde 5): extension functions
// on TvPlayerActivity, same package. Pure mechanical move, no behavior change.

/** Quality menu — mirrors the phone: the renditions of the stream that is
 *  playing (an adaptive HLS/DASH master's video tracks), else the single
 *  resolution it decodes at. Never other sources' labels. */
@UnstableApi
internal fun TvPlayerActivity.buildQualityMenu() {
    val p = player ?: return
    val groups = p.currentTracks.groups
    val video = groups.filter { it.type == C.TRACK_TYPE_VIDEO && it.isSupported }
    val videoTracks = video.flatMap { g -> (0 until g.length).map { g to it } }
        .filter { (g, i) -> g.isTrackSupported(i) }

    if (videoTracks.size > 1) {
        val overridden = p.trackSelectionParameters.overrides.keys.any {
            video.any { g -> g.mediaTrackGroup == it }
        }
        sectionHeader("Quality")
        option("Auto", selected = !overridden) {
            p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
                .clearOverridesOfType(C.TRACK_TYPE_VIDEO).build()
        }
        for ((g, i) in videoTracks.sortedByDescending { (g, i) -> g.getTrackFormat(i).height }) {
            val h = g.getTrackFormat(i).height
            option(if (h > 0) "${h}p" else "Track ${i + 1}",
                selected = overridden && g.isTrackSelected(i)) {
                applyOverride(C.TRACK_TYPE_VIDEO, g, i)
            }
        }
    } else {
        // One video track: nothing to switch inside this stream. Show what
        // is actually playing, measured from the decoded format rather than
        // whatever the provider claimed. The other resolved sources are
        // separate files on separate servers and live under Sources — this
        // menu used to list them by quality label, which meant picking
        // "720p" jumped to some other mirror's file, audio and subtitles.
        val h = p.videoFormat?.height ?: 0
        sectionHeader("Quality")
        option(if (h > 0) "${h}p" else "Auto", selected = true) {}
    }
}

/** Sources menu — the full resolved stream/mirror list (mobile's Sources). */
@UnstableApi
internal fun TvPlayerActivity.buildSourcesMenu() {
    if (episodeSources.size > 1) {
        sectionHeader("Sources")
        episodeSources.forEachIndexed { i, s ->
            val label = (s["label"] as? String) ?: "Source ${i + 1}"
            option(label, selected = (s["url"] as? String) == (currentSourceUrl ?: currentUrl)) { loadSource(i) }
        }
    } else {
        sectionHeader("Sources")
        option(episodeSources.firstOrNull()?.get("label") as? String ?: "Default", selected = true) {}
    }
}

/** Audio / Subtitles / Captions Styling / Volume — Crunchyroll-style Settings. */
@UnstableApi
internal fun TvPlayerActivity.openAvMenu() {
    avMenuActive = true
    avStack.clear()
    showMenu(btnAudioSubs) { buildAvPage(TvAvPage.ROOT) }
}

@UnstableApi
internal fun TvPlayerActivity.pushAv(page: TvAvPage) {
    avStack.addLast(page)
    rebuildAvMenuDeferred()
}

@UnstableApi
internal fun TvPlayerActivity.popAvOrClose() {
    if (avStack.isNotEmpty()) {
        avStack.removeLast()
        rebuildAvMenuDeferred()
    } else {
        closeMenu()
    }
}

@UnstableApi
internal fun TvPlayerActivity.rebuildAvMenu() {
    firstSelectedRow = null
    focusTarget = null
    menuContent.removeAllViews()
    val page = avStack.lastOrNull() ?: TvAvPage.ROOT
    buildAvPage(page)
    menuContent.post {
        (focusTarget ?: firstSelectedRow ?: firstFocusable(menuContent))?.requestFocus()
    }
}

/** Rebuild after the current click/key event finishes. Rebuilding the menu
 *  hierarchy mid-click lets the event fall through to the row below — which
 *  showed up as "I selected English but Spanish got the checkmark". */
@UnstableApi
internal fun TvPlayerActivity.rebuildAvMenuDeferred() {
    menuContent.post { rebuildAvMenu() }
}

@UnstableApi
internal fun TvPlayerActivity.buildAvPage(page: TvAvPage) {
    when (page) {
        TvAvPage.ROOT -> buildAvRoot()
        TvAvPage.AUDIO -> buildAvAudio()
        TvAvPage.SUBS -> buildAvSubs()
        TvAvPage.CAPTION_STYLE -> buildCaptionStyleRoot()
        TvAvPage.SIZE -> buildCaptionSize()
        TvAvPage.COLOR -> buildCaptionColor()
        TvAvPage.EDGE -> buildCaptionEdge()
        TvAvPage.BG -> buildCaptionBg()
        TvAvPage.FONT -> buildCaptionFont()
        TvAvPage.POS -> buildCaptionPos()
        TvAvPage.VOLUME -> buildAvVolume()
    }
}

@UnstableApi
internal fun TvPlayerActivity.menuTitle(title: String) {
    menuContent.addView(TextView(this).apply {
        text = title.uppercase()
        setTextColor(0x80FFFFFF.toInt())
        textSize = 12.5f
        letterSpacing = 0.12f
        setTypeface(typeface, android.graphics.Typeface.BOLD)
        setPadding(dp(10), dp(2), 0, dp(6))
    })
}

@UnstableApi
internal fun TvPlayerActivity.buildAvRoot() {
    val p = player ?: return
    menuTitle(getString(R.string.tv_menu_audio_subs))
    val groups = p.currentTracks.groups

    val audioLabel = selectedTrackLabel(groups, C.TRACK_TYPE_AUDIO)
        ?: if (category == "dub") "Dub" else "Sub"
    navRow("Audio", audioLabel) { pushAv(TvAvPage.AUDIO) }

    val textDisabled = p.trackSelectionParameters.disabledTrackTypes.contains(C.TRACK_TYPE_TEXT)
    navRow("Subtitles/CC", subtitleTrailingLabel(groups, textDisabled)) { pushAv(TvAvPage.SUBS) }

    navRow("Captions Styling", null) { pushAv(TvAvPage.CAPTION_STYLE) }

    val volLabel = if (volumePercent == 100) "100%" else "$volumePercent%"
    navRow("Volume", volLabel) { pushAv(TvAvPage.VOLUME) }
}

@UnstableApi
internal fun TvPlayerActivity.selectedTrackLabel(groups: List<Tracks.Group>, type: Int): String? {
    val gs = groups.filter { it.type == type && it.isSupported }
    for (g in gs) {
        for (i in 0 until g.length) {
            if (!g.isTrackSelected(i)) continue
            val f = g.getTrackFormat(i)
            // Ignore embedded CEA CC in the trailing label — same filter as the picker.
            if (type == C.TRACK_TYPE_TEXT && isEmbeddedCea(f)) continue
            return f.label ?: langName(f.language) ?: "Track ${i + 1}"
        }
    }
    return null
}

/** In-band CEA-608/708 often has no label/language (shows as "Subtitle 1") and
 *  selecting it does nothing useful for anime softsubs — hide from the picker. */
@UnstableApi
internal fun TvPlayerActivity.isEmbeddedCea(f: androidx.media3.common.Format): Boolean {
    val mime = f.sampleMimeType ?: return false
    return mime == MimeTypes.APPLICATION_CEA608 || mime == MimeTypes.APPLICATION_CEA708
}

@UnstableApi
internal fun TvPlayerActivity.textTrackChoices(groups: List<Tracks.Group>): List<Pair<Tracks.Group, Int>> {
    return groups
        .filter { it.type == C.TRACK_TYPE_TEXT }
        .flatMap { g -> (0 until g.length).map { g to it } }
        .filter { (g, i) ->
            g.isTrackSupported(i) && !isEmbeddedCea(g.getTrackFormat(i))
        }
}

@UnstableApi
internal fun TvPlayerActivity.subtitleTrackLabel(f: androidx.media3.common.Format, index: Int): String {
    f.label?.takeIf { it.isNotBlank() }?.let { return it }
    langName(f.language)?.let { return it }
    return "Subtitle ${index + 1}"
}

@UnstableApi
internal fun TvPlayerActivity.buildAvAudio() {
    menuTitle("Audio")
    val p = player ?: return
    val groups = p.currentTracks.groups
    if (availableCategories.size > 1) {
        for (c in availableCategories) {
            option(if (c == "dub") "Dub" else "Sub", selected = c == category, closeOnSelect = false) {
                switchCategory(c)
            }
        }
    }
    // Always list audio tracks — even a single track — so the submenu is never
    // blank when Version isn't available (addTrackSection used to skip size<=1).
    val gs = groups.filter { it.type == C.TRACK_TYPE_AUDIO && it.isSupported }
    val tracks = gs.flatMap { g -> (0 until g.length).map { g to it } }
    if (tracks.isEmpty()) {
        option("Default", selected = true, closeOnSelect = false) {}
    } else {
        for ((g, i) in tracks) {
            val f = g.getTrackFormat(i)
            val label = f.label ?: langName(f.language) ?: "Audio ${i + 1}"
            val group = g
            val trackIndex = i
            option(label, selected = g.isTrackSelected(i), closeOnSelect = false) {
                applyOverride(C.TRACK_TYPE_AUDIO, group, trackIndex)
                rebuildAvMenuDeferred()
            }
        }
    }
}

@UnstableApi
internal fun TvPlayerActivity.subtitleTrailingLabel(groups: List<Tracks.Group>, textDisabled: Boolean): String {
    if (textUiForcedOff) return "Off"
    textUiLabel?.let { return it }
    val selectedSub = selectedTrackLabel(groups, C.TRACK_TYPE_TEXT)
    // Exo often leaves TEXT enabled with nothing selected — that's Off, not "On".
    return if (textDisabled || selectedSub == null) "Off" else selectedSub
}

@UnstableApi
internal fun TvPlayerActivity.clearTextUiOverride() {
    textUiForcedOff = false
    textUiLabel = null
}

@UnstableApi
internal fun TvPlayerActivity.buildAvSubs() {
    menuTitle("Subtitles/CC")
    val p = player ?: return
    val groups = p.currentTracks.groups
    val textTracks = textTrackChoices(groups)
    val textDisabled = p.trackSelectionParameters.disabledTrackTypes.contains(C.TRACK_TYPE_TEXT)
    val exoSelected = textTracks.any { (g, i) -> g.isTrackSelected(i) }
    // Prefer optimistic UI state — Exo's isTrackSelected lags the menu rebuild.
    val subsOff = when {
        textUiForcedOff -> true
        textUiLabel != null -> false
        else -> textDisabled || !exoSelected
    }
    option("Off", selected = subsOff, closeOnSelect = false) {
        textUiForcedOff = true
        textUiLabel = "Off"
        lastFocusLabel = "Off"
        p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
            .clearOverridesOfType(C.TRACK_TYPE_TEXT)
            .setTrackTypeDisabled(C.TRACK_TYPE_TEXT, true).build()
        rebuildAvMenuDeferred()
    }
    textTracks.forEachIndexed { index, (g, i) ->
        val f = g.getTrackFormat(i)
        val label = subtitleTrackLabel(f, index)
        val group = g
        val trackIndex = i
        // Match by label — TrackGroup identity can churn after applyOverride.
        val isSelected = when {
            textUiForcedOff -> false
            textUiLabel != null -> textUiLabel == label
            else -> !subsOff && g.isTrackSelected(i)
        }
        option(label, selected = isSelected, closeOnSelect = false) {
            textUiForcedOff = false
            textUiLabel = label
            lastFocusLabel = label
            applyOverride(C.TRACK_TYPE_TEXT, group, trackIndex)
            rebuildAvMenuDeferred()
        }
    }
    if (subtitleApiKeySet) {
        navRow("Search online…", null) { searchSubtitlesOnline() }
    }
}

@UnstableApi
internal fun TvPlayerActivity.buildCaptionStyleRoot() {
    menuTitle("Captions Styling")
    navRow("Font Size", captionSizeLabel(subScale)) { pushAv(TvAvPage.SIZE) }
    navRow("Text Color", captionColorLabel(subColorHex)) { pushAv(TvAvPage.COLOR) }
    navRow("Edge Style", captionEdgeLabel(subOutlineId)) { pushAv(TvAvPage.EDGE) }
    navRow("Background", captionBgLabel(subBgOpacity)) { pushAv(TvAvPage.BG) }
    navRow("Font", if (subFontFamily.isEmpty()) "Default" else subFontFamily) { pushAv(TvAvPage.FONT) }
    navRow("Position", captionPosLabel(subPositionPref)) { pushAv(TvAvPage.POS) }
}

@UnstableApi
internal fun TvPlayerActivity.buildCaptionSize() {
    menuTitle("Font Size")
    val sizes = listOf("Small" to 0.8f, "Medium" to 1.0f, "Large" to 1.3f)
    val nearest = sizes.minByOrNull { kotlin.math.abs(it.second - subScale) }?.second
    for ((label, s) in sizes) {
        option(label, selected = s == nearest, closeOnSelect = false) {
            subScale = s
            applySubtitleStyleLive()
            MainActivity.tvBridge?.invokeMethod("setSubtitleScale", mapOf("scale" to s.toDouble()))
            rebuildAvMenuDeferred()
        }
    }
}

@UnstableApi
internal fun TvPlayerActivity.buildCaptionColor() {
    menuTitle("Text Color")
    val colors = listOf(
        "#FFFFFFFF" to "White",
        "#FFFF00FF" to "Yellow",
        "#00E5FFFF" to "Cyan",
        "#7CFC00FF" to "Green",
        "#FF6B6BFF" to "Red",
        "#000000FF" to "Black",
    )
    for ((hex, label) in colors) {
        option(label, selected = subColorHex.equals(hex, ignoreCase = true), closeOnSelect = false) {
            subColorHex = hex
            subFg = parseColorHex(hex)
            applySubtitleStyleLive()
            MainActivity.tvBridge?.invokeMethod("setSubtitleColorHex", mapOf("hex" to hex))
            rebuildAvMenuDeferred()
        }
    }
}

@UnstableApi
internal fun TvPlayerActivity.buildCaptionEdge() {
    menuTitle("Edge Style")
    val edges = listOf(
        "none" to ("None" to CaptionStyleCompat.EDGE_TYPE_NONE),
        "outline" to ("Outline" to CaptionStyleCompat.EDGE_TYPE_OUTLINE),
        "shadow" to ("Drop Shadow" to CaptionStyleCompat.EDGE_TYPE_DROP_SHADOW),
        "raised" to ("Raised" to CaptionStyleCompat.EDGE_TYPE_RAISED),
        "depressed" to ("Depressed" to CaptionStyleCompat.EDGE_TYPE_DEPRESSED),
    )
    for ((id, pair) in edges) {
        val (label, type) = pair
        option(label, selected = subEdgeType == type, closeOnSelect = false) {
            subOutlineId = id
            subEdgeType = type
            applySubtitleStyleLive()
            MainActivity.tvBridge?.invokeMethod("setSubtitleOutlineType", mapOf("type" to id))
            rebuildAvMenuDeferred()
        }
    }
}

@UnstableApi
internal fun TvPlayerActivity.buildCaptionBg() {
    menuTitle("Background")
    val bgs = listOf("Off" to 0f, "Light" to 0.25f, "Medium" to 0.5f, "Strong" to 0.75f)
    val nearest = bgs.minByOrNull { kotlin.math.abs(it.second - subBgOpacity) }?.second
    for ((label, o) in bgs) {
        option(label, selected = o == nearest, closeOnSelect = false) {
            subBgOpacity = o
            subBgColor = ((o * 255).toInt() shl 24)
            applySubtitleStyleLive()
            MainActivity.tvBridge?.invokeMethod("setSubtitleBgOpacity", mapOf("opacity" to o.toDouble()))
            rebuildAvMenuDeferred()
        }
    }
}

@UnstableApi
internal fun TvPlayerActivity.buildCaptionFont() {
    menuTitle("Font")
    val fonts = listOf(
        "" to "Default",
        "Inter" to "Inter",
        "Poppins" to "Poppins",
        "Roboto" to "Roboto",
        "Open Sans" to "Open Sans",
        "Lato" to "Lato",
        "Montserrat" to "Montserrat",
        "Nunito" to "Nunito",
        "Rubik" to "Rubik",
        "Noto Sans" to "Noto Sans",
        "Source Sans 3" to "Source Sans 3",
    )
    for ((family, label) in fonts) {
        option(label, selected = subFontFamily == family, closeOnSelect = false) {
            applyCaptionFont(family)
        }
    }
}

/** Persist + stage the bundled font, then re-apply CaptionStyleCompat. */
@UnstableApi
internal fun TvPlayerActivity.applyCaptionFont(family: String) {
    subFontFamily = family
    MainActivity.tvBridge?.invokeMethod("setSubtitleFont", mapOf("font" to family))
    if (family.isEmpty()) {
        subFontPath = null
        applySubtitleStyleLive()
        rebuildAvMenuDeferred()
        return
    }
    val bridge = MainActivity.tvBridge
    if (bridge == null) {
        applySubtitleStyleLive()
        rebuildAvMenuDeferred()
        return
    }
    bridge.invokeMethod(
        "stageSubtitleFont",
        mapOf("font" to family),
        object : MethodChannel.Result {
            override fun success(result: Any?) {
                val path = result as? String
                runOnUiThread {
                    subFontPath = path
                    applySubtitleStyleLive()
                    rebuildAvMenuDeferred()
                    if (path == null) toast("Could not load font")
                }
            }
            override fun error(code: String, msg: String?, details: Any?) {
                runOnUiThread {
                    toast(msg ?: "Could not load font")
                    rebuildAvMenuDeferred()
                }
            }
            override fun notImplemented() {
                runOnUiThread { rebuildAvMenuDeferred() }
            }
        },
    )
}

@UnstableApi
internal fun TvPlayerActivity.applySubtitleStyleLive() {
    // Custom font first, system behind it — otherwise a font without
    // Arabic glyphs renders boxes (see subtitleTypeface).
    val tf = subtitleTypeface(subFontPath.takeUnless { it.isNullOrBlank() })
    subTypeface = tf
    playerView.subtitleView?.apply {
        setApplyEmbeddedStyles(false)
        setApplyEmbeddedFontSizes(false)
        setStyle(
            CaptionStyleCompat(
                subFg,
                subBgColor,
                android.graphics.Color.TRANSPARENT,
                subEdgeType,
                android.graphics.Color.BLACK,
                tf,
            ),
        )
        setFractionalTextSize(SubtitleView.DEFAULT_TEXT_SIZE_FRACTION * subScale)
        // Position is applied by remapping cue lines (see repositionCues) —
        // bottom padding alone is ignored when cues already set a line.
        setBottomPaddingFraction(0.02f)
        invalidate()
    }
    // Re-apply current cues so a Position change takes effect immediately.
    player?.currentCues?.let { playerView.subtitleView?.setCues(repositionCues(it.cues)) }
}

/**
 * Force each cue onto the user's vertical preference (0=top … 100=bottom),
 * keeping simultaneous cues on separate rows. Media3's
 * [SubtitleView.setBottomPaddingFraction] only shifts cues that leave line
 * unset — most VTT/SRT/ASS cues set their own line, so without this remapping
 * Low/Middle/High look identical. See [TvSubtitleCuePositioning].
 */
@UnstableApi
internal fun TvPlayerActivity.repositionCues(cues: List<Cue>): List<Cue> {
    val view = playerView.subtitleView ?: return cues
    return TvSubtitleCuePositioning.position(
        cues,
        positionPercent = subPositionPref,
        textSizeFraction = SubtitleView.DEFAULT_TEXT_SIZE_FRACTION * subScale,
        width = view.width - view.paddingLeft - view.paddingRight,
        height = view.height - view.paddingTop - view.paddingBottom,
        typeface = subTypeface,
    )
}

@UnstableApi
internal fun TvPlayerActivity.buildCaptionPos() {
    menuTitle("Position")
    val positions = listOf("Low" to 95, "Middle" to 70, "High" to 40)
    val nearest = positions.minByOrNull { kotlin.math.abs(it.second - subPositionPref) }?.second
    for ((label, pos) in positions) {
        option(label, selected = pos == nearest, closeOnSelect = false) {
            subPositionPref = pos
            applySubtitleStyleLive()
            MainActivity.tvBridge?.invokeMethod("setSubtitlePosition", mapOf("position" to pos))
            rebuildAvMenuDeferred()
        }
    }
}

@UnstableApi
internal fun TvPlayerActivity.buildAvVolume() {
    menuTitle("Volume")
    for (v in listOf(100, 125, 150, 175, 200)) {
        option(if (v == 100) "100% (normal)" else "$v%", selected = volumePercent == v, closeOnSelect = false) {
            applyVolume(v)
            rebuildAvMenuDeferred()
        }
    }
}

@UnstableApi
internal fun TvPlayerActivity.captionSizeLabel(scale: Float): String {
    val sizes = listOf("Small" to 0.8f, "Medium" to 1.0f, "Large" to 1.3f)
    return sizes.minByOrNull { kotlin.math.abs(it.second - scale) }?.first ?: "Medium"
}

@UnstableApi
internal fun TvPlayerActivity.captionColorLabel(hex: String): String {
    val colors = listOf(
        "#FFFFFFFF" to "White", "#FFFF00FF" to "Yellow", "#00E5FFFF" to "Cyan",
        "#7CFC00FF" to "Green", "#FF6B6BFF" to "Red", "#000000FF" to "Black",
    )
    return colors.firstOrNull { it.first.equals(hex, ignoreCase = true) }?.second ?: "Custom"
}

@UnstableApi
internal fun TvPlayerActivity.captionEdgeLabel(id: String): String = when (id) {
    "none" -> "None"
    "shadow" -> "Drop Shadow"
    "raised" -> "Raised"
    "depressed" -> "Depressed"
    else -> "Outline"
}

@UnstableApi
internal fun TvPlayerActivity.captionBgLabel(opacity: Float): String {
    val bgs = listOf("Off" to 0f, "Light" to 0.25f, "Medium" to 0.5f, "Strong" to 0.75f)
    return bgs.minByOrNull { kotlin.math.abs(it.second - opacity) }?.first ?: "Off"
}

@UnstableApi
internal fun TvPlayerActivity.captionPosLabel(pos: Int): String {
    val positions = listOf("Low" to 95, "Middle" to 70, "High" to 40)
    return positions.minByOrNull { kotlin.math.abs(it.second - pos) }?.first ?: "Low"
}

@UnstableApi
internal fun TvPlayerActivity.parseColorHex(hex: String): Int {
    var h = hex.removePrefix("#").trim()
    if (h.length == 6) h = h + "FF"
    if (h.length != 8) return android.graphics.Color.WHITE
    return try {
        val rgb = h.substring(0, 6)
        val a = h.substring(6, 8)
        android.graphics.Color.parseColor("#$a$rgb")
    } catch (_: Exception) {
        android.graphics.Color.WHITE
    }
}

@UnstableApi
internal fun TvPlayerActivity.addTrackSection(
    title: String,
    groups: List<Tracks.Group>,
    type: Int,
    closeOnSelect: Boolean = true,
    label: (androidx.media3.common.Format, Int) -> String,
) {
    val gs = groups.filter { it.type == type && it.isSupported }
    val tracks = gs.flatMap { g -> (0 until g.length).map { g to it } }
    if (tracks.size <= 1) return
    // When already under a page title (Audio), skip the redundant section header.
    if (closeOnSelect) sectionHeader(title)
    for ((g, i) in tracks) {
        val group = g
        val trackIndex = i
        option(label(g.getTrackFormat(i), i), selected = g.isTrackSelected(i), closeOnSelect = closeOnSelect) {
            applyOverride(type, group, trackIndex)
            if (!closeOnSelect) rebuildAvMenuDeferred()
        }
    }
}

@UnstableApi
internal fun TvPlayerActivity.applyOverride(type: Int, g: Tracks.Group, trackIndex: Int) {
    val p = player ?: return
    p.trackSelectionParameters = p.trackSelectionParameters.buildUpon()
        .setTrackTypeDisabled(type, false)
        .setOverrideForType(TrackSelectionOverride(g.mediaTrackGroup, trackIndex))
        .build()
}
