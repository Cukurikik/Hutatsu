// Chapter/page loading and preloading for the manga reader
// Extracted from manga_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/reading/reader_page_queue.dart';
import '../../core/di/injector.dart';
import '../../core/error/exceptions.dart';
import '../../core/models/episode.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/reading/chapter_nav.dart';
import '../../core/reading/manga_translation/manga_page_translation_models.dart';
import '../../core/models/page_content.dart';
import '../../core/reading/read_store.dart';
import '../../core/reading/reader_prefs.dart';
import '../../core/reading/reader_settings.dart';
import '../../core/repository/source_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'manga_reader_models.dart';


/// Chapter/page loading and preloading for the manga reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class MangaReaderPageLoader {
  MangaReaderPageLoader({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.widgetResolveChaptersOf,
    required this.widgetShowIdOf,
    required this.widgetSourceIdOf,
    required this.indexOf,
    required this.assignIndex,
    required this.chaptersOf,
    required this.assignChapters,
    required this.pageControllerOf,
    required this.assignLoading,
    required this.assignError,
    required this.assignCloudflareUrl,
    required this.pagesOf,
    required this.assignPages,
    required List<MangaPageSlot> slots,
    required List<int> stripChapters,
    required this.pageQueueOf,
    required Map<String, Future<void> Function()> queueTasks,
    required this.appendingOf,
    required this.assignAppending,
    required this.looksLikeWebtoonOf,
    required this.assignLooksLikeWebtoon,
    required this.webtoonAspectOf,
    required this.assignPageIndex,
    required Map<String, MangaPageTranslationResult> translatedPages,
    required Map<String, MangaTranslationPage> failedTranslationPages,
    required this.assignTranslationChapterIndex,
    required this.assignTranslationSourceLanguage,
    required this.assignTranslationTargetLanguage,
    required this.assignTranslationEngine,
    required this.assignTranslationOnlineProvider,
    required this.assignTranslationCompletedPages,
    required this.assignTranslationTotalPages,
    required this.assignChapterTranslationRunning,
    required this.assignChapterTranslationStopRequested,
    required this.assignChapterTranslationStopped,
    required this.assignShowChapterTranslations,
    required this.animatedZoomTargetOf,
    required this.doubleTapZoomAnimationOf,
    required this.wScaleOf,
    required this.wZoomingOf,
    required this.chapterOf,
    required this.nextIndexOf,
    required this.fetchPageBytesFn,
    required this.invalidateMangaTranslationRequestsFn,
    required this.activeSpreadsFn,
    required this.spreadOfPageFn,
    required this.assignChapterAspect,
    required this.measuredFirstPageOf,
    required this.assignMeasuredFirstPage,
    required this.warmedNextOf,
    required this.assignWarmedNext,
    required this.effectiveDirectionFn,
    required this.effectiveFitFn,
    required this.syncControllersAfterDirectionChangeFn,
    required this.armStripReadyFn,
    required this.anchorToPageFn,
    required this.slotAtFn,
    required this.pageProviderFn
  }) : _slots = slots, _stripChapters = stripChapters, _queueTasks = queueTasks, _translatedPages = translatedPages, _failedTranslationPages = failedTranslationPages;

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final bool Function() widgetResolveChaptersOf;
  bool get widgetResolveChapters => widgetResolveChaptersOf();
  final ShowId Function() widgetShowIdOf;
  ShowId get widgetShowId => widgetShowIdOf();
  final SourceId Function() widgetSourceIdOf;
  SourceId get widgetSourceId => widgetSourceIdOf();
  final int Function() indexOf;
  int get _index => indexOf();
  final void Function(int) assignIndex;
  set _index(int value) => assignIndex(value);
  final List<Episode> Function() chaptersOf;
  List<Episode> get _chapters => chaptersOf();
  final void Function(List<Episode>) assignChapters;
  set _chapters(List<Episode> value) => assignChapters(value);
  final PageController Function() pageControllerOf;
  PageController get _pageController => pageControllerOf();
  final void Function(bool) assignLoading;
  set _loading(bool value) => assignLoading(value);
  final void Function(String?) assignError;
  set _error(String? value) => assignError(value);
  final void Function(CloudflareUrl?) assignCloudflareUrl;
  set _cloudflareUrl(CloudflareUrl? value) => assignCloudflareUrl(value);
  final List<PageImage>? Function() pagesOf;
  List<PageImage>? get _pages => pagesOf();
  final void Function(List<PageImage>?) assignPages;
  set _pages(List<PageImage>? value) => assignPages(value);
  final List<MangaPageSlot> _slots;
  final List<int> _stripChapters;
  final ReaderPageQueue Function() pageQueueOf;
  ReaderPageQueue get _pageQueue => pageQueueOf();
  final Map<String, Future<void> Function()> _queueTasks;
  final bool Function() appendingOf;
  bool get _appending => appendingOf();
  final void Function(bool) assignAppending;
  set _appending(bool value) => assignAppending(value);
  final bool? Function() looksLikeWebtoonOf;
  bool? get _looksLikeWebtoon => looksLikeWebtoonOf();
  final void Function(bool?) assignLooksLikeWebtoon;
  set _looksLikeWebtoon(bool? value) => assignLooksLikeWebtoon(value);
  final double Function() webtoonAspectOf;
  double get _webtoonAspect => webtoonAspectOf();
  final void Function(int) assignPageIndex;
  set _pageIndex(int value) => assignPageIndex(value);
  final Map<String, MangaPageTranslationResult> _translatedPages;
  final Map<String, MangaTranslationPage> _failedTranslationPages;
  final void Function(int?) assignTranslationChapterIndex;
  set _translationChapterIndex(int? value) => assignTranslationChapterIndex(value);
  final void Function(String?) assignTranslationSourceLanguage;
  set _translationSourceLanguage(String? value) => assignTranslationSourceLanguage(value);
  final void Function(String?) assignTranslationTargetLanguage;
  set _translationTargetLanguage(String? value) => assignTranslationTargetLanguage(value);
  final void Function(MangaTranslationEngine?) assignTranslationEngine;
  set _translationEngine(MangaTranslationEngine? value) => assignTranslationEngine(value);
  final void Function(MangaOnlineTranslationProvider?) assignTranslationOnlineProvider;
  set _translationOnlineProvider(MangaOnlineTranslationProvider? value) => assignTranslationOnlineProvider(value);
  final void Function(int) assignTranslationCompletedPages;
  set _translationCompletedPages(int value) => assignTranslationCompletedPages(value);
  final void Function(int) assignTranslationTotalPages;
  set _translationTotalPages(int value) => assignTranslationTotalPages(value);
  final void Function(bool) assignChapterTranslationRunning;
  set _chapterTranslationRunning(bool value) => assignChapterTranslationRunning(value);
  final void Function(bool) assignChapterTranslationStopRequested;
  set _chapterTranslationStopRequested(bool value) => assignChapterTranslationStopRequested(value);
  final void Function(bool) assignChapterTranslationStopped;
  set _chapterTranslationStopped(bool value) => assignChapterTranslationStopped(value);
  final void Function(bool) assignShowChapterTranslations;
  set _showChapterTranslations(bool value) => assignShowChapterTranslations(value);
  final TransformationController? Function() animatedZoomTargetOf;
  TransformationController? get _animatedZoomTarget => animatedZoomTargetOf();
  final Animation<Matrix4>? Function() doubleTapZoomAnimationOf;
  Animation<Matrix4>? get _doubleTapZoomAnimation => doubleTapZoomAnimationOf();
  final double Function() wScaleOf;
  double get _wScale => wScaleOf();
  final bool Function() wZoomingOf;
  bool get _wZooming => wZoomingOf();
  final Episode Function() chapterOf;
  Episode get _chapter => chapterOf();
  final int? Function() nextIndexOf;
  int? get _nextIndex => nextIndexOf();
  final Future<void> Function(PageImage p, int index, int width) fetchPageBytesFn;
  Future<void> _fetchPageBytes(PageImage p, int index, int width) => fetchPageBytesFn(p, index, width);
  final void Function() invalidateMangaTranslationRequestsFn;
  void _invalidateMangaTranslationRequests() => invalidateMangaTranslationRequestsFn();
  final List<List<int>>? Function() activeSpreadsFn;
  List<List<int>>? _activeSpreads() => activeSpreadsFn();
  final int Function(List<List<int>> spreads, int page) spreadOfPageFn;
  int _spreadOfPage(List<List<int>> spreads, int page) => spreadOfPageFn(spreads, page);
  final void Function(double?) assignChapterAspect;
  set _chapterAspect(double? value) => assignChapterAspect(value);
  final bool Function() measuredFirstPageOf;
  bool get _measuredFirstPage => measuredFirstPageOf();
  final void Function(bool) assignMeasuredFirstPage;
  set _measuredFirstPage(bool value) => assignMeasuredFirstPage(value);
  final bool Function() warmedNextOf;
  bool get _warmedNext => warmedNextOf();
  final void Function(bool) assignWarmedNext;
  set _warmedNext(bool value) => assignWarmedNext(value);
  final String Function(ReaderPrefs prefs) effectiveDirectionFn;
  String _effectiveDirection(ReaderPrefs prefs) => effectiveDirectionFn(prefs);
  final String Function(ReaderPrefs prefs) effectiveFitFn;
  String _effectiveFit(ReaderPrefs prefs) => effectiveFitFn(prefs);
  final void Function() syncControllersAfterDirectionChangeFn;
  void _syncControllersAfterDirectionChange() => syncControllersAfterDirectionChangeFn();
  final void Function() armStripReadyFn;
  void _armStripReady() => armStripReadyFn();
  final void Function(int index) anchorToPageFn;
  void _anchorToPage(int index) => anchorToPageFn(index);
  final MangaPageSlot? Function(int i) slotAtFn;
  MangaPageSlot? _slotAt(int i) => slotAtFn(i);
  final ImageProvider Function(PageImage page, int width) pageProviderFn;
  ImageProvider _pageProvider(PageImage page, int width) => pageProviderFn(page, width);

  /// Background upgrade for a Continue Reading resume: opened with just the
  /// one already-read chapter, this fetches the show's real chapter list
  /// (same repo call the Detail screen uses) and — once it lands — widens
  /// `_chapters` and corrects `_index` to the same chapter's new position,
  /// so prev/next light up without disturbing whatever's already on screen.
  /// Never touches `load()`/scroll/page state itself. Silent no-op on any
  /// failure, an empty/single-chapter result, or a chapter that can't be
  /// found in the fetched list — the single chapter stays a perfectly usable
  /// reader on its own.
  Future<void> maybeResolveChapters() async {
    if (!widgetResolveChapters || _chapters.length > 1) return;
    final current = _chapter;
    try {
      final fetched = await sl<SourceRepository>().episodes(
        WebUrl(widgetShowId),
        sourceId: widgetSourceId,
      );
      if (!mounted || fetched.length <= 1) return;
      var newIndex = fetched.indexWhere((c) => c.url == current.url);
      if (newIndex < 0) {
        newIndex = fetched.indexWhere((c) => c.id == current.id);
      }
      if (newIndex < 0) return;
      setState(() {
        _chapters = fetched;
        _index = newIndex;
      });
    } catch (_) {
      // Keep the single chapter — no error UI, no regression.
    }
  }

  Future<void> load() async {
    _invalidateMangaTranslationRequests();
    _translatedPages.clear();
    _failedTranslationPages.clear();
    _translationChapterIndex = null;
    _translationSourceLanguage = null;
    _translationTargetLanguage = null;
    _translationEngine = null;
    _translationOnlineProvider = null;
    _translationCompletedPages = 0;
    _translationTotalPages = 0;
    _chapterTranslationRunning = false;
    _chapterTranslationStopRequested = false;
    _chapterTranslationStopped = false;
    _showChapterTranslations = true;
    setState(() {
      _loading = true;
      _error = null;
      _cloudflareUrl = null;
    });
    try {
      final pages = await fetchPages();
      if (!mounted) return;
      final saved = sl<ReadStore>().get(
        widgetSourceId,
        widgetShowId,
        ChapterId(_chapter.id),
      );
      var start = clampPageIndex(saved?.pos ?? 0, pages.length);
      // Reopening a chapter you read to the end used to drop you straight onto
      // the end-of-chapter card, because that IS the saved position and the
      // card rides inside the last page. Useless place to land: nothing above
      // it you haven't read, nothing below it but a button.
      //
      // Vertical only. The card lives in the webtoon strip, so in paged mode
      // the last page is just a page and resuming onto it is exactly right.
      if (start == pages.length - 1 &&
          pages.length > 1 &&
          _effectiveDirection(sl<ReaderPrefs>()) == 'vertical') {
        start = 0;
      }
      setState(() {
        _pages = pages;
        _slots
          ..clear()
          ..addAll([
            for (var i = 0; i < pages.length; i++)
              MangaPageSlot(_index, i, pages.length),
          ]);
        _stripChapters
          ..clear()
          ..add(_index);
        _pageIndex = start;
        _loading = false;
      });
      _armStripReady();
      preload(start, pages);
      restoreControllerPositions(start, pages.length);
      detectWebtoon();
    } on CloudflareRequiredException catch (error) {
      if (!mounted) return;
      setState(() {
        _error = kChapterLoadFailedMessage;
        if (widgetSourceId.startsWith('mg:')) {
          _cloudflareUrl = CloudflareUrl(error.url);
        }
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = kChapterLoadFailedMessage;
        _loading = false;
      });
    }
  }

  /// The chapter's pages, retrying once before giving up.
  ///
  /// The failure this recovers from is transient — a source hiccup, a dropped
  /// request — and opening the same chapter a second time is what worked every
  /// time this was hit by hand. Showing a Retry button for something the app
  /// can do itself just moves the problem onto the reader.
  ///
  /// Deliberately different from Mihon and the other readers, which show the
  /// button and leave it there. The cost is one extra request against a source
  /// that is genuinely down; the gain is that the common case fixes itself.
  ///
  /// A Cloudflare challenge is NOT retried: it needs a person to solve it, and
  /// asking again immediately only wastes their time.
  Future<List<PageImage>> fetchPages() async {
    for (var attempt = 1; attempt <= mangaLoadAttempts; attempt++) {
      try {
        final pages = await sl<SourceRepository>().pages(
          ChapterUrl(_chapter.url),
          sourceId: widgetSourceId,
        );
        if (pages.isNotEmpty || attempt == mangaLoadAttempts) return pages;
        // An empty list from a chapter that plainly has pages is the same
        // transient failure wearing a different hat — worth one more go.
      } on CloudflareRequiredException {
        rethrow;
      } catch (_) {
        if (attempt == mangaLoadAttempts) rethrow;
      }
      if (!mounted) return const [];
      await Future<void>.delayed(mangaRetryDelay);
      if (!mounted) return const [];
    }
    // Unreachable: the last attempt either returns or rethrows.
    return const [];
  }

  /// Jumps whichever controller is actually mounted (paged xor vertical) to
  /// [start] once the freshly-loaded chapter has laid out. No-op for a
  /// never-read chapter (start == 0, both jumps are then harmless no-ops).
  void restoreControllerPositions(int start, int pageCount) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_pageController.hasClients) {
        // In double-page mode the PageView is indexed by spread, so map the
        // real page we're resuming to onto its spread before jumping.
        final spreads = _activeSpreads();
        _pageController.jumpToPage(
          spreads == null ? start : _spreadOfPage(spreads, start),
        );
      }
      if (pageCount > 1) _anchorToPage(start);
    });
  }

  /// Reads the first page's real decoded size to work out whether the chapter
  /// is one long strip (manhwa) rather than comic pages — paged mode shows a
  /// strip as sideways slices, which is unreadable. Deliberately off the build
  /// path: [_effectiveDirection] runs on every build and only reads the result.
  ///
  /// The provider is the same bounded one the page widgets use, so this reads
  /// the page the reader is already decoding instead of fetching a second,
  /// full-size copy. A page that never resolves leaves the flag null and the
  /// reader keeps whatever direction was asked for.
  void detectWebtoon() {
    final pages = _pages;
    if (pages == null || pages.isEmpty) return;
    if (_measuredFirstPage) return; // one resolve per chapter
    // The measurement is taken even with auto-webtoon off. It is the only
    // honest page shape available before anything renders, and the whole list
    // is sized from it — a chapter of unloaded pages reserving a guess is how
    // the list ends up half its real length. Only the DIRECTION decision below
    // is gated on the pref.
    _measuredFirstPage = true;
    final first = pages.first;
    final width = decodeWidth(contextOf());
    final stream = _pageProvider(
      first,
      width,
    ).resolve(ImageConfiguration.empty);
    late ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      stream.removeListener(listener);
      final aspect = info.image.height / info.image.width;
      final tall = aspect >= _webtoonAspect;
      info.dispose(); // only the size was wanted, not a retained decode
      if (!mounted) return;
      // Every page not yet seen reserves this. A webtoon slice runs 3x its
      // width or more, against the 1.45 a print page sits at — reserving the
      // wrong one shortens the list by half, and a fast scroll then reaches a
      // "bottom" that is nowhere near the end of the chapter.
      setState(() => _chapterAspect = aspect);
      if (_looksLikeWebtoon == tall) return;
      // The measurement is recorded even with auto-webtoon off:
      // effectiveDirection already gates on the pref, and
      // _measuredFirstPage blocks re-detection, so skipping the
      // record here made the settings toggle dead for the rest
      // of the chapter when it was switched on mid-read.
      setState(() => _looksLikeWebtoon = tall);
      if (!sl<ReaderPrefs>().autoWebtoon) return;
      // Vertical and paged run off different controllers, so flipping here
      // would otherwise drop the reader back at the top of the chapter.
      _syncControllersAfterDirectionChange();
    }, onError: (_, _) => stream.removeListener(listener));
    stream.addListener(listener);
  }

  /// Decode width for the current device — see `readerDecodeWidth`'s doc.
  /// Computed from `context` rather than cached: it's cheap, and re-reading
  /// it picks up an orientation/window change for free.
  int decodeWidth(BuildContext context) {
    final mq = MediaQuery.of(context);
    return readerDecodeWidth((mq.size.width * mq.devicePixelRatio).round());
  }

  /// Decode width for a page in the WEBTOON strip — see [webtoonZoomHeadroom].
  ///
  /// Tracks the live pinch, so an un-zoomed strip keeps a dozen cheap pages
  /// resident and a zoomed one re-resolves the pages on screen at the
  /// resolution actually being displayed. Settling on [_wScale] AFTER the
  /// gesture ends is deliberate: re-decoding mid-pinch would fight the
  /// gesture for the same frames.
  int webtoonDecodeWidth(BuildContext context) {
    final mq = MediaQuery.of(context);
    final device =
        (webtoonStripWidth(mq.size.width) * mq.devicePixelRatio).round();
    final animating =
        _doubleTapZoomAnimation != null && _animatedZoomTarget == null;
    return readerDecodeWidth(
      device,
      zoomHeadroom: webtoonZoomHeadroom(_wZooming || animating ? 1.0 : _wScale),
    );
  }

  void preload(int index, List<PageImage> pages) {
    // The SAME width the list will ask for, or the page is fetched and decoded
    // twice under two different cache keys — paying double and warming neither.
    // Keyed off the direction actually being rendered, not the auto-webtoon
    // guess: an explicit 'vertical' override renders the strip too.
    final width = _effectiveDirection(sl<ReaderPrefs>()) == 'vertical'
        ? webtoonDecodeWidth(contextOf())
        : decodeWidth(contextOf());
    final window = [
      if (index >= 0 && index < pages.length) index,
      ...preloadWindow(
        index,
        pages.length,
        count: sl<ReaderPrefs>().preloadCount,
      ),
    ];

    // Through the queue, one at a time, nearest first — NOT all at once.
    //
    // Firing the whole window in parallel let the network decide what arrived
    // first, so pages appeared in a scatter rather than top to bottom, and on
    // a rate-limited source (measured at 8-19s per request) the page actually
    // on screen could finish LAST, behind four nobody had reached yet.
    //
    // The visible page goes in at [PagePriority.current] so it always wins;
    // the rest queue behind it in reading order. Anything still waiting that
    // the reader has since scrolled away from is dropped.
    final prefs = sl<ReaderPrefs>();
    final inspect =
        prefs.cropBorders ||
        const {'smart', 'height', 'original'}.contains(_effectiveFit(prefs));
    String queueKey(PageImage page) =>
        inspect ? 'inspect:${prefs.cropBorders}:$width:${page.url}' : page.url;
    final keep = <String>{for (final i in window) queueKey(pages[i])};
    _pageQueue.keepOnly(keep);
    for (final i in window) {
      final p = pages[i];
      // add starts the worker synchronously, so its task must already exist.
      final key = queueKey(p);
      _queueTasks[key] = () => _fetchPageBytes(p, i, width);
      _pageQueue.add(
        key,
        i == index ? PagePriority.current : PagePriority.adjacent,
      );
    }
    warmNextChapter(index, pages.length);
    // Within a couple of pages of the strip's end — pull the next chapter on.
    if (sl<ReaderPrefs>().overscrollChapter && index >= pages.length - 2) {
      unawaited(appendNextChapter());
    }
  }

  /// Moves [_index] onto the chapter the reader has actually scrolled into.
  ///
  /// Without this, reading on past a chapter boundary leaves the reader still
  /// "in" the old chapter: next/prev would skip one, the chapter sheet would
  /// highlight the wrong row, and the comfort of continuous scrolling would
  /// come with a reader that had lost track of where you are.
  void followChapter(int stripIndex) {
    final c = _slotAt(stripIndex)?.chapterIdx;
    if (c == null || c == _index || c < 0 || c >= _chapters.length) return;
    setState(() => _index = c);
    _warmedNext = false; // the next chapter to warm is a different one now
  }

  /// Pulls the next chapter onto the END of the strip, so reading past the
  /// last page of one chapter just carries on into the next.
  ///
  /// This is what replaces the chapter change for anyone who simply keeps
  /// scrolling: nothing is torn down, there is no loading screen, the anchor
  /// does not move, and the pages are already below you by the time you reach
  /// them. Tapping "next chapter" still does a real [_goToChapter] — that is a
  /// deliberate jump, and rebuilding for it is correct.
  ///
  /// Appending only ever adds BELOW the reading position, which is the one
  /// direction that cannot move what you are looking at.
  Future<void> appendNextChapter() async {
    if (_appending || !mounted) return;
    final pages = _pages;
    if (pages == null || pages.isEmpty || _stripChapters.isEmpty) return;
    final after = adjacentChapterIndex(_chapters, _stripChapters.last, step: 1);
    if (after == null || _stripChapters.contains(after)) return;

    // Drives the spinner on the end card, so it has to rebuild.
    setState(() => _appending = true);
    try {
      final next = await sl<SourceRepository>().pages(
        ChapterUrl(_chapters[after].url),
        sourceId: widgetSourceId,
      );
      if (!mounted || next.isEmpty) return;
      // The strip may have been rebuilt underneath us — a chapter jump, a
      // reload — while the request was in the air. Identity is the check: a
      // rebuild always assigns a NEW list.
      if (!identical(_pages, pages) || _stripChapters.contains(after)) return;
      setState(() {
        _pages = [...pages, ...next];
        for (var i = 0; i < next.length; i++) {
          _slots.add(MangaPageSlot(after, i, next.length));
        }
        _stripChapters.add(after);
        // Everything added sits BELOW the reading position, so the anchor and
        // the scroll offset are untouched — no compensation needed.
      });
    } catch (_) {
      // A chapter that will not load is not an error here — you simply reach
      // the end card, which still offers the explicit jump.
    } finally {
      if (mounted) {
        setState(() => _appending = false);
      } else {
        _appending = false;
      }
    }
  }

  /// Fetches the NEXT chapter's page list once you're most of the way through
  /// this one, so tapping through opens on pages instead of a spinner.
  ///
  /// Two thirds in, not on the last page: by the time the footer is on screen
  /// the tap is already coming, and the request needs a head start to be worth
  /// making. One request per chapter read, and only for someone who has
  /// actually read most of it — so it never costs anything for a chapter that
  /// was opened and abandoned.
  void warmNextChapter(int index, int pageCount) {
    if (_warmedNext || pageCount < 3) return;
    // Speculative fetch: incognito never warms (the request itself
    // is the trace), and an identity that has not loaded warms
    // nothing. No age gate: every loaded profile may warm. Not
    // marking _warmedNext, so flipping incognito off later in the
    // chapter can still warm.
    if (IncognitoMode.on) return;
    if (sl.isRegistered<ViewerProfileStore>()) {
      final store = sl<ViewerProfileStore>();
      if (!store.isLoadedForCurrentUser) {
        return;
      }
    }
    // Late on purpose. Sources rate-limit, and this request queues behind the
    // SAME limiter the current chapter's page images are waiting on — warming
    // early bought a faster chapter change at the cost of slower pages in the
    // chapter being read, which is the wrong trade.
    if (index < pageCount - 2) return;
    final next = _nextIndex;
    if (next == null) return;
    _warmedNext = true;
    unawaited(
      sl<SourceRepository>().warmPages(
        ChapterUrl(_chapters[next].url),
        sourceId: widgetSourceId,
      ),
    );
  }
}
