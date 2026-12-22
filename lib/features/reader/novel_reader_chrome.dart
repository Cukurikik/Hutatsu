// Top/bottom bars and chapter sheet for the novel reader
// Extracted from novel_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/reading/chapter_nav.dart';
import '../../core/models/page_content.dart';
import '../../core/reading/reader_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../tts/system_tts.dart';
import '../tts/tts_cubit.dart';
import 'reader_chrome.dart';
import 'reader_auto_scroll.dart';
import 'reader_auto_scroll_ui.dart';
import '../../l10n/l10n.dart';
import 'novel_find.dart';
import 'novel_find_sheet.dart';
import 'novel_toc.dart';
import 'novel_translate_sheet.dart';


/// Top/bottom bars and chapter sheet for the novel reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class NovelReaderChrome {
  NovelReaderChrome({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.widgetShowTitleOf,
    required this.autoScrollOf,
    required this.indexOf,
    required this.chaptersOf,
    required this.scrollControllerOf,
    required this.pageControllerOf,
    required this.textOf,
    required ValueNotifier<bool> chromeVisible,
    required this.ttsOf,
    required this.listeningOf,
    required this.pagesOf,
    required this.pageIndexOf,
    required this.assignPageIndex,
    required this.startListeningFn,
    required this.leaveListeningFn,
    required this.saveProgressFn,
    required this.nextIndexOf,
    required this.prevIndexOf,
    required this.goToChapterFn,
    required this.openTextSizeSheetFn,
    required this.openSettingsSheetFn
  }) : _chromeVisible = chromeVisible;

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final String Function() widgetShowTitleOf;
  String get widgetShowTitle => widgetShowTitleOf();
  final ReaderAutoScroll Function() autoScrollOf;
  ReaderAutoScroll get _autoScroll => autoScrollOf();
  final int Function() indexOf;
  int get _index => indexOf();
  final List<Episode> Function() chaptersOf;
  List<Episode> get _chapters => chaptersOf();
  final ScrollController Function() scrollControllerOf;
  ScrollController get _scrollController => scrollControllerOf();
  final PageController Function() pageControllerOf;
  PageController get _pageController => pageControllerOf();
  final ChapterText? Function() textOf;
  ChapterText? get _text => textOf();
  final ValueNotifier<bool> _chromeVisible;
  final TtsCubit? Function() ttsOf;
  TtsCubit? get _tts => ttsOf();
  final bool Function() listeningOf;
  bool get _listening => listeningOf();
  final List<TextSpan> Function() pagesOf;
  List<TextSpan> get _pages => pagesOf();
  final int Function() pageIndexOf;
  int get _pageIndex => pageIndexOf();
  final void Function(int) assignPageIndex;
  set _pageIndex(int value) => assignPageIndex(value);
  final Future<void> Function() startListeningFn;
  Future<void> _startListening() => startListeningFn();
  final void Function() leaveListeningFn;
  void _leaveListening() => leaveListeningFn();
  final void Function({required bool flush}) saveProgressFn;
  void _saveProgress({required bool flush}) => saveProgressFn(flush: flush);
  final int? Function() nextIndexOf;
  int? get _nextIndex => nextIndexOf();
  final int? Function() prevIndexOf;
  int? get _prevIndex => prevIndexOf();
  final void Function(int? newIndex) goToChapterFn;
  void _goToChapter(int? newIndex) => goToChapterFn(newIndex);
  final void Function() openTextSizeSheetFn;
  void _openTextSizeSheet() => openTextSizeSheetFn();
  final void Function() openSettingsSheetFn;
  void _openSettingsSheet() => openSettingsSheetFn();

  // Chrome bars are always white-on-scrim now, matching the manga reader —
  // a shared dark overlay reads over any of the three page themes (dark/
  // black/sepia) the same way the player's own control bars read over any
  // video, so these no longer take the page theme as a parameter.
  Widget buildTopBar(bool visible, {required bool listening}) {
    // IgnorePointer, not the old `if (_chromeVisible) build it at all` — the
    // bar is always in the tree so AnimatedOpacity has something to fade,
    // but that means it'd otherwise sit invisible on top of the page
    // catching taps meant for chrome-toggle underneath. Ignoring while
    // hidden keeps that tap zone working exactly as before.
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: visible ? 1 : 0,
          // Same floating pills as the manga reader: back · title (tap for
          // chapters) · settings.
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 16, 10, 0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  ReaderPillIconButton(
                    icon: Icons.arrow_back_rounded,
                    tooltip: listening
                        ? contextOf().l10n.ttsBackToReading
                        : contextOf().l10n.back,
                    onTap: listening
                        ? _leaveListening
                        : () => Navigator.of(contextOf()).maybePop(),
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: ReaderTitlePill(
                      title: widgetShowTitle,
                      subtitle:
                          'Chapter ${chapterNumberLabel(_chapters, _index)}'
                          ' / ${chapterCountLabel(_chapters)}',
                      onTap: openChapterSheet,
                    ),
                  ),
                  if (supportsNovelTts && (_text != null || _listening)) ...[
                    const SizedBox(width: 9),
                    ReaderPillIconButton(
                      icon: _listening
                          ? Icons.headphones_rounded
                          : Icons.headphones_outlined,
                      tooltip: _listening
                          ? contextOf().l10n.ttsBackToReading
                          : contextOf().l10n.ttsListen,
                      onTap: listening ? _leaveListening : _startListening,
                    ),
                  ],
                  if (_text != null && !listening) ...[
                    const SizedBox(width: 9),
                    ReaderPillIconButton(
                      icon: Icons.search_rounded,
                      tooltip: contextOf().l10n.findInChapter,
                      onTap: openFindSheet,
                    ),
                    const SizedBox(width: 9),
                    ReaderPillIconButton(
                      icon: Icons.translate_rounded,
                      tooltip: contextOf().l10n.novelTranslationChapterAction,
                      onTap: openTranslateSheet,
                    ),
                  ],
                  const SizedBox(width: 9),
                  ReaderPillIconButton(
                    icon: Icons.more_vert_rounded,
                    tooltip: contextOf().l10n.readerSettings,
                    onTap: _openSettingsSheet,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Reader v2: find-in-chapter. Scroll mode jumps to the match's
  /// fraction of the chapter; paged mode jumps to the exact page. The
  /// chapter on screen already passed the reader's own gates
  /// (Kids/incognito/NSFW), and nothing about the search is persisted.
  /// AY10: translate the chapter on screen through the
  /// one-door translation setting (novel surface). The sheet
  /// refuses by name when the novel surface is off or no
  /// target language is set; nothing is persisted here beyond
  /// the runtime's own per-profile history record.
  void openTranslateSheet() {
    final text = _text;
    if (text == null) return;
    showNovelTranslateSheet(
      contextOf(),
      plainText: novelPlainText(text.html),
    );
  }

  void openFindSheet() {
    final text = _text;
    if (text == null) return;
    final paged = sl<ReaderPrefs>().novelPaginated && _pages.isNotEmpty;
    showNovelFindSheet(
      contextOf(),
      plainText: novelPlainText(text.html),
      pageTexts: paged
          ? [for (final page in _pages) page.toPlainText()]
          : null,
      onJumpFraction: (fraction) {
        if (!_scrollController.hasClients) return;
        final position = _scrollController.position;
        final target = (fraction * position.maxScrollExtent).clamp(
          position.minScrollExtent,
          position.maxScrollExtent,
        );
        _scrollController.animateTo(
          target,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      },
      onJumpPage: (page) {
        setState(() => _pageIndex = page);
        if (_pageController.hasClients) {
          _pageController.jumpToPage(page);
        }
        _saveProgress(flush: true);
      },
    );
  }

  /// Start/stop hands-free reading. Both modes: scroll mode creeps, paged mode
  /// turns a page every so often.
  void setAutoScroll(bool on) {
    final prefs = sl<ReaderPrefs>();
    _autoScroll.speed = prefs.autoScrollSpeed;
    if (!on) {
      _autoScroll.stop();
      return;
    }
    if (prefs.novelPaginated) {
      _autoScroll.start(
        advancePage: () {
          if (!_pageController.hasClients) return false;
          final pos = _pageController.position;
          if (pos.pixels >= pos.maxScrollExtent - 0.5) return false;
          _pageController.nextPage(
            duration: const Duration(milliseconds: 260),
            curve: Curves.easeOut,
          );
          return true;
        },
      );
    } else {
      if (!_scrollController.hasClients) return;
      _autoScroll.start(controller: _scrollController);
    }
    _chromeVisible.value = false;
  }

  void openAutoScrollSheet() {
    final prefs = sl<ReaderPrefs>();
    showModalBottomSheet<void>(
      context: contextOf(),
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ReaderAutoScrollSheet(
        running: _autoScroll.running.value,
        speed: prefs.autoScrollSpeed,
        showButton: prefs.autoScrollButton,
        onToggle: setAutoScroll,
        onSpeed: (v) {
          prefs.setAutoScrollSpeed(v);
          _autoScroll.speed = v;
        },
        onShowButton: (v) {
          prefs.setAutoScrollButton(v);
          if (mounted) setState(() {});
        },
      ),
    );
  }

  Widget buildBottomBar(bool visible) {
    final hasPrev = _prevIndex != null;
    final hasNext = _nextIndex != null;
    final paged = sl<ReaderPrefs>().novelPaginated;
    // Same IgnorePointer-while-hidden reasoning as buildTopBar.
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: IgnorePointer(
        ignoring: !visible,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: visible ? 1 : 0,
          // One floating pill: prev · page slider · text size · next.
          // The slider only exists in PAGED mode, where pages are discrete and
          // a PageController can jump to one. Scrolling mode has no page to
          // seek to — its position is a scroll fraction that only settles after
          // layout — so it gets the plain label instead of a slider that would
          // fight the resume logic.
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
              child: ReaderBottomPill(
                children: [
                  readerBarButton(
                    Icons.skip_previous_rounded,
                    () => _goToChapter(_prevIndex),
                    label: contextOf().l10n.previousChapter,
                    enabled: hasPrev,
                  ),
                  Expanded(
                    child: paged && _pages.length > 1
                        ? ReaderSlider(
                            value: _pageIndex.toDouble().clamp(
                              0,
                              (_pages.length - 1).toDouble(),
                            ),
                            min: 0,
                            max: (_pages.length - 1).toDouble(),
                            divisions: _pages.length - 1,
                            onChanged: (v) {
                              final i = v.round();
                              if (i == _pageIndex) return;
                              setState(() => _pageIndex = i);
                              if (_pageController.hasClients) {
                                _pageController.jumpToPage(i);
                              }
                            },
                            onChangeEnd: (_) => _saveProgress(flush: true),
                          )
                        : Center(
                            child: Text(
                              paged
                                  ? 'Page ${_pageIndex + 1} / ${_pages.length}'
                                  : 'Chapter '
                                        '${chapterNumberLabel(_chapters, _index)}'
                                        ' / ${chapterCountLabel(_chapters)}',
                              style: AppText.caption.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                  ),
                  // Novel-only: the one setting people change mid-read.
                  IconButton(
                    tooltip: contextOf().l10n.textSize,
                    icon: const Icon(
                      Icons.format_size_rounded,
                      color: AppColors.textPrimary,
                    ),
                    onPressed: _openTextSizeSheet,
                  ),
                  readerBarButton(
                    Icons.skip_next_rounded,
                    () => _goToChapter(_nextIndex),
                    label: contextOf().l10n.nextChapter,
                    enabled: hasNext,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// The novel prefs, live-applied: each change writes straight to
  /// [ReaderPrefs] and calls `setState` on both the sheet and the reader
  /// body so the text underneath re-styles immediately. Every row is built
  /// from reader_chrome.dart's shared readerSheetRow/ReaderSegmentedControl/
  /// readerSheetGroup pieces, so this sheet, the manga reader's, and
  /// Settings -> Reader all read as one design.
  /// Chapter list, opened by tapping the title pill. Same [_goToChapter] the
  /// prev/next buttons use, so progress saving and scrobbling are unchanged.
  void openChapterSheet() {
    if (_chapters.length < 2) {
      ScaffoldMessenger.of(contextOf()).showSnackBar(
        SnackBar(content: Text(contextOf().l10n.noOtherChaptersLoadedYet)),
      );
      return;
    }
    const rowHeight = 52.0;
    final controller = ScrollController();
    var query = '';
    // Scrub position as a row in the (possibly filtered) list.
    // Seeded at the chapter being read; dragging jumps the list,
    // it never opens a chapter — only a tap does (AY17).
    int? scrubRow;
    var landed = false;
    showModalBottomSheet<void>(
      context: contextOf(),
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      // Not readerSheetBody: that wraps its children in a
      // SingleChildScrollView, and a lazy ListView inside one has
      // no bounded height — it would try to build all rows at
      // once. Same grabber and title, own scrolling.
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final visible = filterChapterIndices(
            [for (final c in _chapters) c.title],
            [for (final c in _chapters) c.number],
            query,
          );
          final contentHeight = visible.length * rowHeight;
          final listHeight = contentHeight.clamp(
            0.0,
            MediaQuery.sizeOf(contextOf()).height * 0.5,
          );
          final currentRow = visible.indexOf(_index);
          final scrub = (scrubRow ?? (currentRow < 0 ? 0 : currentRow))
              .clamp(0, visible.isEmpty ? 0 : visible.length - 1);
          void jumpToRow(int row) {
            if (!controller.hasClients) return;
            final max = (contentHeight - listHeight).clamp(
              0.0,
              double.infinity,
            );
            controller.jumpTo((row * rowHeight).clamp(0.0, max));
          }

          // First build (and each filter change): land on the
          // chapter being read instead of the top of a list that
          // may hold thousands of rows.
          if (!landed) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!landed) {
                landed = true;
                jumpToRow(scrub);
              }
            });
          }
          return ReaderSheetShell(
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      margin: const EdgeInsets.fromLTRB(0, 8, 0, 4),
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.textTertiary.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 2),
                    child: Text(
                      contextOf().l10n.chapters,
                      style: AppText.headline,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
                    child: Text(
                      query.trim().isEmpty
                          ? '${chapterNumberLabel(_chapters, _index)}'
                                ' of ${chapterCountLabel(_chapters)}'
                          : '${visible.length} / ${_chapters.length}',
                      style: AppText.caption.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: TextField(
                      onChanged: (v) => setSheetState(() {
                        query = v;
                        scrubRow = null;
                        landed = false;
                      }),
                      style: AppText.body.copyWith(
                        color: AppColors.textPrimary,
                      ),
                      decoration: InputDecoration(
                        hintText: contextOf().l10n.search,
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: AppColors.textSecondary,
                          size: 20,
                        ),
                        isDense: true,
                      ),
                    ),
                  ),
                  if (visible.length > 1)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                      child: Row(
                        children: [
                          Expanded(
                            child: Slider(
                              value: tocScrubFraction(scrub, visible.length),
                              activeColor: AppColors.accent,
                              onChanged: (f) {
                                final row = tocScrubIndex(
                                  f,
                                  visible.length,
                                );
                                setSheetState(() => scrubRow = row);
                                jumpToRow(row);
                              },
                            ),
                          ),
                          Text(
                            chapterNumberLabel(
                              _chapters,
                              visible[scrub],
                            ),
                            style: AppText.caption.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Flexible(
                    child: SizedBox(
                      height: listHeight,
                      child: ListView.builder(
                        controller: controller,
                        padding: EdgeInsets.zero,
                        itemCount: visible.length,
                        itemExtent: rowHeight,
                        itemBuilder: (context, row) {
                          final i = visible[row];
                          final current = i == _index;
                          return InkWell(
                            onTap: () {
                              Navigator.of(ctx).pop();
                              if (i != _index) {
                                if (_listening) unawaited(_tts?.pause());
                                _goToChapter(i);
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 18,
                              ),
                              child: Row(
                                children: [
                                  SizedBox(
                                    width: 46,
                                    child: Text(
                                      chapterNumberLabel(_chapters, i),
                                      style: AppText.caption.copyWith(
                                        color: current
                                            ? AppColors.accent
                                            : AppColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                  Expanded(
                                    child: Text(
                                      _chapters[i].title.trim().isNotEmpty
                                          ? _chapters[i].title
                                          : 'Chapter '
                                                '${chapterNumberLabel(_chapters, i)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppText.body.copyWith(
                                        color: current
                                            ? AppColors.accent
                                            : AppColors.textPrimary,
                                        fontWeight: current
                                            ? FontWeight.w700
                                            : FontWeight.w400,
                                      ),
                                    ),
                                  ),
                                  if (current)
                                    Icon(
                                      Icons.play_arrow_rounded,
                                      size: 18,
                                      color: AppColors.accent,
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(controller.dispose);
  }
}
