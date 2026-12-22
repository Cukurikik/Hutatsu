// Vertical/webtoon strip body and zoom for the manga reader
// Extracted from manga_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:async';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import 'package:visibility_detector/visibility_detector.dart';
import '../../core/di/injector.dart';
import '../../core/models/page_content.dart';
import '../../core/reading/reader_prefs.dart';
import '../../core/reading/reader_settings.dart';
import 'manga_reader_models.dart';


/// Vertical/webtoon strip body and zoom for the manga reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class MangaReaderVerticalBody {
  MangaReaderVerticalBody({
    required this.contextOf,
    required this.mountedOf,
    required this.setState,
    required this.verticalControllerOf,
    required this.anchorIndexOf,
    required this.assignAnchorIndex,
    required this.centerKeyOf,
    required this.assignCenterKey,
    required this.assignStripReady,
    required this.stripReadyTimerOf,
    required this.assignStripReadyTimer,
    required this.lastDoubleTapPosOf,
    required this.assignLastDoubleTapPos,
    required Map<int, TransformationController> zoomControllers,
    required this.wScaleOf,
    required this.assignWScale,
    required this.wOffsetOf,
    required this.assignWOffset,
    required this.wZoomingOf,
    required this.assignWZooming,
    required this.wStartScaleOf,
    required this.assignWStartScale,
    required this.wStartFocalChildOf,
    required this.assignWStartFocalChild,
    required Map<int, double> visible,
    required Map<String, double> aspect,
    required Set<int> loaded,
    required this.animateDoubleTapZoomFn,
    required this.cancelDoubleTapZoomFn,
    required this.slotAtFn,
    required this.verticalItemFn,
    required this.chapterEndFooterFn
  }) : _zoomControllers = zoomControllers, _visible = visible, _aspect = aspect, _loaded = loaded;

  final BuildContext Function() contextOf;
  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final ScrollController Function() verticalControllerOf;
  ScrollController get _verticalController => verticalControllerOf();
  final int Function() anchorIndexOf;
  int get _anchorIndex => anchorIndexOf();
  final void Function(int) assignAnchorIndex;
  set _anchorIndex(int value) => assignAnchorIndex(value);
  final Key Function() centerKeyOf;
  Key get _centerKey => centerKeyOf();
  final void Function(Key) assignCenterKey;
  set _centerKey(Key value) => assignCenterKey(value);
  final void Function(bool) assignStripReady;
  set _stripReady(bool value) => assignStripReady(value);
  final Timer? Function() stripReadyTimerOf;
  Timer? get _stripReadyTimer => stripReadyTimerOf();
  final void Function(Timer?) assignStripReadyTimer;
  set _stripReadyTimer(Timer? value) => assignStripReadyTimer(value);
  final Offset? Function() lastDoubleTapPosOf;
  Offset? get _lastDoubleTapPos => lastDoubleTapPosOf();
  final void Function(Offset?) assignLastDoubleTapPos;
  set _lastDoubleTapPos(Offset? value) => assignLastDoubleTapPos(value);
  final Map<int, TransformationController> _zoomControllers;
  final double Function() wScaleOf;
  double get _wScale => wScaleOf();
  final void Function(double) assignWScale;
  set _wScale(double value) => assignWScale(value);
  final Offset Function() wOffsetOf;
  Offset get _wOffset => wOffsetOf();
  final void Function(Offset) assignWOffset;
  set _wOffset(Offset value) => assignWOffset(value);
  final bool Function() wZoomingOf;
  bool get _wZooming => wZoomingOf();
  final void Function(bool) assignWZooming;
  set _wZooming(bool value) => assignWZooming(value);
  final double Function() wStartScaleOf;
  double get _wStartScale => wStartScaleOf();
  final void Function(double) assignWStartScale;
  set _wStartScale(double value) => assignWStartScale(value);
  final Offset Function() wStartFocalChildOf;
  Offset get _wStartFocalChild => wStartFocalChildOf();
  final void Function(Offset) assignWStartFocalChild;
  set _wStartFocalChild(Offset value) => assignWStartFocalChild(value);
  final Map<int, double> _visible;
  final Map<String, double> _aspect;
  final Set<int> _loaded;
  final void Function(Matrix4 begin, Matrix4 end, {TransformationController? controller}) animateDoubleTapZoomFn;
  void _animateDoubleTapZoom(Matrix4 begin, Matrix4 end, { TransformationController? controller, }) => animateDoubleTapZoomFn(begin, end, controller: controller);
  final void Function([TransformationController? ctrl]) cancelDoubleTapZoomFn;
  void _cancelDoubleTapZoom([TransformationController? ctrl]) => cancelDoubleTapZoomFn(ctrl);
  final MangaPageSlot? Function(int i) slotAtFn;
  MangaPageSlot? _slotAt(int i) => slotAtFn(i);
  final Widget Function(BuildContext context, PageImage page, int index) verticalItemFn;
  Widget _verticalItem(BuildContext context, PageImage page, int index) => verticalItemFn(context, page, index);
  final Widget Function(int chapterIdx) chapterEndFooterFn;
  Widget _chapterEndFooter(int chapterIdx) => chapterEndFooterFn(chapterIdx);

  /// Webtoon pinch-zoom. The strip stays a lazy `ListView.builder` (one-finger
  /// scroll, controller, mark-read-on-bottom all untouched); zoom rides on top
  /// of it via a [MangaTwoFingerScaleRecognizer] that only enters the play once a
  /// *second* finger lands. That's the whole fix: the old
  /// `InteractiveViewer(panEnabled:false)` sat above the ListView and lost the
  /// gesture arena — the Scrollable's own vertical-drag recognizer claimed any
  /// two-finger gesture that carried the slightest net drag before the scale
  /// recognizer could, so the pinch never fired. This recognizer instead grabs
  /// the arena the instant the 2nd pointer goes down, before the drag
  /// recognizer can cross its slop, so the pinch reliably wins while a lone
  /// finger is still left entirely to the ListView.
  ///
  /// The scale/offset it produces feed a `Transform` wrapping the list, and the
  /// list is frozen ([NeverScrollableScrollPhysics]) only while a pinch is
  /// live so it can't scroll out from under the zoom. Two-finger drag pans a
  /// zoomed strip sideways; the offset is clamped so the content can't be
  /// pushed past its own edges.
  Widget buildVertical(List<PageImage> pages) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = constraints.biggest;
        return RawGestureDetector(
          behavior: HitTestBehavior.opaque,
          gestures: {
            DoubleTapGestureRecognizer:
                GestureRecognizerFactoryWithHandlers<
                  DoubleTapGestureRecognizer
                >(() => DoubleTapGestureRecognizer(), (r) {
                  r.onDoubleTapDown = (d) =>
                      _lastDoubleTapPos = d.localPosition;
                  r.onDoubleTap = () => toggleWebtoonZoom(viewport);
                }),
            MangaTwoFingerScaleRecognizer:
                GestureRecognizerFactoryWithHandlers<MangaTwoFingerScaleRecognizer>(
                  () => MangaTwoFingerScaleRecognizer(),
                  (r) {
                    r.onStart = onWebtoonScaleStart;
                    r.onUpdate = (d) => onWebtoonScaleUpdate(d, viewport);
                    r.onEnd = onWebtoonScaleEnd;
                  },
                ),
          },
          child: Transform(
            transform: webtoonTransform(_wScale, _wOffset),
            // Two slivers around [_anchorIndex] rather than one flat list.
            // Everything before the centre key lays out UPWARD into negative
            // offsets, so offset 0 is always the top of the anchor page and a
            // page above it finishing its decode — changing height — extends
            // the strip upward instead of shoving the page being read.
            //
            // A plain ListView pinned the viewport to a pixel offset computed
            // from placeholder heights, so every real height that arrived
            // moved the content under the reader. That is the scrambling.
            // Cap + centre the strip on tablet/TV widths; on a phone the
            // cap is the viewport itself, so nothing changes there.
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: webtoonStripWidth(viewport.width),
                ),
                child: CustomScrollView(
                  key: const ValueKey('manga-listview'),
              controller: _verticalController,
              center: _centerKey,
              physics: _wZooming ? const NeverScrollableScrollPhysics() : null,
              // Build and decode well past the viewport. Flutter's default is
              // 250 logical pixels, which on a strip whose pages run THOUSANDS
              // of pixels tall means a page only starts decoding as its top
              // edge arrives — so it arrives blank and fills in late, which is
              // what "pages don't load properly" is.
              //
              // Three quarters of a viewport in each direction — the same
              // reserve the reference Android readers use, for the same
              // reason. Bigger is not better: every laid-out page holds a
              // decoded bitmap, and this reader already fights the image
              // cache (see [_preload]).
              scrollCacheExtent: const ScrollCacheExtent.viewport(0.75),
              slivers: [
                // Pages above the anchor, nearest first — a sliver before the
                // centre is built in reverse, so item 0 here is the page
                // directly above the anchor.
                // Wrap-content, NOT a declared extent.
                //
                // Declaring each page's height let the sliver size the strip
                // without building it, which fixed a collapse — but it forces
                // every child to the height it was promised, and any page
                // whose promise was wrong drew with black around it. A page
                // with no measured aspect of its own falls back to the
                // CHAPTER's aspect, so every page shorter than page one got a
                // black band: caught on device with a speech bubble sliced in
                // half, the same letters continuing below the gap.
                //
                // A page is now exactly as tall as its image, which is the one
                // arrangement in which a gap cannot happen.
                SliverList.builder(
                  itemCount: _anchorIndex,
                  itemBuilder: (context, i) =>
                      verticalStripItem(context, pages, _anchorIndex - 1 - i),
                ),
                SliverList.builder(
                  key: _centerKey,
                  itemCount: pages.length - _anchorIndex,
                  itemBuilder: (context, i) =>
                      verticalStripItem(context, pages, _anchorIndex + i),
                ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// One page of the webtoon strip, by ABSOLUTE page index — shared by both
  /// slivers so a page builds identically whichever side of the anchor it
  /// falls on.
  ///
  /// The end-of-chapter footer rides along INSIDE the last item rather than
  /// being an extra one, so the item count stays == the page count and the
  /// slider's page mapping needs no adjustment for a phantom page.
  Widget verticalStripItem(
    BuildContext context,
    List<PageImage> pages,
    int index,
  ) {
    // The transition card rides with the LAST page of each chapter — which,
    // in a strip that holds several chapters, happens more than once. Its
    // height is declared in [_extentOf] so nothing is clipped.
    final page = _verticalItem(context, pages[index], index);
    final slot = _slotAt(index);
    final body = (slot?.isChapterEnd ?? false)
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [page, _chapterEndFooter(slot!.chapterIdx)],
          )
        : page;
    // What the page counter reads. Cheap — the detector only fires when a
    // page's visible fraction actually changes.
    final detector = VisibilityDetector(
      key: ValueKey('manga-page-$index'),
      onVisibilityChanged: (info) {
        if (!mounted) return;
        if (info.visibleFraction <= 0) {
          _visible.remove(index);
        } else {
          _visible[index] = info.visibleFraction;
        }
        // Learn the page's real shape from the same callback, so scrolling
        // back reserves what it actually takes.
        //
        // Only once the image has DRAWN. Before that the item is the
        // placeholder, whose height was computed from the aspect — measuring
        // it reads back our own guess and locks it in. The chapter-wide
        // aspect comes from the decoded first page instead (see
        // _detectWebtoon).
        //
        if (!_loaded.contains(index)) return;
        final size = info.size;
        if (size.width <= 0 || size.height <= 0) return;
        _aspect[pages[index].url] = size.height / size.width;
      },
      child: body,
    );
    // Reader v2: optional gap between strip pages. Padding sits OUTSIDE
    // the detector so aspect learning above never measures gap as page
    // shape, and the last page gets none — the chapter-end footer already
    // closes the strip. Guarded like the settings sheet: null only in a
    // test harness that never registered prefs.
    final gap = sl.isRegistered<ReaderPrefs>()
        ? sl<ReaderPrefs>().webtoonPageGap
        : 0.0;
    if (gap <= 0 || index >= pages.length - 1) return detector;
    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: detector,
    );
  }

  /// Holds the chapter's spinner over the strip until the strip is actually
  /// worth looking at.
  ///
  /// For a frame or two after the pages arrive, nothing has been laid out and
  /// maxScrollExtent is still 0 — measured on device, exactly that. With no
  /// extent the whole strip collapses and the LAST item surfaces, footer and
  /// all, so a chapter you just opened flashed its own "End of Chapter N" card
  /// over a page that had not loaded. On a slow source that flash lasted
  /// seconds and read as a black screen.
  ///
  /// The strip is still built and still loading underneath — this only covers
  /// it — so nothing is delayed by waiting.
  void armStripReady() {
    _stripReadyTimer?.cancel();
    _stripReady = false;
    // Whichever comes first: the first page drawn, or a short grace period so
    // a source that never answers cannot leave a spinner up forever.
    _stripReadyTimer = Timer.periodic(const Duration(milliseconds: 50), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      final laid =
          _verticalController.hasClients &&
          _verticalController.position.maxScrollExtent > 0;
      if (laid || _loaded.contains(0) || t.tick > 24) {
        t.cancel();
        _stripReadyTimer = null;
        setState(() => _stripReady = true);
      }
    });
  }

  /// Re-centres the strip on [index]. This is what replaces a `jumpTo` in
  /// webtoon mode.
  ///
  /// The anchor is structural — it decides which sliver a page is built into —
  /// so moving it is a setState, and the offset is zeroed on the next frame
  /// because offset 0 means "top of the anchor page" under the new layout.
  /// Unlike a pixel jump this needs no page heights, so it is exact on a
  /// chapter where nothing has loaded yet.
  void anchorToPage(int index) {
    final target = index < 0 ? 0 : index;
    if (_anchorIndex != target) {
      setState(() {
        _anchorIndex = target;
        _centerKey = ValueKey('manga-center-$target');
      });
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_verticalController.hasClients) return;
      _verticalController.jumpTo(0);
    });
  }

  Matrix4 webtoonTransform(double scale, Offset offset) => Matrix4.identity()
    ..translateByDouble(offset.dx, offset.dy, 0, 1.0)
    ..scaleByDouble(scale, scale, 1.0, 1.0);

  void setWebtoonTransform(Matrix4 transform) {
    final translation = transform.getTranslation();
    setState(() {
      _wScale = transform.getMaxScaleOnAxis();
      _wOffset = Offset(translation.x, translation.y);
    });
  }

  void toggleWebtoonZoom(Size viewport) {
    if (_wZooming) return;
    final scale = _wScale > 1.01 ? 1.0 : 2.0;
    final point = _lastDoubleTapPos ?? viewport.center(Offset.zero);
    final childPoint = (point - _wOffset) / _wScale;
    final offset = clampWebtoonOffset(
      point - childPoint * scale,
      viewport,
      scale,
    );
    final target = webtoonTransform(scale, offset);
    _cancelDoubleTapZoom();
    if (MediaQuery.disableAnimationsOf(contextOf())) {
      setWebtoonTransform(target);
      return;
    }
    _animateDoubleTapZoom(webtoonTransform(_wScale, _wOffset), target);
  }

  Offset clampWebtoonOffset(Offset offset, Size viewport, double scale) =>
      Offset(
        offset.dx.clamp(viewport.width * (1 - scale), 0.0),
        offset.dy.clamp(viewport.height * (1 - scale), 0.0),
      );

  void onWebtoonScaleStart(ScaleStartDetails d) {
    _cancelDoubleTapZoom();
    _wStartScale = _wScale;
    // The child-space point currently under the focal — held fixed for the
    // gesture so the zoom stays under the fingers and a two-finger drag pans.
    _wStartFocalChild = (d.localFocalPoint - _wOffset) / _wStartScale;
    setState(() => _wZooming = true);
  }

  void onWebtoonScaleUpdate(ScaleUpdateDetails d, Size viewport) {
    final s = (_wStartScale * d.scale).clamp(1.0, 4.0);
    // Solve the translation that keeps the grabbed child point under the
    // current focal: screen = s * child + offset.
    setState(() {
      _wScale = s;
      _wOffset = clampWebtoonOffset(
        d.localFocalPoint - _wStartFocalChild * s,
        viewport,
        s,
      );
    });
  }

  void onWebtoonScaleEnd(ScaleEndDetails d) {
    // Leaving _wZooming clears the hold on [_webtoonDecodeWidth], so the pages
    // on screen re-resolve at the zoomed resolution — soft during the pinch,
    // sharp the moment it settles. Same bargain a subsampling view makes.
    setState(() => _wZooming = false);
  }

  /// Bounds `_zoomControllers` so a long chapter doesn't retain one
  /// `TransformationController` per page ever visited (they're only ever
  /// added via `_pagedItem`'s `putIfAbsent`, never removed on their own) —
  /// disposes/drops any controller more than 3 pages from wherever the
  /// reader actually is right now. A page revisited after being evicted just
  /// gets a fresh, non-zoomed controller via `putIfAbsent`, same as a page
  /// that was never visited.
  void evictFarZoomControllers(int current) {
    final stale = _zoomControllers.keys
        .where((k) => (k - current).abs() > 3)
        .toList();
    for (final k in stale) {
      final controller = _zoomControllers.remove(k);
      if (controller == null) continue;
      _cancelDoubleTapZoom(controller);
      // Jangan dispose di tengah build pagedItem: item halaman
      // itu (atau cache PageView) masih memegang controller
      // ini dan rebuild berikutnya addListener ke controller
      // mati (terbukti lompat chapter via sheet ke chapter
      // 5 halaman, isi ulang 23). Keluarkan dari map sekarang
      // agar rebuild membuat controller baru, dispose yang
      // lama sesudah frame.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        controller.dispose();
      });
    }
  }
}
