// God-file ronde 4: bagian dari TvExoPlayerScreenState yang diekstrak jadi library
// terpisah (extension), tanpa perubahan perilaku.
import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import '../../core/di/injector.dart';
import '../../core/models/video_source.dart';
import '../../core/playback/hls.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/repository/source_repository.dart';
import '../../core/playback/source_selection.dart';
import '../../core/playback/subtitle_font_stage.dart';
import '../../core/theme/subtitle_font_service.dart';
import '../../core/playback/title_prefs.dart';
import '../../core/playback/tv_track_helpers.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/zmode/playback_resolver.dart';
import '../../l10n/l10n.dart';
import 'tv_exo_controller.dart';
import 'tv_track_menu.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'tv_exo_player_screen.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

extension TvExoPlayerScreenStateMenu on TvExoPlayerScreenState {
  /// Stages the chosen font once (shared with the native TV player) and
  /// caches the path so repeated style changes don't re-copy. Null for default.
  /// Download-on-demand families are fetched via [SubtitleFontService] first.
  Future<String?> stageFont(String family) async {
    if (family.isEmpty) return null;
    if (family == stagedFontFamily && stagedFontPath != null) {
      return stagedFontPath;
    }
    await SubtitleFontService.instance.ensure(family);
    final path = await stageSubtitleFont(family);
    if (path != null) {
      stagedFontFamily = family;
      stagedFontPath = path;
    }
    return path;
  }
  void selectQuality(HlsVariant? v) {
    setState(() => activeQuality = v);
    teC?.setMaxVideoBitrate(v?.bandwidth ?? 0);
  }
  /// Sources for the active sub/dub kind, or all sources when the content
  /// isn't kind-split (movies / unknown). Backs the Servers menu.
  List<VideoSource> qualityPool() {
    final kind = teCategory == 'dub' ? AudioKind.dub : AudioKind.sub;
    final pool = sourcesForKind(teSources, kind);
    return pool.isNotEmpty ? pool : teSources;
  }
  /// Human label for a source mirror in the Servers menu — the provider's own
  /// label (with quality appended when not already present), else the quality,
  /// else the container name.
  String serverLabel(VideoSource s) {
    final label = s.label;
    final q = s.quality;
    if (label != null && label.isNotEmpty) {
      return (q != null && q.isNotEmpty && !label.contains(q))
          ? '$label · $q'
          : label;
    }
    return (q != null && q.isNotEmpty) ? q : s.container.name;
  }
  void selectVideoTrack(TvTrack? t) {
    setState(() => activeVideoTrackId = TrackId.fromNullable(t?.id));
    teC?.selectVideoTrack(t?.id);
  }
  void selectAudio(TvTrack t) => teC?.selectAudioTrack(t.id);
  void switchCategory(String cat) {
    if (cat == teCategory) return;
    // Optimistic checkmark — don't wait for the async re-resolve or the Audio
    // row keeps the previous tick (looked like Sub never selected).
    final previous = teCategory;
    setState(() => teCategory = cat);
    // Re-resolve the current episode under the new category, keeping position.
    final pos = teC?.position.value ?? 0;
    () async {
      final ep = teEp;
      if (ep == null) {
        if (mounted) setState(() => teCategory = previous);
        return;
      }
      try {
        // Two provider shapes: (1) the language is a URL segment (/sub/ ↔ /dub/)
        // — tvEpisodeUrl rewrites in place and the same list works; (2) separate
        // episode lists per language — the rewrite is a no-op, so re-fetch the
        // other list and swap it in (mirrors the phone's switchCategory).
        //
        // Must go through CatalogueRepository (not SourceRepository): Z Mode
        // remembers the sub/dub cut on MetadataRepository when detail/episodes
        // run, and sources() has no category arg — so a SourceRepository call
        // left the cut on sub and Dub kept playing Japanese.
        final rewritten = tvEpisodeUrl(ep.url, cat);
        var epUrl = rewritten;
        var newEpisodes = teEpisodes;
        var newIndex = teIndex;
        if (rewritten == EpisodeUrl(ep.url) && widget.showUrl != null) {
          final other = await sl<CatalogueRepository>().episodes(
            WebUrl(widget.showUrl!),
            category: cat,
            sourceId: widget.sourceId,
          );
          if (other.isNotEmpty) {
            newEpisodes = await enrichList(other);
            newIndex = teIndex < other.length ? teIndex : 0;
            epUrl = EpisodeUrl(other[newIndex].url);
          }
        }
        final sources = await firstSources(WebUrl(epUrl), cat);
        final prefer = cat == 'dub' ? AudioKind.dub : AudioKind.sub;
        final src = pickDefault(sources, prefer: prefer);
        if (src == null) {
          if (mounted) setState(() => teCategory = previous);
          return;
        }
        teSources = sources;
        teEpisodes = newEpisodes;
        teIndex = newIndex;
        // Remember the choice for this title so the next open honours it.
        if (widget.showUrl != null) {
          sl<TitlePrefsStore>().setCategory(
            widget.sourceId,
            widget.showUrl!,
            cat,
          );
        }
        await open(src, seekToMs: pos);
        if (mounted) setState(() {});
      } catch (_) {
        if (mounted) setState(() => teCategory = previous);
      }
    }();
  }
  List<TvMenuOption> buildMenuOptions(TvExoController c) {
    final page =
        menuStack.isEmpty ? TvSettingsPage.root : menuStack.last;
    switch (page) {
      case TvSettingsPage.root:
        return rootSettingsOptions(c);
      case TvSettingsPage.servers:
        return serversOptions(c);
      case TvSettingsPage.quality:
        return qualityOptions(c);
      case TvSettingsPage.audio:
        return audioOptions(c);
      case TvSettingsPage.subs:
        return subsOptions(c);
      case TvSettingsPage.captionStyle:
        return captionStyleOptions();
      case TvSettingsPage.captionSize:
        return captionSizeOptions();
      case TvSettingsPage.captionColor:
        return captionColorOptions();
      case TvSettingsPage.captionEdge:
        return captionEdgeOptions();
      case TvSettingsPage.captionBg:
        return captionBgOptions();
      case TvSettingsPage.captionFont:
        return captionFontOptions();
      case TvSettingsPage.captionPos:
        return captionPosOptions();
      case TvSettingsPage.volume:
        return volumeOptions();
    }
  }
  String get menuTitle {
    if (menuStack.isEmpty) return 'Settings';
    return switch (menuStack.last) {
      TvSettingsPage.root => 'Settings',
      TvSettingsPage.servers => 'Servers',
      TvSettingsPage.quality => 'Quality',
      TvSettingsPage.audio => 'Audio',
      TvSettingsPage.subs => 'Subtitles/CC',
      TvSettingsPage.captionStyle => 'Captions Styling',
      TvSettingsPage.captionSize => 'Font Size',
      TvSettingsPage.captionColor => 'Text Color',
      TvSettingsPage.captionEdge => 'Edge Style',
      TvSettingsPage.captionBg => 'Background',
      TvSettingsPage.captionFont => 'Font',
      TvSettingsPage.captionPos => 'Position',
      TvSettingsPage.volume => 'Volume',
    };
  }
  Future<List<VideoSource>> firstSources(WebUrl url, String category) =>
      widget.pollSources == null
      ? widget.resolveSources(EpisodeUrl(url))
      : sourceLookup.first(url, category);
  Future<void> refreshMirrors() async {
    final episode = teEp;
    final category = teCategory;
    if (episode == null || widget.pollSources == null || resolvingEpisode) {
      return;
    }
    try {
      final sources = await sourceLookup.latest(
        WebUrl(tvEpisodeUrl(episode.url, category)),
        category,
      );
      if (!mounted ||
          teEp != episode ||
          teCategory != category ||
          sources.isEmpty) {
        return;
      }
      setState(() => teSources = sources);
    } catch (_) {
      // Keep the current source list if discovery fails.
    }
  }
  void pushMenu(TvSettingsPage page) {
    setState(() => menuStack.add(page));
    if (page == TvSettingsPage.servers) unawaited(refreshMirrors());
    bumpMenuHide();
  }
  void popOrCloseMenu() {
    if (menuStack.isNotEmpty) {
      setState(() => menuStack.removeLast());
      bumpMenuHide();
    } else {
      closeMenu();
    }
  }
  TvMenuOption navRow(String label, {String? trailing, required VoidCallback onSelect}) =>
      TvMenuOption(
        label: label,
        trailing: trailing,
        showCheck: false,
        onSelect: onSelect,
      );
  List<TvMenuOption> rootSettingsOptions(TvExoController c) {
    final options = <TvMenuOption>[];
    // Raw id of the provider actually playing (cs:hiAnime) — the session id
    // is just 'zm' under Z Mode. Info row, not a setting: selecting it is a
    // no-op.
    options.add(TvMenuOption(
      label: 'Provider',
      trailing: playingProviderId(),
      showCheck: false,
      enabled: false,
    ));
    final servers = sortByQuality(qualityPool());
    if (servers.length > 1) {
      final active = servers.where((s) => s.url == activeSource?.url).firstOrNull;
      options.add(navRow(
        'Servers',
        trailing: active != null ? serverLabel(active) : null,
        onSelect: () => pushMenu(TvSettingsPage.servers),
      ));
    }

    final qTrailing = qualityTrailing(c);
    if (qTrailing != null) {
      options.add(navRow(
        'Quality',
        trailing: qTrailing,
        onSelect: () => pushMenu(TvSettingsPage.quality),
      ));
    }

    final audio = c.audioTracks.value;
    final audioLabel = selectedTrackLabel(audio) ??
        (teCategory == 'dub' ? 'Dub' : 'Sub');
    options.add(navRow(
      'Audio',
      trailing: audioLabel,
      onSelect: () => pushMenu(TvSettingsPage.audio),
    ));

    final text = c.textTracks.value;
    final selectedSub = selectedTrackLabel(text);
    final subsOff = selectedSub == null;
    options.add(navRow(
      'Subtitles/CC',
      trailing: subsOff ? 'Off' : selectedSub,
      onSelect: () => pushMenu(TvSettingsPage.subs),
    ));

    options.add(navRow(
      'Captions Styling',
      onSelect: () => pushMenu(TvSettingsPage.captionStyle),
    ));

    final vol = sl<PlaybackPrefs>().volumeBoost;
    options.add(navRow(
      'Volume',
      trailing: vol == 100 ? '100%' : '$vol%',
      onSelect: () => pushMenu(TvSettingsPage.volume),
    ));
    return options;
  }
  /// Raw id of the provider actually playing (mirrors the phone player's
  /// info-overlay Provider row): the resolver's winner for the current
  /// episode, else the session id — plus the display name when the id is an
  /// opaque number ("HiAnime (ani:7667)").
  ProviderStringId playingProviderId() {
    var id = widget.sourceId;
    try {
      final ep = teEp;
      if (ep != null && sl.isRegistered<PlaybackResolver>()) {
        final winner = sl<PlaybackResolver>().resolvedSourceId(
          EpisodeUrl(tvEpisodeUrl(ep.url, teCategory)),
          category: teCategory,
        );
        if (winner != null && winner.isNotEmpty) id = SourceId(winner);
      }
    } catch (e) {
      ErrorReporting.warning('source winner lookup failed: $e', context: 'player');
    }
    return ProviderStringId(providerInfoLabel(
      EntityId(id),
      (sid) => sl.isRegistered<SourceRepository>()
          ? sl<SourceRepository>().displayName(SourceId(sid))
          : sid,
    ));
  }
  String? qualityTrailing(TvExoController c) {
    if (qualities.isNotEmpty) {
      return activeQuality?.quality ?? 'Auto';
    }
    if (c.videoTracks.value.length > 1) {
      final tracks = c.videoTracks.value;
      final overridden = tracks.any((t) => t.id == EntityId.fromNullable(activeVideoTrackId));
      if (!overridden) return 'Auto';
      final t = tracks.where((t) => t.id == EntityId.fromNullable(activeVideoTrackId)).firstOrNull;
      return t?.height != null ? '${t!.height}p' : 'Track';
    }
    return null;
  }
  String? selectedTrackLabel(List<TvTrack> tracks) {
    for (final t in tracks) {
      if (t.selected) {
        return t.label ?? (t.language.isEmpty ? null : t.language);
      }
    }
    return null;
  }
  List<TvMenuOption> serversOptions(TvExoController c) {
    final servers = sortByQuality(qualityPool());
    return [
      for (final s in servers)
        TvMenuOption(
          label: serverLabel(s),
          selected: s.url == activeSource?.url,
          onSelect: () {
            open(s, seekToMs: c.position.value);
            popOrCloseMenu();
          },
        ),
    ];
  }
  List<TvMenuOption> qualityOptions(TvExoController c) {
    final options = <TvMenuOption>[];
    if (qualities.isNotEmpty) {
      options.add(TvMenuOption(
        label: context.l10n.auto,
        selected: activeQuality == null,
        onSelect: () {
          selectQuality(null);
          setState(() {});
        },
      ));
      for (final v in qualities) {
        options.add(TvMenuOption(
          label: v.quality,
          selected: activeQuality?.url == v.url,
          onSelect: () {
            selectQuality(v);
            setState(() {});
          },
        ));
      }
    } else if (c.videoTracks.value.length > 1) {
      final tracks = c.videoTracks.value;
      final overridden = tracks.any((t) => t.id == EntityId.fromNullable(activeVideoTrackId));
      options.add(TvMenuOption(
        label: context.l10n.auto,
        selected: !overridden,
        onSelect: () {
          selectVideoTrack(null);
          setState(() {});
        },
      ));
      for (final t in tracks) {
        options.add(TvMenuOption(
          label: '${t.height}p',
          selected: overridden && t.id == EntityId.fromNullable(activeVideoTrackId),
          onSelect: () {
            selectVideoTrack(t);
            setState(() {});
          },
        ));
      }
    }
    return options;
  }
  List<TvMenuOption> audioOptions(TvExoController c) {
    final options = <TvMenuOption>[];
    final kinds = availableKinds(teSources);
    final poolHasBoth =
        kinds.contains(AudioKind.sub) && kinds.contains(AudioKind.dub);
    final showHasBoth =
        widget.availableCategories.contains('sub') &&
        widget.availableCategories.contains('dub');
    if (poolHasBoth || showHasBoth) {
      options.add(TvMenuOption(
        label: context.l10n.sub,
        selected: teCategory == 'sub',
        onSelect: () => switchCategory('sub'),
      ));
      options.add(TvMenuOption(
        label: context.l10n.dub,
        selected: teCategory == 'dub',
        onSelect: () => switchCategory('dub'),
      ));
    }
    final audio = c.audioTracks.value;
    if (audio.isEmpty) {
      options.add(TvMenuOption(
        label: context.l10n.defaultLabel,
        selected: true,
        enabled: false,
      ));
    } else {
      for (final t in audio) {
        options.add(TvMenuOption(
          label: t.label ?? (t.language.isEmpty ? 'Track' : t.language),
          selected: t.selected,
          onSelect: () => selectAudio(t),
        ));
      }
    }
    return options;
  }
  List<TvMenuOption> subsOptions(TvExoController c) {
    final text = c.textTracks.value;
    return [
      TvMenuOption(
        label: context.l10n.off,
        selected: text.every((t) => !t.selected),
        onSelect: () => selectSub(c, null, null),
      ),
      for (final t in text)
        TvMenuOption(
          label: t.label ?? (t.language.isEmpty ? 'Subtitle' : t.language),
          selected: t.selected,
          onSelect: () => selectSub(c, t.id, t.language),
        ),
      TvMenuOption(
        label: context.l10n.preferredLanguage,
        showCheck: false,
        onSelect: pickPreferredLanguage,
      ),
      TvMenuOption(
        label: context.l10n.searchOnline,
        showCheck: false,
        onSelect: openSubtitleSearch,
      ),
    ];
  }
  List<TvMenuOption> captionStyleOptions() {
    final p = sl<PlaybackPrefs>();
    return [
      navRow(
        'Font Size',
        trailing: tvCaptionSizeLabel(p.subtitleScale),
        onSelect: () => pushMenu(TvSettingsPage.captionSize),
      ),
      navRow(
        'Text Color',
        trailing: tvCaptionColorLabel(p.subtitleColorHex),
        onSelect: () => pushMenu(TvSettingsPage.captionColor),
      ),
      navRow(
        'Edge Style',
        trailing: tvCaptionEdgeLabel(p.subtitleOutlineType),
        onSelect: () => pushMenu(TvSettingsPage.captionEdge),
      ),
      navRow(
        'Background',
        trailing: tvCaptionBgLabel(p.subtitleBgOpacity),
        onSelect: () => pushMenu(TvSettingsPage.captionBg),
      ),
      navRow(
        'Font',
        trailing: tvCaptionFontLabel(p.subtitleFont),
        onSelect: () => pushMenu(TvSettingsPage.captionFont),
      ),
      navRow(
        'Position',
        trailing: tvCaptionPositionLabel(p.subtitlePosition),
        onSelect: () => pushMenu(TvSettingsPage.captionPos),
      ),
    ];
  }
  List<TvMenuOption> captionSizeOptions() {
    final current = sl<PlaybackPrefs>().subtitleScale;
    return [
      for (final (label, scale) in kTvCaptionSizes)
        TvMenuOption(
          label: label,
          selected: tvCaptionSizeLabel(current) == label,
          onSelect: () => setCaptionScale(scale),
        ),
    ];
  }
  List<TvMenuOption> captionColorOptions() {
    final current = sl<PlaybackPrefs>().subtitleColorHex.toUpperCase();
    return [
      for (final (hex, label) in kTvCaptionColors)
        TvMenuOption(
          label: label,
          selected: current == hex,
          onSelect: () => setCaptionColor(hex),
        ),
    ];
  }
  List<TvMenuOption> captionEdgeOptions() {
    final current = tvEdgeTypeFromOutlinePref(
      sl<PlaybackPrefs>().subtitleOutlineType,
    );
    return [
      for (final (id, label, type) in kTvCaptionEdgeTypes)
        TvMenuOption(
          label: label,
          selected: current == type,
          onSelect: () => setCaptionEdge(EntityId(id)),
        ),
    ];
  }
  List<TvMenuOption> captionBgOptions() {
    final current = sl<PlaybackPrefs>().subtitleBgOpacity;
    return [
      for (final (label, opacity) in kTvCaptionBackgrounds)
        TvMenuOption(
          label: label,
          selected: tvCaptionBgLabel(current) == label,
          onSelect: () => setCaptionBg(opacity),
        ),
    ];
  }
  List<TvMenuOption> captionFontOptions() {
    final current = sl<PlaybackPrefs>().subtitleFont;
    return [
      for (final f in kBundledSubtitleFonts)
        TvMenuOption(
          label: tvCaptionFontLabel(f),
          selected: current == f,
          onSelect: () => setCaptionFont(f),
        ),
    ];
  }
  List<TvMenuOption> captionPosOptions() {
    final current = sl<PlaybackPrefs>().subtitlePosition;
    return [
      for (final (label, pos) in kTvCaptionPositions)
        TvMenuOption(
          label: label,
          selected: tvCaptionPositionLabel(current) == label,
          onSelect: () => setCaptionPos(pos),
        ),
    ];
  }
  List<TvMenuOption> volumeOptions() {
    const volSteps = [100, 125, 150, 175, 200];
    final vol = sl<PlaybackPrefs>().volumeBoost;
    return [
      for (final v in volSteps)
        TvMenuOption(
          label: v == 100 ? '100% (normal)' : '$v%',
          selected: vol == v,
          onSelect: () => setVolume(v),
        ),
    ];
  }
  Future<void> setCaptionScale(double scale) async {
    await sl<PlaybackPrefs>().setSubtitleScale(scale);
    await applyCaptionStyle();
    if (mounted) setState(() {});
  }
}
