// Page items, placeholders, dividers and chapter-end footer for the manga reader
// Extracted from manga_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/reading/reader_page_image.dart';
import '../../core/di/injector.dart';
import '../../core/models/episode.dart';
import '../../core/reading/chapter_nav.dart';
import '../../core/reading/manga_translation/manga_page_translation_models.dart';
import '../../core/reading/manga_translation/manga_page_translation_overlay.dart';
import '../../core/models/page_content.dart';
import '../../core/reading/reader_prefs.dart';
import '../../core/reading/tiles/tile_decoder.dart';
import '../../core/reading/tiles/tiled_page_image.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import 'reader_chrome.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'manga_reader_models.dart';


/// Page items, placeholders, dividers and chapter-end footer for the manga reader, extracted from the reader state as its own class
/// (god-file split round 3). Behaviour, text, gestures and focus order
/// are unchanged; everything the state owned arrives as a field,
/// getter, setter or callback, and context/mounted are read live.
class MangaReaderPageItems {
  MangaReaderPageItems({
    required this.contextOf,
    required this.indexOf,
    required this.chaptersOf,
    required this.pagesOf,
    required List<MangaPageSlot> slots,
    required List<int> stripChapters,
    required this.tileDecoderOf,
    required this.appendingOf,
    required this.pageIndexOf,
    required Map<String, MangaPageTranslationResult> translatedPages,
    required this.translationChapterIndexOf,
    required this.showChapterTranslationsOf,
    required this.assignLastDoubleTapPos,
    required Map<int, TransformationController> zoomControllers,
    required this.decodeWidthFn,
    required this.webtoonDecodeWidthFn,
    required Map<String, double> aspect,
    required Map<String, Size> pixelSize,
    required Map<String, Size> decodedSize,
    required Map<String, String> pageFile,
    required Map<String, ({double x, double y, double w, double h})> crop,
    required this.chapterAspectOf,
    required Set<int> loaded,
    required this.goToChapterFn,
    required this.effectiveFitFn,
    required this.dispatchTapFn,
    required this.toggleZoomFn,
    required this.chapterLabelFn,
    required this.onPagedItemPointerDownFn,
    required this.fitCroppedPageFn,
    required this.evictFarZoomControllersFn,
    required this.drawnLocallyFn,
    required this.pageProviderFn,
    required this.showPageActionsFn
  }) : _slots = slots, _stripChapters = stripChapters, _translatedPages = translatedPages, _zoomControllers = zoomControllers, _aspect = aspect, _pixelSize = pixelSize, _decodedSize = decodedSize, _pageFile = pageFile, _crop = crop, _loaded = loaded;

  final BuildContext Function() contextOf;
  final int Function() indexOf;
  int get _index => indexOf();
  final List<Episode> Function() chaptersOf;
  List<Episode> get _chapters => chaptersOf();
  final List<PageImage>? Function() pagesOf;
  List<PageImage>? get _pages => pagesOf();
  final List<MangaPageSlot> _slots;
  final List<int> _stripChapters;
  final TileDecoder Function() tileDecoderOf;
  TileDecoder get _tileDecoder => tileDecoderOf();
  final bool Function() appendingOf;
  bool get _appending => appendingOf();
  final int Function() pageIndexOf;
  int get _pageIndex => pageIndexOf();
  final Map<String, MangaPageTranslationResult> _translatedPages;
  final int? Function() translationChapterIndexOf;
  int? get _translationChapterIndex => translationChapterIndexOf();
  final bool Function() showChapterTranslationsOf;
  bool get _showChapterTranslations => showChapterTranslationsOf();
  final void Function(Offset?) assignLastDoubleTapPos;
  set _lastDoubleTapPos(Offset? value) => assignLastDoubleTapPos(value);
  final Map<int, TransformationController> _zoomControllers;
  final int Function(BuildContext context) decodeWidthFn;
  int _decodeWidth(BuildContext context) => decodeWidthFn(context);
  final int Function(BuildContext context) webtoonDecodeWidthFn;
  int _webtoonDecodeWidth(BuildContext context) => webtoonDecodeWidthFn(context);
  final Map<String, double> _aspect;
  final Map<String, Size> _pixelSize;
  final Map<String, Size> _decodedSize;
  final Map<String, String> _pageFile;
  final Map<String, ({double x, double y, double w, double h})> _crop;
  final double? Function() chapterAspectOf;
  double? get _chapterAspect => chapterAspectOf();
  final Set<int> _loaded;
  final void Function(int? newIndex) goToChapterFn;
  void _goToChapter(int? newIndex) => goToChapterFn(newIndex);
  final String Function(ReaderPrefs prefs) effectiveFitFn;
  String _effectiveFit(ReaderPrefs prefs) => effectiveFitFn(prefs);
  final void Function(Offset global) dispatchTapFn;
  void _dispatchTap(Offset global) => dispatchTapFn(global);
  final void Function(TransformationController ctrl) toggleZoomFn;
  void _toggleZoom(TransformationController ctrl) => toggleZoomFn(ctrl);
  final String? Function(int? i) chapterLabelFn;
  String? _chapterLabel(int? i) => chapterLabelFn(i);
  final void Function(TransformationController controller, Size viewport, PointerDownEvent event) onPagedItemPointerDownFn;
  void _onPagedItemPointerDown(TransformationController controller, Size viewport, PointerDownEvent event,) => onPagedItemPointerDownFn(controller, viewport, event);
  final Widget Function(Widget image, WebUrl url, BoxFit fit) fitCroppedPageFn;
  Widget _fitCroppedPage(Widget image, WebUrl url, BoxFit fit) => fitCroppedPageFn(image, url, fit);
  final void Function(int current) evictFarZoomControllersFn;
  void _evictFarZoomControllers(int current) => evictFarZoomControllersFn(current);
  final bool Function(PageImage page) drawnLocallyFn;
  bool _drawnLocally(PageImage page) => drawnLocallyFn(page);
  final ImageProvider Function(PageImage page, int width) pageProviderFn;
  ImageProvider _pageProvider(PageImage page, int width) => pageProviderFn(page, width);
  final Future<void> Function(PageImage page) showPageActionsFn;
  Future<void> _showPageActions(PageImage page) => showPageActionsFn(page);

  Widget pagedItem(PageImage page, int index) {
    final ctrl = _zoomControllers.putIfAbsent(
      index,
      () => TransformationController(),
    );
    _evictFarZoomControllers(_pageIndex);
    // RepaintBoundary: a page's own raster is expensive (a decoded bitmap up
    // to readerDecodeWidth), and without this it can get swept into the same
    // repaint as chrome/slider changes above it in the Stack — this pins it
    // to its own compositor layer so those don't re-raster the page. Purely
    // a compositing boundary: it sizes to its child exactly, no layout
    // change.
    return RepaintBoundary(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = _decodeWidth(context);
          final viewport = constraints.biggest;
          final size = _decodedSize[page.url] ?? _pixelSize[page.url];
          final crop = sl<ReaderPrefs>().cropBorders ? _crop[page.url] : null;
          final fit = mangaPageBoxFit(
            _effectiveFit(sl<ReaderPrefs>()),
            pageAspect: size == null
                ? null
                : size.aspectRatio * (crop == null ? 1 : crop.w / crop.h),
            screenAspect: viewport.aspectRatio,
          );
          final innerFit = crop == null ? fit : BoxFit.fill;
          final fittedPage = _fitCroppedPage(
            withPageTranslation(
              ReaderPageImage(
                pageUrl: PageUrl(page.url),
                image: _pageProvider(page, width),
                fit: innerFit,
                onLoaded: () => _loaded.add(index),
                placeholderBuilder: (context, progress) => _drawnLocally(page)
                    ? Center(
                        child: shimmerSlot(
                          context,
                          label: '${index + 1}',
                          progress: progress,
                        ),
                      )
                    : SizedBox.expand(
                        child: ColoredBox(color: AppColors.surface2),
                      ),
                errorBuilder: (_, _, _) => Icon(
                  Icons.broken_image_outlined,
                  color: AppColors.textPrimary.withValues(alpha: 0.38),
                  size: 48,
                ),
              ),
              page: page,
              index: index,
              fit: innerFit,
            ),
            page.url,
            fit,
          );
          // A loose Center lets the image shrink to its intrinsic aspect
          // before BoxFit runs. Explicit width/height modes need the viewport
          // as their fitting box, including when the page was cropped.
          final image = fit == BoxFit.fitWidth || fit == BoxFit.fitHeight
              ? SizedBox.expand(child: fittedPage)
              : Center(child: fittedPage);
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => _dispatchTap(d.globalPosition),
            onDoubleTapDown: (d) => _lastDoubleTapPos = d.localPosition,
            onDoubleTap: () => _toggleZoom(ctrl),
            onLongPress: () => _showPageActions(page),
            child: Listener(
              behavior: HitTestBehavior.opaque,
              onPointerDown: (event) =>
                  _onPagedItemPointerDown(ctrl, viewport, event),
              child: AnimatedBuilder(
                animation: ctrl,
                builder: (context, child) => ClipRect(
                  child: Transform(
                    key: ValueKey('manga-page-transform-$index'),
                    alignment: Alignment.topLeft,
                    transform: ctrl.value,
                    child: child,
                  ),
                ),
                child: image,
              ),
            ),
          );
        },
      ),
    );
  }

  /// Webtoon mode has its own zones: top and bottom scroll a screenful, the
  /// middle opens the controls. There are no pages to turn in a continuous
  /// strip, so tapping used to do nothing here but toggle chrome.
  /// The slot for strip position [i], or null when the strip has not caught up
  /// (a frame between the pages landing and the slots being filled).
  MangaPageSlot? slotAt(int i) => (i >= 0 && i < _slots.length) ? _slots[i] : null;

  /// Height to hold for a page that hasn't drawn yet.
  ///
  /// It used to be a flat 200px against a page that renders at fifteen hundred
  /// or more, so every load grew the list by most of a screen: the page you
  /// were reading slid away under you, and `maxScrollExtent` moved so much
  /// that anything derived from it was noise. Reserving the real shape is what
  /// makes the list stop moving.
  double reservedHeight(BuildContext context, int index) {
    final pages = _pages;
    final url = (pages != null && index >= 0 && index < pages.length)
        ? pages[index].url
        : null;
    return reservedPageHeight(
      MediaQuery.sizeOf(context).width,
      measured: url == null ? null : _aspect[url],
      chapter: _chapterAspect,
    );
  }

  Widget verticalItem(BuildContext context, PageImage page, int index) {
    final fitMode = _effectiveFit(sl<ReaderPrefs>());
    final fit = mangaVerticalBoxFit(fitMode);
    final cropped =
        sl<ReaderPrefs>().cropBorders && _crop.containsKey(page.url);
    final viewportFit = fitMode == 'height' || fitMode == 'original';
    final image = withPageTranslation(
      cropped || viewportFit
          ? plainPageImage(
              context,
              page,
              index,
              fit: cropped ? BoxFit.fill : fit,
            )
          : verticalPageImage(context, page, index),
      page: page,
      index: index,
      fit: cropped ? BoxFit.fill : fit,
    );
    final fitted = _fitCroppedPage(image, page.url, fit);
    final crop = cropped ? _crop[page.url] : null;
    final size = _decodedSize[page.url] ?? _pixelSize[page.url];
    final pageBody = size == null || (!viewportFit && crop == null)
        ? fitted
        : LayoutBuilder(
            builder: (context, constraints) {
              final pixels = Size(
                size.width * (crop?.w ?? 1),
                size.height * (crop?.h ?? 1),
              );
              final height = viewportFit
                  ? applyBoxFit(
                      fit,
                      pixels,
                      Size(
                        constraints.maxWidth,
                        MediaQuery.sizeOf(context).height,
                      ),
                    ).destination.height
                  : constraints.maxWidth / pixels.aspectRatio;
              return SizedBox(height: height, child: fitted);
            },
          );
    return RepaintBoundary(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapUp: (d) => _dispatchTap(d.globalPosition),
        onLongPress: () => _showPageActions(page),
        child: pageBody,
      ),
    );
  }

  /// Adds the translated text as a sibling of the exact image widget, inside
  /// the same page, crop and zoom transforms. The default reader path returns
  /// [image] unchanged when no translation was explicitly requested.
  Widget withPageTranslation(
    Widget image, {
    required PageImage page,
    required int index,
    required BoxFit fit,
  }) {
    final chapterIndex = slotAt(index)?.chapterIdx ?? _index;
    final result = _translatedPages[page.url];
    if (!_showChapterTranslations ||
        _translationChapterIndex != chapterIndex ||
        result == null ||
        result.regions.isEmpty) {
      return image;
    }
    final translationAppearance = sl<ReaderPrefs>();
    return Stack(
      fit: StackFit.passthrough,
      children: [
        image,
        Positioned.fill(
          child: MangaPageTranslationOverlay(
            result: result,
            fit: fit,
            textStyle: TextStyle(
              color: translationAppearance.mangaTranslationTextColor,
              fontSize: translationAppearance.mangaTranslationFontSize,
              fontWeight: FontWeight.w600,
            ),
            backgroundColor: translationAppearance
                .mangaTranslationBackgroundColor
                .withValues(
                  alpha:
                      translationAppearance.mangaTranslationBackgroundOpacity,
                ),
          ),
        ),
      ],
    );
  }

  /// Tiles the page when tiling is on and everything it needs is in hand;
  /// otherwise draws it whole, exactly as before. Every null check below is
  /// load-bearing — a page with no recorded file or no true pixel size takes
  /// the plain path, not a guessed one.
  Widget verticalPageImage(BuildContext context, PageImage page, int index) {
    final pixels = _pixelSize[page.url];
    final file = _pageFile[page.url];
    final canTile =
        !sl<ReaderPrefs>().cropBorders &&
        pixels != null &&
        file != null &&
        // Below about two screens there is nothing to win and the plain path
        // is simpler and faster.
        (pixels.height / pixels.width * _webtoonDecodeWidth(context)) >
            MediaQuery.sizeOf(context).height * 2;

    if (canTile) {
      return TiledPageImage(
        path: file,
        imageWidth: pixels.width.round(),
        imageHeight: pixels.height.round(),
        decoder: _tileDecoder,
        fallbackBuilder: () => plainPageImage(context, page, index),
      );
    }
    return plainPageImage(context, page, index);
  }

  /// The old, untiled page draw — used directly when tiling is off or not
  /// possible for this page, and as [TiledPageImage]'s fallback.
  Widget plainPageImage(
    BuildContext context,
    PageImage page,
    int index, {
    BoxFit? fit,
  }) {
    final width = _webtoonDecodeWidth(context);
    return ReaderPageImage(
      pageUrl: PageUrl(page.url),
      image: _pageProvider(page, width),
      width: double.infinity,
      fit: fit ?? mangaVerticalBoxFit(_effectiveFit(sl<ReaderPrefs>())),
      onLoaded: () => _loaded.add(index),
      placeholderBuilder: (context, progress) =>
          pagePlaceholder(context, index, progress),
      errorBuilder: (_, _, _) => SizedBox(
        height: 200,
        child: Icon(
          Icons.broken_image_outlined,
          color: AppColors.textPrimary.withValues(alpha: 0.38),
          size: 48,
        ),
      ),
    );
  }

  /// The strip, before there are any pages to put in it.
  ///
  /// Deliberately the same slots [pagePlaceholder] draws, so the moment the
  /// page list lands the screen does not change character — the skeletons are
  /// simply replaced one by one by the art.
  /// The shimmering surface a page shows in its own place until its image
  /// arrives. Only pages use it — see the `_loading` branch of [_buildBody]
  /// for why the chapter fetch deliberately looks like something else.
  /// What a page shows while it is still coming: a progress ring, and nothing
  /// else.
  ///
  /// It used to be a shimmering slab with "Page 7 · 45%" written across it,
  /// which on a page several screens tall reads as a loading SCREEN rather
  /// than a page that has not arrived. A ring on the reader's own background
  /// says the same thing and gets out of the way.
  ///
  /// Determinate as soon as the download reports a total, so a page that is
  /// nearly there looks nearly there.
  Widget shimmerSlot(
    BuildContext context, {
    required String label,
    double? progress,
    double? band,
  }) {
    return repeatDown(
      band,
      SizedBox(
        width: 36,
        height: 36,
        child: CircularProgressIndicator(
          value: progress,
          // The current Material 3 drawing, set property by property. The
          // `year2023: false` shorthand does the same thing but is deprecated.
          strokeWidth: 3,
          strokeCap: StrokeCap.round,
          trackGap: 4,
          color: AppColors.accent,
          backgroundColor: AppColors.textSecondary.withValues(alpha: 0.16),
        ),
      ),
    );
  }

  /// Repeats [child] roughly once per screenful down a tall slot.
  ///
  /// A manhwa page runs several screens tall, and now that the slot is sized
  /// correctly BEFORE the image arrives (see [_measureFromFile]) a single
  /// centred spinner sits thousands of pixels away — off screen. What you got
  /// instead was a black slab with nothing on it, which is exactly the "it
  /// just shows black" report. Measuring ahead made that worse, not better,
  /// because the slots got bigger.
  ///
  /// So the indicator appears about once per screen: wherever you are in a
  /// page that has not arrived, one is in view telling you which page it is
  /// and how far along it is. Capped, because a very tall page must not turn
  /// into a hundred widgets.
  Widget repeatDown(double? band, Widget child) {
    if (band == null || band <= 0) return Center(child: child);
    return LayoutBuilder(
      builder: (context, c) {
        final h = c.maxHeight;
        if (!h.isFinite || h <= band) return Center(child: child);
        final n = math.min((h / band).ceil(), 10);
        return Column(
          children: [
            for (var i = 0; i < n; i++) Expanded(child: Center(child: child)),
          ],
        );
      },
    );
  }

  /// Shown in a page's place until its image arrives.
  ///
  /// Holds the page's real height (see [reservedHeight]) so nothing shifts
  /// when the image lands, and sweeps a soft highlight across itself so the
  /// wait reads as loading rather than as a dead grey slab. The page number
  /// sits in the middle: on a slow source it is the only evidence the reader
  /// is where you think it is.
  ///
  /// A sweeping gradient rather than a pulsing block — a pulse dims the whole
  /// screen at once when several placeholders are visible, which is precisely
  /// the "broken app" look it was meant to avoid.
  Widget pagePlaceholder(BuildContext context, int index, [double? progress]) {
    return SizedBox(
      height: reservedHeight(context, index),
      width: double.infinity,
      child: shimmerSlot(
        context,
        label: '${index + 1}',
        progress: progress,
        band: MediaQuery.sizeOf(context).height,
      ),
    );
  }

  /// End-of-chapter card, shown under the last page of the webtoon strip.
  ///
  /// Part of the scrolling content rather than floating over it, so it can
  /// never sit on top of the art. Reading the last page now ends the way it
  /// should: the page finishes, then the card, then a pull opens the next
  /// chapter — the three line up instead of overlapping.
  /// The marker between two chapters that are BOTH already in the strip.
  ///
  /// Reading here is continuous — the next chapter's pages are directly below
  /// — so this has nothing to ask and nothing to load. It only says which
  /// chapter you are crossing into, so the hand-off is not silent.
  ///
  /// Deliberately quiet: no button, because there is nothing to press that
  /// scrolling would not do for you, and tapping one used to tear the strip
  /// down to rebuild a chapter already an inch below.
  Widget chapterDivider(int fromIdx, int toIdx) {
    final rule = Expanded(
      child: Container(
        height: 1,
        color: AppColors.textSecondary.withValues(alpha: 0.18),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 30, 24, 30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              rule,
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Icon(
                  Icons.south_rounded,
                  size: 15,
                  color: AppColors.textSecondary.withValues(alpha: 0.55),
                ),
              ),
              rule,
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'UP NEXT',
            style: AppText.caption.copyWith(
              color: AppColors.textSecondary.withValues(alpha: 0.55),
              fontSize: 10,
              letterSpacing: 1.4,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            _chapterLabel(toIdx) ?? '',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.body.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 14.5,
            ),
          ),
        ],
      ),
    );
  }

  /// The card between two chapters, for the chapter ENDING at this point —
  /// [chapterIdx], not necessarily the one being read. The strip can hold
  /// several chapters, so there can be several of these in it.
  Widget chapterEndFooter(int chapterIdx) {
    final nextIdx = adjacentChapterIndex(_chapters, chapterIdx, step: 1);

    // The next chapter is already sitting below this card — so this is a
    // divider between two chapters in one strip, not the end of the road.
    //
    // Offering "Chapter 2 →" here was wrong twice over: it appeared in the
    // MIDDLE of a scroll with nothing ended, and tapping it tore the strip
    // down and rebuilt it for a chapter already loaded two inches below. A
    // quiet marker is all this position wants; keep scrolling and you are
    // there.
    if (nextIdx != null && _stripChapters.contains(nextIdx)) {
      return chapterDivider(chapterIdx, nextIdx);
    }

    final hasNext = nextIdx != null;
    final next = _chapterLabel(nextIdx);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 34, 20, 48),
      child: Column(
        children: [
          Text(
            'FINISHED',
            style: AppText.caption.copyWith(
              color: AppColors.textSecondary.withValues(alpha: 0.5),
              fontSize: 10,
              letterSpacing: 1.4,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            _chapterLabel(chapterIdx) ?? 'this chapter',
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.body.copyWith(
              color: AppColors.textPrimary,
              fontWeight: FontWeight.w600,
              fontSize: 14.5,
            ),
          ),
          if (hasNext) ...[
            const SizedBox(height: 20),
            // The next chapter is being pulled onto the strip right now — say
            // so, rather than offering a button that races the fetch.
            if (_appending)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(
                      strokeWidth: 3,
                      strokeCap: StrokeCap.round,
                      trackGap: 4,
                      color: AppColors.accent,
                      backgroundColor: AppColors.textSecondary.withValues(
                        alpha: 0.16,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    next ?? contextOf().l10n.nextChapter,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.caption.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              )
            else ...[
              Text(
                'UP NEXT',
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary.withValues(alpha: 0.5),
                  fontSize: 10,
                  letterSpacing: 1.4,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              ReaderPillSurface(
                radius: 22,
                onTap: () => _goToChapter(nextIdx),
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 11,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        next ?? contextOf().l10n.nextChapter,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppText.body.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 17,
                      color: AppColors.accent,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                contextOf().l10n.orKeepPulling,
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary.withValues(alpha: 0.7),
                  fontSize: 10.5,
                ),
              ),
            ],
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 14),
              child: Text(
                contextOf().l10n.thatSTheLastChapter,
                style: AppText.caption.copyWith(color: AppColors.textSecondary),
              ),
            ),
        ],
      ),
    );
  }
}
