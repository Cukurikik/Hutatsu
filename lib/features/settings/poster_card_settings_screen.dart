import 'package:flutter/material.dart';

import '../../l10n/l10n.dart';
import '../../core/di/injector.dart';
import '../../core/metadata/tmdb.dart';
import '../../core/models/media_item.dart';
import '../../core/models/provider_info.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/poster_source/custom_poster_prefs.dart';
import '../../core/poster_source/custom_poster_url_resolver.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/poster_card.dart';
import '../../core/ui/settings_widgets.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _previewItem = MediaItem(
  id: EntityId('tmdb:tv:76479'),
  title: 'The Boys',
  englishTitle: 'The Boys',
  cover: ImageUrl('${Tmdb.img}/w500/in1R2dDc421JxsoRWaIIAqVI2KE.jpg'),
  banner: ImageUrl('${Tmdb.img}/w780/bq28ajZaoMyzEIm6REelqyqtEDZ.jpg'),
  url: WebUrl('preview:the-boys'),
  type: ProviderType.movie,
  sourceId: SourceId('poster-preview'),
  genres: ['Action'],
  isAdult: true,
  tmdbId: TmdbId(76479),
  tmdbIsTv: true,
);

const _previewItems = [
  _previewItem,
  MediaItem(
    id: EntityId('tmdb:tv:1396'),
    title: 'Breaking Bad',
    englishTitle: 'Breaking Bad',
    cover: ImageUrl('${Tmdb.img}/w500/ggFHVNu6YYI5L9pCfOacjizRGt.jpg'),
    banner: ImageUrl('${Tmdb.img}/w780/bsNm9z2TJfe0WO3RedPGWQ8mG1X.jpg'),
    url: WebUrl('preview:breaking-bad'),
    type: ProviderType.movie,
    sourceId: SourceId('poster-preview'),
    genres: ['Crime'],
  ),
  MediaItem(
    id: EntityId('tmdb:tv:94605'),
    title: 'Arcane',
    englishTitle: 'Arcane',
    cover: ImageUrl('${Tmdb.img}/w500/fqldf2t8ztc9aiwn3k6mlX3tvRT.jpg'),
    url: WebUrl('preview:arcane'),
    type: ProviderType.movie,
    sourceId: SourceId('poster-preview'),
    genres: ['Animation'],
  ),
];

class PosterCardSettingsScreen extends StatefulWidget {
  const PosterCardSettingsScreen({super.key});

  @override
  State<PosterCardSettingsScreen> createState() =>
      _PosterCardSettingsScreenState();
}

class _PosterCardSettingsScreenState extends State<PosterCardSettingsScreen> {
  PlaybackPrefs get prefs => sl<PlaybackPrefs>();

  Future<void> _change(Future<void> change) async {
    try {
      await change;
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.somethingWentWrong)),
        );
      }
    }
    if (mounted) setState(() {});
  }

  Widget _switch(
    IconData icon,
    String title,
    String subtitle,
    bool value,
    Future<void> Function(bool) save, {
    bool enabled = true,
  }) {
    void flip(bool selected) => _change(save(selected));
    return SettingsTile(
      icon: icon,
      title: title,
      subtitle: subtitle,
      subtitleMaxLines: 2,
      onTap: enabled ? () => flip(!value) : null,
      trailing: Switch.adaptive(
        value: value,
        activeThumbColor: AppColors.accent,
        onChanged: enabled ? flip : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = prefs.posterCardLayout == PosterCardLayout.wide;
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: settingsAppBar(context.l10n.settingsPosterCards),
      body: ListView(
        padding: const EdgeInsets.only(top: 4, bottom: 32),
        children: [
          SettingsSectionLabel(l10n.smartPreviewTitle, first: true),
          LayoutBuilder(
            builder: (context, constraints) {
              final gridColumns = posterGridColumns(context);
              final sampleCount = gridColumns
                  .clamp(1, _previewItems.length)
                  .toInt();
              final rowWidth = constraints.maxWidth.clamp(0.0, 440.0);
              final width =
                  (rowWidth - 32 - 12 * (gridColumns - 1)) / gridColumns;
              final previewWidth =
                  (width * sampleCount + 12 * (sampleCount - 1) + 32)
                      .clamp(0.0, rowWidth)
                      .toDouble();
              final height = posterCellHeight(
                width,
                textScaler: MediaQuery.textScalerOf(context),
                wide: wide,
                titleInside: posterTitleInside(context, wide: wide),
              );
              return SizedBox(
                height: height + 12,
                child: Center(
                  child: SizedBox(
                    width: previewWidth,
                    height: height,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          for (var index = 0; index < sampleCount; index++) ...[
                            if (index == 1)
                              const VerticalDivider(
                                width: 12,
                                thickness: 1,
                                color: AppColors.textTertiary,
                              )
                            else if (index > 1)
                              const SizedBox(width: 12),
                            SizedBox(
                              width: width,
                              height: height,
                              child: PosterCard(
                                title: _previewItems[index].title,
                                imageUrl: _previewItems[index].cover,
                                wideImageUrl: _previewItems[index].banner,
                                logoItem: index == 0 ? _previewItem : null,
                                cellWidth: width,
                                qualityBadge: index == 0 ? 'HD' : null,
                                genres: _previewItems[index].genres,
                                isAdult: _previewItems[index].isAdult,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          SettingsSectionLabel(l10n.posterCardShape),
          SettingsCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: SizedBox(
                  width: double.infinity,
                  child: SegmentedButton<PosterCardLayout>(
                    segments: [
                      ButtonSegment(
                        value: PosterCardLayout.portrait,
                        label: Text(l10n.posterCardPortrait),
                        icon: Icon(Icons.crop_portrait_rounded),
                      ),
                      ButtonSegment(
                        value: PosterCardLayout.wide,
                        label: Text(l10n.posterCardLandscape),
                        icon: Icon(Icons.crop_landscape_rounded),
                      ),
                    ],
                    selected: {prefs.posterCardLayout},
                    onSelectionChanged: (value) =>
                        _change(prefs.setPosterCardLayout(value.first)),
                  ),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              l10n.posterCardLandscapeNote,
              style: AppText.caption,
            ),
          ),
          SettingsSectionLabel(l10n.posterCardSizeSection),
          SettingsCard(
            children: [
              _sizeControl(
                context,
                l10n.posterPortraitCardSize,
                prefs.posterPortraitSize,
                prefs.setPosterPortraitSize,
              ),
              _sizeControl(
                context,
                l10n.posterLandscapeCardSize,
                prefs.posterLandscapeSize,
                prefs.setPosterLandscapeSize,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
            child: Text(
              l10n.posterCardSizeNote,
              style: AppText.caption,
            ),
          ),
          SettingsSectionLabel(l10n.posterCardTitleSection),
          SettingsCard(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(l10n.posterTitlePlacement),
                    ),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<PosterTitlePlacement>(
                        segments: [
                          ButtonSegment(
                            value: PosterTitlePlacement.adaptive,
                            label: Text(l10n.posterTitlePlacementAutomatic),
                          ),
                          ButtonSegment(
                            value: PosterTitlePlacement.inside,
                            label: Text(l10n.posterTitlePlacementInside),
                          ),
                          ButtonSegment(
                            value: PosterTitlePlacement.below,
                            label: Text(l10n.posterTitlePlacementBelow),
                          ),
                        ],
                        selected: {prefs.posterTitlePlacement},
                        onSelectionChanged: (value) =>
                            _change(prefs.setPosterTitlePlacement(value.first)),
                      ),
                    ),
                  ],
                ),
              ),
              _switch(
                Icons.title_rounded,
                l10n.posterCardTitleArtwork,
                l10n.posterCardTitleArtworkSubtitle,
                prefs.posterTitleStyle == PosterTitleStyle.artwork,
                (enabled) => prefs.setPosterTitleStyle(
                  enabled ? PosterTitleStyle.artwork : PosterTitleStyle.text,
                ),
              ),
            ],
          ),
          SettingsSectionLabel(l10n.posterCardLabels),
          SettingsCard(
            children: [
              _switch(
                Icons.hd_outlined,
                l10n.quality,
                l10n.posterSourceReportedSubtitle,
                prefs.posterQualityBadge,
                prefs.setPosterQualityBadge,
              ),
              _switch(
                Icons.subtitles_outlined,
                l10n.posterSubDubBadge,
                l10n.posterSourceReportedSubtitle,
                prefs.posterAudioBadge,
                prefs.setPosterAudioBadge,
              ),
              _switch(
                Icons.star_outline_rounded,
                l10n.score,
                l10n.posterScoreBadgeSubtitle,
                prefs.posterScoreBadge,
                prefs.setPosterScoreBadge,
              ),
              _switch(
                Icons.category_outlined,
                l10n.smartRuleGenre,
                wide
                    ? l10n.posterGenreBadgeSubtitle
                    : l10n.posterGenreLandscapeOnlySubtitle,
                prefs.posterGenreBadge,
                prefs.setPosterGenreBadge,
                enabled: wide,
              ),
              _switch(
                Icons.eighteen_up_rating_outlined,
                l10n.posterAdultBadge,
                l10n.posterAdultBadgeSubtitle,
                prefs.posterAdultBadge,
                prefs.setPosterAdultBadge,
              ),
              _switch(
                Icons.timelapse_rounded,
                l10n.posterWatchProgressBadge,
                l10n.posterWatchProgressBadgeSubtitle,
                prefs.posterProgressBadge,
                prefs.setPosterProgressBadge,
              ),
            ],
          ),
          SettingsSectionLabel(context.l10n.customPosterSection),
          CustomPosterSourceSection(),
        ],
      ),
    );
  }

  Widget _sizeControl(
    BuildContext context,
    String title,
    PosterCardSize size,
    Future<void> Function(PosterCardSize) save,
  ) => Padding(
    padding: const EdgeInsets.all(12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(title)),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<PosterCardSize>(
            segments: [
              ButtonSegment(
                value: PosterCardSize.small,
                label: Text(context.l10n.posterCardSizeSmall),
              ),
              ButtonSegment(
                value: PosterCardSize.standard,
                label: Text(context.l10n.defaultLabel),
              ),
              ButtonSegment(
                value: PosterCardSize.large,
                label: Text(context.l10n.posterCardSizeLarge),
              ),
            ],
            selected: {size},
            onSelectionChanged: (selected) => _change(save(selected.first)),
          ),
        ),
      ],
    ),
  );
}

class CustomPosterSourceSection extends StatefulWidget {
  const CustomPosterSourceSection({
    super.key,
    this.savePattern,
    this.clearPattern,
    this.resetPattern,
    this.actionTimeout = const Duration(seconds: 30),
  });

  /// Test seams; production uses [CustomPosterPrefs].
  final Future<void> Function(String)? savePattern;
  final Future<void> Function()? clearPattern;
  final Future<void> Function()? resetPattern;

  /// Deadline for save/clear/reset. A hung prefs layer must not
  /// leave the buttons dead (or double-tappable) forever; seam so
  /// tests prove the timeout path.
  final Duration actionTimeout;
  @override
  State<CustomPosterSourceSection> createState() =>
      CustomPosterSourceSectionState();
}

class CustomPosterSourceSectionState extends State<CustomPosterSourceSection> {
  late TextEditingController _controller;
  String? _validationError;
  bool _dirty = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: CustomPosterPrefs.pattern);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onPatternChanged(String value) {
    setState(() {
      _dirty = value != CustomPosterPrefs.pattern;
      _validationError = CustomPosterUrlResolver.validatePattern(value);
    });
  }

  Future<void> _run(
    Future<void> Function() action,
    void Function() onDone,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action().timeout(widget.actionTimeout);
      if (!mounted) return;
      setState(onDone);
    } catch (_) {
      // Throw/hang: say so, keep the draft, buttons revive in
      // finally so the user can retry instead of a silent dead tap
      // (or setState after dispose on a slow write).
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(context.l10n.somethingWentWrong)),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() => _run(
    () => (widget.savePattern ?? CustomPosterPrefs.setPattern)(
      _controller.text,
    ),
    () {
      _dirty = false;
      _controller.text = CustomPosterPrefs.pattern;
    },
  );

  Future<void> _clear() => _run(
    widget.clearPattern ?? CustomPosterPrefs.clearPattern,
    () {
      _dirty = false;
      _controller.clear();
      _validationError = null;
    },
  );

  Future<void> _reset() => _run(
    widget.resetPattern ?? CustomPosterPrefs.reset,
    () {
      _dirty = false;
      _controller.text = CustomPosterPrefs.pattern;
      _validationError = null;
    },
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final isActive = CustomPosterPrefs.pattern.trim().isNotEmpty;

    return SettingsCard(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ValueListenableBuilder<int>(
              valueListenable: CustomPosterPrefs.revision,
              builder: (context, _, _) {
                return SettingsTile(
                  icon: Icons.image_outlined,
                  title: l10n.customPosterUse,
                  subtitle: l10n.customPosterUseSub,
                  subtitleMaxLines: 2,
                  onTap: () =>
                      CustomPosterPrefs.setEnabled(!CustomPosterPrefs.enabled),
                  trailing: Switch.adaptive(
                    value: CustomPosterPrefs.enabled,
                    activeThumbColor: AppColors.accent,
                    onChanged: (v) => CustomPosterPrefs.setEnabled(v),
                  ),
                );
              },
            ),
            ValueListenableBuilder<int>(
              valueListenable: CustomPosterPrefs.revision,
              builder: (context, _, _) {
                return SettingsTile(
                  icon: Icons.label_off_outlined,
                  title: l10n.customPosterHideLabels,
                  subtitle: l10n.customPosterHideLabelsSub,
                  subtitleMaxLines: 2,
                  onTap: () => CustomPosterPrefs.setHideLabelsOnCustom(
                    !CustomPosterPrefs.hideLabelsOnCustom,
                  ),
                  trailing: Switch.adaptive(
                    value: CustomPosterPrefs.hideLabelsOnCustom,
                    activeThumbColor: AppColors.accent,
                    onChanged: CustomPosterPrefs.setHideLabelsOnCustom,
                  ),
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Text(
                l10n.customPosterHelp(
                  '{imdb_id}, {tmdb_id}, {id}, {type}, {shape}',
                ),
                style: AppText.caption.copyWith(color: AppColors.textSecondary),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: TextField(
                controller: _controller,
                onChanged: _onPatternChanged,
                maxLines: 2,
                style: AppText.body.copyWith(fontFamily: 'monospace'),
                decoration: InputDecoration(
                  labelText: l10n.customPosterUrlLabel,
                  hintText:
                      'https://example.com/poster?id={imdb_id}&type={type}',
                  errorText: _validationError,
                  border: const OutlineInputBorder(),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      // Never persist a pattern the resolver would reject.
                      onPressed: _dirty && _validationError == null && !_busy
                          ? _save
                          : null,
                      child: Text(l10n.save),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: isActive && !_busy ? _clear : null,
                      child: Text(l10n.clear),
                    ),
                  ),
                  const SizedBox(width: 12),
                  if (isActive)
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _busy ? null : _reset,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.accent,
                          side: BorderSide(color: AppColors.accent),
                        ),
                        child: Text(l10n.reset),
                      ),
                    ),
                ],
              ),
            ),
            if (isActive) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Text(
                  l10n.customPosterActive,
                  style: AppText.caption.copyWith(color: AppColors.accent),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  l10n.customPosterApplyTo,
                  style: AppText.body.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
              ValueListenableBuilder<int>(
                valueListenable: CustomPosterPrefs.revision,
                builder: (context, _, _) {
                  return Column(
                    children: [
                      for (final surface in CustomPosterSurface.values)
                        _SurfaceToggleRow(surface: surface),
                    ],
                  );
                },
              ),
            ],
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                l10n.customPosterPlaceholders(
                  '{id}, {id_type}, {typed_id}, {type}, {shape}, {imdb_id}, {tmdb_id}, {tvdb_id}, {kitsu_id}, {anilist_id}, {mal_id}, {anidb_id}',
                  '{imdb_id?}',
                  '{imdb_id|tmdb_id|tvdb_id}',
                ),
                style: AppText.caption.copyWith(color: AppColors.textTertiary),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _SurfaceToggleRow extends StatelessWidget {
  const _SurfaceToggleRow({required this.surface});

  final CustomPosterSurface surface;

  static String _label(BuildContext context, CustomPosterSurface surface) {
    switch (surface) {
      case CustomPosterSurface.home:
        return context.l10n.customPosterSurfaceHome;
      case CustomPosterSurface.continueWatching:
        return context.l10n.customPosterSurfaceContinue;
      case CustomPosterSurface.collections:
        return context.l10n.customPosterSurfaceCollections;
      case CustomPosterSurface.library:
        return context.l10n.customPosterSurfaceLibrary;
      case CustomPosterSurface.search:
        return context.l10n.customPosterSurfaceSearch;
      case CustomPosterSurface.details:
        return context.l10n.customPosterSurfaceDetails;
    }
  }

  @override
  Widget build(BuildContext context) {
    final enabled = CustomPosterPrefs.isSurfaceEnabled(surface);
    return SettingsTile(
      icon: Icons.check_circle_outline,
      title: _label(context, surface),
      subtitle: '',
      subtitleMaxLines: 1,
      onTap: () {
        CustomPosterPrefs.setSurfaceEnabled(surface, !enabled);
      },
      trailing: Switch.adaptive(
        value: enabled,
        activeThumbColor: AppColors.accent,
        onChanged: (v) => CustomPosterPrefs.setSurfaceEnabled(surface, v),
      ),
    );
  }
}
