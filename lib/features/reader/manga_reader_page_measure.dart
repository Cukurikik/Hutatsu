// Page byte fetching, measuring and aspect recording for the manga reader
// Extracted from manga_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import '../../core/reading/reader_image_budget.dart';
import '../../core/reading/crop_borders.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import '../../core/di/injector.dart';
import '../../core/models/page_content.dart';
import '../../core/reading/page_file_cache.dart';
import '../../core/reading/reader_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';


/// Page byte fetching, measuring and aspect recording for the manga reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class MangaReaderPageMeasure {
  MangaReaderPageMeasure({
    required this.mountedOf,
    required this.setState,
    required this.verticalControllerOf,
    required this.anchorIndexOf,
    required this.pagesOf,
    required this.pageFilesOf,
    required this.pageIndexOf,
    required this.assignPageIndex,
    required Map<int, TransformationController> zoomControllers,
    required this.pagedPinchActiveOf,
    required this.pagedZoomedOf,
    required this.assignPagedZoomed,
    required this.seekingOf,
    required this.preloadFn,
    required this.aspectFlushOf,
    required this.assignAspectFlush,
    required this.activeSpreadsFn,
    required Map<String, double> aspect,
    required Map<String, Size> pixelSize,
    required Map<String, Size> decodedSize,
    required Set<String> cropChecked,
    required Map<String, String> pageFile,
    required Map<String, ({double x, double y, double w, double h})> crop,
    required this.saveProgressFn,
    required this.effectiveFitFn,
    required this.drawnLocallyFn,
    required this.pageProviderFn
  }) : _zoomControllers = zoomControllers, _aspect = aspect, _pixelSize = pixelSize, _decodedSize = decodedSize, _cropChecked = cropChecked, _pageFile = pageFile, _crop = crop;

  final bool Function() mountedOf;

  /// The owning state's mounted flag, read live at each check.
  bool get mounted => mountedOf();
  final void Function(void Function()) setState;
  final ScrollController Function() verticalControllerOf;
  ScrollController get _verticalController => verticalControllerOf();
  final int Function() anchorIndexOf;
  int get _anchorIndex => anchorIndexOf();
  final List<PageImage>? Function() pagesOf;
  List<PageImage>? get _pages => pagesOf();
  final PageFileCache Function() pageFilesOf;
  PageFileCache get _pageFiles => pageFilesOf();
  final int Function() pageIndexOf;
  int get _pageIndex => pageIndexOf();
  final void Function(int) assignPageIndex;
  set _pageIndex(int value) => assignPageIndex(value);
  final Map<int, TransformationController> _zoomControllers;
  final bool Function() pagedPinchActiveOf;
  bool get _pagedPinchActive => pagedPinchActiveOf();
  final bool Function() pagedZoomedOf;
  bool get _pagedZoomed => pagedZoomedOf();
  final void Function(bool) assignPagedZoomed;
  set _pagedZoomed(bool value) => assignPagedZoomed(value);
  final bool Function() seekingOf;
  bool get _seeking => seekingOf();
  final void Function(int index, List<PageImage> pages) preloadFn;
  void _preload(int index, List<PageImage> pages) => preloadFn(index, pages);
  final Timer? Function() aspectFlushOf;
  Timer? get _aspectFlush => aspectFlushOf();
  final void Function(Timer?) assignAspectFlush;
  set _aspectFlush(Timer? value) => assignAspectFlush(value);
  final List<List<int>>? Function() activeSpreadsFn;
  List<List<int>>? _activeSpreads() => activeSpreadsFn();
  final Map<String, double> _aspect;
  final Map<String, Size> _pixelSize;
  final Map<String, Size> _decodedSize;
  final Set<String> _cropChecked;
  final Map<String, String> _pageFile;
  final Map<String, ({double x, double y, double w, double h})> _crop;
  final void Function({required bool flush, bool complete}) saveProgressFn;
  void _saveProgress({required bool flush, bool complete = false}) => saveProgressFn(flush: flush, complete: complete);
  final String Function(ReaderPrefs prefs) effectiveFitFn;
  String _effectiveFit(ReaderPrefs prefs) => effectiveFitFn(prefs);
  final bool Function(PageImage page) drawnLocallyFn;
  bool _drawnLocally(PageImage page) => drawnLocallyFn(page);
  final ImageProvider Function(PageImage page, int width) pageProviderFn;
  ImageProvider _pageProvider(PageImage page, int width) => pageProviderFn(page, width);

  /// Downloads one page's bytes, and learns its shape on the way past.
  ///
  /// Deliberately NOT precacheImage. A page decodes to width x height x 4 —
  /// around 28MB at our decode width — so precaching even a few pushed the
  /// already-decoded ones straight back out of the image cache and the reader
  /// paid to decode them again on the way past. Cache the original bytes;
  /// resizing on disk can squash tall images before the tile decoder sees them.
  Future<void> fetchPageBytes(PageImage p, int index, int width) async {
    // A tile crop needs a real file on disk, which most pages do not start
    // with — resolve one here, off the same preload pass that measures the
    // page, so it is ready by the time the page is built.
    if (!_pageFile.containsKey(p.url)) {
      final f = await _pageFiles.fileFor(p.url, p.headers);
      if (f != null && mounted) {
        // Read the TRUE pixel size here rather than leaving it to the measure
        // paths below, because neither can supply it for every page kind: a
        // page the native side draws never reaches [measureFromFile], and
        // [measureFromProvider] only ever knows the size it decoded AT, not
        // the size the file really is. Getting that wrong means a tile crop
        // addressed in the wrong space — and a page cropped wrong is a visibly
        // broken page, not a slow one.
        await recordPageFile(f, p.url);
      }
    }
    // A page the NATIVE side draws must be measured from what the native side
    // draws — never from the url.
    //
    // These are the sources that serve their pages scrambled and reassemble
    // them in their own interceptor. Fetching the url from Dart gets the
    // scrambled bytes, whose dimensions need not match the reassembled page at
    // all; reserving a slot from those and then rendering the real one leaves
    // black space around it. It also downloads every page twice, once here and
    // once natively, for nothing.
    // Trimming borders means looking at the pixels, which the header-only
    // path below deliberately never does. Opting in to the crop is opting in
    // to that decode.
    if (_drawnLocally(p) ||
        sl<ReaderPrefs>().cropBorders ||
        _effectiveFit(sl<ReaderPrefs>()) == 'smart' ||
        _effectiveFit(sl<ReaderPrefs>()) == 'height' ||
        _effectiveFit(sl<ReaderPrefs>()) == 'original') {
      await measureFromProvider(p, width);
      return;
    }
    final stream = DefaultCacheManager().getFileStream(
      p.url,
      headers: p.headers,
    );
    await for (final r in stream) {
      if (r is FileInfo) {
        if (!mounted) return;
        await recordPageFile(r.file, p.url);
        // Shape read off the file BEFORE the page is ever built — see
        // [measureFromFile] for why that matters so much here.
        if (!_aspect.containsKey(p.url)) {
          await measureFromFile(r.file, p.url, index);
        }
        return;
      }
    }
  }

  /// Records a page's shape, and — when the reader is trimming borders — the
  /// part of it that is actually artwork.
  ///
  /// The aspect stored is the CROPPED one, so the slot reserved for the page
  /// is the size the page will really draw at. Storing the full aspect and
  /// then drawing a cropped image would just move the flat band from inside
  /// the picture to underneath it.
  Future<void> recordShape(WebUrl url, ui.Image image, int w, int h) async {
    if (sl<ReaderPrefs>().cropBorders && !_cropChecked.contains(url)) {
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (!mounted || !sl<ReaderPrefs>().cropBorders) return;
        if (data != null) {
          final r = findContentRect(data.buffer.asUint8List(), w, h);
          final cw = r.right - r.left, ch = r.bottom - r.top;
          if (cw > 0 && ch > 0 && (cw != w || ch != h)) {
            _crop[url] = (x: r.left / w, y: r.top / h, w: cw / w, h: ch / h);
          }
          _cropChecked.add(url);
        }
      } catch (_) {
        // Keep displaying the full image if reading its pixels fails.
      }
    }
    if (!mounted) return;
    _decodedSize[url] = Size(w.toDouble(), h.toDouble());
    final crop = sl<ReaderPrefs>().cropBorders ? _crop[url] : null;
    _aspect[url] = crop == null ? h / w : (h * crop.h) / (w * crop.w);
    flushAspects();
  }

  /// Resolves a natively-drawn page far enough to learn its real shape.
  ///
  /// This is the only honest measurement for a page whose bytes the extension
  /// rewrites — it asks the very provider that will draw it. It costs a decode,
  /// which is why it is only ever done for pages [_preload] was going to fetch
  /// anyway, and why [ReaderImageBudget] raises the image cache while a chapter
  /// is open.
  Future<void> measureFromProvider(PageImage p, int width) async {
    if (!mounted ||
        (_decodedSize.containsKey(p.url) &&
            (!sl<ReaderPrefs>().cropBorders || _cropChecked.contains(p.url)))) {
      return;
    }
    final done = Completer<void>();
    final stream = _pageProvider(p, width).resolve(ImageConfiguration.empty);
    late final ImageStreamListener listener;
    listener = ImageStreamListener(
      (info, _) {
        final w = info.image.width, h = info.image.height;
        stream.removeListener(listener);
        unawaited(() async {
          try {
            if (mounted && w > 0 && h > 0) {
              await recordShape(p.url, info.image, w, h);
            }
          } finally {
            info.dispose();
            if (!done.isCompleted) done.complete();
          }
        }());
      },
      onError: (_, _) {
        stream.removeListener(listener);
        if (!done.isCompleted) done.complete();
      },
    );
    stream.addListener(listener);
    return done.future;
  }

  /// Reads a page's true shape out of the downloaded file's header, without
  /// decoding the image.
  ///
  /// This is the fix for manhwa. A comic page is about one screen tall, so a
  /// placeholder guessing wrong is a small correction. A manhwa page is
  /// SEVERAL screens tall — the guess reserves one screen, the real image
  /// wants five, and the page grows by thousands of pixels while you are
  /// standing inside it. Anchoring cannot save you there: the anchor pins the
  /// page's TOP, and everything you are reading is below that top, so it all
  /// slides down. Measured on device, a page finishing its decode moved the
  /// panel being read ~700px down the screen with no input at all.
  ///
  /// So the shape is learned from the bytes [_preload] has already fetched,
  /// one download ahead of where you are reading. By the time a page reaches
  /// the viewport its slot is already the right size and there is nothing left
  /// to correct. `ImageDescriptor` parses the header only — no full decode, no
  /// bitmap, nothing added to the image cache.
  /// Records a page's true pixel size, read header-only from the file
  /// [PageFileCache] resolved for it. Header-only on purpose: the point is to
  /// avoid decoding the page, so pulling the whole thing in to ask how big it
  /// is would defeat the feature it serves.
  Future<void> recordPageFile(File file, WebUrl url) async {
    if (_pageFile[url] == file.path && _pixelSize.containsKey(url)) return;
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? desc;
    try {
      buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
      desc = await ui.ImageDescriptor.encoded(buffer);
      final w = desc.width, h = desc.height;
      if (w <= 0 || h <= 0 || !mounted) return;
      _pixelSize[url] = Size(w.toDouble(), h.toDouble());
      _pageFile[url] = file.path;
      flushAspects();
    } catch (_) {
      // Unreadable means no tiling for this page, which is the same as not
      // having a file at all — the plain path draws it.
    } finally {
      desc?.dispose();
      buffer?.dispose();
    }
  }

  Future<void> measureFromFile(File file, WebUrl url, int index) async {
    if (!mounted || _aspect.containsKey(url)) return;
    // ONLY pages below the one being read.
    //
    // Resizing a slot at or above the reading position pushes everything under
    // it down — that is the "it slides down while I'm reading" report, and it
    // is why the idle re-anchor alone was not enough: between stopping and the
    // anchor catching up, every page from the anchor down to you can still
    // shove you.
    //
    // Below the reading position there is nothing to shove: the strip simply
    // grows downward into space nobody is looking at. And because [_preload]
    // runs ahead, a page is measured while it is still below you and is the
    // right size by the time you arrive — so it never resizes under you at
    // all. Pages you have already passed keep their estimate, which costs
    // nothing but a slightly inexact scrollbar.
    if (index < _pageIndex) return;
    if (index == _pageIndex) {
      // The page you are standing in — allowed ONLY while you are at its very
      // top, where it can grow downward without moving anything on screen.
      // That is the chapter-open case, and skipping it cost a measured 316px
      // lurch the moment page one's image landed. Once you have scrolled into
      // the page its top is above you, and resizing it would shove the panel
      // you are reading.
      if (index != _anchorIndex || !_verticalController.hasClients) return;
      if (_verticalController.position.pixels > 0) return;
    }
    ui.ImmutableBuffer? buffer;
    ui.ImageDescriptor? desc;
    try {
      // fromFilePath, NOT readAsBytes + fromUint8List. The latter pulls the
      // whole page into the Dart heap and then copies it again — several MB
      // per page, on the UI isolate, while you are scrolling. This hands the
      // path to the engine and never materialises the bytes in Dart at all.
      buffer = await ui.ImmutableBuffer.fromFilePath(file.path);
      desc = await ui.ImageDescriptor.encoded(buffer);
      final w = desc.width, h = desc.height;
      if (w <= 0 || h <= 0 || !mounted) return;
      _aspect[url] = h / w;
      _pixelSize[url] = Size(w.toDouble(), h.toDouble());
      flushAspects();
    } catch (_) {
      // An unreadable file is the image loader's problem, not ours — it will
      // show its own error. Leaving the aspect unset just means the old guess.
    } finally {
      desc?.dispose();
      buffer?.dispose();
    }
  }

  /// Batches newly-measured shapes into one rebuild.
  ///
  /// [_preload] fetches several pages at once, and calling setState per page
  /// would lay the strip out several times for one scroll — which is how an
  /// earlier attempt at measuring ahead ended up tripling scroll bounce.
  void flushAspects() {
    if (_aspectFlush?.isActive ?? false) return;
    _aspectFlush = Timer(const Duration(milliseconds: 250), () {
      if (!mounted) return;
      if (!_verticalController.hasClients) {
        setState(() {});
        return;
      }
      // Never while the finger is down or the fling is running. setState here
      // rebuilds every laid-out page, and doing that mid-scroll is a stutter
      // you can feel. These corrections only ever apply to pages BELOW the
      // reader, so nothing is lost by waiting for the scroll to settle.
      if (_verticalController.position.isScrollingNotifier.value) {
        _aspectFlush = Timer(
          const Duration(milliseconds: 250),
          () => flushAspects(),
        );
        return;
      }
      // Hold `pixels` — NOT the distance from the top of the strip.
      //
      // Offset 0 is the anchor page's top, so a page ABOVE the anchor getting
      // its true height only pushes minScrollExtent further negative; at the
      // same `pixels` the anchor is still in the same place on screen and
      // nothing you are looking at moves. Restoring the distance-from-top
      // instead would faithfully re-apply every correction made above you,
      // which is precisely the shove this is here to stop.
      final pixels = _verticalController.position.pixels;
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_verticalController.hasClients) return;
        final p = _verticalController.position;
        if ((p.pixels - pixels).abs() < 0.5) return;
        _verticalController.jumpTo(
          pixels.clamp(p.minScrollExtent, p.maxScrollExtent),
        );
      });
    });
  }

  void onPageChanged(int index) {
    // `index` is a spread index when the double-page view is active, else a
    // real page index. Map it back to a real page so `_pageIndex` NEVER holds
    // a spread index — every downstream consumer (`_saveProgress`, resume,
    // mark-read, scrobble, the slider, the "pg x/N" label) reads it as an
    // actual page. Using the highest page of the spread means the final spread
    // yields the final page, so `ReadStore.finished` still fires at the end.
    final spreads = _activeSpreads();
    // The transition page sits past the last real one. Leave _pageIndex on the
    // final page rather than letting it run out of range — everything
    // downstream (the pg x/N label, resume, mark-read, scrobble, the slider)
    // reads it as a real page.
    final count = spreads?.length ?? _pages?.length ?? 0;
    if (index >= count) return;
    final page = spreads == null
        ? index
        : spreads[index].reduce((a, b) => a > b ? a : b);
    // Just the notifier, not setState — see the field comment on
    // _pageIndexVN. The next-chapter overlay and chrome's page counter each
    // listen for this themselves.
    _pageIndex = page;
    if (!_pagedPinchActive) {
      final zoomed =
          (_zoomControllers[page]?.value.getMaxScaleOnAxis() ?? 1.0) > 1.01;
      if (zoomed != _pagedZoomed) {
        setState(() => _pagedZoomed = zoomed);
      }
    }
    // A slider drag drives this too (jumpToPage fires onPageChanged) —
    // _commitSeek does the preload/save exactly once when the drag ends.
    if (_seeking) return;
    final pages = _pages;
    if (pages != null) _preload(page, pages);
    _saveProgress(flush: false);
  }
}
