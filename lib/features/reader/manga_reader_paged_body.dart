// Paged (ltr/rtl/spread) body and pinch/pan gestures for the manga reader
// Extracted from manga_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/models/page_content.dart';
import '../../core/reading/chapter_nav.dart';
import '../../core/reading/reader_prefs.dart';
import '../../core/reading/reader_settings.dart';
import 'reader_auto_scroll.dart';
import 'reader_pull_chapter.dart';
import 'paper_turn_pager.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'manga_reader_models.dart';
import 'manga_reader_widgets.dart';


/// Paged (ltr/rtl/spread) body and pinch/pan gestures for the manga reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class MangaReaderPagedBody {
  MangaReaderPagedBody({
    required this.contextOf,
    required this.setState,
    required this.autoScrollOf,
    required this.indexOf,
    required this.chaptersOf,
    required this.pageControllerOf,
    required this.loadingOf,
    required this.errorOf,
    required this.pagesOf,
    required this.stripReadyOf,
    required Map<int, Offset> pagedPointerPositions,
    required GlobalKey pagedViewportKey,
    required this.pagedGestureStartPositionOf,
    required this.assignPagedGestureStartPosition,
    required this.pagedGestureControllerOf,
    required this.assignPagedGestureController,
    required this.pagedGestureViewportOf,
    required this.assignPagedGestureViewport,
    required this.pagedGestureViewportOriginOf,
    required this.assignPagedGestureViewportOrigin,
    required this.pagedPinchStartOf,
    required this.assignPagedPinchStart,
    required this.pagedPanStartOf,
    required this.assignPagedPanStart,
    required this.pagedPinchActiveOf,
    required this.assignPagedPinchActive,
    required this.pagedZoomedOf,
    required this.assignPagedZoomed,
    required this.lockPagedScrollOf,
    required this.prevIndexOf,
    required this.afterStripOf,
    required this.onPageChangedFn,
    required this.activeSpreadsFn,
    required this.pageIndexOf,
    required this.spreadOfPageFn,
    required Map<String, Size> decodedSize,
    required Map<String, ({double x, double y, double w, double h})> crop,
    required this.goToChapterFn,
    required this.toggleChromeFn,
    required this.effectiveDirectionFn,
    required this.cancelDoubleTapZoomFn,
    required this.chapterLabelFn,
    required this.buildVerticalFn,
    required this.pagedItemFn,
    required this.chapterEndFooterFn,
    required this.buildErrorFn,
    required this.buildMessageFn
  }) : _pagedPointerPositions = pagedPointerPositions, _pagedViewportKey = pagedViewportKey, _decodedSize = decodedSize, _crop = crop;

  final BuildContext Function() contextOf;
  final void Function(void Function()) setState;
  final ReaderAutoScroll Function() autoScrollOf;
  ReaderAutoScroll get _autoScroll => autoScrollOf();
  final int Function() indexOf;
  int get _index => indexOf();
  final List<Episode> Function() chaptersOf;
  List<Episode> get _chapters => chaptersOf();
  final PageController Function() pageControllerOf;
  PageController get _pageController => pageControllerOf();
  final bool Function() loadingOf;
  bool get _loading => loadingOf();
  final String? Function() errorOf;
  String? get _error => errorOf();
  final List<PageImage>? Function() pagesOf;
  List<PageImage>? get _pages => pagesOf();
  final bool Function() stripReadyOf;
  bool get _stripReady => stripReadyOf();
  final Map<int, Offset> _pagedPointerPositions;
  final GlobalKey _pagedViewportKey;
  final int? Function() pagedGestureStartPositionOf;
  int? get _pagedGestureStartPosition => pagedGestureStartPositionOf();
  final void Function(int?) assignPagedGestureStartPosition;
  set _pagedGestureStartPosition(int? value) => assignPagedGestureStartPosition(value);
  final TransformationController? Function() pagedGestureControllerOf;
  TransformationController? get _pagedGestureController => pagedGestureControllerOf();
  final void Function(TransformationController?) assignPagedGestureController;
  set _pagedGestureController(TransformationController? value) => assignPagedGestureController(value);
  final Size Function() pagedGestureViewportOf;
  Size get _pagedGestureViewport => pagedGestureViewportOf();
  final void Function(Size) assignPagedGestureViewport;
  set _pagedGestureViewport(Size value) => assignPagedGestureViewport(value);
  final Offset Function() pagedGestureViewportOriginOf;
  Offset get _pagedGestureViewportOrigin => pagedGestureViewportOriginOf();
  final void Function(Offset) assignPagedGestureViewportOrigin;
  set _pagedGestureViewportOrigin(Offset value) => assignPagedGestureViewportOrigin(value);
  final MangaPagedPinchStart? Function() pagedPinchStartOf;
  MangaPagedPinchStart? get _pagedPinchStart => pagedPinchStartOf();
  final void Function(MangaPagedPinchStart?) assignPagedPinchStart;
  set _pagedPinchStart(MangaPagedPinchStart? value) => assignPagedPinchStart(value);
  final MangaPagedPanStart? Function() pagedPanStartOf;
  MangaPagedPanStart? get _pagedPanStart => pagedPanStartOf();
  final void Function(MangaPagedPanStart?) assignPagedPanStart;
  set _pagedPanStart(MangaPagedPanStart? value) => assignPagedPanStart(value);
  final bool Function() pagedPinchActiveOf;
  bool get _pagedPinchActive => pagedPinchActiveOf();
  final void Function(bool) assignPagedPinchActive;
  set _pagedPinchActive(bool value) => assignPagedPinchActive(value);
  final bool Function() pagedZoomedOf;
  bool get _pagedZoomed => pagedZoomedOf();
  final void Function(bool) assignPagedZoomed;
  set _pagedZoomed(bool value) => assignPagedZoomed(value);
  final bool Function() lockPagedScrollOf;
  bool get _lockPagedScroll => lockPagedScrollOf();
  final int? Function() prevIndexOf;
  int? get _prevIndex => prevIndexOf();
  final int? Function() afterStripOf;
  int? get _afterStrip => afterStripOf();
  final void Function(int index) onPageChangedFn;
  void _onPageChanged(int index) => onPageChangedFn(index);
  final List<List<int>>? Function() activeSpreadsFn;
  List<List<int>>? _activeSpreads() => activeSpreadsFn();
  final int Function() pageIndexOf;
  final int Function(List<List<int>> spreads, int page) spreadOfPageFn;

  /// Signature of the pairing the PageView was last built with. When a wide
  /// page gets measured (or the window crosses the tablet breakpoint) the
  /// pairing changes under the same controller, so its index would point at
  /// a different spread — re-anchor on the page being read instead.
  String? _lastSpreadSignature;
  final Map<String, Size> _decodedSize;
  final Map<String, ({double x, double y, double w, double h})> _crop;
  final void Function(int? newIndex) goToChapterFn;
  void _goToChapter(int? newIndex) => goToChapterFn(newIndex);
  final void Function() toggleChromeFn;
  void _toggleChrome() => toggleChromeFn();
  final String Function(ReaderPrefs prefs) effectiveDirectionFn;
  String _effectiveDirection(ReaderPrefs prefs) => effectiveDirectionFn(prefs);
  final void Function([TransformationController? ctrl]) cancelDoubleTapZoomFn;
  void _cancelDoubleTapZoom([TransformationController? ctrl]) => cancelDoubleTapZoomFn(ctrl);
  final String? Function(int? i) chapterLabelFn;
  String? _chapterLabel(int? i) => chapterLabelFn(i);
  final Widget Function(List<PageImage> pages) buildVerticalFn;
  Widget _buildVertical(List<PageImage> pages) => buildVerticalFn(pages);
  final Widget Function(PageImage page, int index) pagedItemFn;
  Widget _pagedItem(PageImage page, int index) => pagedItemFn(page, index);
  final Widget Function(int chapterIdx) chapterEndFooterFn;
  Widget _chapterEndFooter(int chapterIdx) => chapterEndFooterFn(chapterIdx);
  final Widget Function() buildErrorFn;
  Widget _buildError() => buildErrorFn();
  final Widget Function(String text) buildMessageFn;
  Widget _buildMessage(String text) => buildMessageFn(text);

  Widget buildBody(ReaderPrefs prefs) {
    if (_loading) {
      // A spinner and the chapter's name, and nothing else.
      //
      // This used to draw a full screen of shimmering page slots. The problem
      // was that they looked EXACTLY like the placeholder a real page shows
      // while its image downloads — so you couldn't tell "the chapter list is
      // still being fetched" from "page 3 is still coming", and the whole
      // thing read as one long loading screen you were never getting out of.
      //
      // The two states are now different on sight: a spinner means the chapter
      // hasn't arrived, a shimmering slot with a page number on it means that
      // page hasn't. Reopening a chapter usually skips this entirely now —
      // see SourceRepository's page-list cache.
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleChrome,
        child: MangaChapterLoadingBar(label: _chapterLabel(_index)),
      );
    }
    if (_error != null) {
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleChrome,
        child: _buildError(),
      );
    }
    final pages = _pages;
    if (pages == null || pages.isEmpty) {
      // A source answering with an EMPTY list isn't an exception, so this
      // never set _error and the reader drew an empty box: a black screen with
      // no message and no way out. Opening the same chapter again often works,
      // which is exactly what the retry button does.
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleChrome,
        child: _buildMessage(kChapterLoadFailedMessage),
      );
    }
    final direction = _effectiveDirection(prefs);
    // Touching PAUSES auto-scroll; lifting resumes it after a short grace.
    // The first version stopped it outright on any drag, so nudging the page
    // to re-read a line killed the whole thing and you had to go and switch it
    // back on. Listener rather than scroll notifications: this needs to know
    // about a finger resting on the page, not only one that moved it.
    Widget content = Listener(
      onPointerDown: (_) => _autoScroll.pauseForTouch(),
      onPointerUp: (_) => _autoScroll.resumeAfterTouch(),
      onPointerCancel: (_) => _autoScroll.resumeAfterTouch(),
      child: ReaderPullChapter(
        enabled: prefs.overscrollChapter,
        // Past the END OF THE STRIP, not past the chapter being read. The
        // strip can already hold the next chapter or two, so pulling at its
        // bottom means "the one after everything loaded" — offering the one
        // after the CURRENT chapter would have jumped backwards into pages
        // already sitting below.
        hasPrev: _prevIndex != null,
        hasNext: _afterStrip != null,
        prevLabel: _chapterLabel(_prevIndex),
        nextLabel: _chapterLabel(_afterStrip),
        onChangeChapter: (d) => _goToChapter(d > 0 ? _afterStrip : _prevIndex),
        child: direction == 'vertical'
            ? _buildVertical(pages)
            : buildPaged(pages, direction),
      ),
    );
    if (!_stripReady) {
      content = Stack(
        children: [
          content,
          Positioned.fill(
            child: IgnorePointer(
              child: ColoredBox(
                color: readerBgColor(prefs.mangaBackground),
                child: MangaChapterLoadingBar(label: _chapterLabel(_index)),
              ),
            ),
          ),
        ],
      );
    }
    // Only wrap in ColorFiltered when a filter is actually chosen — 'none'
    // (the default) must leave this widget out of the tree entirely so the
    // default reading path is byte-for-byte what it was before this feature.
    // A custom tint wins over the preset when both are set.
    final colorFilter = prefs.customColorFilter
        ? ColorFilter.mode(
            Color(prefs.customFilterColor),
            readerCustomBlendMode(prefs.customFilterBlend),
          )
        : readerColorFilter(prefs.colorFilter);
    if (colorFilter != null) {
      content = ColorFiltered(colorFilter: colorFilter, child: content);
    }
    return Stack(
      children: [
        Positioned.fill(child: content),

        // _pageIndex no longer setState()s on every page/scroll tick (see
        // _pageIndexVN), so the overlay has to watch it directly to still
        // appear/disappear exactly at the last page, same as before.
      ],
    );
  }

  /// One extra swipeable page after the last, when there's a chapter to go to.
  /// The old floating contextOf().l10n.nextChapter button sat on top of the artwork; this
  /// gets out of the way instead. Webtoon does the same thing with a footer
  /// under the strip.
  // Scanlator-aware, not positional: at the true end of a multi-group
  // list there are still rows after the current chapter (another group's
  // same/lower number), and a positional check added a phantom
  // transition page with no next chapter behind it.
  bool get hasTransitionPage => hasNextChapter(_chapters, _index);

  Widget buildPaged(List<PageImage> pages, String direction) {
    final spreads = _activeSpreads();
    final extra = hasTransitionPage ? 1 : 0;
    if (spreads == null) {
      return pagedGestureLayer(
        PaperTurnPager(
          pageViewKey: const ValueKey('manga-pageview'),
          controller: _pageController,
          enabled: sl<ReaderPrefs>().paperPageTurn &&
              !MediaQuery.disableAnimationsOf(contextOf()),
          reverse: direction == 'rtl',
          physics: _lockPagedScroll ? const MangaPagedPinchLockPhysics() : null,
          pageCount: pages.length,
          itemCount: pages.length + extra,
          onPageChanged: _onPageChanged,
          itemBuilder: (context, index) => index >= pages.length
              ? chapterEndPage()
              : _pagedItem(pages[index], index),
        ),
      );
    }
    final signature = spreadPairingSignature(spreads);
    if (_lastSpreadSignature != null &&
        _lastSpreadSignature != signature &&
        _pageController.hasClients) {
      final target = spreadOfPageFn(spreads, pageIndexOf());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!_pageController.hasClients) return;
        if (_pageController.page?.round() != target) {
          _pageController.jumpToPage(target);
        }
      });
    }
    _lastSpreadSignature = signature;
    // Double-page spread: each PageView page is a spread. `onPageChanged`
    // still maps the spread index back to a real page (see there).
    return pagedGestureLayer(
      PageView.builder(
        key: const ValueKey('manga-pageview'),
        controller: _pageController,
        reverse: direction == 'rtl',
        physics: _lockPagedScroll ? const MangaPagedPinchLockPhysics() : null,
        itemCount: spreads.length + extra,
        onPageChanged: _onPageChanged,
        itemBuilder: (context, index) => index >= spreads.length
            ? chapterEndPage()
            : spreadItem(spreads[index], pages),
      ),
    );
  }

  Widget pagedGestureLayer(Widget pageView) => SizedBox.expand(
    key: _pagedViewportKey,
    child: Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: onPagedPointerDown,
      onPointerMove: onPagedPointerMove,
      onPointerUp: onPagedPointerEnd,
      onPointerCancel: onPagedPointerEnd,
      child: pageView,
    ),
  );

  void capturePagedGestureStart() {
    _pagedGestureStartPosition = _pageController.hasClients
        ? _pageController.page?.round()
        : null;
  }

  void onPagedItemPointerDown(
    TransformationController controller,
    Size viewport,
    PointerDownEvent event,
  ) {
    if (event.kind != PointerDeviceKind.touch) return;
    _cancelDoubleTapZoom(controller);

    final viewportObject = _pagedViewportKey.currentContext?.findRenderObject();
    final viewportPosition = viewportObject is RenderBox
        ? viewportObject.globalToLocal(event.position)
        : event.localPosition;
    if (_pagedPointerPositions.isEmpty) capturePagedGestureStart();
    _pagedPointerPositions[event.pointer] = viewportPosition;

    if (_pagedGestureController == null) {
      _pagedGestureController = controller;
      _pagedGestureViewport = viewport;
      _pagedGestureViewportOrigin = viewportPosition - event.localPosition;
      final zoomed = controller.value.getMaxScaleOnAxis() > 1.01;
      if (zoomed != _pagedZoomed) {
        setState(() => _pagedZoomed = zoomed);
      }
    }

    tryBeginPagedPinch();
    tryBeginPagedPan();
  }

  void onPagedPointerDown(PointerDownEvent event) {
    if (event.kind != PointerDeviceKind.touch) return;
    if (_pagedPointerPositions.isEmpty) capturePagedGestureStart();
    _pagedPointerPositions[event.pointer] = event.localPosition;
    tryBeginPagedPinch();
    tryBeginPagedPan();
  }

  void onPagedPointerMove(PointerMoveEvent event) {
    if (event.kind != PointerDeviceKind.touch ||
        !_pagedPointerPositions.containsKey(event.pointer)) {
      return;
    }
    _pagedPointerPositions[event.pointer] = event.localPosition;
    if (_pagedPointerPositions.length >= 2) {
      tryBeginPagedPinch();
      updatePagedPinch();
    } else {
      tryBeginPagedPan();
      updatePagedPan();
    }
  }

  void onPagedPointerEnd(PointerEvent event) {
    if (event.kind != PointerDeviceKind.touch ||
        !_pagedPointerPositions.containsKey(event.pointer)) {
      return;
    }
    _pagedPointerPositions.remove(event.pointer);
    if (_pagedPinchActive && _pagedPointerPositions.length < 2) {
      final scale = _pagedGestureController?.value.getMaxScaleOnAxis() ?? 1.0;
      setState(() {
        _pagedPinchActive = false;
        _pagedZoomed = scale > 1.01;
      });
      _pagedPinchStart = null;
      _pagedPanStart = null;
      tryBeginPagedPan();
    }
    if (_pagedPointerPositions.isEmpty) {
      _pagedGestureStartPosition = null;
      _pagedGestureController = null;
      _pagedGestureViewport = Size.zero;
      _pagedGestureViewportOrigin = Offset.zero;
      _pagedPinchStart = null;
      _pagedPanStart = null;
    }
  }

  void tryBeginPagedPinch() {
    if (_pagedPinchActive ||
        _pagedPointerPositions.length < 2 ||
        _pagedGestureController == null) {
      return;
    }
    final points = _pagedPointerPositions.values.take(2).toList();
    final first = points[0] - _pagedGestureViewportOrigin;
    final second = points[1] - _pagedGestureViewportOrigin;
    final span = (first - second).distance;
    if (span <= 0) return;

    final focal = (first + second) / 2;
    final controller = _pagedGestureController!;
    _pagedPinchStart = MangaPagedPinchStart(
      scale: controller.value.getMaxScaleOnAxis(),
      span: span,
      focalScene: controller.toScene(focal),
      viewport: _pagedGestureViewport,
    );
    _pagedPanStart = null;
    setState(() => _pagedPinchActive = true);

    final startPosition = _pagedGestureStartPosition;
    if (startPosition != null && _pageController.hasClients) {
      final currentPosition = _pageController.page;
      if (currentPosition == null ||
          (currentPosition - startPosition).abs() > 0.001) {
        // A drag may already have moved the current page partway through the
        // viewport. Return to the page where finger one began before scaling.
        _pageController.jumpToPage(startPosition);
      }
    }
  }

  void tryBeginPagedPan() {
    final controller = _pagedGestureController;
    if (_pagedPanStart != null ||
        _pagedPinchActive ||
        _pagedPointerPositions.length != 1 ||
        !_pagedZoomed ||
        controller == null) {
      return;
    }
    final pointer = _pagedPointerPositions.entries.first;
    final position = pointer.value - _pagedGestureViewportOrigin;
    final matrix = controller.value;
    _pagedPanStart = MangaPagedPanStart(
      pointer: position,
      translation: Offset(matrix.storage[12], matrix.storage[13]),
    );
  }

  void updatePagedPinch() {
    final controller = _pagedGestureController;
    final start = _pagedPinchStart;
    if (controller == null ||
        start == null ||
        _pagedPointerPositions.length < 2) {
      return;
    }
    final points = _pagedPointerPositions.values.take(2).toList();
    final first = points[0] - _pagedGestureViewportOrigin;
    final second = points[1] - _pagedGestureViewportOrigin;
    final span = (first - second).distance;
    final scale = (start.scale * span / start.span).clamp(1.0, 4.0).toDouble();
    final focal = (first + second) / 2;
    final translation = clampPagedTranslation(
      focal - start.focalScene * scale,
      start.viewport,
      scale,
    );
    controller.value = Matrix4.identity()
      ..translateByDouble(translation.dx, translation.dy, 0, 1.0)
      ..scaleByDouble(scale, scale, scale, 1.0);
  }

  void updatePagedPan() {
    final controller = _pagedGestureController;
    final start = _pagedPanStart;
    if (controller == null ||
        start == null ||
        _pagedPointerPositions.length != 1) {
      return;
    }
    final scale = controller.value.getMaxScaleOnAxis();
    if (scale <= 1.01) return;
    final pointer =
        _pagedPointerPositions.values.first - _pagedGestureViewportOrigin;
    final translation = clampPagedTranslation(
      start.translation + pointer - start.pointer,
      _pagedGestureViewport,
      scale,
    );
    controller.value = Matrix4.identity()
      ..translateByDouble(translation.dx, translation.dy, 0, 1.0)
      ..scaleByDouble(scale, scale, scale, 1.0);
  }

  Offset clampPagedTranslation(
    Offset translation,
    Size viewport,
    double scale,
  ) {
    if (scale <= 1.0) return Offset.zero;
    return Offset(
      translation.dx.clamp(viewport.width * (1 - scale), 0.0).toDouble(),
      translation.dy.clamp(viewport.height * (1 - scale), 0.0).toDouble(),
    );
  }

  /// Full-screen end-of-chapter page, same card the webtoon strip ends with.
  Widget chapterEndPage() =>
      Center(child: SingleChildScrollView(child: _chapterEndFooter(_index)));

  /// One PageView page in double-page mode: a lone page renders exactly like
  /// the single-page path, a two-page spread lays the two page images side by
  /// side. Reusing [_pagedItem] per side keeps each page's own fit, pinch-zoom,
  /// RepaintBoundary, decode width and tap zones (a tap still turns a whole
  /// spread — the tap advances the PageController one page, i.e. one spread).
  Widget spreadItem(List<int> spread, List<PageImage> pages) {
    if (spread.length == 1) {
      return _pagedItem(pages[spread.first], spread.first);
    }
    return Row(
      children: [
        for (final i in spread) Expanded(child: _pagedItem(pages[i], i)),
      ],
    );
  }

  Widget fitCroppedPage(Widget image, WebUrl url, BoxFit fit) {
    final crop = sl<ReaderPrefs>().cropBorders ? _crop[url] : null;
    final size = _decodedSize[url];
    if (crop == null || size == null) return image;
    return FittedBox(
      fit: fit,
      clipBehavior: Clip.hardEdge,
      child: SizedBox(
        width: size.width * crop.w,
        height: size.height * crop.h,
        child: ClipRect(
          child: Stack(
            children: [
              Positioned(
                left: -size.width * crop.x,
                top: -size.height * crop.y,
                width: size.width,
                height: size.height,
                child: image,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
