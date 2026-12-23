import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/page_content.dart';
import '../../core/reading/reader_prefs.dart';
import '../tts/system_tts.dart';
import '../tts/tts_cubit.dart';
import 'reader_chrome.dart';
import 'reader_auto_scroll.dart';
import 'reader_auto_scroll_ui.dart';
import 'reader_comfort.dart';
import 'reader_pull_chapter.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../../core/theme/subtitle_font_service.dart';
import 'novel_reader_theme.dart';
import 'novel_reader_load_tts.dart';
import 'novel_reader_scroll_nav.dart';
import 'novel_reader_body.dart';
import 'novel_reader_chrome.dart';
import 'novel_reader_settings_sheet.dart';
import 'novel_translate_sheet.dart';
export 'novel_reader_text.dart' show novelFontFamily, cleanNovelHtml, novelSpans, resolveNovelDirection;

/// Text reader for manga/novel chapters — the reading counterpart of the
/// video player. Phone-only (no TV twin, no TV focus handling needed).
///
/// Nothing routes here yet; Task 11 wires the Detail screen to push it.
class NovelReaderScreen extends StatefulWidget {
  const NovelReaderScreen({
    super.key,
    required this.sourceId,
    required this.showId,
    this.showUrl,
    required this.showTitle,
    required this.cover,
    required this.chapters, // sorted ascending
    required this.startIndex,
    this.malId,
    this.resolveChapters = false,
    this.peek = false,
    this.createTts = SystemTts.instance,
  });

  final SourceId sourceId;
  final ShowId showId;
  final ShowUrl? showUrl;
  final String showTitle;
  final ImageUrl? cover;
  final List<Episode> chapters;
  final int startIndex;
  final Future<SystemTts> Function() createTts;

  /// Opened as a look-ahead (or look-back) rather than as your current place:
  /// nothing is persisted. Every write lives behind [_scrollNav.saveProgress] — the
  /// per-chapter mark, the Continue entry AND the tracker scrobble — so one
  /// guard there covers all three. The mark matters as much as the rest,
  /// because the detail screen derives "where you left off" from the highest
  /// marked chapter; a peek mark alone would move your place.
  final bool peek;

  /// MAL id, when known — identifies the title for tracker chapter scrobble
  /// (AniList/MAL manga list). Falls back to [showTitle] when null/unmatched.
  final MalId? malId;

  /// True when [chapters] may be a single-chapter placeholder (e.g. a
  /// Continue Reading resume, which only has the last-read chapter) that
  /// should widen to the show's real chapter list in the background — see
  /// `_loadTts.maybeResolveChapters`. Default false: every other caller (Detail
  /// screen) already passes the full list, so this is a no-op for them.
  final bool resolveChapters;

  @override
  State<NovelReaderScreen> createState() => _NovelReaderScreenState();
}

class _NovelReaderScreenState extends State<NovelReaderScreen>
    with ReaderComfortMixin<NovelReaderScreen>, TickerProviderStateMixin {
  /// Hands-free scrolling — scroll mode only; paged mode turns whole pages.
  late final ReaderAutoScroll _autoScroll;
  late int _index;
  // Mutable so a Continue Reading resume (opened with just the one chapter)
  // can widen to the show's full list in the background — see
  // `_loadTts.maybeResolveChapters`. Every read of the chapter list goes through
  // this, never `widget.chapters` directly.
  late List<Episode> _chapters = widget.chapters;
  late final ScrollController _scrollController;
  late final PageController _pageController;

  bool _loading = true;
  String? _error;
  ChapterText? _text;
  final _chromeVisible = ValueNotifier(false);
  int _lastScrollSaveMs = 0;
  // Last scroll permille computed while the controller was still attached.
  // `dispose()` flushes progress AFTER the Scrollable has detached, so
  // `_scrollNav.currentPermille()` can't read the live position then — it falls back to
  // this instead of saving 0, which would blank the Continue-Reading progress
  // bar and make the chapter reopen at the top. Manga keeps its position in a
  // retained field for the same reason.
  int _lastScrollPermille = 0;

  SystemTts? _voice;
  TtsCubit? _tts;
  StreamSubscription<TtsState>? _ttsSubscription;
  bool _startingTts = false;
  bool _cancelledTtsStart = false;
  bool _listening = false;
  ChapterId? _ttsChapterId;
  TtsState? _previousSpeech;
  int _loadRequest = 0;

  // Paged (book) mode state — only used when `prefs.novelPaginated` is true.
  // The scroll path above is left completely untouched so the default reader
  // stays byte-for-byte today's behavior. `_paginationKey` fingerprints the
  // inputs (chapter + text style + page size) so we only re-paginate when one
  // of them actually changes, not on every LayoutBuilder tick.
  List<TextSpan> _pages = const [];
  int _pageIndex = 0;
  String? _paginationKey;

  // Chapter ids already scrobbled this session — dedupes a repeated
  // "finished" save (throttled scroll ticks + the flush on chapter
  // change/dispose can all observe the same finished chapter).
  final Set<String> _scrobbled = {};

  late final NovelReaderLoadTts _loadTts = NovelReaderLoadTts(
    contextOf: () => context,
    mountedOf: () => mounted,
    setState: (fn) => setState(fn),
    widgetCreateTtsOf: () => widget.createTts,
    widgetResolveChaptersOf: () => widget.resolveChapters,
    widgetShowIdOf: () => widget.showId,
    widgetShowTitleOf: () => widget.showTitle,
    widgetSourceIdOf: () => widget.sourceId,
    autoScrollOf: () => _autoScroll,
    indexOf: () => _index,
    assignIndex: (value) { _index = value; },
    chaptersOf: () => _chapters,
    assignChapters: (value) { _chapters = value; },
    assignLoading: (value) { _loading = value; },
    assignError: (value) { _error = value; },
    textOf: () => _text,
    assignText: (value) { _text = value; },
    assignLastScrollPermille: (value) { _lastScrollPermille = value; },
    voiceOf: () => _voice,
    assignVoice: (value) { _voice = value; },
    ttsOf: () => _tts,
    assignTts: (value) { _tts = value; },
    ttsSubscriptionOf: () => _ttsSubscription,
    assignTtsSubscription: (value) { _ttsSubscription = value; },
    startingTtsOf: () => _startingTts,
    assignStartingTts: (value) { _startingTts = value; },
    cancelledTtsStartOf: () => _cancelledTtsStart,
    assignCancelledTtsStart: (value) { _cancelledTtsStart = value; },
    listeningOf: () => _listening,
    assignListening: (value) { _listening = value; },
    ttsChapterIdOf: () => _ttsChapterId,
    assignTtsChapterId: (value) { _ttsChapterId = value; },
    previousSpeechOf: () => _previousSpeech,
    assignPreviousSpeech: (value) { _previousSpeech = value; },
    loadRequestOf: () => _loadRequest,
    assignLoadRequest: (value) { _loadRequest = value; },
    chapterOf: () => _chapter,
    restoreScrollPositionFn: () => _scrollNav.restoreScrollPosition(),
    currentPermilleFn: () => _scrollNav.currentPermille(),
    saveProgressFn: ({required bool flush}) => _scrollNav.saveProgress(flush: flush),
    flushProgressFn: () => _scrollNav.flushProgress(),
    nextIndexOf: () => _scrollNav.nextIndex,
    goToChapterFn: (int? newIndex) => _scrollNav.goToChapter(newIndex),
    chapterLabelFn: (int? i) => _body.chapterLabel(i),
  );

  late final NovelReaderScrollNav _scrollNav = NovelReaderScrollNav(
    mountedOf: () => mounted,
    setState: (fn) => setState(fn),
    widgetCoverOf: () => widget.cover,
    widgetMalIdOf: () => widget.malId,
    widgetPeekOf: () => widget.peek,
    widgetShowIdOf: () => widget.showId,
    widgetShowTitleOf: () => widget.showTitle,
    widgetShowUrlOf: () => widget.showUrl,
    widgetSourceIdOf: () => widget.sourceId,
    autoScrollOf: () => _autoScroll,
    indexOf: () => _index,
    assignIndex: (value) { _index = value; },
    chaptersOf: () => _chapters,
    scrollControllerOf: () => _scrollController,
    assignError: (value) { _error = value; },
    textOf: () => _text,
    assignText: (value) { _text = value; },
    chromeVisible: _chromeVisible,
    lastScrollSaveMsOf: () => _lastScrollSaveMs,
    assignLastScrollSaveMs: (value) { _lastScrollSaveMs = value; },
    lastScrollPermilleOf: () => _lastScrollPermille,
    assignLastScrollPermille: (value) { _lastScrollPermille = value; },
    ttsOf: () => _tts,
    listeningOf: () => _listening,
    ttsChapterIdOf: () => _ttsChapterId,
    pagesOf: () => _pages,
    assignPages: (value) { _pages = value; },
    pageIndexOf: () => _pageIndex,
    assignPageIndex: (value) { _pageIndex = value; },
    assignPaginationKey: (value) { _paginationKey = value; },
    scrobbled: _scrobbled,
    chapterOf: () => _chapter,
    loadFn: () => _loadTts.load(),
  );

  late final NovelReaderBody _body = NovelReaderBody(
    contextOf: () => context,
    mountedOf: () => mounted,
    setState: (fn) => setState(fn),
    chaptersOf: () => _chapters,
    scrollControllerOf: () => _scrollController,
    pageControllerOf: () => _pageController,
    loadingOf: () => _loading,
    errorOf: () => _error,
    textOf: () => _text,
    voiceOf: () => _voice,
    ttsOf: () => _tts,
    startingTtsOf: () => _startingTts,
    ttsChapterIdOf: () => _ttsChapterId,
    pagesOf: () => _pages,
    assignPages: (value) { _pages = value; },
    pageIndexOf: () => _pageIndex,
    assignPageIndex: (value) { _pageIndex = value; },
    paginationKeyOf: () => _paginationKey,
    assignPaginationKey: (value) { _paginationKey = value; },
    chapterOf: () => _chapter,
    loadFn: () => _loadTts.load(),
    changePronunciationsFn: (Map<String, String> names) => _loadTts.changePronunciations(names),
    pagedPermilleFn: () => _scrollNav.pagedPermille(),
    savedPermilleFn: () => _scrollNav.savedPermille(),
    pageForPermilleFn: (int permille, int count) => _scrollNav.pageForPermille(permille, count),
    saveProgressFn: ({required bool flush}) => _scrollNav.saveProgress(flush: flush),
    nextIndexOf: () => _scrollNav.nextIndex,
    prevIndexOf: () => _scrollNav.prevIndex,
    goToChapterFn: (int? newIndex) => _scrollNav.goToChapter(newIndex),
    toggleChromeFn: () => _scrollNav.toggleChrome(),
    // AY12: translate the selected passage through the same
    // one-door novel sheet as the whole chapter.
    translateSelectionFn: (selectedText) {
      if (!mounted) return;
      showNovelTranslateSheet(context, plainText: selectedText);
    },
  );

  late final NovelReaderChrome _chrome = NovelReaderChrome(
    contextOf: () => context,
    mountedOf: () => mounted,
    setState: (fn) => setState(fn),
    widgetShowTitleOf: () => widget.showTitle,
    autoScrollOf: () => _autoScroll,
    indexOf: () => _index,
    chaptersOf: () => _chapters,
    scrollControllerOf: () => _scrollController,
    pageControllerOf: () => _pageController,
    textOf: () => _text,
    chromeVisible: _chromeVisible,
    ttsOf: () => _tts,
    listeningOf: () => _listening,
    pagesOf: () => _pages,
    pageIndexOf: () => _pageIndex,
    assignPageIndex: (value) { _pageIndex = value; },
    startListeningFn: () => _loadTts.startListening(),
    leaveListeningFn: () => _loadTts.leaveListening(),
    saveProgressFn: ({required bool flush}) => _scrollNav.saveProgress(flush: flush),
    nextIndexOf: () => _scrollNav.nextIndex,
    prevIndexOf: () => _scrollNav.prevIndex,
    goToChapterFn: (int? newIndex) => _scrollNav.goToChapter(newIndex),
    openTextSizeSheetFn: () => _settingsSheet.openTextSizeSheet(),
    openSettingsSheetFn: () => _settingsSheet.openSettingsSheet(),
  );

  late final NovelReaderSettingsSheet _settingsSheet = NovelReaderSettingsSheet(
    contextOf: () => context,
    mountedOf: () => mounted,
    setState: (fn) => setState(fn),
    assignPages: (value) { _pages = value; },
    assignPageIndex: (value) { _pageIndex = value; },
    assignPaginationKey: (value) { _paginationKey = value; },
    restoreScrollPositionFn: () => _scrollNav.restoreScrollPosition(),
    saveProgressFn: ({required bool flush}) => _scrollNav.saveProgress(flush: flush),
    openAutoScrollSheetFn: () => _chrome.openAutoScrollSheet(),
    applyReaderComfortFn: () => applyReaderComfort(),
  );
  @override
  void initState() {
    super.initState();
    _index = widget.startIndex;
    _scrollController = ScrollController()..addListener(_scrollNav.onScroll);
    _pageController = PageController();
    // Built here, NOT lazily: createTicker reads TickerMode off the
    // context, and a `late final` initialiser would run that on first
    // access — which, if auto-scroll was never used, is dispose(), where
    // the element is already deactivated and the lookup throws.
    _autoScroll = ReaderAutoScroll(vsync: this);
    // Wakelock/brightness/orientation — see ReaderComfortMixin. The novel
    // reader never held a wakelock before this; it now does, same as manga.
    applyReaderComfort();
    // Imported novel font (AY17): FontLoader registrations do
    // not survive a restart, and only the player re-registers
    // cached fonts — a reader who never opens the player would
    // silently fall back to the default face. Register, then
    // rebuild so the text re-styles in the imported family.
    final fontFamily = sl<ReaderPrefs>().fontFamily;
    if (fontFamily.startsWith('custom:')) {
      unawaited(
        SubtitleFontService.instance
            .ensure(fontFamily.substring('custom:'.length))
            .then((_) {
              if (mounted) setState(() {});
            }),
      );
    }
    _loadTts.load();
    _loadTts.maybeResolveChapters();
  }

  @override
  void dispose() {
    final cubit = _tts;
    unawaited(_ttsSubscription?.cancel());
    if (cubit != null) {
      unawaited(cubit.close().whenComplete(() => _voice?.detach(cubit)));
    }
    _scrollNav.flushProgress(); // reader close: don't lose the last-read position
    _autoScroll.dispose();
    _chromeVisible.dispose();
    restoreReaderComfort();
    _scrollController.removeListener(_scrollNav.onScroll);
    _scrollController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  Episode get _chapter => _chapters[_index];


  @override
  Widget build(BuildContext context) {
    final prefs = sl<ReaderPrefs>();
    final theme = novelReaderTheme(
      prefs.theme,
      customBg: Color(prefs.novelCustomBgArgb),
      customText: Color(prefs.novelCustomTextArgb),
    );
    final listening = _listening || (_startingTts && !_cancelledTtsStart);
    return PopScope(
      canPop: !listening,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && listening) _loadTts.leaveListening();
      },
      child: Scaffold(
        backgroundColor: novelDimmedBg(theme, prefs.novelBgOpacity),
        body: Stack(
          children: [
            Positioned.fill(
              child: listening
                  ? SafeArea(
                      bottom: false,
                      child: Padding(
                        padding: const EdgeInsets.only(
                          top: 16 + kReaderPillHeight,
                        ),
                        child: _body.buildListeningBody(theme, prefs),
                      ),
                    )
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) => _body.dispatchTap(d.globalPosition),
                      // Touch pauses; lifting resumes after a grace. See the manga
                      // reader — stopping outright on a drag made a nudge fatal.
                      child: Listener(
                        onPointerDown: (_) => _autoScroll.pauseForTouch(),
                        onPointerUp: (_) => _autoScroll.resumeAfterTouch(),
                        onPointerCancel: (_) => _autoScroll.resumeAfterTouch(),
                        child: ReaderPullChapter(
                          enabled: prefs.overscrollChapter,
                          hasPrev: _scrollNav.prevIndex != null,
                          hasNext: _scrollNav.nextIndex != null,
                          prevLabel: _body.chapterLabel(_scrollNav.prevIndex),
                          nextLabel: _body.chapterLabel(_scrollNav.nextIndex),
                          onChangeChapter: (d) =>
                              _scrollNav.goToChapter(d > 0 ? _scrollNav.nextIndex : _scrollNav.prevIndex),
                          child: RepaintBoundary(
                            child: _body.buildBody(theme, prefs),
                          ),
                        ),
                      ),
                    ),
            ),
            // Always mounted now (fade instead of build-if-visible) — see the
            // IgnorePointer inside each for why that doesn't eat page taps.
            Positioned.fill(
              child: ValueListenableBuilder(
                valueListenable: _chromeVisible,
                builder: (_, visible, _) => Stack(
                  children: [
                    _chrome.buildTopBar(visible || listening, listening: listening),
                    if (!listening) _chrome.buildBottomBar(visible),
                  ],
                ),
              ),
            ),
            if (!listening && prefs.autoScrollButton)
              ReaderAutoScrollButton(
                autoScroll: _autoScroll,
                onTap: _chrome.openAutoScrollSheet,
                initialX: prefs.autoScrollButtonX,
                initialY: prefs.autoScrollButtonY,
                onMoved: prefs.setAutoScrollButtonPos,
              ),
          ],
        ),
      ),
    );
  }


}


