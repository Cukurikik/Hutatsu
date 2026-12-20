import 'dart:async';
import 'package:media_kit/media_kit.dart' show Track;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/models/video_source.dart';
import '../../core/stremio/stremio_ref.dart';
import '../../core/ui/app_toast.dart';
import '../../core/playback/subtitle_language.dart';
import '../../core/playback/subtitle_search_service.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/subtitle_language_picker.dart';
import 'player_controller.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'player_sheets_online.dart';
import 'player_sheets_color.dart';
import 'player_sheets_delay.dart';

// Audio & subtitles, online subtitle search, subtitle styling and colour sheets.
String subtitleOutlineLabel(AppLocalizations l10n, EntityId id) => switch (id) {
  'none' => l10n.subtitleOutlineNone,
  'soft' => l10n.subtitleOutlineSoft,
  'outline' => l10n.subtitleOutlineOutline,
  'bold' => l10n.subtitleOutlineBold,
  'shadow' => l10n.subtitleOutlineShadow,
  'glow' => l10n.subtitleOutlineGlow,
  _ => id,
};
String subtitleColourLabel(AppLocalizations l10n, String hex) => switch (hex) {
  '#FFFFFFFF' => l10n.colourWhite,
  '#FFFF00FF' => l10n.colourYellow,
  '#00E5FFFF' => l10n.accentCyan,
  '#7CFC00FF' => l10n.colourGreen,
  '#FF6B6BFF' => l10n.colourRed,
  '#000000FF' => l10n.colourBlack,
  _ => hex,
};
/// Which half of the combined Audio|Subtitles sheet a portrait chip opens.
/// Fullscreen passes nothing and keeps both columns side by side.
enum AudioSubsFocus { audio, subtitles }
/// Columns the sheet shows for [focus]: null keeps the fullscreen pair.
({bool audio, bool subtitles}) audioSubsColumns(AudioSubsFocus? focus) => (
  audio: focus != AudioSubsFocus.subtitles,
  subtitles: focus != AudioSubsFocus.audio,
);
class AudioSubsSheet extends StatefulWidget {
  const AudioSubsSheet({super.key,     required this.controller,
    required this.onInteract,
    required this.onLoadFile,
    required this.onSearchOnline,
    required this.onTranslate,
    this.onImportDanmaku,
    this.castMode = false,
    this.focus,
    this.onAfterChange,
    this.onSoftSubPicked,
    this.onSubtitlesOff,
  });
  final PlayerCubit controller;
  final VoidCallback onInteract;
  final VoidCallback onLoadFile;
  final VoidCallback onSearchOnline;
  final VoidCallback onTranslate;

  /// UI picker impor danmaku lokal; null menyembunyikan barisnya.
  final VoidCallback? onImportDanmaku;

  /// Chromecast can't switch muxed in-stream tracks or apply local files.
  final bool castMode;

  /// Portrait entry point: show only the chosen column full-width instead of
  /// the side-by-side pair. Null (every existing caller) keeps both columns.
  final AudioSubsFocus? focus;
  final VoidCallback? onAfterChange;
  final ValueChanged<Subtitle>? onSoftSubPicked;
  final VoidCallback? onSubtitlesOff;

  @override
  State<AudioSubsSheet> createState() => AudioSubsSheetState();
}
class AudioSubsSheetState extends State<AudioSubsSheet> {
  late String psCategory = widget.controller.activeCategory;
  String? pendingAudio;
  String? pendingSubtitle;

  Future<void> selectTrack({
    required EntityId id,
    required bool audio,
    required Future<void> Function() apply,
  }) async {
    if ((audio ? pendingAudio : pendingSubtitle) != null) return;
    setState(() {
      if (audio) {
        pendingAudio = id;
      } else {
        pendingSubtitle = id;
      }
    });
    try {
      await apply();
    } catch (_) {
      if (mounted) {
        showAppToast(
          context,
          audio
              ? 'Could not switch audio. Try again.'
              : 'Could not switch subtitles. Try again.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          if (audio) {
            pendingAudio = null;
          } else {
            pendingSubtitle = null;
          }
        });
      }
    }
    if (mounted) widget.onInteract();
  }

  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.loadAddonSubtitles());
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final h = MediaQuery.of(context).size.height;
    final show = audioSubsColumns(widget.focus);
    return StreamBuilder<Track>(
      stream: c.player.stream.track,
      builder: (context, snap) {
        final track = snap.data ?? c.player.state.track;
        final audioId = track.audio.id;
        final subId = track.subtitle.id;
        return Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 10),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  margin: const EdgeInsets.symmetric(vertical: 10),
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: h * 0.5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (show.audio) Expanded(child: audioColumn(c, AudioTrackId(audioId))),
                      if (show.audio && show.subtitles)
                        Container(
                          width: 0.5,
                          margin: const EdgeInsets.symmetric(vertical: 8),
                          color: AppColors.hairline,
                        ),
                      if (show.subtitles) Expanded(child: subColumn(c, SubtitleTrackId(subId))),
                    ],
                  ),
                ),
                if (!widget.castMode) ...[
                  const Divider(color: AppColors.hairline, height: 18),
                  DelayAdjuster(
                    label: context.l10n.subtitleDelay,
                    initial: c.subtitleDelay,
                    onChanged: (d) => c.setSubtitleDelay(d),
                    // Aniyomi-style two-tap auto-sync (subtitle only). Captures
                    // live on the controller so they survive closing the sheet.
                    sync: (
                      capture: c.captureSubSync,
                      clear: c.clearSubSync,
                      currentMs: () => c.subtitleDelay.inMilliseconds,
                      voiceOn: () => c.subSyncVoiceMs != null,
                      textOn: () => c.subSyncTextMs != null,
                    ),
                  ),
                  DelayAdjuster(
                    label: context.l10n.audioDelay,
                    initial: c.audioDelay,
                    onChanged: (d) => c.setAudioDelay(d),
                  ),
                  SheetRow(
                    label: context.l10n.audioNormalization,
                    subtitle: context.l10n.audioNormalizationSubtitle,
                    active: sl<PlaybackPrefs>().audioNormalize,
                    onTap: () async {
                      await c.toggleAudioNormalize();
                      if (mounted) setState(() {});
                      widget.onInteract();
                    },
                  ),
                  SheetRow(
                    label: context.l10n.audioEq,
                    subtitle: sl<PlaybackPrefs>().audioEqPreset,
                    active: sl<PlaybackPrefs>().audioEqPreset != 'flat',
                    onTap: () async {
                      await c.cycleAudioEqPreset();
                      if (mounted) setState(() {});
                      widget.onInteract();
                    },
                  ),
                  SheetRow(
                    label: context.l10n.subtitleStyle,
                    icon: Icons.text_fields_rounded,
                    active: false,
                    onTap: () {
                      widget.onInteract();
                      openSubtitleStyleSheet(context, c, widget.onInteract);
                    },
                  ),
                  SheetRow(
                    label: context.l10n.styledSubtitlesLibass,
                    subtitle: context.l10n.styledSubtitlesLibassSubtitle,
                    toggleValue: c.styledSubtitlesOn,
                    active: false,
                    onTap: () {
                      c.toggleStyledSubtitles();
                      if (mounted) setState(() {});
                      widget.onInteract();
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget audioColumn(PlayerCubit c, AudioTrackId audioId) {
    final cats = c.categories;
    final tracks = c.mediaAudioTracks;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetSectionHeader(context.l10n.audio),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              if (cats.length > 1)
                for (final cat in cats)
                  SheetRow(
                    label: cat.toUpperCase(),
                    active: psCategory == cat,
                    onTap: () async {
                      await c.switchCategory(cat);
                      if (!mounted) return;
                      setState(() => psCategory = cat);
                      widget.onInteract();
                      widget.onAfterChange?.call();
                    },
                  ),
              if (!widget.castMode)
                for (final (i, t) in tracks.indexed)
                  SheetRow(
                    label: trackLabel(
                      t.title,
                      t.language,
                      '${context.l10n.audio} ${i + 1}',
                      titleSaysSomething: titlesSaySomething(
                        tracks.map((t) => t.title),
                      ),
                    ),
                    subtitle: c.audioDetail(t),
                    active: audioId == t.id,
                    loading: pendingAudio == t.id,
                    onTap: () => selectTrack(
                      id: EntityId(t.id),
                      audio: true,
                      apply: () => c.setAudioTrack(t),
                    ),
                  ),
              if (cats.length <= 1 && (widget.castMode || tracks.length <= 1))
                SheetRow(
                  label: context.l10n.defaultLabel,
                  active: true,
                  // Sole track, already active: disabled row, no
                  // dead tap handler (R30).
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget subColumn(PlayerCubit c, SubtitleTrackId subId) =>
      BlocBuilder<PlayerCubit, PlayerState>(
        bloc: c,
        builder: (context, state) => subtitleChoices(c, subId),
      );

  Widget subtitleChoices(PlayerCubit c, SubtitleTrackId subId) {
    final embedded = c.mediaSubtitleTracks;
    final soft = c.softSubs;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SheetSectionHeader(context.l10n.subtitles),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: EdgeInsets.zero,
            children: [
              SheetRow(
                label: () {
                  final p = sl<PlaybackPrefs>().subtitlePreference;
                  final name = p.isEmpty
                      ? context.l10n.auto
                      : (p == 'off'
                            ? context.l10n.off
                            : (languageByPref(p)?.name ?? p.toUpperCase()));
                  return context.l10n.preferredLanguageColon(name);
                }(),
                icon: Icons.language_rounded,
                active: false,
                onTap: () async {
                  final picked = await showSubtitleLanguagePicker(
                    context,
                    sl<PlaybackPrefs>().subtitlePreference,
                  );
                  if (picked == null) return;
                  await sl<PlaybackPrefs>().setSubtitlePreference(picked);
                  c.reapplyPreferredSubtitle();
                  widget.onInteract();
                },
              ),
              SheetRow(
                label: context.l10n.off,
                active: subId == 'no',
                loading: pendingSubtitle == 'no',
                onTap: () => selectTrack(
                  id: EntityId('no'),
                  audio: false,
                  apply: () async {
                    widget.onSubtitlesOff?.call();
                    await c.subtitlesOff();
                    widget.onAfterChange?.call();
                  },
                ),
              ),
              if (c.sourceId == stremioSourceId) ...[
                if (c.state.loadingAddonSubtitles)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 8),
                        Expanded(child: Text('Loading addon subtitles…')),
                      ],
                    ),
                  )
                else
                  SheetRow(
                    label: c.state.addonSubtitlesChecked && soft.isEmpty
                        ? 'No addon subtitles found · Retry'
                        : 'Reload addon subtitles',
                    icon: Icons.refresh_rounded,
                    active: false,
                    onTap: () => unawaited(c.loadAddonSubtitles(retry: true)),
                  ),
              ],
              if (!widget.castMode)
                for (final t in embedded)
                  SheetRow(
                    label: trackLabel(
                      t.title,
                      t.language,
                      t.id,
                      titleSaysSomething: titlesSaySomething(
                        embedded.map((t) => t.title),
                      ),
                    ),
                    subtitle: c.sourceId == stremioSourceId
                        ? context.l10n.builtIn
                        : null,
                    active: subId == t.id,
                    loading: pendingSubtitle == t.id,
                    onTap: () => selectTrack(
                      id: EntityId(t.id),
                      audio: false,
                      apply: () => c.setSubtitle(t),
                    ),
                  ),
              for (final s in soft)
                SheetRow(
                  label: s.label ?? s.lang,
                  subtitle: s.providerName,
                  active: c.isSoftSubtitleSelected(s, EntityId(subId)),
                  loading: pendingSubtitle == s.url,
                  onTap: () => selectTrack(
                    id: EntityId(s.url),
                    audio: false,
                    apply: () async {
                      widget.onSoftSubPicked?.call(s);
                      await c.setSoftSub(s);
                      widget.onAfterChange?.call();
                    },
                  ),
                ),
              if (!widget.castMode) ...[
                SheetRow(
                  label: context.l10n.searchSubtitlesOnline,
                  icon: Icons.search_rounded,
                  active: false,
                  onTap: widget.onSearchOnline,
                ),
                SheetRow(
                  label: context.l10n.loadFromFile,
                  icon: Icons.upload_file,
                  active: false,
                  onTap: widget.onLoadFile,
                ),
                if (widget.onImportDanmaku != null)
                  SheetRow(
                    label: 'Import danmaku file…',
                    icon: Icons.forum_outlined,
                    active: false,
                    onTap: () => widget.onImportDanmaku?.call(),
                  ),
                if (c.softSubs.isNotEmpty || c.canTranslateSub)
                  SheetRow(
                    label: context.l10n.translateSubtitles,
                    icon: Icons.translate_rounded,
                    active: false,
                    onTap: widget.onTranslate,
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
/// Online subtitle search (OpenSubtitles). A query field (prefilled with the
/// show title) + a results list; tapping a result downloads it and calls
/// [onApply] with the local file path. Surfaces a loading state and readable
/// errors (including the "add an API key" hint when no key is set).
class OnlineSubtitleSheet extends StatefulWidget {
  const OnlineSubtitleSheet({super.key,     required this.initialQuery,
    required this.onApply,
    this.initialLanguage = '',
    this.imdbId,
    this.tmdbId,
  });
  final String initialQuery;
  final Future<void> Function(String localPath) onApply;

  /// ISO-639-1 code pre-selected in the language picker ('' = any language).
  final String initialLanguage;

  /// When non-null, passed to [SubtitleSearchService.search] for higher
  /// accuracy (OpenSubtitles can search by IMDb/TMDB id in addition to title).
  final ImdbId? imdbId;
  final TmdbId? tmdbId;

  @override
  State<OnlineSubtitleSheet> createState() => OnlineSubtitleSheetState();
}
