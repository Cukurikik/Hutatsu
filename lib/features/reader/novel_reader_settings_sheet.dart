// Text-size and reader settings sheets for the novel reader
// Extracted from novel_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/reading/reader_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import 'reader_chrome.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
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
          final bgFloor = novelBgOpacityFloor(novelReaderTheme(prefs.theme));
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
                                ])
                                  themeSwatch(
                                    EntityId(t),
                                    prefs.theme == t,
                                    () => apply(() => prefs.setTheme(t)),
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

  Widget themeSwatch(EntityId id, bool selected, VoidCallback onTap) {
    final theme = novelReaderTheme(id);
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
