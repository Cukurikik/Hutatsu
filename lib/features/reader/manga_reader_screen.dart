import 'dart:async';

import 'package:flutter/material.dart';

import '../../core/reading/reader_image_budget.dart';
import '../../core/reading/reader_page_queue.dart';

import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/reading/chapter_nav.dart';
import '../../core/reading/manga_translation/manga_page_translation_models.dart';
import '../../core/reading/manga_translation/manga_page_translation_service.dart';
import '../../core/models/page_content.dart';
import '../../core/reading/page_file_cache.dart';
import '../../core/reading/reader_prefs.dart';
import '../../core/reading/reader_settings.dart';
import '../../core/reading/tiles/tile_decoder.dart';
import '../../core/reading/volume_keys.dart';
import 'reader_auto_scroll.dart';
import 'reader_auto_scroll_ui.dart';
import 'reader_comfort.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'manga_reader_models.dart';
import 'manga_reader_widgets.dart';
import 'manga_reader_page_loader.dart';
import 'manga_reader_page_measure.dart';
import 'manga_reader_translation_actions.dart';
import 'manga_reader_navigation.dart';
import 'manga_reader_paged_body.dart';
import 'manga_reader_vertical_body.dart';
import 'manga_reader_page_items.dart';
import 'manga_reader_chrome.dart';
import 'manga_reader_menu_actions.dart';
import 'manga_reader_settings_sheet.dart';
export 'manga_reader_models.dart' show verticalPageIndex, mostVisiblePage, reservedPageHeight, preloadWindow, clampPageIndex, estimateIndexFromScroll, kChapterLoadFailedMessage, kDefaultPageAspect;

/// Image reader for manga chapters — the paged/webtoon counterpart of
/// [package:hutatsu/features/reader/novel_reader_screen.dart]'s text
/// reader. Phone-only (no TV twin, no TV focus handling needed).
class MangaReaderScreen extends StatefulWidget {
  const MangaReaderScreen({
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
    this.translationService,
    this.pageFileCache,
  });

  final SourceId sourceId;
  final ShowId showId;
  final ShowUrl? showUrl;
  final String showTitle;
  final ImageUrl? cover;
  final List<Episode> chapters;
  final int startIndex;

  /// Opened as a look-ahead (or look-back) rather than as your current place:
  /// nothing is persisted. Every write lives behind [_nav.saveProgress] — the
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
  /// `_loader.maybeResolveChapters`. Default false: every other caller (Detail
  /// screen) already passes the full list, so this is a no-op for them.
  final bool resolveChapters;

  /// Per-reader session service. The optional injection is also the seam for
  /// reader tests; production creates a fresh service for each open reader.
  final MangaPageTranslationService? translationService;

  /// Optional page-file cache seam for tests; production keeps its normal
  /// reader-owned cache instance.
  final PageFileCache? pageFileCache;

  @override
  State<MangaReaderScreen> createState() => _MangaReaderScreenState();
}

class _MangaReaderScreenState extends State<MangaReaderScreen>
    with ReaderComfortMixin<MangaReaderScreen>, TickerProviderStateMixin {
  /// Hands-free scrolling — webtoon only; paged modes step whole pages and
  /// have nothing to creep.
  late final ReaderAutoScroll _autoScroll;
  final GlobalKey _menuButtonKey = GlobalKey();
  late int _index; // chapter index
  // Mutable so a Continue Reading resume (opened with just the one chapter)
  // can widen to the show's full list in the background — see
  // `_loader.maybeResolveChapters`. Every read of the chapter list goes through
  // this, never `widget.chapters` directly.
  late List<Episode> _chapters = widget.chapters;
  late final PageController _pageController;
  late final ScrollController _verticalController;

  /// The page the webtoon strip is CENTRED on — scroll offset 0 is its top.
  ///
  /// The strip is built as two slivers around it: the pages above, laid out
  /// upward into negative offsets, and this page onward laid out downward.
  /// That is what makes resuming exact. The old code jumped to
  /// `index / pageCount * maxScrollExtent`, a percentage of a height built
  /// from pages that had not loaded yet — so page 31 of 112 landed 28% down
  /// the strip and drifted further as the real heights arrived. Anchoring
  /// instead means a page above changing height extends the strip upward and
  /// cannot move what you are reading.
  int _anchorIndex = 0;

  /// Marks the centre sliver. Rebuilt with [_anchorIndex] so a seek re-centres
  /// rather than trying to compute where the page lives in pixels.
  Key _centerKey = const ValueKey('manga-center-0');

  bool _loading = true;
  String? _error;
  CloudflareUrl? _cloudflareUrl;
  bool _solvingCloudflare = false;

  /// Every page currently in the strip — which, once you read past the end of
  /// a chapter, spans MORE THAN ONE chapter. [_slots] says which.
  List<PageImage>? _pages;

  /// Parallel to [_pages]: where each page came from. This is what lets one
  /// flat strip hold several chapters, so reading into the next one is just
  /// scrolling rather than tearing the reader down and building it again.
  final List<MangaPageSlot> _slots = [];

  /// Chapter indices already in the strip, in the order they were appended.
  final List<int> _stripChapters = [];

  /// One page at a time, nearest first. See [ReaderPageQueue].
  late final ReaderPageQueue _pageQueue;

  /// Resolves a page to a real on-disk file, for tiled decoding. See
  /// [PageFileCache].
  late final PageFileCache _pageFiles;

  /// Decodes tile-sized crops of a page file. See [TileDecoder].
  late final TileDecoder _tileDecoder;

  /// What the queue should actually do for a given page url.
  final Map<String, Future<void> Function()> _queueTasks = {};

  /// True while the next chapter is being fetched for the strip's tail.
  bool _appending = false;

  // Whether this chapter's first page turned out to be a long vertical strip.
  // Null until _loader.detectWebtoon resolves it, and again on every chapter change.
  bool? _looksLikeWebtoon;

  /// Height/width past which a page is a strip rather than a comic page. A
  /// print-shaped page sits near 1.4 and a double spread below 1; a webtoon
  /// slice is usually 3x its width or more, so 2.5 lands in the gap.
  static const double _webtoonAspect = 2.5;

  // Current page, as a ValueNotifier rather than plain state: the top-bar
  // label and the bottom slider listen to it directly (ValueListenableBuilder
  // below), so a page turn/scroll tick no longer has to setState() the whole
  // screen — the PageView/ListView, chrome, etc. don't get rebuilt just to
  // update a page counter. `_pageIndex` stays as a getter/setter so every
  // existing read/write in this file (there are many) is unchanged.
  final ValueNotifier<int> _pageIndexVN = ValueNotifier<int>(0);
  int get _pageIndex => _pageIndexVN.value;
  set _pageIndex(int value) => _pageIndexVN.value = value;

  /// Bumped on every scroll frame (both modes — PageView scrolls too) so the
  /// page pill can show *while* scrolling, not just when the page flips.
  /// Nobody rebuilds on this except the pill itself.
  final ValueNotifier<int> _scrollTickVN = ValueNotifier<int>(0);

  late final MangaPageTranslationService _translationService =
      widget.translationService ?? MangaPageTranslationService();
  final Map<String, MangaPageTranslationResult> _translatedPages = {};
  final Map<String, MangaTranslationPage> _failedTranslationPages = {};
  int? _translationChapterIndex;
  String? _translationSourceLanguage;
  String? _translationTargetLanguage;
  MangaTranslationEngine? _translationEngine;
  MangaOnlineTranslationProvider? _translationOnlineProvider;
  int _translationCompletedPages = 0;
  int _translationTotalPages = 0;
  int _translationRequestGeneration = 0;
  bool _showFloatingMangaTranslation = false;
  bool _chapterTranslationRunning = false;
  bool _chapterTranslationStopRequested = false;
  bool _chapterTranslationStopped = false;
  bool _showChapterTranslations = true;

  bool _chromeVisible = false;
  int _lastScrollSaveMs = 0;

  /// False for the moment between a chapter's pages arriving and the strip
  /// actually having laid out. See [_pagedBody.buildBody] for what it hides.
  bool _stripReady = true;
  Timer? _stripReadyTimer;

  /// Fires once scrolling has actually stopped, to move the anchor onto the
  /// page being read. See [_reanchorToCurrentPage].
  Offset? _lastDoubleTapPos;
  final Map<int, TransformationController> _zoomControllers = {};
  late final AnimationController _doubleTapZoomController;
  TransformationController? _animatedZoomTarget;
  Animation<Matrix4>? _doubleTapZoomAnimation;

  /// Paged mode observes raw pointers outside the gesture arena. That matters
  /// when PageView has already accepted a one-finger drag before finger two
  /// lands: a child ScaleGestureRecognizer cannot take that pointer back, but
  /// the reader can still freeze the pager and keep scaling the page.
  final Map<int, Offset> _pagedPointerPositions = {};
  final GlobalKey _pagedViewportKey = GlobalKey();
  int? _pagedGestureStartPosition;
  TransformationController? _pagedGestureController;
  Size _pagedGestureViewport = Size.zero;
  Offset _pagedGestureViewportOrigin = Offset.zero;
  MangaPagedPinchStart? _pagedPinchStart;
  MangaPagedPanStart? _pagedPanStart;
  bool _pagedPinchActive = false;
  bool _pagedZoomed = false;

  bool get _lockPagedScroll => _pagedPinchActive || _pagedZoomed;

  // Webtoon (vertical) pinch-zoom. The strip stays a lazy ListView for
  // one-finger scrolling; a two-finger pinch drives this scale/offset which a
  // Transform applies over the whole list. See _verticalBody.buildVertical.
  double _wScale = 1.0; // current strip scale, clamped [1, 4]

  /// ONE controller drives every page placeholder, so a screenful of them
  /// pulses together and costs a single ticker — same convention as
  /// `states.dart`'s skeleton grid.
  Offset _wOffset = Offset.zero; // current strip translation
  bool _wZooming = false; // true only while a 2-finger pinch is live
  double _wStartScale = 1.0; // scale at pinch start
  Offset _wStartFocalChild = Offset.zero; // child point grabbed under the focal

  // Chapter ids already scrobbled this session — dedupes a repeated
  // "finished" save (page turns, throttled scroll ticks, and the flush on
  // chapter change/dispose can all observe the same finished chapter).
  final Set<String> _scrobbled = {};

  /// True while the bottom-bar page slider is being dragged. `_nav.seekToPage`
  /// jumps the real `PageController`/`ScrollController` on every drag tick
  /// (so the page/list stays visually in sync with the thumb) — but a
  /// `PageController.jumpToPage`/`ScrollController.jumpTo` synchronously
  /// re-fires `onPageChanged`/the scroll listener, which would otherwise
  /// call `_loader.preload`/`_nav.saveProgress` on every tick too. This flag makes
  /// those two listeners skip that work while a drag is live; `_nav.commitSeek`
  /// (`onChangeEnd`) does it exactly once, when the drag settles.
  bool _seeking = false;

  late final MangaReaderPageLoader _loader = MangaReaderPageLoader(
    contextOf: () => context,
    mountedOf: () => mounted,
    setState: (fn) => setState(fn),
    widgetResolveChaptersOf: () => widget.resolveChapters,
    widgetShowIdOf: () => widget.showId,
    widgetSourceIdOf: () => widget.sourceId,
    indexOf: () => _index,
    assignIndex: (value) { _index = value; },
    chaptersOf: () => _chapters,
    assignChapters: (value) { _chapters = value; },
    pageControllerOf: () => _pageController,
    assignLoading: (value) { _loading = value; },
    assignError: (value) { _error = value; },
    assignCloudflareUrl: (value) { _cloudflareUrl = value; },
    pagesOf: () => _pages,
    assignPages: (value) { _pages = value; },
    slots: _slots,
    stripChapters: _stripChapters,
    pageQueueOf: () => _pageQueue,
    queueTasks: _queueTasks,
    appendingOf: () => _appending,
    assignAppending: (value) { _appending = value; },
    looksLikeWebtoonOf: () => _looksLikeWebtoon,
    assignLooksLikeWebtoon: (value) { _looksLikeWebtoon = value; },
    webtoonAspectOf: () => _webtoonAspect,
    assignPageIndex: (value) { _pageIndex = value; },
    translatedPages: _translatedPages,
    failedTranslationPages: _failedTranslationPages,
    assignTranslationChapterIndex: (value) { _translationChapterIndex = value; },
    assignTranslationSourceLanguage: (value) { _translationSourceLanguage = value; },
    assignTranslationTargetLanguage: (value) { _translationTargetLanguage = value; },
    assignTranslationEngine: (value) { _translationEngine = value; },
    assignTranslationOnlineProvider: (value) { _translationOnlineProvider = value; },
    assignTranslationCompletedPages: (value) { _translationCompletedPages = value; },
    assignTranslationTotalPages: (value) { _translationTotalPages = value; },
    assignChapterTranslationRunning: (value) { _chapterTranslationRunning = value; },
    assignChapterTranslationStopRequested: (value) { _chapterTranslationStopRequested = value; },
    assignChapterTranslationStopped: (value) { _chapterTranslationStopped = value; },
    assignShowChapterTranslations: (value) { _showChapterTranslations = value; },
    animatedZoomTargetOf: () => _animatedZoomTarget,
    doubleTapZoomAnimationOf: () => _doubleTapZoomAnimation,
    wScaleOf: () => _wScale,
    wZoomingOf: () => _wZooming,
    chapterOf: () => _chapter,
    nextIndexOf: () => _nextIndex,
    fetchPageBytesFn: (PageImage p, int index, int width) => _measure.fetchPageBytes(p, index, width),
    invalidateMangaTranslationRequestsFn: () => _translation.invalidateMangaTranslationRequests(),
    activeSpreadsFn: () => _nav.activeSpreads(),
    spreadOfPageFn: (List<List<int>> spreads, int page) => _nav.spreadOfPage(spreads, page),
    assignChapterAspect: (value) { _chapterAspect = value; },
    measuredFirstPageOf: () => _measuredFirstPage,
    assignMeasuredFirstPage: (value) { _measuredFirstPage = value; },
    warmedNextOf: () => _warmedNext,
    assignWarmedNext: (value) { _warmedNext = value; },
    effectiveDirectionFn: (ReaderPrefs prefs) => _nav.effectiveDirection(prefs),
    effectiveFitFn: (ReaderPrefs prefs) => _nav.effectiveFit(prefs),
    syncControllersAfterDirectionChangeFn: () => _nav.syncControllersAfterDirectionChange(),
    armStripReadyFn: () => _verticalBody.armStripReady(),
    anchorToPageFn: (int index) => _verticalBody.anchorToPage(index),
    slotAtFn: (int i) => _pageItems.slotAt(i),
    pageProviderFn: (PageImage page, int width) => MangaReaderChrome.pageProvider(page, width),
  );

  late final MangaReaderPageMeasure _measure = MangaReaderPageMeasure(
    mountedOf: () => mounted,
    setState: (fn) => setState(fn),
    verticalControllerOf: () => _verticalController,
    anchorIndexOf: () => _anchorIndex,
    pagesOf: () => _pages,
    pageFilesOf: () => _pageFiles,
    pageIndexOf: () => _pageIndex,
    assignPageIndex: (value) { _pageIndex = value; },
    zoomControllers: _zoomControllers,
    pagedPinchActiveOf: () => _pagedPinchActive,
    pagedZoomedOf: () => _pagedZoomed,
    assignPagedZoomed: (value) { _pagedZoomed = value; },
    seekingOf: () => _seeking,
    preloadFn: (int index, List<PageImage> pages) => _loader.preload(index, pages),
    aspectFlushOf: () => _aspectFlush,
    assignAspectFlush: (value) { _aspectFlush = value; },
    activeSpreadsFn: () => _nav.activeSpreads(),
    aspect: _aspect,
    pixelSize: _pixelSize,
    decodedSize: _decodedSize,
    cropChecked: _cropChecked,
    pageFile: _pageFile,
    crop: _crop,
    saveProgressFn: ({required bool flush, bool complete = false}) => _nav.saveProgress(flush: flush, complete: complete),
    effectiveFitFn: (ReaderPrefs prefs) => _nav.effectiveFit(prefs),
    drawnLocallyFn: (PageImage page) => MangaReaderChrome.drawnLocally(page),
    pageProviderFn: (PageImage page, int width) => MangaReaderChrome.pageProvider(page, width),
  );

  late final MangaReaderTranslationActions _translation = MangaReaderTranslationActions(
    contextOf: () => context,
    mountedOf: () => mounted,
    setState: (fn) => setState(fn),
    indexOf: () => _index,
    pagesOf: () => _pages,
    pageFilesOf: () => _pageFiles,
    pageIndexOf: () => _pageIndex,
    translationServiceOf: () => _translationService,
    translatedPages: _translatedPages,
    failedTranslationPages: _failedTranslationPages,
    translationChapterIndexOf: () => _translationChapterIndex,
    assignTranslationChapterIndex: (value) { _translationChapterIndex = value; },
    translationSourceLanguageOf: () => _translationSourceLanguage,
    assignTranslationSourceLanguage: (value) { _translationSourceLanguage = value; },
    translationTargetLanguageOf: () => _translationTargetLanguage,
    assignTranslationTargetLanguage: (value) { _translationTargetLanguage = value; },
    translationEngineOf: () => _translationEngine,
    assignTranslationEngine: (value) { _translationEngine = value; },
    translationOnlineProviderOf: () => _translationOnlineProvider,
    assignTranslationOnlineProvider: (value) { _translationOnlineProvider = value; },
    translationCompletedPagesOf: () => _translationCompletedPages,
    assignTranslationCompletedPages: (value) { _translationCompletedPages = value; },
    assignTranslationTotalPages: (value) { _translationTotalPages = value; },
    translationRequestGenerationOf: () => _translationRequestGeneration,
    assignTranslationRequestGeneration: (value) { _translationRequestGeneration = value; },
    assignShowFloatingMangaTranslation: (value) { _showFloatingMangaTranslation = value; },
    chapterTranslationRunningOf: () => _chapterTranslationRunning,
    assignChapterTranslationRunning: (value) { _chapterTranslationRunning = value; },
    chapterTranslationStopRequestedOf: () => _chapterTranslationStopRequested,
    assignChapterTranslationStopRequested: (value) { _chapterTranslationStopRequested = value; },
    chapterTranslationStoppedOf: () => _chapterTranslationStopped,
    assignChapterTranslationStopped: (value) { _chapterTranslationStopped = value; },
    showChapterTranslationsOf: () => _showChapterTranslations,
    assignShowChapterTranslations: (value) { _showChapterTranslations = value; },
    decodeWidthFn: (BuildContext context) => _loader.decodeWidth(context),
    webtoonDecodeWidthFn: (BuildContext context) => _loader.webtoonDecodeWidth(context),
    fetchPageBytesFn: (PageImage p, int index, int width) => _measure.fetchPageBytes(p, index, width),
    pageFile: _pageFile,
    effectiveDirectionFn: (ReaderPrefs prefs) => _nav.effectiveDirection(prefs),
    slotAtFn: (int i) => _pageItems.slotAt(i),
    drawnLocallyFn: (PageImage page) => MangaReaderChrome.drawnLocally(page),
  );

  late final MangaReaderNavigation _nav = MangaReaderNavigation(
    contextOf: () => context,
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
    pageControllerOf: () => _pageController,
    verticalControllerOf: () => _verticalController,
    assignAnchorIndex: (value) { _anchorIndex = value; },
    assignCenterKey: (value) { _centerKey = value; },
    assignError: (value) { _error = value; },
    pagesOf: () => _pages,
    assignPages: (value) { _pages = value; },
    looksLikeWebtoonOf: () => _looksLikeWebtoon,
    assignLooksLikeWebtoon: (value) { _looksLikeWebtoon = value; },
    pageIndexOf: () => _pageIndex,
    assignPageIndex: (value) { _pageIndex = value; },
    chromeVisibleOf: () => _chromeVisible,
    assignChromeVisible: (value) { _chromeVisible = value; },
    lastScrollSaveMsOf: () => _lastScrollSaveMs,
    assignLastScrollSaveMs: (value) { _lastScrollSaveMs = value; },
    lastDoubleTapPosOf: () => _lastDoubleTapPos,
    zoomControllers: _zoomControllers,
    doubleTapZoomControllerOf: () => _doubleTapZoomController,
    animatedZoomTargetOf: () => _animatedZoomTarget,
    assignAnimatedZoomTarget: (value) { _animatedZoomTarget = value; },
    doubleTapZoomAnimationOf: () => _doubleTapZoomAnimation,
    assignDoubleTapZoomAnimation: (value) { _doubleTapZoomAnimation = value; },
    pagedPointerPositions: _pagedPointerPositions,
    assignPagedGestureStartPosition: (value) { _pagedGestureStartPosition = value; },
    assignPagedGestureController: (value) { _pagedGestureController = value; },
    assignPagedPinchStart: (value) { _pagedPinchStart = value; },
    assignPagedPanStart: (value) { _pagedPanStart = value; },
    assignPagedPinchActive: (value) { _pagedPinchActive = value; },
    pagedZoomedOf: () => _pagedZoomed,
    assignPagedZoomed: (value) { _pagedZoomed = value; },
    assignWScale: (value) { _wScale = value; },
    assignWOffset: (value) { _wOffset = value; },
    assignWZooming: (value) { _wZooming = value; },
    scrobbled: _scrobbled,
    seekingOf: () => _seeking,
    assignSeeking: (value) { _seeking = value; },
    nextIndexOf: () => _nextIndex,
    prevIndexOf: () => _prevIndex,
    loadFn: () => _loader.load(),
    preloadFn: (int index, List<PageImage> pages) => _loader.preload(index, pages),
    followChapterFn: (int stripIndex) => _loader.followChapter(stripIndex),
    visible: _visible,
    aspect: _aspect,
    assignChapterAspect: (value) { _chapterAspect = value; },
    assignMeasuredFirstPage: (value) { _measuredFirstPage = value; },
    assignWarmedNext: (value) { _warmedNext = value; },
    loaded: _loaded,
    anchorToPageFn: (int index) => _verticalBody.anchorToPage(index),
    setWebtoonTransformFn: (Matrix4 transform) => _verticalBody.setWebtoonTransform(transform),
    slotAtFn: (int i) => _pageItems.slotAt(i),
  );

  late final MangaReaderPagedBody _pagedBody = MangaReaderPagedBody(
    contextOf: () => context,
    setState: (fn) => setState(fn),
    autoScrollOf: () => _autoScroll,
    indexOf: () => _index,
    chaptersOf: () => _chapters,
    pageControllerOf: () => _pageController,
    loadingOf: () => _loading,
    errorOf: () => _error,
    pagesOf: () => _pages,
    stripReadyOf: () => _stripReady,
    pagedPointerPositions: _pagedPointerPositions,
    pagedViewportKey: _pagedViewportKey,
    pagedGestureStartPositionOf: () => _pagedGestureStartPosition,
    assignPagedGestureStartPosition: (value) { _pagedGestureStartPosition = value; },
    pagedGestureControllerOf: () => _pagedGestureController,
    assignPagedGestureController: (value) { _pagedGestureController = value; },
    pagedGestureViewportOf: () => _pagedGestureViewport,
    assignPagedGestureViewport: (value) { _pagedGestureViewport = value; },
    pagedGestureViewportOriginOf: () => _pagedGestureViewportOrigin,
    assignPagedGestureViewportOrigin: (value) { _pagedGestureViewportOrigin = value; },
    pagedPinchStartOf: () => _pagedPinchStart,
    assignPagedPinchStart: (value) { _pagedPinchStart = value; },
    pagedPanStartOf: () => _pagedPanStart,
    assignPagedPanStart: (value) { _pagedPanStart = value; },
    pagedPinchActiveOf: () => _pagedPinchActive,
    assignPagedPinchActive: (value) { _pagedPinchActive = value; },
    pagedZoomedOf: () => _pagedZoomed,
    assignPagedZoomed: (value) { _pagedZoomed = value; },
    lockPagedScrollOf: () => _lockPagedScroll,
    prevIndexOf: () => _prevIndex,
    afterStripOf: () => _afterStrip,
    onPageChangedFn: (int index) => _measure.onPageChanged(index),
    activeSpreadsFn: () => _nav.activeSpreads(),
    pageIndexOf: () => _pageIndex,
    spreadOfPageFn: (List<List<int>> spreads, int page) =>
        _nav.spreadOfPage(spreads, page),
    decodedSize: _decodedSize,
    crop: _crop,
    goToChapterFn: (int? newIndex) => _nav.goToChapter(newIndex),
    toggleChromeFn: () => _nav.toggleChrome(),
    effectiveDirectionFn: (ReaderPrefs prefs) => _nav.effectiveDirection(prefs),
    cancelDoubleTapZoomFn: ([TransformationController? ctrl]) => _nav.cancelDoubleTapZoom(ctrl),
    chapterLabelFn: (int? i) => _nav.chapterLabel(i),
    buildVerticalFn: (List<PageImage> pages) => _verticalBody.buildVertical(pages),
    pagedItemFn: (PageImage page, int index) => _pageItems.pagedItem(page, index),
    chapterEndFooterFn: (int chapterIdx) => _pageItems.chapterEndFooter(chapterIdx),
    buildErrorFn: () => _chrome.buildError(),
    buildMessageFn: (String text) => _chrome.buildMessage(text),
  );

  late final MangaReaderVerticalBody _verticalBody = MangaReaderVerticalBody(
    contextOf: () => context,
    mountedOf: () => mounted,
    setState: (fn) => setState(fn),
    verticalControllerOf: () => _verticalController,
    anchorIndexOf: () => _anchorIndex,
    assignAnchorIndex: (value) { _anchorIndex = value; },
    centerKeyOf: () => _centerKey,
    assignCenterKey: (value) { _centerKey = value; },
    assignStripReady: (value) { _stripReady = value; },
    stripReadyTimerOf: () => _stripReadyTimer,
    assignStripReadyTimer: (value) { _stripReadyTimer = value; },
    lastDoubleTapPosOf: () => _lastDoubleTapPos,
    assignLastDoubleTapPos: (value) { _lastDoubleTapPos = value; },
    zoomControllers: _zoomControllers,
    wScaleOf: () => _wScale,
    assignWScale: (value) { _wScale = value; },
    wOffsetOf: () => _wOffset,
    assignWOffset: (value) { _wOffset = value; },
    wZoomingOf: () => _wZooming,
    assignWZooming: (value) { _wZooming = value; },
    wStartScaleOf: () => _wStartScale,
    assignWStartScale: (value) { _wStartScale = value; },
    wStartFocalChildOf: () => _wStartFocalChild,
    assignWStartFocalChild: (value) { _wStartFocalChild = value; },
    visible: _visible,
    aspect: _aspect,
    loaded: _loaded,
    animateDoubleTapZoomFn: (Matrix4 begin, Matrix4 end, { TransformationController? controller, }) => _nav.animateDoubleTapZoom(begin, end, controller: controller),
    cancelDoubleTapZoomFn: ([TransformationController? ctrl]) => _nav.cancelDoubleTapZoom(ctrl),
    slotAtFn: (int i) => _pageItems.slotAt(i),
    verticalItemFn: (BuildContext context, PageImage page, int index) => _pageItems.verticalItem(context, page, index),
    chapterEndFooterFn: (int chapterIdx) => _pageItems.chapterEndFooter(chapterIdx),
  );

  late final MangaReaderPageItems _pageItems = MangaReaderPageItems(
    contextOf: () => context,
    indexOf: () => _index,
    chaptersOf: () => _chapters,
    pagesOf: () => _pages,
    slots: _slots,
    stripChapters: _stripChapters,
    tileDecoderOf: () => _tileDecoder,
    appendingOf: () => _appending,
    pageIndexOf: () => _pageIndex,
    translatedPages: _translatedPages,
    translationChapterIndexOf: () => _translationChapterIndex,
    showChapterTranslationsOf: () => _showChapterTranslations,
    assignLastDoubleTapPos: (value) { _lastDoubleTapPos = value; },
    zoomControllers: _zoomControllers,
    decodeWidthFn: (BuildContext context) => _loader.decodeWidth(context),
    webtoonDecodeWidthFn: (BuildContext context) => _loader.webtoonDecodeWidth(context),
    aspect: _aspect,
    pixelSize: _pixelSize,
    decodedSize: _decodedSize,
    pageFile: _pageFile,
    crop: _crop,
    chapterAspectOf: () => _chapterAspect,
    loaded: _loaded,
    goToChapterFn: (int? newIndex) => _nav.goToChapter(newIndex),
    effectiveFitFn: (ReaderPrefs prefs) => _nav.effectiveFit(prefs),
    dispatchTapFn: (Offset global) => _nav.dispatchTap(global),
    toggleZoomFn: (TransformationController ctrl) => _nav.toggleZoom(ctrl),
    chapterLabelFn: (int? i) => _nav.chapterLabel(i),
    onPagedItemPointerDownFn: (TransformationController controller, Size viewport, PointerDownEvent event,) => _pagedBody.onPagedItemPointerDown(controller, viewport, event),
    fitCroppedPageFn: (Widget image, WebUrl url, BoxFit fit) => _pagedBody.fitCroppedPage(image, url, fit),
    evictFarZoomControllersFn: (int current) => _verticalBody.evictFarZoomControllers(current),
    drawnLocallyFn: (PageImage page) => MangaReaderChrome.drawnLocally(page),
    pageProviderFn: (PageImage page, int width) => MangaReaderChrome.pageProvider(page, width),
    showPageActionsFn: (PageImage page) => _menu.showPageActions(page),
  );

  late final MangaReaderChrome _chrome = MangaReaderChrome(
    contextOf: () => context,
    mountedOf: () => mounted,
    setState: (fn) => setState(fn),
    widgetShowTitleOf: () => widget.showTitle,
    widgetShowIdOf: () => widget.showId,
    peekOf: () => widget.peek,
    widgetSourceIdOf: () => widget.sourceId,
    autoScrollOf: () => _autoScroll,
    menuButtonKey: _menuButtonKey,
    indexOf: () => _index,
    chaptersOf: () => _chapters,
    pageControllerOf: () => _pageController,
    verticalControllerOf: () => _verticalController,
    errorOf: () => _error,
    cloudflareUrlOf: () => _cloudflareUrl,
    solvingCloudflareOf: () => _solvingCloudflare,
    assignSolvingCloudflare: (value) { _solvingCloudflare = value; },
    pagesOf: () => _pages,
    pageIndexVN: _pageIndexVN,
    pageIndexOf: () => _pageIndex,
    translatedPages: _translatedPages,
    failedTranslationPages: _failedTranslationPages,
    translationChapterIndexOf: () => _translationChapterIndex,
    translationCompletedPagesOf: () => _translationCompletedPages,
    translationTotalPagesOf: () => _translationTotalPages,
    chapterTranslationRunningOf: () => _chapterTranslationRunning,
    chapterTranslationStopRequestedOf: () => _chapterTranslationStopRequested,
    chapterTranslationStoppedOf: () => _chapterTranslationStopped,
    showChapterTranslationsOf: () => _showChapterTranslations,
    assignShowChapterTranslations: (value) { _showChapterTranslations = value; },
    chromeVisibleOf: () => _chromeVisible,
    assignChromeVisible: (value) { _chromeVisible = value; },
    assignSeeking: (value) { _seeking = value; },
    chapterOf: () => _chapter,
    nextIndexOf: () => _nextIndex,
    prevIndexOf: () => _prevIndex,
    loadFn: () => _loader.load(),
    requestMangaTranslationStopFn: () => _translation.requestMangaTranslationStop(),
    onFloatingMangaTranslationTapFn: () => _translation.onFloatingMangaTranslationTap(),
    goToChapterFn: (int? newIndex) => _nav.goToChapter(newIndex),
    seekToPageFn: (int page) => _nav.seekToPage(page),
    commitSeekFn: (int page) => _nav.commitSeek(page),
    effectiveDirectionFn: (ReaderPrefs prefs) => _nav.effectiveDirection(prefs),
    slotAtFn: (int i) => _pageItems.slotAt(i),
    openReaderMenuFn: () => _menu.openReaderMenu(),
  );

  late final MangaReaderMenuActions _menu = MangaReaderMenuActions(
    contextOf: () => context,
    mountedOf: () => mounted,
    setState: (fn) => setState(fn),
    widgetShowIdOf: () => widget.showId,
    widgetShowTitleOf: () => widget.showTitle,
    widgetSourceIdOf: () => widget.sourceId,
    menuButtonKey: _menuButtonKey,
    pagesOf: () => _pages,
    pageIndexOf: () => _pageIndex,
    chapterOf: () => _chapter,
    openMangaTranslationSheetFn: () => _translation.openMangaTranslationSheet(),
    openSettingsSheetFn: () => _settingsSheet.openSettingsSheet(),
  );

  late final MangaReaderSettingsSheet _settingsSheet = MangaReaderSettingsSheet(
    contextOf: () => context,
    mountedOf: () => mounted,
    setState: (fn) => setState(fn),
    widgetShowIdOf: () => widget.showId,
    widgetSourceIdOf: () => widget.sourceId,
    pagesOf: () => _pages,
    pageIndexOf: () => _pageIndex,
    detectWebtoonFn: () => _loader.detectWebtoon(),
    preloadFn: (int index, List<PageImage> pages) => _loader.preload(index, pages),
    openMangaTranslationSheetFn: () => _translation.openMangaTranslationSheet(),
    syncControllersAfterDirectionChangeFn: () => _nav.syncControllersAfterDirectionChange(),
    syncVolumeKeysFn: () => _nav.syncVolumeKeys(),
    openAutoScrollSheetFn: () => _chrome.openAutoScrollSheet(),
    directionLabelFn: (String d) => _menu.directionLabel(d),
    fitLabelFn: (String f) => _menu.fitLabel(f),
    backgroundLabelFn: (String b) => _menu.backgroundLabel(b),
    filterLabelFn: (String f) => _menu.filterLabel(f),
    channelLabelFn: (String ch) => MangaReaderMenuActions.channelLabel(ch),
    channelValueFn: (int color, String ch) => MangaReaderMenuActions.channelValue(color, ch),
    channelSetFn: (int color, String ch, int v) => MangaReaderMenuActions.channelSet(color, ch, v),
    channelPillFn: (int value) => MangaReaderMenuActions.channelPill(value),
    systemBrightnessTagFn: (bool active, VoidCallback onTap) => _menu.systemBrightnessTag(active, onTap),
    applyReaderComfortFn: () => applyReaderComfort(),
  );
  @override
  void initState() {
    super.initState();
    _pageIndexVN.addListener(_translation.refreshTranslationForPageChanges);
    _index = widget.startIndex;
    _pageController = PageController();
    _doubleTapZoomController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 240),
    )..addListener(_nav.tickDoubleTapZoom);
    // Built here, NOT lazily: createTicker reads TickerMode off the
    // context, and a `late final` initialiser would run that on first
    // access — which, if auto-scroll was never used, is dispose(), where
    // the element is already deactivated and the lookup throws.
    _autoScroll = ReaderAutoScroll(vsync: this);
    // keepScrollOffset:false — the strip's position is OURS to set, via the
    // anchor. Left on (the default), Flutter stashes the offset in
    // PageStorage under the list's key and restores it when the strip is
    // rebuilt for the next chapter — so tapping "next" opened the new chapter
    // at the old one's offset, i.e. at the bottom, showing its end-of-chapter
    // card over a screen of pages that hadn't loaded.
    _pageQueue = ReaderPageQueue(
      fetch: (key) async =>
          await (_queueTasks.remove(key)?.call() ?? Future.value()),
    );
    _pageFiles = widget.pageFileCache ?? PageFileCache();
    _tileDecoder = TileDecoder();
    _verticalController = ScrollController(keepScrollOffset: false)
      ..addListener(_nav.onVerticalScroll);
    // Wakelock/brightness/orientation — see ReaderComfortMixin. Best-effort:
    // a plugin-channel failure (e.g. an unusual device, or — in widget tests
    // — no host handler at all) must not crash the reader; the mixin itself
    // swallows that.
    applyReaderComfort();
    _nav.syncVolumeKeys();
    // A manga page dwarfs the covers the app-wide 80MB budget was sized for;
    // measured mid-scroll the cache sat pinned at 79.4/80MB, evicting a page
    // for every page it took in. Raised for as long as a chapter is open.
    unawaited(ReaderImageBudget.acquire());
    // One-way loop: the highlight travels down the page and starts again.
    // reverse:true would walk it back up, which reads as a glitch.
    _loader.load();
    _loader.maybeResolveChapters();
  }

  @override
  void dispose() {
    // Same ordering as NovelReaderScreen: capture the final position before
    // any controller it depends on is disposed. Paged mode's _pageIndex is
    // already current (set on every settled onPageChanged); vertical mode's
    // is only updated on scroll events, so re-derive it from the live
    // ScrollController one last time before that controller goes away.
    ReaderImageBudget.release(); // hands the page bitmaps back to the OS
    _pageIndexVN.removeListener(_translation.refreshTranslationForPageChanges);
    _translation.invalidateMangaTranslationRequests();
    _nav.captureFinalVerticalIndex();
    _nav.flushProgress(); // reader close: don't lose the last-read position
    _autoScroll.dispose();
    VolumeKeys.disable(); // give the volume rocker back
    restoreReaderComfort();
    _pageQueue.dispose();
    unawaited(_tileDecoder.dispose());
    _stripReadyTimer?.cancel();
    _aspectFlush?.cancel();
    _verticalController.removeListener(_nav.onVerticalScroll);
    _verticalController.dispose();
    _pageController.dispose();
    _doubleTapZoomController
      ..removeListener(_nav.tickDoubleTapZoom)
      ..dispose();
    for (final c in _zoomControllers.values) {
      c.dispose();
    }
    _pageIndexVN.dispose();
    _scrollTickVN.dispose();
    super.dispose();
  }

  Episode get _chapter => _chapters[_index];

  /// Where next/prev actually go. A multi-group source lists every group's
  /// release in one flat list, so stepping by row lands on the SAME chapter
  /// from another group — see [adjacentChapterIndex].
  int? get _nextIndex => adjacentChapterIndex(_chapters, _index, step: 1);
  int? get _prevIndex => adjacentChapterIndex(_chapters, _index, step: -1);

  /// The chapter after everything currently in the strip — what an overscroll
  /// at the bottom should reach for.
  int? get _afterStrip => _stripChapters.isEmpty
      ? _nextIndex
      : adjacentChapterIndex(_chapters, _stripChapters.last, step: 1);


  Timer? _aspectFlush;


  /// index -> how much of that page is on screen, for the pages currently
  /// built. The webtoon page number used to be `pixels / maxExtent`, which
  /// assumes every page is the same height; they are not, so the counter
  /// stuck, jumped and skipped numbers and you could not tell whether you
  /// were reading in order. This is what is actually in front of you.
  final Map<int, double> _visible = {};

  /// Height/width of pages we've laid out, so a page that has been seen once
  /// reserves its real height on the way back. Keyed by index rather than url
  /// because the same url can legitimately repeat within a chapter.
  /// Measured page shapes, keyed by the page's URL — NOT by its index.
  ///
  /// Index keys were a bug: page 5 of this chapter and page 5 of the next one
  /// shared a key, so the map had to be thrown away on every chapter change
  /// and each chapter re-learned every height from scratch. Keyed by URL it
  /// can simply be kept, so a chapter you come back to reserves the right
  /// space on the first frame and nothing shifts as the images arrive.
  final Map<String, double> _aspect = {};

  /// True pixel size, for pages that may be tiled. [_aspect] keeps only the
  /// ratio, but a tile crop is addressed in the file's own pixels.
  final Map<String, Size> _pixelSize = {};
  final Map<String, Size> _decodedSize = {};
  final Set<String> _cropChecked = {};

  /// The on-disk file backing a page, once [PageFileCache] has one. Tiling
  /// needs a file descriptor; most pages do not start with one.
  final Map<String, String> _pageFile = {};

  /// The part of a page that is actually artwork, as fractions of the whole,
  /// for pages whose flat margins are being trimmed. Empty when "crop borders"
  /// is off, and empty for any page we could not inspect.
  ///
  /// Kept beside [_aspect] because the two must agree: the height reserved for
  /// a page is derived from the CROPPED shape, so that trimming a margin makes
  /// the page shorter rather than leaving the same hole with the art moved up
  /// inside it.
  final Map<String, ({double x, double y, double w, double h})> _crop = {};

  /// The first page's real decoded aspect, used for every page not yet seen.
  /// Measured in [_loader.detectWebtoon] from the decoded image — NOT from the laid
  /// out widget, which before an image arrives is the placeholder, whose
  /// height came from this value in the first place.
  double? _chapterAspect;

  /// One first-page resolve per chapter, whatever the auto-webtoon pref says.
  bool _measuredFirstPage = false;

  /// Set once the next chapter's page list has been asked for, so reading
  /// back and forth across the threshold doesn't re-request it. Cleared on
  /// every chapter change.
  bool _warmedNext = false;

  /// Pages whose image has actually drawn. A page still showing its
  /// placeholder has NOT been read, however far past it the list has scrolled.
  final Set<int> _loaded = {};


  @override
  Widget build(BuildContext context) {
    final prefs = sl<ReaderPrefs>();
    final pageTotal = _nav.activeSpreads()?.length ?? _pages?.length ?? 0;
    return Scaffold(
      backgroundColor: readerBgColor(prefs.mangaBackground),
      // StackFit.expand: every child is Positioned (or shrink when the
      // chrome is hidden), so a loose Stack collapses to 0x0 under the
      // Scaffold's loose body constraints and the pages never lay out.
      body: Stack(
        fit: StackFit.expand,
        children: [
          Positioned.fill(
            child: NotificationListener<ScrollNotification>(
              // ScrollUpdate covers drags, flings and programmatic moves
              // in both modes. Bubbles up from the deep PageView/ListView
              // — returning false so nothing else is affected.
              onNotification: (n) {
                if (n is ScrollUpdateNotification) _scrollTickVN.value++;
                return false;
              },
              child: _pagedBody.buildBody(prefs),
            ),
          ),
          // Both bars stay in the tree at all times now (an AnimatedOpacity
          // fade instead of the old conditional if (_chromeVisible) build) so
          // the fade can actually animate — see the IgnorePointer below for
          // why that doesn't let a hidden bar eat page taps.
          _chrome.buildTapZoneOverlay(),
          _chrome.buildTopBar(),
          _chrome.buildBottomBar(),
          // Mihon-style page pill ("08/26"): pops up on every page turn in
          // both modes and fades 1.5s after the last one. Hidden while the
          // chrome (which carries its own counter) is up.
          if (prefs.showPageNumber)
            MangaScrollPagePill(
              key: const ValueKey('reader-scroll-page-number'),
              pageIndex: _pageIndexVN,
              activity: _scrollTickVN,
              total: pageTotal,
              visible: !_chromeVisible,
            ),
          if (_showFloatingMangaTranslation &&
              _pages != null &&
              _pages!.isNotEmpty)
            _chrome.buildFloatingMangaTranslationControl(),
          if (prefs.autoScrollButton)
            ReaderAutoScrollButton(
              autoScroll: _autoScroll,
              onTap: _chrome.openAutoScrollSheet,
              initialX: prefs.autoScrollButtonX,
              initialY: prefs.autoScrollButtonY,
              onMoved: prefs.setAutoScrollButtonPos,
            ),
        ],
      ),
    );
  }


}


