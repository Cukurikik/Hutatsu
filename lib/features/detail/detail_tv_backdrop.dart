// Backdrop art, title logo and shared metrics for the TV detail page.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/cache/app_image_cache.dart';
import '../../core/di/injector.dart';
import '../../core/metadata/title_logo_service.dart';
import '../../core/models/media_item.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/tv/tv_art.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Building blocks of the TV detail page: the full-screen backdrop, the title
// logo, the action buttons, the episode cards and the cast / related rows.

/// Left and right inset of the TV detail content.
const double kTvDetailEdge = 48;

/// Width of an episode card on the TV detail page (16:9).
const double kTvEpisodeCardWidth = 248;

/// How far from a row's edge a focused card may sit before the row slides.
const double kTvDetailRowEdge = 96;

/// Where a focused row sits on screen, as a fraction of the page height.
const double kTvDetailRowAlignment = 0.55;

/// The title's wide art behind the whole TV detail page. Uses TMDB's backdrop
/// when there is one, then the source banner, then a blurred cover; shaded on
/// the left and bottom so the text reads, and darkened further as the page
/// scrolls down to the episodes and other rows.
class TvDetailBackdrop extends StatefulWidget {
  const TvDetailBackdrop({
    super.key,
    required this.item,
    required this.banner,
    required this.cover,
    required this.headers,
    this.scroll,
    this.edgeFades = true,
  });

  /// The title, used to look up its TMDB backdrop.
  final MediaItem item;

  /// The source's own wide art, or null.
  final ImageUrl? banner;

  /// The poster, used blurred when there is no wide art at all.
  final ImageUrl cover;

  /// HTTP headers the source's images need.
  final Map<String, String>? headers;

  /// The page scroll; the art darkens as it moves down. Null for a page
  /// that keeps the art at one shade, like the TV person page.
  final ScrollController? scroll;

  /// Whether the art fades to the page colour on the left and at the bottom.
  /// False leaves it over the whole screen, for a page that dims it evenly
  /// itself, like the TV person page.
  final bool edgeFades;

  @override
  State<TvDetailBackdrop> createState() => TvDetailBackdropState();
}

/// Loads the TMDB backdrop once and swaps it in when it arrives.
class TvDetailBackdropState extends State<TvDetailBackdrop> {
  String? _tmdbArt;

  /// The art being shown now, and whether it is the blurred cover.
  ({WebUrl url, bool blurred})? _art;

  /// The art shown before [_art], kept underneath until [_art] has faded in
  /// so a swap never dips to an empty screen.
  ({WebUrl url, bool blurred})? _under;

  @override
  void initState() {
    super.initState();
    if (!sl.isRegistered<TitleLogoService>()) return;
    sl<TitleLogoService>().bannerFor(widget.item).then((url) {
      if (mounted && url != null && url.isNotEmpty) {
        setState(() => _tmdbArt = url);
      }
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final wide = _tmdbArt ?? widget.banner;
    final blurred = wide == null || wide.isEmpty;
    // Asked from TMDB at the size the screen needs, not the 4K original.
    final url = tvArtUrl(
      WebUrl(blurred ? widget.cover : wide),
      blurred ? 100 : size.width * dpr,
    );
    final bg = AppColors.bg;
    if (url.isNotEmpty && url != ImageUrl.fromNullable(_art?.url)) {
      _under = _art;
      _art = (url: WebUrl(url), blurred: blurred);
    }
    final art = _art;
    final under = _under;
    ImageProvider provider(({WebUrl url, bool blurred}) a) => ResizeImage(
      CachedNetworkImageProvider(
        a.url,
        headers: widget.headers,
        cacheManager: AppImageCache.cacheManagerOrDefault,
      ),
      // A cover with no wide art is decoded tiny and stretched, which
      // blurs it without a GPU blur on every frame.
      height: a.blurred ? 28 : (size.height * dpr).round(),
      policy: ResizeImagePolicy.fit,
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        if (under != null)
          Image(
            key: ValueKey('under-${under.url}'),
            image: provider(under),
            fit: BoxFit.cover,
            alignment: Alignment.topCenter,
            filterQuality: FilterQuality.medium,
            opacity: AlwaysStoppedAnimation(under.blurred ? 0.55 : 1),
            gaplessPlayback: true,
            errorBuilder: (_, _, _) => const SizedBox.expand(),
          ),
        if (art != null)
          TvFadeInArt(
            key: ValueKey(art.url),
            image: provider(art),
            maxOpacity: art.blurred ? 0.55 : 1,
            onShown: () {
              if (mounted && _under != null) setState(() => _under = null);
            },
          ),
        if (widget.edgeFades) ...[
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [
                  bg.withValues(alpha: 0.96),
                  bg.withValues(alpha: 0.72),
                  bg.withValues(alpha: 0),
                ],
                stops: const [0, 0.38, 0.72],
              ),
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.bottomCenter,
                end: Alignment.topCenter,
                colors: [bg, bg.withValues(alpha: 0)],
                stops: const [0, 0.5],
              ),
            ),
          ),
        ],
        // Darkens with scrolling so the rows below the info read clearly.
        if (widget.scroll case final scroll?)
          AnimatedBuilder(
            animation: scroll,
            builder: (_, _) {
              final offset = scroll.hasClients ? scroll.offset : 0.0;
              final t = (offset / (size.height * 0.5)).clamp(0.0, 1.0);
              return ColoredBox(color: bg.withValues(alpha: 0.72 * t));
            },
          ),
      ],
    );
  }
}

/// Full-screen art that stays invisible until its first frame is decoded,
/// then fades in, even when it was already in memory. The fade drives the
/// image's own opacity, so it adds no extra layer on low-end GPUs.
class TvFadeInArt extends StatefulWidget {
  const TvFadeInArt({
    super.key,
    required this.image,
    required this.maxOpacity,
    required this.onShown,
  });

  /// The art to show.
  final ImageProvider image;

  /// Opacity the art ends at (the blurred cover is dimmed).
  final double maxOpacity;

  /// Called once the art is fully shown.
  final VoidCallback onShown;

  @override
  State<TvFadeInArt> createState() => TvFadeInArtState();
}

/// Starts the fade when the first frame arrives.
class TvFadeInArtState extends State<TvFadeInArt>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fade = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );
  late final Animation<double> _opacity = _fade
      .drive(CurveTween(curve: Curves.easeInOut))
      .drive(Tween(begin: 0, end: widget.maxOpacity));
  bool _started = false;

  /// Fades the art in. Art that was already decoded (a title opened before,
  /// or a source that hands its picture over at once) fades too, so the page
  /// never pops its picture in.
  void _start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _fade.forward().whenComplete(() {
        if (mounted) widget.onShown();
      });
    });
  }

  @override
  void dispose() {
    _fade.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Image(
    image: widget.image,
    fit: BoxFit.cover,
    alignment: Alignment.topCenter,
    filterQuality: FilterQuality.medium,
    opacity: _opacity,
    frameBuilder: (_, child, frame, _) {
      if (frame != null) _start();
      return child;
    },
    errorBuilder: (_, _, _) => const SizedBox.expand(),
  );
}

/// The title's logo art (TMDB), or its name in large type while the logo
/// loads or when there is none.
class TvDetailTitle extends StatefulWidget {
  const TvDetailTitle({super.key, required this.item, required this.title});

  /// The title, used to look up its logo.
  final MediaItem item;

  /// The name shown when there is no logo.
  final String title;

  @override
  State<TvDetailTitle> createState() => TvDetailTitleState();
}

/// Looks the logo up once, from the cache first.
class TvDetailTitleState extends State<TvDetailTitle> {
  ImageUrl? _logo;

  @override
  void initState() {
    super.initState();
    if (!sl.isRegistered<TitleLogoService>()) return;
    final logos = sl<TitleLogoService>();
    _logo = ImageUrl.fromNullable(logos.cachedLogoFor(widget.item));
    if (_logo != null) return;
    logos.logoFor(widget.item).then((url) {
      if (mounted && url != null && url.isNotEmpty) {
        setState(() => _logo = ImageUrl(url));
      }
    }, onError: (_) {});
  }

  /// The name in large type.
  Widget _text() => Text(
    widget.title,
    maxLines: 2,
    overflow: TextOverflow.ellipsis,
    style: AppText.largeTitle.copyWith(
      fontSize: 34,
      height: 1.05,
      fontWeight: FontWeight.w800,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final logo = _logo;
    return Semantics(
      header: true,
      label: widget.title,
      child: ExcludeSemantics(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 92, maxWidth: 360),
          child: logo == null
              ? _text()
              : CachedNetworkImage(
                  imageUrl: logo,
                  cacheManager: AppImageCache.cacheManagerOrDefault,
                  fit: BoxFit.contain,
                  alignment: AlignmentDirectional.bottomStart.resolve(
                    Directionality.of(context),
                  ),
                  // Decoded at the size it is shown, not the logo's own size.
                  memCacheWidth: (360 * MediaQuery.devicePixelRatioOf(context))
                      .round(),
                  fadeOutDuration: const Duration(milliseconds: 150),
                  placeholder: (_, _) => _text(),
                  errorWidget: (_, _, _) => _text(),
                ),
        ),
      ),
    );
  }
}
