// Text-size and reader settings sheets for the novel reader
// Extracted from novel_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/reading/reader_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import 'reader_chrome.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/theme/subtitle_font_service.dart';
import 'novel_font_import.dart';
import 'novel_reader_theme.dart';


/// Text-size and reader settings sheets for the novel reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class NovelReaderSettingsSheet {
  NovelReaderSettingsSheet({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.assignPages,
    required this.assignPageIndex,
    required this.assignPaginationKey,
    required this.restoreScrollPositionFn,
    required this.saveProgressFn,
    required this.openAutoScrollSheetFn,
    required this.applyReaderComfortFn,
  });

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final void Function(List<TextSpan>) assignPages;
  set _pages(List<TextSpan> value) => assignPages(value);
  final void Function(int) assignPageIndex;
  set _pageIndex(int value) => assignPageIndex(value);
  final void Function(String?) assignPaginationKey;
  set _paginationKey(String? value) => assignPaginationKey(value);
  final void Function() restoreScrollPositionFn;
  void _restoreScrollPosition() => restoreScrollPositionFn();
  final void Function({required bool flush}) saveProgressFn;
  void _saveProgress({required bool flush}) => saveProgressFn(flush: flush);
  final void Function() openAutoScrollSheetFn;
  void _openAutoScrollSheet() => openAutoScrollSheetFn();
  final void Function() applyReaderComfortFn;
  void applyReaderComfort() => applyReaderComfortFn();

  /// Font size + line height only — the two things people reach for mid-read.
  /// Everything else (theme, font family, paged mode) stays in the full
  /// settings sheet rather than being duplicated here.
  ///
  /// Writes through the same prefs setters the settings sheet uses, so paged
  /// mode re-paginates through its usual path (`_paginationKey` notices the
  /// text style changed) instead of needing anything special here.
  void openTextSizeSheet() {
    showModalBottomSheet<void>(
      context: contextOf(),
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final prefs = sl<ReaderPrefs>();
          void preview(VoidCallback change) {
            change();
            setSheetState(() {});
          }

          return readerSheetBody(
            context: ctx,
            title: contextOf().l10n.textSize,
            children: [
              readerSheetSection('Text'),
              readerSheetGroup([
                readerSheetRow(
                  icon: Icons.format_size_rounded,
                  label: contextOf().l10n.fontSize,
                  trailing: Text(
                    prefs.fontSize.round().toString(),
                    style: AppText.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  child: Slider(
                    value: prefs.fontSize.clamp(12, 28),
                    min: 12,
                    max: 28,
                    activeColor: AppColors.accent,
                    onChangeEnd: (_) => refreshReader(),
                    onChanged: (v) => preview(() => prefs.setFontSize(v)),
                  ),
                ),
                readerSheetRow(
                  icon: Icons.format_line_spacing_rounded,
                  label: contextOf().l10n.lineHeight,
                  trailing: Text(
                    prefs.lineHeight.toStringAsFixed(1),
                    style: AppText.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                  child: Slider(
                    value: prefs.lineHeight.clamp(1.2, 2.4),
                    min: 1.2,
                    max: 2.4,
                    activeColor: AppColors.accent,
                    onChangeEnd: (_) => refreshReader(),
                    onChanged: (v) => preview(() => prefs.setLineHeight(v)),
                  ),
                ),
              ]),
            ],
          );
        },
      ),
    );
  }

  void refreshReader() {
    if (mounted) setState(() {});
  }

  void openSettingsSheet() {
    showModalBottomSheet<void>(
      context: contextOf(),
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final prefs = sl<ReaderPrefs>();
          void apply(VoidCallback change) {
            change();
            setSheetState(() {});
            if (mounted) setState(() {});
          }

          final fontOptions = <({String value, String label})>[
            for (final f in const ['inter', 'serif', 'system'])
              (value: f, label: fontLabel(f)),
            // Fonts the user imported themselves (AY17) — stored
            // by the same service subtitle fonts use, selected
            // here as 'custom:<family>'.
            for (final family in importedNovelFonts())
              (value: 'custom:$family', label: family),
          ];
          final alignmentOptions = <({String value, String label})>[
            (value: 'left', label: contextOf().l10n.left),
            (value: 'justify', label: contextOf().l10n.justify),
          ];
          final directionOptions = <({String value, String label})>[
            (value: 'auto', label: contextOf().l10n.auto),
            (value: 'ltr', label: contextOf().l10n.ltr),
            (value: 'rtl', label: contextOf().l10n.rtl),
          ];
          // Recomputed on every sheet rebuild, so picking a light theme pulls
          // the slider (and the page) back up to that theme's floor.
          final bgFloor = novelBgOpacityFloor(
            novelReaderTheme(
              prefs.theme,
              customBg: Color(prefs.novelCustomBgArgb),
              customText: Color(prefs.novelCustomTextArgb),
            ),
          );
          final bgOpacity = prefs.novelBgOpacity.clamp(bgFloor, 1.0);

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
                        readerSheetSection('Text'),
                        readerSheetGroup([
                          readerSheetRow(
                            icon: Icons.text_fields_rounded,
                            label: contextOf().l10n.font,
                            child: ReaderSegmentedControl(
                              options: fontOptions,
                              selected: prefs.fontFamily,
                              onSelect: (v) =>
                                  apply(() => prefs.setFontFamily(v)),
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.upload_file_rounded,
                            label: contextOf().l10n.addFont,
                            trailing: Icon(
                              Icons.chevron_right_rounded,
                              color: AppColors.textSecondary,
                              size: 20,
                            ),
                            onTap: () => importNovelFont(apply),
                          ),
                          readerSheetRow(
                            icon: Icons.format_size_rounded,
                            label: contextOf().l10n.fontSize,
                            child: Slider(
                              value: prefs.fontSize.clamp(12, 28),
                              min: 12,
                              max: 28,
                              activeColor: AppColors.accent,
                              onChangeEnd: (_) => refreshReader(),
                              onChanged: (v) {
                                prefs.setFontSize(v);
                                setSheetState(() {});
                              },
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.format_line_spacing_rounded,
                            label: contextOf().l10n.lineHeight,
                            child: Slider(
                              value: prefs.lineHeight.clamp(1.2, 2.4),
                              min: 1.2,
                              max: 2.4,
                              activeColor: AppColors.accent,
                              onChangeEnd: (_) => refreshReader(),
                              onChanged: (v) {
                                prefs.setLineHeight(v);
                                setSheetState(() {});
                              },
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.text_fields_rounded,
                            label: contextOf().l10n.letterSpacing,
                            trailing: Text(
                              prefs.letterSpacing.toStringAsFixed(1),
                              style: AppText.caption.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            child: Slider(
                              value: prefs.letterSpacing.clamp(-0.5, 3),
                              min: -0.5,
                              max: 3,
                              activeColor: AppColors.accent,
                              onChangeEnd: (_) => refreshReader(),
                              onChanged: (v) {
                                prefs.setLetterSpacing(v);
                                setSheetState(() {});
                              },
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.space_bar_rounded,
                            label: contextOf().l10n.wordSpacing,
                            trailing: Text(
                              prefs.wordSpacing.toStringAsFixed(1),
                              style: AppText.caption.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            child: Slider(
                              value: prefs.wordSpacing.clamp(0, 10),
                              min: 0,
                              max: 10,
                              activeColor: AppColors.accent,
                              onChangeEnd: (_) => refreshReader(),
                              onChanged: (v) {
                                prefs.setWordSpacing(v);
                                setSheetState(() {});
                              },
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.format_align_justify_rounded,
                            label: contextOf().l10n.alignment,
                            child: ReaderSegmentedControl(
                              options: alignmentOptions,
                              selected: prefs.textAlignJustify
                                  ? 'justify'
                                  : 'left',
                              onSelect: (v) => apply(
                                () => prefs.setTextAlignJustify(v == 'justify'),
                              ),
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.format_textdirection_r_to_l_rounded,
                            label: contextOf().l10n.direction,
                            child: ReaderSegmentedControl(
                              options: directionOptions,
                              selected: prefs.textDirection,
                              onSelect: (v) =>
                                  apply(() => prefs.setTextDirection(v)),
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.view_stream_outlined,
                            label: contextOf().l10n.paragraphSpacing,
                            child: Slider(
                              value: prefs.paragraphSpacing.clamp(0, 24),
                              min: 0,
                              max: 24,
                              activeColor: AppColors.accent,
                              onChangeEnd: (_) => refreshReader(),
                              onChanged: (v) {
                                prefs.setParagraphSpacing(v);
                                setSheetState(() {});
                              },
                            ),
                          ),
                        ]),
                        readerSheetSection('Page'),
                        readerSheetGroup([
                          readerSheetRow(
                            icon: Icons.format_indent_increase_rounded,
                            label: contextOf().l10n.margin,
                            child: Slider(
                              value: prefs.marginWidth.clamp(0, 48),
                              min: 0,
                              max: 48,
                              activeColor: AppColors.accent,
                              onChangeEnd: (_) => refreshReader(),
                              onChanged: (v) {
                                prefs.setMarginWidth(v);
                                setSheetState(() {});
                              },
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.menu_book_rounded,
                            label: contextOf().l10n.paginated,
                            trailing: Switch(
                              value: prefs.novelPaginated,
                              activeTrackColor: AppColors.accent,
                              activeThumbColor: AppColors.textPrimary,
                              inactiveTrackColor: AppColors.surface2,
                              inactiveThumbColor: AppColors.textSecondary,
                              onChanged: (v) => apply(() {
                                // Persist the spot in the CURRENT mode first,
                                // then switch — so the other mode resumes from
                                // the same permille (see _ensurePaginated /
                                // _restoreScrollPosition).
                                _saveProgress(flush: false);
                                prefs.setNovelPaginated(v);
                                _paginationKey = null;
                                _pages = const [];
                                _pageIndex = 0;
                                if (!v) {
                                  WidgetsBinding.instance.addPostFrameCallback((
                                    _,
                                  ) {
                                    if (mounted) _restoreScrollPosition();
                                  });
                                }
                              }),
                            ),
                          ),
                          if (prefs.novelPaginated)
                            readerSheetRow(
                              icon: Icons.auto_stories_outlined,
                              label: contextOf().l10n.paperPageTurn,
                              trailing: Switch(
                                value: prefs.novelPaperPageTurn,
                                activeTrackColor: AppColors.accent,
                                activeThumbColor: AppColors.textPrimary,
                                inactiveTrackColor: AppColors.surface2,
                                inactiveThumbColor: AppColors.textSecondary,
                                onChanged: (v) =>
                                    apply(() => prefs.setNovelPaperPageTurn(v)),
                              ),
                            ),
                        ]),
                        readerSheetSection(contextOf().l10n.theme),
                        readerSheetGroup([
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              vertical: 10,
                              horizontal: 12,
                            ),
                            child: Wrap(
                              spacing: 12,
                              runSpacing: 10,
                              children: [
                                for (final t in const [
                                  'dark',
                                  'black',
                                  'sepia',
                                  'gray',
                                  'paper',
                                  'custom',
                                ])
                                  themeSwatch(
                                    EntityId(t),
                                    prefs.theme == t,
                                    () => apply(() => prefs.setTheme(t)),
                                  ),
                              ],
                            ),
                          ),
                          // Curated custom page/text pairs (AY17),
                          // every one AA-contrast safe; picking one
                          // writes the custom colours and selects
                          // the custom theme together.
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
                            child: Wrap(
                              spacing: 12,
                              runSpacing: 10,
                              children: [
                                for (final pair in novelCustomThemePairs)
                                  GestureDetector(
                                    onTap: () => apply(() {
                                      prefs.setNovelCustomTheme(
                                        pair.$1,
                                        pair.$2,
                                      );
                                      prefs.setTheme('custom');
                                    }),
                                    child: Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: Color(pair.$1),
                                        shape: BoxShape.circle,
                                        border: Border.all(
                                          color:
                                              prefs.theme == 'custom' &&
                                                  prefs.novelCustomBgArgb ==
                                                      pair.$1
                                              ? AppColors.accent
                                              : AppColors.textPrimary
                                                    .withValues(alpha: 0.16),
                                          width:
                                              prefs.theme == 'custom' &&
                                                  prefs.novelCustomBgArgb ==
                                                      pair.$1
                                              ? 2
                                              : 1,
                                        ),
                                      ),
                                      child: Center(
                                        child: Text(
                                          'A',
                                          style: TextStyle(
                                            color: Color(pair.$2),
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          readerSheetRow(
                            icon: Icons.brightness_2_outlined,
                            label: contextOf().l10n.background,
                            trailing: Text(
                              '${(bgOpacity * 100).round()}%',
                              style: AppText.caption.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                            child: Slider(
                              value: bgOpacity,
                              min: bgFloor,
                              max: 1,
                              activeColor: AppColors.accent,
                              onChanged: (v) =>
                                  apply(() => prefs.setNovelBgOpacity(v)),
                            ),
                          ),
                        ]),
                        readerSheetSection('Navigation'),
                        readerSheetGroup([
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
  }

  String fontLabel(String f) => switch (f) {
    'serif' => 'Serif',
    'system' => contextOf().l10n.system,
    _ => 'Inter',
  };

  /// Families of fonts the user imported (AY17). They live in the
  /// subtitle-font store because that service owns the files and
  /// FontLoader registration; degrade to none when prefs are not
  /// registered yet (tests, early boot).
  List<String> importedNovelFonts() => sl.isRegistered<PlaybackPrefs>()
      ? (sl<PlaybackPrefs>().customSubtitleFonts.keys.toList()..sort())
      : const [];

  /// Pick a .ttf/.otf the user owns, validate it as a real sfnt
  /// (AY17 — a renamed archive must fail here, named, not render
  /// as the default forever), then store + register it through
  /// the existing font service and select it for novel reading.
  Future<void> importNovelFont(void Function(VoidCallback) apply) async {
    try {
      final picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: const ['ttf', 'otf'],
      );
      final path = picked?.path;
      if (path == null) return;
      final bytes = await File(path).readAsBytes();
      final verdict = validateNovelFontBytes(bytes, path);
      if (!verdict.ok) {
        if (mounted) {
          ScaffoldMessenger.maybeOf(contextOf())?.showSnackBar(
            SnackBar(content: Text(contextOf().l10n.couldntAddFont)),
          );
        }
        return;
      }
      final family = await SubtitleFontService.instance.addCustomFont(path);
      if (!mounted) return;
      if (family == null) {
        ScaffoldMessenger.maybeOf(contextOf())?.showSnackBar(
          SnackBar(content: Text(contextOf().l10n.couldntAddFont)),
        );
        return;
      }
      apply(() => sl<ReaderPrefs>().setFontFamily('custom:$family'));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(contextOf())?.showSnackBar(
          SnackBar(content: Text(contextOf().l10n.couldntAddFont)),
        );
      }
    }
  }

  Widget themeSwatch(EntityId id, bool selected, VoidCallback onTap) {
    final prefs = sl<ReaderPrefs>();
    final theme = novelReaderTheme(
      id,
      customBg: Color(prefs.novelCustomBgArgb),
      customText: Color(prefs.novelCustomTextArgb),
    );
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: theme.bg,
          shape: BoxShape.circle,
          border: Border.all(
            color: selected
                ? AppColors.accent
                : AppColors.textPrimary.withValues(alpha: 0.16),
            width: selected ? 2 : 1,
          ),
        ),
        child: Center(
          child: Text(
            'A',
            style: TextStyle(color: theme.text, fontWeight: FontWeight.w600),
          ),
        ),
      ),
    );
  }
}


/// Curated custom page/text colour pairs (AY17), ARGB32
/// (background, text). Every pair clears WCAG AA 4.5 — the
/// resolver in novel_reader_theme.dart enforces it again, so a
/// pair edited below the line falls back instead of rendering.
const List<(int, int)> novelCustomThemePairs = [
  (0xFF1E2A38, 0xFFE8E0C8), // ink blue / parchment
  (0xFF102010, 0xFFD8F0D8), // deep green / mint
  (0xFF2A1A2E, 0xFFF0DCE8), // plum / rose
  (0xFFF5EFE0, 0xFF33302A), // cream / charcoal
  (0xFFFFFFFF, 0xFF1A1A1A), // white / near-black
  (0xFF000000, 0xFFFFD54F), // black / amber (low-vision)
];
