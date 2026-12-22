// Reader settings sheet for the manga reader
// Extracted from manga_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/models/page_content.dart';
import '../../core/reading/reader_overrides.dart';
import '../../core/reading/reader_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import 'reader_chrome.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';


/// Reader settings sheet for the manga reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class MangaReaderSettingsSheet {
  MangaReaderSettingsSheet({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.widgetShowIdOf,
    required this.widgetSourceIdOf,
    required this.pagesOf,
    required this.pageIndexOf,
    required this.detectWebtoonFn,
    required this.preloadFn,
    required this.openMangaTranslationSheetFn,
    required this.syncControllersAfterDirectionChangeFn,
    required this.syncVolumeKeysFn,
    required this.openAutoScrollSheetFn,
    required this.directionLabelFn,
    required this.fitLabelFn,
    required this.backgroundLabelFn,
    required this.filterLabelFn,
    required this.channelLabelFn,
    required this.channelValueFn,
    required this.channelSetFn,
    required this.channelPillFn,
    required this.systemBrightnessTagFn,
    required this.applyReaderComfortFn,
  });

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final ShowId Function() widgetShowIdOf;
  ShowId get widgetShowId => widgetShowIdOf();
  final SourceId Function() widgetSourceIdOf;
  SourceId get widgetSourceId => widgetSourceIdOf();
  final List<PageImage>? Function() pagesOf;
  List<PageImage>? get _pages => pagesOf();
  final int Function() pageIndexOf;
  int get _pageIndex => pageIndexOf();
  final void Function() detectWebtoonFn;
  void _detectWebtoon() => detectWebtoonFn();
  final void Function(int index, List<PageImage> pages) preloadFn;
  void _preload(int index, List<PageImage> pages) => preloadFn(index, pages);
  final Future<void> Function() openMangaTranslationSheetFn;
  Future<void> _openMangaTranslationSheet() => openMangaTranslationSheetFn();
  final void Function() syncControllersAfterDirectionChangeFn;
  void _syncControllersAfterDirectionChange() => syncControllersAfterDirectionChangeFn();
  final void Function() syncVolumeKeysFn;
  void _syncVolumeKeys() => syncVolumeKeysFn();
  final void Function() openAutoScrollSheetFn;
  void _openAutoScrollSheet() => openAutoScrollSheetFn();
  final String Function(String d) directionLabelFn;
  String _directionLabel(String d) => directionLabelFn(d);
  final String Function(String f) fitLabelFn;
  String _fitLabel(String f) => fitLabelFn(f);
  final String Function(String b) backgroundLabelFn;
  String _backgroundLabel(String b) => backgroundLabelFn(b);
  final String Function(String f) filterLabelFn;
  String _filterLabel(String f) => filterLabelFn(f);
  final String Function(String ch) channelLabelFn;
  String _channelLabel(String ch) => channelLabelFn(ch);
  final int Function(int color, String ch) channelValueFn;
  int _channelValue(int color, String ch) => channelValueFn(color, ch);
  final int Function(int color, String ch, int v) channelSetFn;
  int _channelSet(int color, String ch, int v) => channelSetFn(color, ch, v);
  final Widget Function(int value) channelPillFn;
  Widget _channelPill(int value) => channelPillFn(value);
  final Widget Function(bool active, VoidCallback onTap) systemBrightnessTagFn;
  Widget _systemBrightnessTag(bool active, VoidCallback onTap) => systemBrightnessTagFn(active, onTap);
  final void Function() applyReaderComfortFn;
  void applyReaderComfort() => applyReaderComfortFn();

  Future<void> openSettingsSheet() async {
    var openTranslationSettings = false;
    await showModalBottomSheet<void>(
      context: contextOf(),
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final prefs = sl<ReaderPrefs>();
          // Guarded the same way as the reader body — see _effectiveDirection's
          // doc. Null only in a test harness that never registered the store;
          // the app itself always does (injector.dart).
          final overrides = sl.isRegistered<ReaderOverrideStore>()
              ? sl<ReaderOverrideStore>()
              : null;
          final modeOverride = overrides?.modeOverride(
            widgetSourceId,
            widgetShowId,
          );
          final fitOverride = overrides?.fitOverride(
            widgetSourceId,
            widgetShowId,
          );
          void apply(VoidCallback change) {
            change();
            setSheetState(() {});
            if (mounted) setState(() {});
          }

          // 'default' is a sentinel segment, not a real direction/fit value —
          // picking it clears the per-series override (same
          // setModeOverride/setFitOverride(..., null) the old null-chip did).
          final directionOptions = <({String value, String label})>[
            (value: 'default', label: contextOf().l10n.defaultLabel),
            for (final d in const ['ltr', 'rtl', 'vertical'])
              (value: d, label: _directionLabel(d)),
          ];
          final fitOptions = <({String value, String label})>[
            (value: 'default', label: contextOf().l10n.defaultLabel),
            for (final f in const [
              'contain',
              'width',
              'height',
              'original',
              'smart',
            ])
              (value: f, label: _fitLabel(f)),
          ];
          final backgroundOptions = <({String value, String label})>[
            for (final b in const ['black', 'white', 'gray', 'system'])
              (value: b, label: _backgroundLabel(b)),
          ];
          final filterOptions = <({String value, String label})>[
            for (final f in const ['none', 'grayscale', 'invert', 'sepia'])
              (value: f, label: _filterLabel(f)),
          ];

          return ReaderSheetShell(
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(contextOf()).size.height * 0.85,
                ),
                child: SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 4),
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: AppColors.textTertiary.withValues(
                                alpha: 0.5,
                              ),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        Text(
                          contextOf().l10n.readerSettings,
                          style: AppText.headline,
                        ),
                        readerSheetSection(
                          contextOf().l10n.mangaTranslationSection,
                        ),
                        readerSheetGroup([
                          KeyedSubtree(
                            key: const ValueKey(
                              'reader-settings-manga-translation',
                            ),
                            child: readerSheetRow(
                              icon: Icons.translate_rounded,
                              label: contextOf().l10n.mangaTranslationSettings,
                              trailing: const Icon(
                                Icons.chevron_right_rounded,
                                color: AppColors.textSecondary,
                                size: 20,
                              ),
                              onTap: () {
                                openTranslationSettings = true;
                                Navigator.of(ctx).pop();
                              },
                            ),
                          ),
                        ]),
                        readerSheetSection(contextOf().l10n.statusReading),
                        readerSheetGroup([
                          readerSheetRow(
                            icon: Icons.swap_horiz_rounded,
                            label: contextOf().l10n.direction,
                            trailing: modeOverride != null
                                ? readerOverrideTag(contextOf())
                                : null,
                            child: ReaderSegmentedControl(
                              options: directionOptions,
                              selected: modeOverride ?? 'default',
                              onSelect: (v) => apply(() {
                                overrides?.setModeOverride(
                                  widgetSourceId,
                                  widgetShowId,
                                  v == 'default' ? null : v,
                                );
                                _syncControllersAfterDirectionChange();
                              }),
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.auto_stories_outlined,
                            label: contextOf().l10n.paperPageTurn,
                            trailing: Switch(
                              value: prefs.paperPageTurn,
                              activeTrackColor: AppColors.accent,
                              activeThumbColor: AppColors.textPrimary,
                              inactiveTrackColor: AppColors.surface2,
                              inactiveThumbColor: AppColors.textSecondary,
                              onChanged: (v) =>
                                  apply(() => prefs.setPaperPageTurn(v)),
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.view_day_outlined,
                            label: contextOf().l10n.autoWebtoonMode,
                            trailing: Switch(
                              key: const ValueKey('reader-auto-webtoon'),
                              value: prefs.autoWebtoon,
                              activeTrackColor: AppColors.accent,
                              activeThumbColor: AppColors.textPrimary,
                              inactiveTrackColor: AppColors.surface2,
                              inactiveThumbColor: AppColors.textSecondary,
                              onChanged: (v) => apply(() {
                                prefs.setAutoWebtoon(v);
                                _detectWebtoon(); // no-op once off
                                _syncControllersAfterDirectionChange();
                              }),
                            ),
                          ),
                        ]),
                        readerSheetSection(contextOf().l10n.display),
                        readerSheetGroup([
                          readerSheetRow(
                            icon: Icons.format_list_numbered_rounded,
                            label: contextOf().l10n.showPageNumber,
                            trailing: Switch(
                              key: const ValueKey('reader-show-page-number'),
                              value: prefs.showPageNumber,
                              activeTrackColor: AppColors.accent,
                              activeThumbColor: AppColors.textPrimary,
                              inactiveTrackColor: AppColors.surface2,
                              inactiveThumbColor: AppColors.textSecondary,
                              onChanged: (v) =>
                                  apply(() => prefs.setShowPageNumber(v)),
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.fit_screen_outlined,
                            label: contextOf().l10n.fit,
                            trailing: fitOverride != null
                                ? readerOverrideTag(contextOf())
                                : null,
                            child: ReaderSegmentedControl(
                              options: fitOptions,
                              selected: fitOverride ?? 'default',
                              onSelect: (v) => apply(() {
                                overrides?.setFitOverride(
                                  widgetSourceId,
                                  widgetShowId,
                                  v == 'default' ? null : v,
                                );
                                final pages = _pages;
                                if (pages != null) {
                                  _preload(_pageIndex, pages);
                                }
                              }),
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.palette_outlined,
                            label: contextOf().l10n.background,
                            child: ReaderSegmentedControl(
                              options: backgroundOptions,
                              selected: prefs.mangaBackground,
                              onSelect: (v) =>
                                  apply(() => prefs.setMangaBackground(v)),
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.tune_rounded,
                            label: contextOf().l10n.filter,
                            child: ReaderSegmentedControl(
                              options: filterOptions,
                              selected: prefs.colorFilter,
                              onSelect: (v) =>
                                  apply(() => prefs.setColorFilter(v)),
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.palette_outlined,
                            label: 'Custom color filter',
                            trailing: Switch(
                              value: prefs.customColorFilter,
                              activeTrackColor: AppColors.accent,
                              activeThumbColor: AppColors.textPrimary,
                              inactiveTrackColor: AppColors.surface2,
                              inactiveThumbColor: AppColors.textSecondary,
                              onChanged: (v) =>
                                  apply(() => prefs.setCustomColorFilter(v)),
                            ),
                          ),
                          if (prefs.customColorFilter) ...[
                            for (final ch in const ['r', 'g', 'b', 'a'])
                              readerSheetRow(
                                icon: Icons.circle,
                                label: _channelLabel(ch),
                                trailing: _channelPill(
                                  _channelValue(prefs.customFilterColor, ch),
                                ),
                                child: Slider(
                                  value: _channelValue(
                                    prefs.customFilterColor,
                                    ch,
                                  ).toDouble(),
                                  min: 0,
                                  max: 255,
                                  divisions: 255,
                                  activeColor: AppColors.accent,
                                  onChanged: (v) => apply(
                                    () => prefs.setCustomFilterColor(
                                      _channelSet(
                                        prefs.customFilterColor,
                                        ch,
                                        v.round().clamp(0, 255),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            readerSheetRow(
                              icon: Icons.layers_outlined,
                              label: 'Color filter blend mode',
                              child: ReaderSegmentedControl(
                                options: const [
                                  (value: 'default', label: 'Default'),
                                  (value: 'multiply', label: 'Multiply'),
                                  (value: 'screen', label: 'Screen'),
                                  (value: 'overlay', label: 'Overlay'),
                                  (value: 'dodge', label: 'Dodge'),
                                  (value: 'lighten', label: 'Lighten'),
                                ],
                                selected: prefs.customFilterBlend,
                                onSelect: (v) =>
                                    apply(() => prefs.setCustomFilterBlend(v)),
                              ),
                            ),
                          ],
                          readerSheetRow(
                            icon: Icons.auto_stories_outlined,
                            label: contextOf().l10n.doublePageLandscape,
                            trailing: Switch(
                              value: prefs.doublePageLandscape,
                              activeTrackColor: AppColors.accent,
                              activeThumbColor: AppColors.textPrimary,
                              inactiveTrackColor: AppColors.surface2,
                              inactiveThumbColor: AppColors.textSecondary,
                              onChanged: (v) => apply(() {
                                prefs.setDoublePageLandscape(v);
                                // itemCount flips page-count↔spread-count under
                                // the same controller — re-anchor on the page
                                // we're already reading.
                                _syncControllersAfterDirectionChange();
                              }),
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.view_day_outlined,
                            label: contextOf().l10n.webtoonPageGap,
                            trailing: Text(
                              '${prefs.webtoonPageGap.round()}',
                              style: AppText.caption.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            child: Slider(
                              key: const ValueKey('reader-webtoon-page-gap'),
                              value: prefs.webtoonPageGap,
                              min: 0,
                              max: 48,
                              divisions: 24,
                              activeColor: AppColors.accent,
                              onChanged: (v) =>
                                  apply(() => prefs.setWebtoonPageGap(v)),
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.crop_outlined,
                            label: contextOf().l10n.cropBorders,
                            trailing: Switch(
                              value: prefs.cropBorders,
                              activeTrackColor: AppColors.accent,
                              activeThumbColor: AppColors.textPrimary,
                              inactiveTrackColor: AppColors.surface2,
                              inactiveThumbColor: AppColors.textSecondary,
                              onChanged: (v) => apply(() {
                                unawaited(prefs.setCropBorders(v));
                                final pages = _pages;
                                if (pages != null) _preload(_pageIndex, pages);
                              }),
                            ),
                          ),
                        ]),
                        readerSheetSection('Navigation'),
                        readerSheetGroup([
                          readerSheetRow(
                            icon: Icons.swipe_vertical_rounded,
                            label: contextOf().l10n.pullToChangeChapter,
                            trailing: Switch(
                              value: prefs.overscrollChapter,
                              activeTrackColor: AppColors.accent,
                              activeThumbColor: AppColors.textPrimary,
                              inactiveTrackColor: AppColors.surface2,
                              inactiveThumbColor: AppColors.textSecondary,
                              onChanged: (v) =>
                                  apply(() => prefs.setOverscrollChapter(v)),
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.play_circle_outline_rounded,
                            label: contextOf().l10n.autoScroll,
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.textSecondary,
                              size: 20,
                            ),
                            onTap: () {
                              Navigator.of(ctx).pop();
                              _openAutoScrollSheet();
                            },
                          ),
                          readerSheetRow(
                            icon: Icons.volume_up_rounded,
                            label: contextOf().l10n.volumeKeysTurnPages,
                            trailing: Switch(
                              value: prefs.volumeKeyPaging,
                              activeTrackColor: AppColors.accent,
                              activeThumbColor: AppColors.textPrimary,
                              inactiveTrackColor: AppColors.surface2,
                              inactiveThumbColor: AppColors.textSecondary,
                              onChanged: (v) => apply(() {
                                prefs.setVolumeKeyPaging(v);
                                _syncVolumeKeys();
                              }),
                            ),
                          ),
                          // Only worth showing once the keys actually do
                          // something — a lone "invert" switch above a feature
                          // that's off reads as broken.
                          if (prefs.volumeKeyPaging)
                            readerSheetRow(
                              icon: Icons.swap_vert_rounded,
                              label: contextOf().l10n.invertVolumeKeys,
                              trailing: Switch(
                                value: prefs.invertVolumeKeys,
                                activeTrackColor: AppColors.accent,
                                activeThumbColor: AppColors.textPrimary,
                                inactiveTrackColor: AppColors.surface2,
                                inactiveThumbColor: AppColors.textSecondary,
                                onChanged: (v) =>
                                    apply(() => prefs.setInvertVolumeKeys(v)),
                              ),
                            ),
                        ]),
                        readerSheetSection('Comfort'),
                        readerSheetGroup([
                          readerSheetRow(
                            icon: Icons.visibility_outlined,
                            label: contextOf().l10n.keepScreenOn,
                            trailing: Switch(
                              value: prefs.keepScreenOn,
                              activeTrackColor: AppColors.accent,
                              activeThumbColor: AppColors.textPrimary,
                              inactiveTrackColor: AppColors.surface2,
                              inactiveThumbColor: AppColors.textSecondary,
                              onChanged: (v) => apply(() {
                                prefs.setKeepScreenOn(v);
                                applyReaderComfort();
                              }),
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.fullscreen_rounded,
                            label: contextOf().l10n.readerFullscreen,
                            trailing: Switch(
                              value: prefs.fullscreen,
                              activeTrackColor: AppColors.accent,
                              activeThumbColor: AppColors.textPrimary,
                              inactiveTrackColor: AppColors.surface2,
                              inactiveThumbColor: AppColors.textSecondary,
                              onChanged: (v) => apply(() {
                                prefs.setFullscreen(v);
                                applyReaderComfort();
                              }),
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.brightness_6_rounded,
                            label: contextOf().l10n.brightness,
                            trailing: _systemBrightnessTag(
                              prefs.brightness < 0,
                              () => apply(() {
                                prefs.setBrightness(-1.0);
                                applyReaderComfort();
                              }),
                            ),
                            child: Slider(
                              value: prefs.brightness.clamp(-1.0, 1.0),
                              min: -1.0,
                              max: 1.0,
                              activeColor: AppColors.accent,
                              onChanged: (v) => apply(() {
                                prefs.setBrightness(v);
                                applyReaderComfort();
                              }),
                            ),
                          ),
                        ]),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    if (openTranslationSettings && mounted) {
      await _openMangaTranslationSheet();
    }
  }
}
