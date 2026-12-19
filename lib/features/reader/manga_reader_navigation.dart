// Scroll tracking, progress, chapter navigation, tap zones and zoom for the manga reader
// Extracted from manga_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:async';
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/reading/chapter_nav.dart';
import '../../core/models/page_content.dart';
import '../../core/models/provider_info.dart';
import '../../core/reading/read_history.dart';
import '../../core/reading/read_store.dart';
import '../../core/state/session_snapshot.dart';
import '../../core/reading/reader_overrides.dart';
import '../../core/reading/reader_prefs.dart';
import '../../core/reading/tap_zones.dart';
import '../../core/reading/reader_settings.dart';
import '../../core/reading/volume_keys.dart';
import '../../core/tracker/tracker.dart';
import '../../core/tracker/tracker_hub.dart';
import 'reader_auto_scroll.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'manga_reader_models.dart';


/// Scroll tracking, progress, chapter navigation, tap zones and zoom for the manga reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class MangaReaderNavigation {
  MangaReaderNavigation({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.widgetCoverOf,
    required this.widgetMalIdOf,
    required this.widgetPeekOf,
    required this.widgetShowIdOf,
    required this.widgetShowTitleOf,
    required this.widgetShowUrlOf,
    required this.widgetSourceIdOf,
    required this.autoScrollOf,
    required this.indexOf,
    required this.assignIndex,
    required this.chaptersOf,
    required this.pageControllerOf,
    required this.verticalControllerOf,
    required this.assignAnchorIndex,
    required this.assignCenterKey,
    required this.assignError,
    required this.pagesOf,
    required this.assignPages,
    required this.looksLikeWebtoonOf,
    required this.assignLooksLikeWebtoon,
    required this.pageIndexOf,
    required this.assignPageIndex,
    required this.chromeVisibleOf,
    required this.assignChromeVisible,
    required this.lastScrollSaveMsOf,
    required this.assignLastScrollSaveMs,
    required this.lastDoubleTapPosOf,
    required Map<int, TransformationController> zoomControllers,
    required this.doubleTapZoomControllerOf,
    required this.animatedZoomTargetOf,
    required this.assignAnimatedZoomTarget,
    required this.doubleTapZoomAnimationOf,
    required this.assignDoubleTapZoomAnimation,
    required Map<int, Offset> pagedPointerPositions,
    required this.assignPagedGestureStartPosition,
    required this.assignPagedGestureController,
    required this.assignPagedPinchStart,
    required this.assignPagedPanStart,
    required this.assignPagedPinchActive,
    required this.pagedZoomedOf,
    required this.assignPagedZoomed,
    required this.assignWScale,
    required this.assignWOffset,
    required this.assignWZooming,
    required Set<String> scrobbled,
    required this.seekingOf,
    required this.assignSeeking,
    required this.nextIndexOf,
    required this.prevIndexOf,
    required this.loadFn,
    required this.preloadFn,
    required this.followChapterFn,
    required Map<int, double> visible,
    required this.assignChapterAspect,
    required this.assignMeasuredFirstPage,
    required this.assignWarmedNext,
    required Set<int> loaded,
    required this.anchorToPageFn,
    required this.setWebtoonTransformFn,
    required this.slotAtFn,
    required Map<String, double> aspect
  }) : _zoomControllers = zoomControllers, _pagedPointerPositions = pagedPointerPositions, _scrobbled = scrobbled, _visible = visible, _loaded = loaded, _aspect = aspect;

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final ImageUrl? Function() widgetCoverOf;
  ImageUrl? get widgetCover => widgetCoverOf();
  final MalId? Function() widgetMalIdOf;
  MalId? get widgetMalId => widgetMalIdOf();
  final bool Function() widgetPeekOf;
  bool get widgetPeek => widgetPeekOf();
  final ShowId Function() widgetShowIdOf;
  ShowId get widgetShowId => widgetShowIdOf();
  final String Function() widgetShowTitleOf;
  String get widgetShowTitle => widgetShowTitleOf();
  final ShowUrl? Function() widgetShowUrlOf;
  ShowUrl? get widgetShowUrl => widgetShowUrlOf();
  final SourceId Function() widgetSourceIdOf;
  SourceId get widgetSourceId => widgetSourceIdOf();
  final ReaderAutoScroll Function() autoScrollOf;
  ReaderAutoScroll get _autoScroll => autoScrollOf();
  final int Function() indexOf;
  int get _index => indexOf();
  final void Function(int) assignIndex;
  set _index(int value) => assignIndex(value);
  final List<Episode> Function() chaptersOf;
  List<Episode> get _chapters => chaptersOf();
  final PageController Function() pageControllerOf;
  PageController get _pageController => pageControllerOf();
  final ScrollController Function() verticalControllerOf;
  ScrollController get _verticalController => verticalControllerOf();
  final void Function(int) assignAnchorIndex;
  set _anchorIndex(int value) => assignAnchorIndex(value);
  final void Function(Key) assignCenterKey;
  set _centerKey(Key value) => assignCenterKey(value);
  final void Function(String?) assignError;
  set _error(String? value) => assignError(value);
  final List<PageImage>? Function() pagesOf;
  List<PageImage>? get _pages => pagesOf();
  final void Function(List<PageImage>?) assignPages;
  set _pages(List<PageImage>? value) => assignPages(value);
  final bool? Function() looksLikeWebtoonOf;
  bool? get _looksLikeWebtoon => looksLikeWebtoonOf();
  final void Function(bool?) assignLooksLikeWebtoon;
  set _looksLikeWebtoon(bool? value) => assignLooksLikeWebtoon(value);
  final int Function() pageIndexOf;
  int get _pageIndex => pageIndexOf();
  final void Function(int) assignPageIndex;
  set _pageIndex(int value) => assignPageIndex(value);
  final bool Function() chromeVisibleOf;
  bool get _chromeVisible => chromeVisibleOf();
  final void Function(bool) assignChromeVisible;
  set _chromeVisible(bool value) => assignChromeVisible(value);
  final int Function() lastScrollSaveMsOf;
  int get _lastScrollSaveMs => lastScrollSaveMsOf();
  final void Function(int) assignLastScrollSaveMs;
  set _lastScrollSaveMs(int value) => assignLastScrollSaveMs(value);
  final Offset? Function() lastDoubleTapPosOf;
  Offset? get _lastDoubleTapPos => lastDoubleTapPosOf();
  final Map<int, TransformationController> _zoomControllers;
  final AnimationController Function() doubleTapZoomControllerOf;
  AnimationController get _doubleTapZoomController => doubleTapZoomControllerOf();
  final TransformationController? Function() animatedZoomTargetOf;
  TransformationController? get _animatedZoomTarget => animatedZoomTargetOf();
  final void Function(TransformationController?) assignAnimatedZoomTarget;
  set _animatedZoomTarget(TransformationController? value) => assignAnimatedZoomTarget(value);
  final Animation<Matrix4>? Function() doubleTapZoomAnimationOf;
  Animation<Matrix4>? get _doubleTapZoomAnimation => doubleTapZoomAnimationOf();
  final void Function(Animation<Matrix4>?) assignDoubleTapZoomAnimation;
  set _doubleTapZoomAnimation(Animation<Matrix4>? value) => assignDoubleTapZoomAnimation(value);
  final Map<int, Offset> _pagedPointerPositions;
  final void Function(int?) assignPagedGestureStartPosition;
  set _pagedGestureStartPosition(int? value) => assignPagedGestureStartPosition(value);
  final void Function(TransformationController?) assignPagedGestureController;
  set _pagedGestureController(TransformationController? value) => assignPagedGestureController(value);
  final void Function(MangaPagedPinchStart?) assignPagedPinchStart;
  set _pagedPinchStart(MangaPagedPinchStart? value) => assignPagedPinchStart(value);
  final void Function(MangaPagedPanStart?) assignPagedPanStart;
  set _pagedPanStart(MangaPagedPanStart? value) => assignPagedPanStart(value);
  final void Function(bool) assignPagedPinchActive;
  set _pagedPinchActive(bool value) => assignPagedPinchActive(value);
  final bool Function() pagedZoomedOf;
  bool get _pagedZoomed => pagedZoomedOf();
  final void Function(bool) assignPagedZoomed;
  set _pagedZoomed(bool value) => assignPagedZoomed(value);
  final void Function(double) assignWScale;
  set _wScale(double value) => assignWScale(value);
  final void Function(Offset) assignWOffset;
  set _wOffset(Offset value) => assignWOffset(value);
  final void Function(bool) assignWZooming;
  set _wZooming(bool value) => assignWZooming(value);
  final Set<String> _scrobbled;
  final bool Function() seekingOf;
  bool get _seeking => seekingOf();
  final void Function(bool) assignSeeking;
  set _seeking(bool value) => assignSeeking(value);
  final int? Function() nextIndexOf;
  int? get _nextIndex => nextIndexOf();
  final int? Function() prevIndexOf;
  int? get _prevIndex => prevIndexOf();
  final Future<void> Function() loadFn;
  Future<void> _load() => loadFn();
  final void Function(int index, List<PageImage> pages) preloadFn;
  void _preload(int index, List<PageImage> pages) => preloadFn(index, pages);
  final void Function(int stripIndex) followChapterFn;
  void _followChapter(int stripIndex) => followChapterFn(stripIndex);
  final Map<int, double> _visible;
  final void Function(double?) assignChapterAspect;
  set _chapterAspect(double? value) => assignChapterAspect(value);
  final void Function(bool) assignMeasuredFirstPage;
  set _measuredFirstPage(bool value) => assignMeasuredFirstPage(value);
  final void Function(bool) assignWarmedNext;
  set _warmedNext(bool value) => assignWarmedNext(value);
  final Set<int> _loaded;
  final void Function(int index) anchorToPageFn;
  void _anchorToPage(int index) => anchorToPageFn(index);
  final void Function(Matrix4 transform) setWebtoonTransformFn;
  void _setWebtoonTransform(Matrix4 transform) => setWebtoonTransformFn(transform);
  final MangaPageSlot? Function(int i) slotAtFn;
  final Map<String, double> _aspect;
  MangaPageSlot? _slotAt(int i) => slotAtFn(i);

  /// The double-page spread grouping in effect right now, or null when the
  /// reader is on its ordinary one-page-per-view path (portrait phone,
  /// double-page pref off, or vertical/webtoon mode). Landscape always
  /// qualifies; a tablet-sized window qualifies in portrait too. Measured
  /// pages wider than tall stand alone instead of being squeezed into half
  /// a spread. Recomputed on demand — a single pass
  /// over the page indices, cheap enough to call from every page-turn/seek —
  /// so the page↔spread mapping in the callbacks can never drift from whatever
  /// the current build produced.
  List<List<int>>? activeSpreads() {
    if (!mounted) return null;
    final pages = _pages;
    if (pages == null || pages.isEmpty) return null;
    final prefs = sl<ReaderPrefs>();
    if (!prefs.doublePageLandscape) return null;
    final dir = effectiveDirection(prefs);
    if (dir == 'vertical') return null;
    if (!doublePageSpreadEligible(MediaQuery.sizeOf(contextOf()))) {
      return null;
    }
    return pairPages(
      pages.length,
      rtl: dir == 'rtl',
      wide: wideSpreadPages([for (final page in pages) _aspect[page.url]]),
    );
  }

  /// The index of the spread that contains real page [page]. Falls back to 0
  /// so a stale/out-of-range page never throws while seeking or restoring.
  int spreadOfPage(List<List<int>> spreads, int page) {
    for (var s = 0; s < spreads.length; s++) {
      if (spreads[s].contains(page)) return s;
    }
    return 0;
  }

  void onVerticalScroll() {
    final pages = _pages;
    if (pages == null || pages.isEmpty || !_verticalController.hasClients) {
      return;
    }
    final pos = _verticalController.position;
    // Bottom of the list is the last page, whatever the visibility says: the
    // end-of-chapter footer rides inside the last item, so the page above it
    // can still be the most visible one there — and a chapter that never
    // reaches its last index is never marked read, so it never scrobbles.
    final current =
        verticalPageIndex(
          atBottom: pos.pixels >= pos.maxScrollExtent - 8,
          lastPageLoaded: _loaded.contains(pages.length - 1),
          pageCount: pages.length,
          visible: _visible,
        ) ??
        estimateOrKeep(pos, pages.length);
    if (current != _pageIndex) {
      _pageIndex = current; // notifier only — see _onPageChanged
      _followChapter(current);
      if (!_seeking) _preload(current, pages);
    }
    // Same reasoning as _onPageChanged: a slider drag also drives this via
    // ScrollController.jumpTo, and commitSeek is the single source of
    // truth for the preload/save once the drag ends.
    if (_seeking) return;

    // Deliberately NO idle re-anchor here. Moving the anchor forward changes
    // what offset 0 means, so the frame after the rebuild renders at the old
    // offset — one page out — before the correction lands. That single bad
    // frame is a visible lurch, and measured on device it was a full page:
    //
    //   re-anchor jump: was=1961 want=-221 delta=-2182   (page height 2182)
    //
    // Its job — stopping a page above from shoving you — is done earlier and
    // better now: [_measureFromFile] and [_measureFromProvider] size a page
    // before you ever reach it, so it does not resize under you at all.

    // Throttle routine in-chapter saves to ~once/second, same as the novel
    // reader's scroll listener.
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastScrollSaveMs < 1000) return;
    _lastScrollSaveMs = now;
    saveProgress(flush: false);
  }

  /// The scroll-derived page, or the one we already had when the strip has no
  /// extent to derive it FROM.
  ///
  /// On the first frame after a chapter loads, nothing has been laid out yet
  /// and maxScrollExtent is still 0 — and `estimateIndexFromScroll(0, 0, n)`
  /// answers `n - 1`, the LAST page (it is pinned that way by its own test, so
  /// a chapter scrolled to a zero-height bottom still counts as finished).
  ///
  /// Harmless when a scroll position was the source of truth. Not harmless now
  /// that the anchor follows `_pageIndex`: the reader took that answer, moved
  /// the anchor to the final page, and opened the chapter on its
  /// end-of-chapter card over a page that had not loaded — a black screen
  /// saying "End of Chapter 8" on page 1 of 36.
  int estimateOrKeep(ScrollPosition pos, int pageCount) {
    final span = pos.maxScrollExtent - pos.minScrollExtent;
    if (span <= 0) return clampPageIndex(_pageIndex, pageCount);
    return estimateIndexFromScroll(
      pos.pixels - pos.minScrollExtent,
      span,
      pageCount,
    );
  }

  /// Re-derives `_pageIndex` from the live ScrollController — called from
  /// [dispose] only, and only meaningful in vertical mode (paged mode keeps
  /// `_pageIndex` current via [_onPageChanged] on every settled page turn).
  /// MUST run before `_verticalController.dispose()`.
  void captureFinalVerticalIndex() {
    final pages = _pages;
    if (pages == null || pages.isEmpty || !_verticalController.hasClients) {
      return;
    }
    final pos = _verticalController.position;
    _pageIndex =
        verticalPageIndex(
          atBottom: pos.pixels >= pos.maxScrollExtent - 8,
          lastPageLoaded: _loaded.contains(pages.length - 1),
          pageCount: pages.length,
          visible: _visible,
        ) ??
        estimateOrKeep(pos, pages.length);
  }

  /// Persists the current chapter's position. `ReadStore.save`/
  /// `ReadHistory.save` both already start with `if (IncognitoMode.on)
  /// return;` internally, so no extra guard belongs here — adding one would
  /// duplicate that check for no behavioral change.
  /// [complete] forces the mark to the last page regardless of where the user
  /// actually scrolled — used when they explicitly move ON to the next chapter,
  /// which is a "done with this one" signal even if they skipped the tail.
  void saveProgress({required bool flush, bool complete = false}) {
    if (widgetPeek) return; // just looking — leave saved progress alone
    final pages = _pages;
    if (pages == null || pages.isEmpty) return; // nothing loaded yet
    // The strip can hold several chapters, so progress belongs to the chapter
    // under the reading position — NOT to the strip as a whole, and not to
    // whichever chapter happened to be opened first.
    final slot = _slotAt(_pageIndex) ?? _slotAt(pages.length - 1);
    if (slot == null) return;
    final ep = _chapters[slot.chapterIdx];
    final total = slot.chapterPages;
    final pos = complete ? total - 1 : slot.pageInChapter;
    sl<ReadStore>().save(
      widgetSourceId,
      widgetShowId,
      ChapterId(ep.id),
      pos: pos,
      total: total,
    );
    sl<ReadHistory>().save(
      ReadEntry(
        sourceId: widgetSourceId,
        showId: ShowId(widgetShowId),
        // Metadata link when the title has one, so the Continue Reading
        // card reopens the metadata detail like streaming cards do —
        // otherwise it reopens whichever source page the session began on.
        showUrl: ShowUrl(preferredHistoryUrl(
          ProviderType.manga,
          malId: widgetMalId,
          showId: widgetShowId,
          showUrl: widgetShowUrl,
        )),
        title: widgetShowTitle,
        cover: widgetCover,
        chapterId: ChapterId(ep.id),
        chapterNumber: ep.number,
        chapterUrl: ChapterUrl(ep.url),
        pos: pos,
        total: total,
        updatedMs: DateTime.now().millisecondsSinceEpoch,
        type: ProviderType.manga,
      ),
      flush: flush,
    );
    if (sl<ReadStore>().finished(widgetSourceId, widgetShowId, ChapterId(ep.id))) {
      maybeScrobble(ep);
    }
    // P4: snapshot the exact reading session (chapter queue + chapter
    // + page) for process-death restoration. Peek returned above;
    // incognito is refused inside the store; finishing the last page
    // of the last chapter clears instead of saving (store rule).
    if (sl.isRegistered<SessionSnapshotStore>()) {
      unawaited(
        sl<SessionSnapshotStore>()
            .save(
              SessionSnapshot(
                kind: SessionKind.reader,
                sourceId: widgetSourceId,
                showId: '$widgetShowId',
                showTitle: widgetShowTitle,
                showUrl: widgetShowUrl,
                cover: widgetCover,
                malId: widgetMalId,
                queue: _chapters,
                index: slot.chapterIdx,
                pagePos: pos,
                pageTotal: total,
                updatedMs: DateTime.now().millisecondsSinceEpoch,
              ),
            )
            .catchError((_) {}),
      );
    }
  }

  /// Chapter scrobble on completion — mirrors player_controller.dart's
  /// maybeScrobble guard structure exactly (TrackerHub registration check,
  /// a dedupe set, then TrackerHub.scrobble). TrackerHub already gates
  /// incognito internally, so no extra check belongs here.
  void maybeScrobble(Episode ep) {
    if (_scrobbled.contains(ep.id)) return;
    final n = ep.number;
    if (n == null || n <= 0 || n != n.truncateToDouble()) return;
    if (!sl.isRegistered<TrackerHub>()) return;
    _scrobbled.add(ep.id);
    sl<TrackerHub>().scrobble(
      malId: widgetMalId,
      title: widgetShowTitle,
      episode: n.toInt(),
      kind: MediaKind.manga,
    );
  }

  void flushProgress() {
    saveProgress(flush: true);
    // P4: explicit reader exit ends the restorable session (process
    // death never reaches dispose). After saveProgress so clear wins.
    if (!widgetPeek && sl.isRegistered<SessionSnapshotStore>()) {
      unawaited(
        sl<SessionSnapshotStore>()
            .clearIfMatches(
              kind: SessionKind.reader,
              sourceId: widgetSourceId,
              showId: '$widgetShowId',
            )
            .catchError((_) {}),
      );
    }
  }

  void goToChapter(int? newIndex) {
    if (newIndex == null || newIndex < 0 || newIndex >= _chapters.length) {
      return;
    }
    if (newIndex == _index) return;
    // The next chapter starts at the top with nothing laid out yet; carrying a
    // live auto-scroll across would race the load and creep through a blank.
    _autoScroll.stop();
    // Moving ON to a later chapter means the user is done with this one — mark
    // it read and let it scrobble even if they never scrolled the tail (the
    // contextOf().l10n.nextChapter2 footer button is the common path). Going BACKWARDS is
    // not completion, so it just saves the real position.
    saveProgress(flush: true, complete: newIndex > _index);
    cancelDoubleTapZoom();
    for (final c in _zoomControllers.values) {
      c.dispose();
    }
    _zoomControllers.clear();
    _pagedPointerPositions.clear();
    _pagedGestureStartPosition = null;
    _pagedGestureController = null;
    _pagedPinchStart = null;
    _pagedPanStart = null;
    setState(() {
      _index = newIndex;
      _pages = null;
      // Shapes and visibility belong to the chapter that was open.
      _visible.clear();
      _loaded.clear();
      _chapterAspect = null;
      _measuredFirstPage = false;
      _error = null;
      _looksLikeWebtoon = null;
      _warmedNext = false;
      _pageIndex = 0;
      // Back to the top, or the next chapter opens centred on the page number
      // the last one was left on.
      _anchorIndex = 0;
      _centerKey = const ValueKey('manga-center-0');
      _lastScrollSaveMs = 0;
      // A new chapter starts un-zoomed — don't carry the last one's pinch over.
      _wScale = 1.0;
      _wOffset = Offset.zero;
      _wZooming = false;
      _pagedPinchActive = false;
      _pagedZoomed = false;
    });
    _load();
  }

  /// Slider drag tick — just moves the visible page and updates the label.
  /// Preloading and progress-saving are deferred to [commitSeek]
  /// (`onChangeEnd`): dragging across a long chapter fires this on every
  /// tick, and doing the image-fetch/Hive-write work there would queue
  /// hundreds of preload requests for one drag.
  void seekToPage(int page) {
    final pages = _pages;
    if (pages == null || pages.isEmpty) return;
    final clamped = clampPageIndex(page, pages.length);
    setState(() => _pageIndex = clamped);
    if (_pageController.hasClients) {
      // The slider seeks in real page numbers; map to the containing spread
      // when the double-page view is active.
      final spreads = activeSpreads();
      _pageController.jumpToPage(
        spreads == null ? clamped : spreadOfPage(spreads, clamped),
      );
    }
    if (pages.length > 1) _anchorToPage(clamped);
  }

  /// Slider drag settled — preload around the page it landed on and persist
  /// it, exactly once per drag. Clears [_seeking] first so this is the only
  /// preload/save that fires for the whole drag.
  void commitSeek(int page) {
    _seeking = false;
    final pages = _pages;
    if (pages == null || pages.isEmpty) return;
    final clamped = clampPageIndex(page, pages.length);
    _preload(clamped, pages);
    saveProgress(flush: false);
  }

  void toggleChrome() => setState(() => _chromeVisible = !_chromeVisible);

  /// The direction this chapter is actually shown with, in priority order:
  /// this series' own override (set from the settings sheet's Direction
  /// chips), then auto-webtoon if the chapter turned out to be a long strip,
  /// then the global `prefs.direction`. An explicit per-series choice wins —
  /// auto never second-guesses one.
  ///
  /// Called from build() and a handful of callbacks, so it only ever reads
  /// state that's already computed — see [_detectWebtoon] for the work.
  ///
  /// The `isRegistered` guard matters for tests: most build this reader with
  /// a GetIt that never registers `ReaderOverrideStore`, and this simply
  /// falls back to the global pref there rather than throwing — same fallback
  /// the app itself would never need, since the injector always registers it.
  String effectiveDirection(ReaderPrefs prefs) {
    final override = sl.isRegistered<ReaderOverrideStore>()
        ? sl<ReaderOverrideStore>().modeOverride(widgetSourceId, widgetShowId)
        : null;
    if (override != null) return override;
    if (prefs.autoWebtoon && _looksLikeWebtoon == true) return 'vertical';
    return prefs.direction;
  }

  /// Same idea as [effectiveDirection], for fit.
  String effectiveFit(ReaderPrefs prefs) =>
      sl.isRegistered<ReaderOverrideStore>()
      ? sl<ReaderOverrideStore>().effectiveFit(
          widgetSourceId,
          widgetShowId,
          prefs,
        )
      : prefs.fitMode;

  /// Best-effort continuity when the direction pref changes mid-chapter from
  /// the settings sheet: jumps whichever view becomes active to the page the
  /// reader was already on, instead of snapping back to the top.
  void syncControllersAfterDirectionChange() {
    final pages = _pages;
    if (pages == null || pages.isEmpty) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_pageController.hasClients) {
        // Reused when the double-page toggle flips too (itemCount goes
        // page-count↔spread-count under the same controller): re-anchor on the
        // spread holding the current page instead of trusting the stale index.
        final spreads = activeSpreads();
        _pageController.jumpToPage(
          spreads == null ? _pageIndex : spreadOfPage(spreads, _pageIndex),
        );
      }
      if (pages.length > 1) _anchorToPage(_pageIndex);
    });
  }

  /// Run whatever the current reading mode's tap zones say for a tap at
  /// [global].
  ///
  /// Screen coordinates on purpose: in webtoon mode the tap lands on a page
  /// widget that can be several screens tall, so a position local to that
  /// widget says nothing about where on the SCREEN the finger went. Zones are
  /// normalised, so this is the one measurement that works in every mode.
  void dispatchTap(Offset global) {
    final size = MediaQuery.sizeOf(contextOf());
    if (size.width <= 0 || size.height <= 0) return;
    final prefs = sl<ReaderPrefs>();
    final mode = effectiveDirection(prefs);
    final layout = prefs.tapZonesForMode(mode);
    final action = layout.actionAt(
      Offset(
        (global.dx / size.width).clamp(0.0, 1.0),
        (global.dy / size.height).clamp(0.0, 1.0),
      ),
      rtl: mode == 'rtl',
    );
    runReaderAction(action);
  }

  void runReaderAction(ReaderAction action) {
    const dur = Duration(milliseconds: 200);
    switch (action) {
      case ReaderAction.none:
        return;
      case ReaderAction.toggleMenu:
        toggleChrome();
      case ReaderAction.nextPage:
        _pageController.nextPage(duration: dur, curve: Curves.easeOut);
      case ReaderAction.prevPage:
        _pageController.previousPage(duration: dur, curve: Curves.easeOut);
      case ReaderAction.scrollUp:
        scrollStrip(-1);
      case ReaderAction.scrollDown:
        scrollStrip(1);
      case ReaderAction.nextChapter:
        goToChapter(_nextIndex);
      case ReaderAction.prevChapter:
        goToChapter(_prevIndex);
    }
  }

  /// One screenful, less a sliver of overlap so the line you were on is still
  /// visible after the jump.
  void scrollStrip(int direction) {
    if (!_verticalController.hasClients) return;
    final pos = _verticalController.position;
    final step = pos.viewportDimension * 0.85 * direction;
    _verticalController.animateTo(
      (pos.pixels + step).clamp(pos.minScrollExtent, pos.maxScrollExtent),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOut,
    );
  }

  void toggleZoom(TransformationController ctrl) {
    cancelDoubleTapZoom();
    if (ctrl.value.getMaxScaleOnAxis() > 1.01) {
      animateDoubleTapZoom(ctrl.value, Matrix4.identity(), controller: ctrl);
      return;
    }
    final pos = _lastDoubleTapPos;
    late final Matrix4 target;
    if (pos == null) {
      target = Matrix4.identity()..scaleByDouble(2.0, 2.0, 2.0, 1.0);
    } else {
      target = Matrix4.identity()
        ..translateByDouble(-pos.dx, -pos.dy, 0, 1.0)
        ..scaleByDouble(2.0, 2.0, 2.0, 1.0);
    }
    if (mounted && !_pagedZoomed) setState(() => _pagedZoomed = true);
    animateDoubleTapZoom(ctrl.value, target, controller: ctrl);
  }

  void animateDoubleTapZoom(
    Matrix4 begin,
    Matrix4 end, {
    TransformationController? controller,
  }) {
    _animatedZoomTarget = controller;
    _doubleTapZoomAnimation = Matrix4Tween(begin: Matrix4.copy(begin), end: end)
        .chain(CurveTween(curve: Curves.easeInOutCubic))
        .animate(_doubleTapZoomController);
    _doubleTapZoomController
      ..value = 0
      ..forward();
  }

  void tickDoubleTapZoom() {
    final ctrl = _animatedZoomTarget;
    final animation = _doubleTapZoomAnimation;
    if (animation == null) return;
    if (ctrl == null) {
      final transform = animation.value;
      if (_doubleTapZoomController.isCompleted) {
        _doubleTapZoomAnimation = null;
      }
      _setWebtoonTransform(transform);
      return;
    }
    final tracked = _zoomControllers.values.any(
      (candidate) => identical(candidate, ctrl),
    );
    if (!tracked) {
      cancelDoubleTapZoom();
      return;
    }

    ctrl.value = animation.value;
    if (!_doubleTapZoomController.isCompleted) return;

    _animatedZoomTarget = null;
    _doubleTapZoomAnimation = null;
    final remainsZoomed = ctrl.value.getMaxScaleOnAxis() > 1.01;
    if (mounted && _pagedZoomed != remainsZoomed) {
      setState(() => _pagedZoomed = remainsZoomed);
    }
  }

  void cancelDoubleTapZoom([TransformationController? ctrl]) {
    if (ctrl != null && !identical(ctrl, _animatedZoomTarget)) return;
    _doubleTapZoomController.stop();
    _animatedZoomTarget = null;
    _doubleTapZoomAnimation = null;
  }

  /// Volume-key paging, driven by the native `dispatchKeyEvent` hook (see
  /// [VolumeKeys] for why it can't be done in Dart).
  ///
  /// Down = forward by default; the invert pref swaps that. Vertical/webtoon
  /// mode scrolls a viewport instead of stepping pages, so the keys nudge the
  /// strip rather than doing nothing.
  void onVolumeKey(bool up) {
    if (!mounted) return;
    final prefs = sl<ReaderPrefs>();
    final forward = up == prefs.invertVolumeKeys;

    if (effectiveDirection(prefs) == 'vertical') {
      if (!_verticalController.hasClients) return;
      final page = _verticalController.position.viewportDimension * 0.85;
      final pos = _verticalController.position;
      final target = (_verticalController.offset + (forward ? page : -page))
          .clamp(pos.minScrollExtent, pos.maxScrollExtent);
      _verticalController.animateTo(
        target,
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
      return;
    }

    // Same controller calls a tap makes, so paging, progress saving and the
    // last-page next-chapter overlay all behave identically either way.
    const dur = Duration(milliseconds: 180);
    if (forward) {
      _pageController.nextPage(duration: dur, curve: Curves.easeOut);
    } else {
      _pageController.previousPage(duration: dur, curve: Curves.easeOut);
    }
  }

  /// Re-applies the volume-key pref — called on init and whenever the settings
  /// sheet changes it, so toggling it takes effect without leaving the reader.
  void syncVolumeKeys() {
    if (sl<ReaderPrefs>().volumeKeyPaging) {
      VolumeKeys.enable(onVolumeKey);
    } else {
      VolumeKeys.disable();
    }
  }

  /// Display name for a neighbouring chapter, for the pull indicator. Null
  /// when the index is out of range, which the indicator treats as "no label".
  String? chapterLabel(int? i) {
    if (i == null || i < 0 || i >= _chapters.length) return null;
    final t = _chapters[i].title.trim();
    return t.isNotEmpty ? t : 'Chapter ${chapterNumberLabel(_chapters, i)}';
  }
}
