// Scroll/paged body, pagination and tap zones for the novel reader
// Extracted from novel_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_widget_from_html/flutter_widget_from_html.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/reading/chapter_nav.dart';
import '../../core/models/page_content.dart';
import '../../core/reading/reader_prefs.dart';
import '../../core/reading/tap_zones.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../tts/system_tts.dart';
import '../tts/tts_cubit.dart';
import '../tts/tts_view.dart';
import 'novel_paginator.dart';
import 'paper_turn_pager.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'novel_reader_theme.dart';
import 'novel_reader_text.dart';
import 'novel_selection_translate.dart';


/// Scroll/paged body, pagination and tap zones for the novel reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class NovelReaderBody {
  NovelReaderBody({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.chaptersOf,
    required this.scrollControllerOf,
    required this.pageControllerOf,
    required this.loadingOf,
    required this.errorOf,
    required this.textOf,
    required this.voiceOf,
    required this.ttsOf,
    required this.startingTtsOf,
    required this.ttsChapterIdOf,
    required this.pagesOf,
    required this.assignPages,
    required this.pageIndexOf,
    required this.assignPageIndex,
    required this.paginationKeyOf,
    required this.assignPaginationKey,
    required this.chapterOf,
    required this.loadFn,
    required this.changePronunciationsFn,
    required this.pagedPermilleFn,
    required this.savedPermilleFn,
    required this.pageForPermilleFn,
    required this.saveProgressFn,
    required this.nextIndexOf,
    required this.prevIndexOf,
    required this.goToChapterFn,
    required this.toggleChromeFn,
    required this.translateSelectionFn,
  });

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final List<Episode> Function() chaptersOf;
  List<Episode> get _chapters => chaptersOf();
  final ScrollController Function() scrollControllerOf;
  ScrollController get _scrollController => scrollControllerOf();
  final PageController Function() pageControllerOf;
  PageController get _pageController => pageControllerOf();
  final bool Function() loadingOf;
  bool get _loading => loadingOf();
  final String? Function() errorOf;
  String? get _error => errorOf();
  final ChapterText? Function() textOf;
  ChapterText? get _text => textOf();
  final SystemTts? Function() voiceOf;
  SystemTts? get _voice => voiceOf();
  final TtsCubit? Function() ttsOf;
  TtsCubit? get _tts => ttsOf();
  final bool Function() startingTtsOf;
  bool get _startingTts => startingTtsOf();
  final ChapterId? Function() ttsChapterIdOf;
  ChapterId? get _ttsChapterId => ttsChapterIdOf();
  final List<TextSpan> Function() pagesOf;
  List<TextSpan> get _pages => pagesOf();
  final void Function(List<TextSpan>) assignPages;
  set _pages(List<TextSpan> value) => assignPages(value);
  final int Function() pageIndexOf;
  int get _pageIndex => pageIndexOf();
  final void Function(int) assignPageIndex;
  set _pageIndex(int value) => assignPageIndex(value);
  final String? Function() paginationKeyOf;
  String? get _paginationKey => paginationKeyOf();
  final void Function(String?) assignPaginationKey;
  set _paginationKey(String? value) => assignPaginationKey(value);
  final Episode Function() chapterOf;
  Episode get _chapter => chapterOf();
  final Future<void> Function() loadFn;
  Future<void> _load() => loadFn();
  final Future<void> Function(Map<String, String> names) changePronunciationsFn;
  Future<void> _changePronunciations(Map<String, String> names) => changePronunciationsFn(names);
  final int Function() pagedPermilleFn;
  int _pagedPermille() => pagedPermilleFn();
  final int Function() savedPermilleFn;
  int _savedPermille() => savedPermilleFn();
  final int Function(int permille, int count) pageForPermilleFn;
  int _pageForPermille(int permille, int count) => pageForPermilleFn(permille, count);
  final void Function({required bool flush}) saveProgressFn;
  void _saveProgress({required bool flush}) => saveProgressFn(flush: flush);
  final int? Function() nextIndexOf;
  int? get _nextIndex => nextIndexOf();
  final int? Function() prevIndexOf;
  int? get _prevIndex => prevIndexOf();
  final void Function(int? newIndex) goToChapterFn;
  void _goToChapter(int? newIndex) => goToChapterFn(newIndex);
  final void Function() toggleChromeFn;
  final void Function(String selectedText) translateSelectionFn;
  void _toggleChrome() => toggleChromeFn();

  Widget buildListeningBody(NovelReaderTheme theme, ReaderPrefs prefs) {
    final chapterText = _text;
    return chapterText == null || _ttsChapterId != ChapterId(_chapter.id)
        ? Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                if (_startingTts) ...[
                  const SizedBox(height: 16),
                  Text(
                    contextOf().l10n.ttsStartingVoice,
                    style: TextStyle(color: theme.text),
                  ),
                ],
              ],
            ),
          )
        : TtsView(
            textDirection: resolveNovelDirection(prefs, chapterText.html),
            key: ValueKey(_ttsChapterId),
            cubit: _tts!,
            voice: _voice!,
            names: prefs.novelPronunciations,
            onNamesChanged: _changePronunciations,
            style: TextStyle(
              fontFamily: novelFontFamily(prefs.fontFamily),
              fontSize: prefs.fontSize,
              height: prefs.lineHeight,
              letterSpacing: prefs.letterSpacing,
              wordSpacing: prefs.wordSpacing,
              color: theme.text,
            ),
          );
  }

  /// Display name for a neighbouring chapter, for the pull indicator.
  String? chapterLabel(int? i) {
    if (i == null || i < 0 || i >= _chapters.length) return null;
    final t = _chapters[i].title.trim();
    return t.isNotEmpty ? t : 'Chapter ${chapterNumberLabel(_chapters, i)}';
  }

  Widget buildBody(NovelReaderTheme theme, ReaderPrefs prefs) {
    if (_loading) {
      return Center(
        child: CircularProgressIndicator(
          color: theme.text.withValues(alpha: 0.6),
        ),
      );
    }
    if (_error != null) return buildError(theme);
    final text = _text;
    if (text == null) return const SizedBox.shrink();

    // Optional page-flip mode. When off (the default) the scroll path below is
    // left exactly as it was — same widgets, same restore, same behavior.
    if (prefs.novelPaginated) return buildPaged(theme, prefs, text);

    final base = TextStyle(
      fontFamily: novelFontFamily(prefs.fontFamily),
      fontSize: prefs.fontSize,
      height: prefs.lineHeight,
      letterSpacing: prefs.letterSpacing,
      wordSpacing: prefs.wordSpacing,
      color: theme.text,
    );
    // Keep the footer in the scroll extent so reaching the bottom does not
    // move it away from the reader or trigger a rebuild from the scroll listener.
    final hasNext = _nextIndex != null;
    final direction = resolveNovelDirection(prefs, text.html);

    // Lazy sliver HTML instead of a paragraph-per-ListView-item — a long
    // chapter with a few huge paragraphs used to still lay those out (and
    // repaint) whole; `flutter_widget_from_html`'s sliverList mode only
    // builds the blocks actually on screen. Same `_scrollController`, so
    // progress/resume/mark-read (all pixels/maxScrollExtent based) are
    // untouched — <img> tags render via the package's own bundled
    // cached-network-image support, no wiring needed here.
    //
    // Wrapped in [Directionality] so Arabic (and other RTL-script) chapters
    // read right-to-left: 'text-align: start' below then resolves to right
    // instead of left, and HtmlWidget mirrors block layout to match.
    return SafeArea(
      child: Directionality(
        textDirection: direction,
        // AY12: selectable chapter text with a translate action
        // in the selection toolbar. AY14: paged mode is
        // selectable via a long-press sheet (see buildPaged).
        child: NovelSelectionTranslateArea(
          onTranslateSelection: translateSelectionFn,
          onTapUpPosition: dispatchTap,
          child: CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            SliverPadding(
              padding: EdgeInsets.symmetric(
                horizontal: prefs.marginWidth,
                vertical: 32,
              ),
              sliver: HtmlWidget(
                cleanNovelHtml(text.html),
                renderMode: RenderMode.sliverList,
                // Only a downloaded chapter carries a folder — resolves an
                // image's relative `src` (the download saves them bare, e.g.
                // `img_0.jpg`) to the local file next to the saved HTML.
                // Null for anything read live, same as before this existed.
                baseUrl: text.folder == null
                    ? null
                    : Uri.file('${text.folder}/'),
                textStyle: base,
                // HtmlWidget caches its built tree and only re-renders when the
                // HTML or one of these triggers changes — a changed `textStyle`
                // alone does NOT re-render it. So every setting that feeds `base`
                // (font size/family/line height/colour) or `customStylesBuilder`
                // (spacing/alignment/direction) has to be listed here, or the
                // slider moves but the text doesn't.
                rebuildTriggers: [
                  prefs.fontSize,
                  prefs.fontFamily,
                  prefs.lineHeight,
                  theme.text,
                  prefs.paragraphSpacing,
                  prefs.textAlignJustify,
                  direction,
                ],
                customStylesBuilder: (element) {
                  // Force font size + line height as CSS on every element so a
                  // source that baked its own sizing in can't win over the
                  // reader's setting (textStyle alone loses to inline CSS).
                  final styles = <String, String>{
                    'font-size': '${prefs.fontSize}px',
                    'line-height': '${prefs.lineHeight}',
                    'direction': direction == TextDirection.rtl ? 'rtl' : 'ltr',
                  };
                  if (element.localName == 'p' || element.localName == 'div') {
                    styles['margin'] = '0 0 ${prefs.paragraphSpacing}px 0';
                    styles['text-align'] = prefs.textAlignJustify
                        ? 'justify'
                        : 'start';
                  }
                  return styles;
                },
              ),
            ),
            if (hasNext)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.only(top: 28, bottom: 40),
                  child: Center(
                    child: TextButton(
                      onPressed: () => _goToChapter(_nextIndex),
                      child: Text(
                        contextOf().l10n.nextChapter2,
                        style: AppText.body.copyWith(color: AppColors.accent),
                      ),
                    ),
                  ),
                ),
              ),
          ],
          ),
        ),
      ),
    );
  }

  Widget buildError(NovelReaderTheme theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline,
              size: 40,
              color: AppColors.textTertiary,
            ),
            const SizedBox(height: 12),
            Text(
              _error!,
              style: AppText.body.copyWith(color: theme.text),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            TextButton(
              onPressed: _load,
              child: Text(
                contextOf().l10n.retry,
                style: AppText.body.copyWith(color: AppColors.accent),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Page-flip (book) mode: the same styled text split into page-sized
  /// [TextSpan]s by [paginateSpans] and shown in a horizontal [PageView].
  /// Left/right thirds turn the page, the center toggles chrome — the novel's
  /// analogue of the manga reader's tap zones. The scroll reader is untouched
  /// by this path; `prefs.novelPaginated` picks between them in `buildBody`.
  Widget buildPaged(NovelReaderTheme theme, ReaderPrefs prefs, ChapterText text) {
    final base = TextStyle(
      fontFamily: novelFontFamily(prefs.fontFamily),
      fontSize: prefs.fontSize,
      height: prefs.lineHeight,
      letterSpacing: prefs.letterSpacing,
      wordSpacing: prefs.wordSpacing,
      color: theme.text,
    );
    final direction = resolveNovelDirection(prefs, text.html);
    return SafeArea(
      child: Directionality(
        // Same auto/user-forced direction as the scroll reader. `textAlign:
        // start` and `AlignmentDirectional.topStart` below then resolve
        // against it, so an RTL chapter's pages read right-to-left.
        textDirection: direction,
        child: LayoutBuilder(
          builder: (context, constraints) {
            // The page's text area, matching the item padding below exactly
            // (horizontal margin each side, 32 top + 32 bottom) so a paginated
            // page fills the view without ever overflowing it.
            final pageSize = Size(
              (constraints.maxWidth - prefs.marginWidth * 2).clamp(
                1.0,
                double.infinity,
              ),
              (constraints.maxHeight - 64).clamp(1.0, double.infinity),
            );
            ensurePaginated(text.html, base, pageSize);
            final pages = _pages;
            final paperTurn =
                prefs.novelPaperPageTurn &&
                !MediaQuery.disableAnimationsOf(context);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => dispatchTap(d.globalPosition),
              child: PaperTurnPager(
                controller: _pageController,
                enabled: paperTurn,
                pageCount: pages.length,
                itemCount: pages.isEmpty ? 1 : pages.length,
                onPageChanged: onPageChanged,
                itemBuilder: (context, index) {
                  if (pages.isEmpty) return const SizedBox.shrink();
                  final page = Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: prefs.marginWidth,
                      vertical: 32,
                    ),
                    child: Align(
                      alignment: AlignmentDirectional.topStart,
                      // AY14: long-press a page to select a
                      // passage from it and translate it, the
                      // paged analogue of scroll-mode selection
                      // (AY12). The selection surface is a sheet,
                      // not an inline SelectionArea: SelectionArea
                      // registers a horizontal-drag recognizer on
                      // touch devices, which steals the pager's
                      // own swipe (proven by the AY14 test), while
                      // a long press here loses the arena to a
                      // swipe that starts moving and wins over
                      // the tap zones only when the finger stays.
                      child: GestureDetector(
                        onLongPress: () => _showPagedSelectionSheet(
                          pages[index].toPlainText(),
                          base,
                        ),
                        child: Text.rich(
                          pages[index],
                          textAlign: prefs.textAlignJustify
                              ? TextAlign.justify
                              : TextAlign.start,
                        ),
                      ),
                    ),
                  );
                  return paperTurn
                      ? ColoredBox(
                          color: novelDimmedBg(theme, prefs.novelBgOpacity),
                          child: page,
                        )
                      : page;
                },
              ),
            );
          },
        ),
      ),
    );
  }

  /// AY14: selection sheet for one paged-mode page. The page's
  /// plain text is selectable with the same translate toolbar
  /// action as scroll mode; picking it closes this sheet and
  /// hands the passage to the same translate door. Nothing is
  /// persisted here — history/identity rules live behind
  /// [translateSelectionFn] exactly as in scroll mode.
  void _showPagedSelectionSheet(String pageText, TextStyle style) {
    final text = pageText.trim();
    if (text.isEmpty) return;
    showModalBottomSheet<void>(
      context: contextOf(),
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sheetContext.l10n.novelTranslationSelectionAction,
                  style: Theme.of(sheetContext).textTheme.titleMedium,
                ),
                const SizedBox(height: 16),
                Flexible(
                  child: NovelSelectionTranslateArea(
                    onTranslateSelection: (selected) {
                      Navigator.of(sheetContext).pop();
                      translateSelectionFn(selected);
                    },
                    child: SingleChildScrollView(
                      child: Text(text, style: style),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Recomputes pagination only when the chapter, text style, or page size
  /// changes (not on every rebuild), then jumps the [PageController] to the
  /// resume/carry-over page. A never-read chapter with empty `_pages` uses its
  /// saved permille (0 → page 0); a re-paginate (font/size/rotation) carries
  /// the live position so the reader stays roughly in place.
  void ensurePaginated(String html, TextStyle base, Size pageSize) {
    final key =
        '${identityHashCode(_text)}|${base.fontSize}|${base.fontFamily}'
        '|${base.height}|${base.letterSpacing}|${base.wordSpacing}'
        '|${pageSize.width.toStringAsFixed(1)}'
        '|${pageSize.height.toStringAsFixed(1)}';
    if (key == _paginationKey) return;
    final carry = _pages.isEmpty ? _savedPermille() : _pagedPermille();
    _paginationKey = key;
    final spans = novelSpans(html, base); // paragraphSpacing 0 → pure TextSpans
    _pages = paginateSpans(
      TextSpan(style: base, children: spans),
      pageSize: pageSize,
      style: base,
    );
    final target = _pageForPermille(carry, _pages.length);
    _pageIndex = target;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_pageController.hasClients) return;
      if (_pageController.page?.round() != target) {
        _pageController.jumpToPage(target);
      }
    });
  }

  void onPageChanged(int index) {
    if (index == _pageIndex) return; // e.g. the restore jump landing on target
    setState(() => _pageIndex = index); // refresh the page x / y indicator
    _saveProgress(flush: false); // same save/scrobble path as scroll mode
  }

  /// Run whatever the reader's tap zones say for a tap at [global].
  ///
  /// Paged and scroll mode use different layouts: turning a page means nothing
  /// in a continuous scroll, and scrolling means nothing on a fixed page.
  DateTime? _lastTapAt;
  Offset? _lastTapPosition;

  void dispatchTap(Offset global) {
    // AY12: the selection wrapper re-reports plain taps that
    // SelectionArea swallowed; when the screen detector also
    // fires for the same tap, dispatch exactly once.
    final now = DateTime.now();
    final lastAt = _lastTapAt;
    final lastPosition = _lastTapPosition;
    if (lastAt != null &&
        lastPosition != null &&
        now.difference(lastAt) < const Duration(milliseconds: 80) &&
        (global - lastPosition).distance < 24) {
      return;
    }
    _lastTapAt = now;
    _lastTapPosition = global;
    final size = MediaQuery.sizeOf(contextOf());
    if (size.width <= 0 || size.height <= 0) return;
    final prefs = sl<ReaderPrefs>();
    // Novels are laid out left-to-right whichever manga mode is set, so the
    // paged layout is read directly rather than through the reading mode.
    final layout = prefs.tapZones(
      TapLayoutId(prefs.novelPaginated ? TapZoneLayout.paged : TapZoneLayout.webtoon),
    );
    runReaderAction(
      layout.actionAt(
        Offset(
          (global.dx / size.width).clamp(0.0, 1.0),
          (global.dy / size.height).clamp(0.0, 1.0),
        ),
      ),
    );
  }

  void runReaderAction(ReaderAction action) {
    const dur = Duration(milliseconds: 200);
    switch (action) {
      case ReaderAction.none:
        return;
      case ReaderAction.toggleMenu:
        _toggleChrome();
      case ReaderAction.nextPage:
        if (_pageController.hasClients) {
          _pageController.nextPage(duration: dur, curve: Curves.easeOut);
        }
      case ReaderAction.prevPage:
        if (_pageController.hasClients) {
          _pageController.previousPage(duration: dur, curve: Curves.easeOut);
        }
      case ReaderAction.scrollUp:
        scrollBy(-1);
      case ReaderAction.scrollDown:
        scrollBy(1);
      case ReaderAction.nextChapter:
        _goToChapter(_nextIndex);
      case ReaderAction.prevChapter:
        _goToChapter(_prevIndex);
    }
  }

  /// One screenful, less a sliver of overlap so the line you were on is still
  /// on screen after the jump.
  void scrollBy(int direction) {
    if (!_scrollController.hasClients) return;
    final pos = _scrollController.position;
    final step = pos.viewportDimension * 0.85 * direction;
    _scrollController.animateTo(
      (pos.pixels + step).clamp(pos.minScrollExtent, pos.maxScrollExtent),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }
}
