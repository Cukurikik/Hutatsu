import 'dart:async';

import 'package:flutter/foundation.dart'
    show ValueListenable, listEquals, visibleForTesting;
import 'package:flutter/material.dart';

import '../models/media_item.dart';
import 'banner_image_preloader.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import '../../l10n/l10n.dart';
import 'banner_actions.dart';
import 'featured_carousel.dart' show heroHeightFor;
import 'featured_hero.dart' show HeroMeta;
import 'backdrop_focus.dart';
import 'mobile_hero_art.dart';
import 'native_cover_provider.dart';
import 'poster_palette.dart';
import 'route_observer.dart';
import 'tmdb_hero_banner.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Full-bleed Home banner: centered title art, badges above the title, and
/// a Watch Now / View Details action row over the artwork.
class FeaturedBannerEdge extends StatefulWidget {
  const FeaturedBannerEdge({
    super.key,
    required this.items,
    required this.onInfo,
    this.onPlay,
    this.onToggleList,
    this.inList,
    this.meta,
    this.reading = false,
    this.isActive = true,
    this.onArtColor,
    this.backgroundTint,
    this.paletteLoader,
  });

  final List<MediaItem> items;
  final void Function(MediaItem) onInfo;

  /// Plays the visible title now (the hero's primary action). Optional so
  /// existing callers keep compiling: when null, the Watch Now pill falls
  /// back to [onInfo] — details is where Play lives — so the button is
  /// never dead. Home wires the real play callback here.
  final void Function(MediaItem)? onPlay;

  /// Adds/removes the visible title from My List. Optional: when null the
  /// bookmark button is not shown at all, because a bookmark that does
  /// nothing would be a dead control. Home wires its toggle-list callback.
  final void Function(MediaItem)? onToggleList;

  /// Whether the visible title is already in My List (drives the bookmark
  /// glyph). Only read when [onToggleList] is given.
  final bool Function(MediaItem)? inList;
  final Future<HeroMeta?> Function(MediaItem)? meta;
  final bool reading;
  final bool isActive;

  /// Reports the visible artwork's dominant colour (null when there is none),
  /// so Home can tint its background. Mirrors [FeaturedCarousel].
  final ValueChanged<Color?>? onArtColor;

  /// Background tint Home is currently painting behind the banner. The bottom
  /// gradient melts into it so the banner and the page never form a seam.
  final ValueListenable<Color?>? backgroundTint;

  @visibleForTesting
  final Future<Color?> Function(ImageUrl, Map<String, String>?)? paletteLoader;

  @override
  State<FeaturedBannerEdge> createState() => _FeaturedBannerEdgeState();
}

class _FeaturedBannerEdgeState extends State<FeaturedBannerEdge>
    with RouteAware {
  late List<MediaItem> _pages;
  int _index = 0;
  Timer? _timer;
  final _imagePreloader = BannerImagePreloader();
  PageRoute<dynamic>? _route;
  bool _routeIsCurrent = true;

  /// TMDB backdrop per AniList anime item (by id), once resolved — AniList's
  /// own `bannerImage` is often missing or low-res. Items with no entry here
  /// just keep their own banner.
  final Map<String, String> _tmdbBanners = {};

  bool get _isVisible => widget.isActive && _routeIsCurrent;

  /// Current background tint from [widget.backgroundTint] (null → theme bg).
  Color? _bgTint;

  /// One-shot timer that restarts auto-advance 10 s after the last touch.
  /// Re-armed on every interaction; the periodic timer only runs while the
  /// user has left the hero alone.
  Timer? _resumeTimer;

  @override
  void initState() {
    super.initState();
    _pages = widget.items.take(6).toList();
    _bgTint = widget.backgroundTint?.value;
    widget.backgroundTint?.addListener(_onBackgroundTint);
    _startTimer();
    _syncTintAfterFrame();
    _loadTmdbBanners();
  }

  /// Each title's TMDB backdrop resolves (and precaches) independently; one
  /// already on screen when its backdrop lands just crossfades to it via
  /// [_artwork]'s own AnimatedSwitcher.
  void _loadTmdbBanners() => loadTmdbBanners(
    _pages,
    _tmdbBanners,
    context: context,
    mounted: () => mounted,
    onResolved: (id, url) => setState(() => _tmdbBanners[id] = url),
  );

  String? _bannerFor(MediaItem item) => tmdbBannerFor(item, _tmdbBanners);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route == _route) return;
    appRouteObserver.unsubscribe(this);
    if (route is PageRoute<dynamic>) {
      _route = route;
      _routeIsCurrent = route.isCurrent;
      appRouteObserver.subscribe(this, route);
    } else {
      _route = null;
      _routeIsCurrent = true;
    }
    _startTimer();
  }

  @override
  void didPush() => _setRouteCurrent(true);

  @override
  void didPopNext() => _setRouteCurrent(true);

  @override
  void didPushNext() => _setRouteCurrent(false);

  @override
  void didPop() => _setRouteCurrent(false);

  void _setRouteCurrent(bool current) {
    if (_routeIsCurrent == current) return;
    _routeIsCurrent = current;
    _startTimer();
    if (_isVisible) _syncTintAfterFrame();
  }

  void _syncTintAfterFrame() {
    // The notifier must not be written during this build phase.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _syncTint();
    });
  }

  @override
  void didUpdateWidget(FeaturedBannerEdge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.backgroundTint != widget.backgroundTint) {
      oldWidget.backgroundTint?.removeListener(_onBackgroundTint);
      _bgTint = widget.backgroundTint?.value;
      widget.backgroundTint?.addListener(_onBackgroundTint);
    }
    final next = widget.items.take(6).toList();
    final changed = !listEquals(next, _pages);
    if (changed) {
      setState(() {
        _pages = next;
        _index = 0;
      });
      _loadTmdbBanners();
    }
    if (changed || oldWidget.isActive != widget.isActive) _startTimer();
    if (changed ||
        (!oldWidget.isActive && widget.isActive) ||
        (oldWidget.onArtColor == null && widget.onArtColor != null)) {
      _syncTintAfterFrame();
    }
  }

  void _onBackgroundTint() {
    if (!mounted) return;
    setState(() => _bgTint = widget.backgroundTint?.value);
  }

  @override
  void dispose() {
    _imagePreloader.dispose();
    appRouteObserver.unsubscribe(this);
    widget.backgroundTint?.removeListener(_onBackgroundTint);
    _timer?.cancel();
    _resumeTimer?.cancel();
    super.dispose();
  }

  void _startTimer() {
    _timer?.cancel();
    _resumeTimer?.cancel();
    if (_isVisible && _pages.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) => _go(1));
    }
  }

  /// Pause auto-advance while the hero is being touched: cancel both timers
  /// and schedule nothing — the resume is armed when the touch ends.
  void _holdAutoAdvance() {
    _timer?.cancel();
    _timer = null;
    _resumeTimer?.cancel();
    _resumeTimer = null;
  }

  /// Arm the 10 s resume after the last interaction. The periodic timer
  /// only restarts from here, so a swipe, a dot tap or any touch buys the
  /// user ten quiet seconds before the hero moves again.
  void _releaseAutoAdvance() {
    _timer?.cancel();
    _timer = null;
    _resumeTimer?.cancel();
    _resumeTimer = Timer(const Duration(seconds: 10), () {
      if (!mounted) return;
      _startTimer();
    });
  }

  void _go(int delta) {
    if (!mounted || !_isVisible || _pages.isEmpty) return;
    setState(() => _index = (_index + delta + _pages.length) % _pages.length);
    _syncTint();
  }

  /// Extracts the visible item's artwork colour for the caller's background
  /// tint. A slow decode that resolves after the banner moved on is discarded.
  Future<void> _syncTint() async {
    if (!_isVisible || widget.onArtColor == null) return;
    if (_pages.isEmpty) {
      widget.onArtColor?.call(null);
      return;
    }
    final item = _pages[_index];
    final banner = _bannerFor(item);
    final art = homeHeroArt(item.cover, ImageUrl.fromNullable(banner));
    if (art == null || art.isEmpty) {
      widget.onArtColor?.call(null);
      return;
    }
    final poster = item.cover?.trim();
    final backdrop = banner?.trim();
    final sampleArt = adaptiveArtUrl(ImageUrl.fromNullable(poster), ImageUrl.fromNullable(backdrop)) ?? art;
    final usingBackdrop =
        (poster == null || poster.isEmpty) &&
        backdrop != null &&
        backdrop.isNotEmpty;
    final c = await (widget.paletteLoader ?? extractAdaptiveColor)(
      ImageUrl(WebUrl(adaptiveSampleUrl(WebUrl(sampleArt), backdrop: usingBackdrop))),
      item.coverHeaders,
    );
    if (!mounted ||
        !_isVisible ||
        _pages.isEmpty ||
        !identical(_pages[_index], item)) {
      return;
    }
    widget.onArtColor?.call(c);
  }

  @override
  Widget build(BuildContext context) {
    final height = heroHeightFor(context);
    if (_pages.isEmpty) return SizedBox(height: height);

    if (_isVisible) {
      final mq = MediaQuery.of(context);
      _imagePreloader.warm(
        context,
        _pages,
        _index,
        artwork: (item) {
          final url = homeHeroArt(item.cover, ImageUrl.fromNullable(_bannerFor(item)));
          if (url == null || url.isEmpty) return null;
          // The next pages' framing is worked out ahead too, so a page never
          // waits for it when it comes round.
          final base = nativeCoverProvider(WebUrl(url), item.coverHeaders);
          unawaited(backdropFocusFor(base, key: url));
          return heroImage(
            base,
            screenWidth: (mq.size.width * mq.devicePixelRatio).round(),
            cardHeight: heroCardDecodeHeight(
              mq.size.height,
              mq.devicePixelRatio,
            ),
          );
        },
      );
    }

    final item = _pages[_index];
    final pageColor = _bgTint ?? AppColors.bg;
    // Reduced motion: the hero cross-fade becomes an instant swap instead
    // of a 650 ms fade; auto-advance itself keeps running (it is content,
    // not decoration) and stays pausable by touch.
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final crossFade = reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 650);
    return RepaintBoundary(
      child: SizedBox(
        key: const ValueKey('featuredEdgeBanner'),
        width: double.infinity,
        height: height,
        child: GestureDetector(
          key: const ValueKey('edgeBannerGesture'),
          behavior: HitTestBehavior.opaque,
          // Touch pauses auto-advance for the touch + 10 s after it, so a
          // user reading the hero is never yanked to the next slide.
          onTapDown: (_) => _holdAutoAdvance(),
          onTapUp: (_) => _releaseAutoAdvance(),
          onTapCancel: _releaseAutoAdvance,
          onHorizontalDragStart: (_) => _holdAutoAdvance(),
          onHorizontalDragCancel: _releaseAutoAdvance,
          onHorizontalDragEnd: (details) {
            final velocity = details.primaryVelocity ?? 0;
            if (velocity < -80) {
              _go(1);
            } else if (velocity > 80) {
              _go(-1);
            } else {
              // A drag that went nowhere is still an interaction: restart
              // the quiet window instead of advancing immediately.
              _releaseAutoAdvance();
              return;
            }
            _releaseAutoAdvance();
          },
          child: Stack(
            fit: StackFit.expand,
            children: [
              AnimatedSwitcher(
                duration: crossFade,
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: KeyedSubtree(
                  key: ValueKey(item.id),
                  child: _artwork(item, reduceMotion: reduceMotion),
                ),
              ),
              IgnorePointer(
                child: TweenAnimationBuilder<Color?>(
                  tween: ColorTween(end: pageColor),
                  duration: adaptiveColourDuration,
                  curve: adaptiveColourCurve,
                  builder: (context, colour, _) => DecoratedBox(
                    key: const ValueKey('edgeBannerScrim'),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        // Legibility scrim (owner vc23956): the tinted
                        // variant was near-transparent (0.02–0.34), so
                        // the UNTUKMU/JELAJAH tabs and the hero title
                        // washed out over bright artwork. Both variants
                        // now carry a real Deep Ocean gradient top (header)
                        // and bottom (badges/title/CTA), melting into
                        // the page colour only at the very bottom.
                        colors: [
                          AppColors.bg.withValues(alpha: 0.55),
                          AppColors.bg.withValues(alpha: 0.2),
                          AppColors.bg.withValues(alpha: 0.7),
                          colour ?? AppColors.bg,
                        ],
                        stops: const [0, 0.3, 0.78, 1],
                      ),
                    ),
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: crossFade,
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (child, animation) =>
                    FadeTransition(opacity: animation, child: child),
                child: Align(
                  alignment: Alignment.bottomCenter,
                  key: ValueKey('edgeBannerContent-${item.id}'),
                  child: Padding(
                    // 44, not 64: with the floating header (brand +
                    // UNTUKMU/JELAJAH tabs + source row ≈136dp) over
                    // the hero, the old block rose into the tabs and
                    // the SEDANG TREN badge sat on them (vc23956).
                    padding: const EdgeInsets.fromLTRB(24, 0, 24, 44),
                    // The title logo resolves after the text placeholder, and
                    // the two can differ by a few pixels. Animating the block
                    // size keeps the meta line and button from jumping when it
                    // swaps in.
                    child: AnimatedSize(
                      duration: reduceMotion
                          ? Duration.zero
                          : const Duration(milliseconds: 200),
                      curve: Curves.easeOut,
                      alignment: Alignment.bottomCenter,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _HeroBadges(item: item, rank: _index + 1),
                          const SizedBox(height: 8),
                          BannerTitleLogo(
                            item: item,
                            // Cap by hero height so badges+title+CTA
                            // stay below the floating header tabs.
                            maxHeight: height < 460 ? 64 : 88,
                            maxWidthFactor: 0.82,
                            fontSize: 36,
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            height: 18,
                            child: Center(
                              child: BannerMetaLine(
                                metaFuture: widget.meta?.call(item),
                                reading: widget.reading,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          _HeroCtaRow(
                            // Reading mode has nothing to watch: the primary
                            // action reads "Baca"/"Read", same as the card
                            // hero. Otherwise it is Watch Now.
                            watchLabel: widget.reading
                                ? context.l10n.read
                                : context.l10n.watchNow,
                            // Home wires onPlay, so Watch Now plays
                            // directly; callers that leave onPlay null fall
                            // back to the title's details — where Play
                            // lives — rather than doing nothing.
                            onWatch: () =>
                                (widget.onPlay ?? widget.onInfo)(item),
                            onInfo: () => widget.onInfo(item),
                            inList: widget.inList?.call(item) ?? false,
                            onToggleList: widget.onToggleList == null
                                ? null
                                : () => widget.onToggleList!(item),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (_pages.length > 1)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 18,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_pages.length, (index) {
                      final active = index == _index;
                      // Each dot is a 48×48 button: the visual dot sits at
                      // the bottom of its cell, so it stays exactly where it
                      // was (bottom 18), while the tap target reaches 42dp
                      // above it. Tapping a dot jumps to that slide and buys
                      // 10 s of quiet before auto-advance resumes.
                      return Semantics(
                        button: true,
                        selected: active,
                        label: '${index + 1} / ${_pages.length}',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            _go(index - _index);
                            _releaseAutoAdvance();
                          },
                          child: SizedBox(
                            width: 48,
                            height: 48,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: AnimatedContainer(
                                duration: reduceMotion
                                    ? Duration.zero
                                    : const Duration(milliseconds: 250),
                                curve: Curves.easeOutCubic,
                                width: active ? 24 : 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(
                                    alpha: active ? 1 : 0.55,
                                  ),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _artwork(MediaItem item, {required bool reduceMotion}) {
    final url = homeHeroArt(item.cover, ImageUrl.fromNullable(_bannerFor(item)));
    final provider = url == null || url.isEmpty
        ? null
        : nativeCoverProvider(WebUrl(url), item.coverHeaders);
    final width =
        (MediaQuery.sizeOf(context).width *
                MediaQuery.devicePixelRatioOf(context))
            .round();
    return Stack(
      fit: StackFit.expand,
      children: [
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF473958), Color(0xFF15151D)],
            ),
          ),
        ),
        if (provider != null)
          // Keyed on the resolved url: when the TMDB backdrop lands for this
          // (already-visible) item, this crossfades to it instead of popping
          // — precached in _loadTmdbBanners first, so it's never a blank
          // frame. The outer page-to-page switch (keyed on item.id) is
          // unaffected since that key doesn't change.
          AnimatedSwitcher(
            duration: reduceMotion
                ? Duration.zero
                : const Duration(milliseconds: 300),
            layoutBuilder: (currentChild, previousChildren) => Stack(
              fit: StackFit.expand,
              children: [...previousChildren, ?currentChild],
            ),
            child: FocusedHeroImage(
              key: ValueKey(url),
              source: provider,
              image: heroImage(
                provider,
                screenWidth: width,
                cardHeight: heroCardDecodeHeight(
                  MediaQuery.sizeOf(context).height,
                  MediaQuery.devicePixelRatioOf(context),
                ),
              ),
              focusKey: url!,
            ),
          ),
      ],
    );
  }
}

/// Badges above the hero title — only the ones the data actually supports.
///
/// - ★ rating: the catalogue score ([MediaItem.score], 0–100), shown as
///   x.x like the poster badge. Hidden when the source reports no score.
/// - 4K ULTRA HD: only when the source claims quality "4K".
/// - TRENDING #n: the slide's 1-based position in the trending hero list
///   (hero items prefer the Trending section, falling back to the source's
///   first — Popular — section, so the rank is the list position, never a
///   made-up number).
///
/// Deliberately NO Critics' Choice and NO Dolby Atmos: no source reports
/// either, and a badge without data would be a fabricated claim.
class _HeroBadges extends StatelessWidget {
  const _HeroBadges({required this.item, required this.rank});

  final MediaItem item;

  /// 1-based position of this slide in the hero list.
  final int rank;

  @override
  Widget build(BuildContext context) {
    final badges = <Widget>[];
    final score = item.score;
    if (score != null) {
      badges.add(
        _HeroBadge(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.star_rounded, size: 11, color: AppColors.star),
              const SizedBox(width: 3),
              Text(
                (score / 10).toStringAsFixed(1),
                style: AppText.heroBadge.copyWith(
                  letterSpacing: 0.3,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (item.quality?.trim().toUpperCase() == '4K') {
      badges.add(
        _HeroBadge(
          child: Text('4K ULTRA HD', style: AppText.heroBadge),
        ),
      );
    }
    badges.add(
      _HeroBadge(
        child: Text(
          '${context.l10n.sortTrending.toUpperCase()} #$rank',
          style: AppText.heroBadge,
        ),
      ),
    );
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: badges,
    );
  }
}

/// One dark pill in the hero badge row — the same black-60 treatment the
/// poster rating badge uses, so the two read as one system.
class _HeroBadge extends StatelessWidget {
  const _HeroBadge({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(6),
      ),
      child: child,
    );
  }
}

/// The hero's action row: Watch Now (white pill, primary), View Details
/// (dark glass pill), and — only when the caller wires [onToggleList] — a
/// glass bookmark circle.
///
/// The two pills share the row by flex, so the row fits a 360dp phone: the
/// 220dp single-CTA width from the design draft cannot hold two pills plus
/// a bookmark (220 + 220 + 54 + gaps is ~518dp). Pills stay 54 high with a
/// full 27 pill radius and 16.5pt labels; a label shrinks (never clips or
/// ellipsizes) only when the row runs out of room.
class _HeroCtaRow extends StatelessWidget {
  const _HeroCtaRow({
    required this.watchLabel,
    required this.onWatch,
    required this.onInfo,
    this.inList = false,
    this.onToggleList,
  });

  /// Already-localised primary label (Watch Now, or Read in reading mode).
  final String watchLabel;
  final VoidCallback onWatch;
  final VoidCallback onInfo;

  /// Whether the title is already in My List (bookmark glyph).
  final bool inList;

  /// Null hides the bookmark entirely (see [FeaturedBannerEdge.onToggleList]).
  final VoidCallback? onToggleList;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final toggleList = onToggleList;
    return Row(
      mainAxisSize: MainAxisSize.max,
      children: [
        Flexible(
          flex: 6,
          child: _HeroPill(
            key: const ValueKey('edgeBannerWatchButton'),
            label: watchLabel,
            icon: Icons.play_arrow_rounded,
            filled: true,
            onTap: onWatch,
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 5,
          child: _HeroPill(
            key: const ValueKey('edgeBannerViewButton'),
            label: l10n.viewDetails,
            filled: false,
            onTap: onInfo,
          ),
        ),
        if (toggleList != null) ...[
          const SizedBox(width: 8),
          BannerCircleButton(
            key: const ValueKey('edgeBannerBookmarkButton'),
            icon: inList
                ? Icons.bookmark_rounded
                : Icons.bookmark_border_rounded,
            onTap: toggleList,
            size: 54,
            active: inList,
            semanticLabel: inList
                ? l10n.removeFromMyList
                : l10n.addToMyList,
          ),
        ],
      ],
    );
  }
}

/// One hero pill: white (primary) or dark glass (secondary). 54 high, full
/// pill radius, press scale 0.97. The label shrinks to fit rather than
/// clipping on narrow screens.
class _HeroPill extends StatefulWidget {
  const _HeroPill({
    super.key,
    required this.label,
    this.icon,
    required this.filled,
    required this.onTap,
  });

  final String label;
  final IconData? icon;
  final bool filled;
  final VoidCallback onTap;

  @override
  State<_HeroPill> createState() => _HeroPillState();
}

class _HeroPillState extends State<_HeroPill> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final labelColor = widget.filled ? AppColors.bg : Colors.white;
    final radius = BorderRadius.circular(27);
    return SizedBox(
      height: 54,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1,
        duration: reduceMotion
            ? Duration.zero
            : const Duration(milliseconds: 120),
        curve: Curves.easeOut,
        child: Material(
          color: widget.filled
              ? Colors.white
              : Colors.white.withValues(alpha: 0.16),
          elevation: widget.filled ? 6 : 0,
          shadowColor: widget.filled
              ? Colors.black.withValues(alpha: 0.45)
              : null,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: widget.filled
                ? BorderSide.none
                : BorderSide(color: Colors.white.withValues(alpha: 0.28)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: widget.onTap,
            onHighlightChanged: (pressed) {
              if (mounted) setState(() => _pressed = pressed);
            },
            borderRadius: radius,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.icon != null) ...[
                        Icon(widget.icon, size: 20, color: labelColor),
                        const SizedBox(width: 6),
                      ],
                      Text(
                        widget.label,
                        maxLines: 1,
                        style: AppText.heroCtaLabel.copyWith(
                          color: labelColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
