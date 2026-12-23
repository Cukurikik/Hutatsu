import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../app_mode.dart';
import '../cache/app_image_cache.dart';
import '../cache/image_decode_budget.dart';
import '../di/injector.dart';
import '../metadata/title_logo_service.dart';
import '../models/media_item.dart';
import '../poster_source/custom_poster_prefs.dart';
import '../poster_source/custom_poster_source.dart';
import '../stremio/stremio_poster_shape.dart';
import '../playback/playback_prefs.dart';
import '../public_assets/public_asset_image.dart';

import 'adaptive_layout.dart';
import 'image_fade.dart';
import 'motion_system.dart';
import '../aniyomi/aniyomi_image_provider.dart';
import '../kotatsu/kotatsu_image_provider.dart';
import '../mihon/mihon_image_provider.dart';
import '../theme/app_colors.dart';
import '../theme/app_text.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _posterTextScrim = LinearGradient(
  begin: Alignment.bottomCenter,
  end: Alignment.topCenter,
  colors: [Color(0x8C0B0B0F), Color(0x2E0B0B0F), Color(0x000B0B0F)],
  stops: [0, 0.26, 0.68],
);

class PosterCard extends StatefulWidget {
  const PosterCard({
    super.key,
    required this.title,
    this.imageUrl,
    this.wideImageUrl,
    this.headers,
    this.onTap,
    this.onLongPress,
    this.tags = const [],
    this.cellWidth = 180,
    this.showTitle = true,
    this.logoItem,
    this.qualityBadge,
    this.dubBadge,
    this.topLeftBadge,
    this.scoreBadge,
    this.episodeNumber,
    this.isNewRelease = false,
    this.genres = const [],
    this.isAdult = false,
    this.progressBadge,
    this.topRightBadge,
    this.wideOverride,
    this.surface,
  });
  final String title;
  final ImageUrl? imageUrl;
  final ImageUrl? wideImageUrl;
  final Map<String, String>? headers;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Small overlay badges drawn at the bottom-left of the art (e.g. SUB/DUB).
  final List<String> tags;

  /// Release quality ("4K", "HD", "CAM"), drawn in the TOP-RIGHT corner —
  /// its own spot, so it reads at a glance and never competes with the
  /// SUB/DUB tags along the bottom. Null for the many sources that don't
  /// report one, and the corner stays empty.
  ///
  /// Pass the raw label; the card applies the user's quality-label setting.
  final String? qualityBadge;

  /// "SUB" / "DUB" / "SUB DUB" for anime listings that report it. Sits opposite
  /// the quality badge and follows the audio-label setting.
  final String? dubBadge;

  /// Behind-count ("3/12") for library cards: unwatched over released.
  /// Top-left, sharing the corner with the dub badge; hidden when the
  /// behind-badge setting is off.
  final String? topLeftBadge;

  /// Community score, 0-100, from the metadata catalogue — see
  /// [MediaItem.score]. Follows the score-label setting.
  ///
  /// Only catalogue rows carry one, so this is null on source posters and the
  /// badge simply never appears there. It shares the top-right corner with the
  /// quality badge for that reason: a poster has a score or a resolution,
  /// never both.
  final int? scoreBadge;

  /// Latest episode number, from real data only — the caller passes what
  /// the source actually reports (e.g. `max(subCount, dubCount)` from
  /// [MediaItem], where the counts are the provider's Sub/Dub episode
  /// counts). Drives the bottom-inside-art episode pill (see
  /// [episodePillLabel]). Null — the default — means "no episode data",
  /// and the pill stays hidden: never a made-up number.
  final int? episodeNumber;

  /// True only when the catalogue or source genuinely marks this title a
  /// new release. Drives the "NEW RELEASE" pill when there is no episode
  /// number (see [episodePillLabel]). False by default — nothing is ever
  /// labelled new on a guess.
  final bool isNewRelease;
  final List<String> genres;
  final bool isAdult;
  final String? progressBadge;
  final Widget? topRightBadge;

  /// Home catalogue artwork can declare its shape independently of preferences.
  final bool? wideOverride;
  final double cellWidth;

  /// Which Custom Poster Source surface this card belongs to. Null keeps the
  /// original poster — used by the settings preview, where showing the user's
  /// live service would hide the very card style they are tuning.
  final CustomPosterSurface? surface;

  /// When false, omit an external title. An inside-image title still follows
  /// the saved placement setting, including TV cards.
  final bool showTitle;

  /// Metadata identity for title-logo lookup. When absent, the title is
  /// searched by name only when the user selects poster title artwork.
  final MediaItem? logoItem;

  @override
  State<PosterCard> createState() => _PosterCardState();
}

/// Poster preferences, read defensively for standalone widget tests.
PlaybackPrefs? get _posterPrefs {
  try {
    return sl<PlaybackPrefs>();
  } catch (_) {
    return null;
  }
}

/// Only geometry consumers depend on this scope; cards listen to the same
/// revision themselves so standalone cards and widget tests also update.
class PosterCardScope extends InheritedNotifier<ValueNotifier<int>> {
  PosterCardScope({super.key, required super.child})
    : super(notifier: PlaybackPrefs.posterRevision);

  static void watch(BuildContext context) {
    context.dependOnInheritedWidgetOfExactType<PosterCardScope>();
  }
}

PosterCardLayout posterLayout(BuildContext context) {
  PosterCardScope.watch(context);
  return _posterPrefs?.posterCardLayout ?? PosterCardLayout.portrait;
}

PosterCardSize _posterSize(PosterCardLayout layout) {
  final prefs = _posterPrefs;
  return layout == PosterCardLayout.wide
      ? prefs?.posterLandscapeSize ?? PosterCardSize.standard
      : prefs?.posterPortraitSize ?? PosterCardSize.standard;
}

double posterCardScale(BuildContext context) =>
    switch (_posterSize(posterLayout(context))) {
      PosterCardSize.small => 0.85,
      PosterCardSize.standard => 1,
      PosterCardSize.large => 1.15,
    };

int _columnsForSize(int base, PosterCardSize size) => switch (size) {
  PosterCardSize.small => base + 1,
  PosterCardSize.standard => base,
  PosterCardSize.large => base - 1,
};

int _responsiveColumns(
  int desired, {
  required double availableWidth,
  required double minimumCellWidth,
  required double spacing,
  required int maxColumns,
  int minColumns = 1,
}) {
  final widthLimit = ((availableWidth + spacing) / (minimumCellWidth + spacing))
      .floor()
      .clamp(1, maxColumns);
  // A floor as well as a ceiling: landscape cards used to fall to one
  // full-width column on a phone when "Large" subtracted one from a base of
  // two. Clamp the floor to the width limit so a genuinely tiny window can
  // still use one column rather than overflowing.
  final floor = minColumns < widthLimit ? minColumns : widthLimit;
  return desired.clamp(floor, widthLimit).toInt();
}

/// [tabletFit] false keeps the phone count even on a wide screen, for grids
/// that sit in a pane narrower than the screen (the TV detail tabs).
int posterGridColumns(BuildContext context, {bool tabletFit = true}) {
  final wide = posterLayout(context) == PosterCardLayout.wide;
  final availableWidth = MediaQuery.sizeOf(context).width - 32;
  final base = wide ? 2 : 3;
  if (tabletFit && isTabletLayout(context)) {
    // A tablet keeps the phone's card size and fits more of them, instead of
    // stretching 3 posters across the screen.
    final fit = ((availableWidth + 12) / ((wide ? 200 : 128) + 12)).floor();
    return _columnsForSize(
      fit > base ? fit : base,
      _posterSize(wide ? PosterCardLayout.wide : PosterCardLayout.portrait),
    ).clamp(2, 9).toInt();
  }
  return _responsiveColumns(
    _columnsForSize(
      base,
      _posterSize(wide ? PosterCardLayout.wide : PosterCardLayout.portrait),
    ),
    availableWidth: availableWidth,
    minimumCellWidth: wide ? 110 : 72,
    spacing: 12,
    // Landscape cards are already wide; two across is the phone maximum. The
    // size preference changes their row width and height, not the column
    // count, so "Large" can never take over the screen.
    maxColumns: wide ? 2 : 6,
    minColumns: wide ? 2 : 1,
  );
}

double posterGridCellWidth(BuildContext context) {
  final columns = posterGridColumns(context);
  return (MediaQuery.sizeOf(context).width - 32 - 12 * (columns - 1)) / columns;
}

/// Portrait rail card width, from the final Home reference: ~3.2 cards per
/// viewport (3 full + a peek) on a compact 360dp screen.
///
/// The rail is a [ContentRow]: 16dp padding on each side, 12dp between
/// cards. Card starts sit at 16 + k * (w + 12); for 3 full cards plus a
/// 0.2-card peek: 16 + 3 * (w + 12) + 0.2w = 360, so 3.2w = 308 and
/// w = 96.25. Rounded to 96: starts at 16 / 124 / 232 / 340, so the
/// fourth card peeks 20dp (0.21 of a card) — 3.21 cards per viewport.
/// The reference screenshot agrees (720px wide ~= 360dp @2x; its cards
/// measure ~192px ~= 96dp, 3 full + ~0.3 peek).
///
/// This REPLACES the 116 of the earlier "bigger cards" draft (UI-UX-REF.md
/// §2.5.B, which aimed at 150 for 2 + peek): the final reference the
/// owner sent at 21:36 shows the denser 3.2-per-viewport rail, and the
/// brief for this change fixes that count. The 0.85 / 1 / 1.15 size scale
/// is unchanged (81.6 / 96 / 110.4 across small / standard / large).
///
/// home_screen `_sectionRow` uses this same 96 base for its Stremio
/// portrait-aspect branch (in the wide layout it multiplies the 96 base by
/// the scale itself, since [posterRowWidth] there is the 184 wide base).
/// Wide cards (184) are untouched.
double posterRowWidth(BuildContext context) {
  final wide = posterLayout(context) == PosterCardLayout.wide;
  return (wide ? 184 : 96) * posterCardScale(context);
}

double posterRowHeight(BuildContext context) {
  final wide = posterLayout(context) == PosterCardLayout.wide;
  return posterCellHeight(
    posterRowWidth(context),
    textScaler: MediaQuery.textScalerOf(context),
    wide: wide,
    titleInside: posterTitleInside(context, wide: wide),
  );
}

int tvPosterGridColumns(BuildContext context) {
  final wide = posterLayout(context) == PosterCardLayout.wide;
  return _responsiveColumns(
    _columnsForSize(
      wide ? 4 : 6,
      _posterSize(wide ? PosterCardLayout.wide : PosterCardLayout.portrait),
    ),
    availableWidth: MediaQuery.sizeOf(context).width - 80,
    minimumCellWidth: wide ? 150 : 100,
    spacing: 18,
    maxColumns: 10,
  );
}

double tvPosterGridAspect(BuildContext context) {
  final wide = posterLayout(context) == PosterCardLayout.wide;
  final placement =
      _posterPrefs?.posterTitlePlacement ?? PosterTitlePlacement.adaptive;
  if (placement == PosterTitlePlacement.adaptive) {
    return wide ? 16 / 9 : 0.56;
  }
  final columns = tvPosterGridColumns(context);
  final width =
      (MediaQuery.sizeOf(context).width - 80 - 18 * (columns - 1)) / columns;
  final artHeight = wide ? width * 9 / 16 : width * 1.5;
  final titleHeight = posterTitleInside(context, wide: wide)
      ? 0.0
      : _kTitleGap + 20;
  return width / (artHeight + titleHeight);
}

bool posterTitleInside(
  BuildContext context, {
  required bool wide,
  MediaItem? item,
}) {
  PosterCardScope.watch(context);
  return switch (_posterPrefs?.posterTitlePlacement ??
      PosterTitlePlacement.adaptive) {
    PosterTitlePlacement.adaptive => item?.sourceId == 'stremio' ? false : wide,
    PosterTitlePlacement.inside => true,
    PosterTitlePlacement.below => false,
  };
}

class _PosterCardState extends State<PosterCard> {
  bool _pressed = false;

  /// Set when a custom URL fails so the card sticks to the original poster.
  /// Cleared on any settings change so a new pattern is picked up at once.
  bool _customArtFailed = false;

  @override
  void initState() {
    super.initState();
    PlaybackPrefs.posterRevision.addListener(_refresh);
    CustomPosterPrefs.revision.addListener(_refresh);
  }

  void _refresh() {
    if (!mounted) return;
    setState(() => _customArtFailed = false);
  }

  @override
  void dispose() {
    PlaybackPrefs.posterRevision.removeListener(_refresh);
    CustomPosterPrefs.revision.removeListener(_refresh);
    super.dispose();
  }

  void _handleTapDown(TapDownDetails _) => setState(() => _pressed = true);
  void _handleTapUp(TapUpDetails _) => setState(() => _pressed = false);
  void _handleTapCancel() => setState(() => _pressed = false);

  /// The Aniyomi source id for this cover, or null when the header is absent
  /// or malformed. Parsing here (instead of inline with `!`/`int.parse`) keeps
  /// a bad `x-ani-src` value or a null cover from throwing during build — an
  /// unhandled throw here renders the whole card as Flutter's grey error box.
  EntityNumericId? get _aniSrcId {
    final raw = widget.headers?['x-ani-src'];
    if (raw == null || widget.imageUrl == null) return null;
    return EntityNumericId.fromNullable(int.tryParse(raw));
  }

  /// The Mihon source id for this cover, or null. Twin of [_aniSrcId] — routes
  /// Cloudflare-gated manga covers through the native, cf_clearance-carrying
  /// [MihonImage] instead of CachedNetworkImage.
  EntityNumericId? get _mihonSrcId {
    final raw = widget.headers?['x-mihon-src'];
    if (raw == null || widget.imageUrl == null) return null;
    return EntityNumericId.fromNullable(int.tryParse(raw));
  }

  /// The Kotatsu channel key for this cover, or null (ronde 57).
  String? get _kotaSrcKey {
    final raw = widget.headers?['x-kota-src'];
    if (raw == null || raw.isEmpty || widget.imageUrl == null) return null;
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final landscapeMode = posterLayout(context) == PosterCardLayout.wide;
    final wide = widget.wideOverride ?? landscapeMode;
    final titleInside = posterTitleInside(
      context,
      wide: wide,
      item: widget.wideOverride == null ? null : widget.logoItem,
    );
    final titleBoxHeight = _posterTitleHeight(
      MediaQuery.textScalerOf(context),
      Localizations.maybeLocaleOf(context),
    );
    final stremio = widget.logoItem?.sourceId == 'stremio';
    final originalArtUrl = stremio
        ? stremioPosterImage(widget.logoItem!, landscape: landscapeMode)
        : widget.wideOverride == null &&
              wide &&
              widget.wideImageUrl?.isNotEmpty == true
        ? widget.wideImageUrl
        : widget.imageUrl;
    // The settings preview (surface == null) keeps the real artwork. Every
    // other caller opts into a surface so the per-surface toggles are honest.
    final customArtUrl = _customArtFailed ||
            widget.surface == null ||
            widget.logoItem == null
        ? null
        : CustomPosterSource.urlForItem(
            widget.logoItem!,
            surface: widget.surface!,
            shape: wide ? 'landscape' : 'poster',
          );
    final usingCustomArt = customArtUrl != null;
    // Services like RPDB bake ratings into the artwork. When enabled, drop
    // every overlay label for this card so nothing is drawn on top of it.
    final hideLabels = usingCustomArt && CustomPosterPrefs.hideLabelsOnCustom;
    final artUrl = customArtUrl ?? originalArtUrl;
    final overlayTitle =
        !hideLabels &&
        (titleInside ||
        (stremio &&
            landscapeMode &&
            (_posterPrefs?.posterTitlePlacement ??
                    PosterTitlePlacement.adaptive) ==
                PosterTitlePlacement.adaptive &&
            widget.logoItem!.landscapePoster?.trim().isNotEmpty != true &&
            widget.logoItem!.banner?.trim().isNotEmpty == true &&
            artUrl == widget.logoItem!.banner));
    final artFit = BoxFit.cover;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    // Bucketed decode width (B10): slight cell-width changes reuse the
    // same decoded variant; ContentRow prefetch uses the same helper
    // so the warmed variant is the one the card displays.
    final memW =
        decodeWidthFor(
          logicalWidth: widget.cellWidth,
          devicePixelRatio: dpr,
          surface: ImageSurface.cover,
        ) ??
        (widget.cellWidth * dpr).round();
    final aniSrcId =
        !usingCustomArt && artUrl == widget.imageUrl ? _aniSrcId : null;
    final mihonSrcId =
        !usingCustomArt && artUrl == widget.imageUrl ? _mihonSrcId : null;
    final kotaSrcKey =
        !usingCustomArt && artUrl == widget.imageUrl ? _kotaSrcKey : null;
    // Only wire the press-scale handlers when this card is actually tappable.
    // On TV the card is wrapped in a TvFocusable and passed onTap: null — if we
    // still attached onTapDown/Up/Cancel they'd claim the tap in the gesture
    // arena and do nothing (onTap is null), swallowing the touch before the
    // parent TvFocusable's onTap could fire. Null handlers = no recognizer = the
    // parent gets the tap. (D-pad is unaffected; it never uses the arena.)
    final interactive = widget.onTap != null || widget.onLongPress != null;
    // Captured once: image error callbacks re-enter networkArtwork with
    // a context that may not sit under a MediaQuery.
    final motion = MotionPolicy.of(context);
    final prefs = _posterPrefs;
    // Episode pill, bottom inside the art (reference: "EP. 12 • SUB").
    // Null unless the caller supplied real episode/new-release data —
    // the pill never renders from a guess. It joins the bottom badge
    // cluster, so the bottom scrim covers it too.
    final episodePill = hideLabels
        ? null
        : episodePillLabel(
            episodeNumber: widget.episodeNumber,
            dubBadge: widget.dubBadge,
            isNewRelease: widget.isNewRelease,
          );
    // When the episode pill carries the audio ("EP. 12 • SUB"), the
    // separate top-left SUB/DUB tag would say the same thing twice, so it
    // steps aside — the reference shows the audio only inside the
    // episode pill. The behind-count ("3/12") is different information
    // and stays.
    final showDubBadge =
        widget.dubBadge != null &&
        (prefs?.posterAudioBadge ?? true) &&
        episodePill == null;
    // UR3 badge hierarchy: at most two badges are ever visible on a
    // card, chosen by [visiblePosterBadges] priority. Every candidate
    // below already honours its own setting toggle and hideLabels;
    // the hierarchy only decides which two survive when more than
    // two compete, so a card never turns into a wall of chips.
    final visibleBadges = visiblePosterBadges(
      adult:
          !hideLabels && prefs?.posterAdultBadge == true && widget.isAdult,
      sourceMark: !hideLabels && widget.topRightBadge != null,
      behind:
          !hideLabels &&
          widget.topLeftBadge != null &&
          (prefs?.posterBehindBadge ?? true),
      progress:
          !hideLabels &&
          prefs?.posterProgressBadge == true &&
          widget.progressBadge != null,
      episode: episodePill != null,
      quality:
          !hideLabels &&
          widget.qualityBadge != null &&
          (prefs?.posterQualityBadge ?? true),
      audio: !hideLabels && showDubBadge,
      tagCount: hideLabels ? 0 : widget.tags.length,
      score:
          !hideLabels &&
          widget.scoreBadge != null &&
          widget.qualityBadge == null &&
          (prefs?.posterScoreBadge ?? true),
      genre:
          !hideLabels &&
          wide &&
          prefs?.posterGenreBadge == true &&
          widget.genres.isNotEmpty,
    );
    bool badgeVisible(PosterBadgeKind kind) =>
        visibleBadges.kinds.contains(kind);
    final showAdult = badgeVisible(PosterBadgeKind.adult);
    final showGenre = badgeVisible(PosterBadgeKind.genre);
    final showBehind = badgeVisible(PosterBadgeKind.behind);
    final showAudio = badgeVisible(PosterBadgeKind.audio);
    final showQuality = badgeVisible(PosterBadgeKind.quality);
    final showScore = badgeVisible(PosterBadgeKind.score);
    final showSourceMark = badgeVisible(PosterBadgeKind.sourceMark);
    final showEpisodePill = badgeVisible(PosterBadgeKind.episode);
    final showProgress = badgeVisible(PosterBadgeKind.progress);
    final visibleTags = widget.tags.take(visibleBadges.tagSlots).toList();
    final hasBottomBadges =
        showEpisodePill || visibleTags.isNotEmpty || showProgress;
    final hasRightBadges = showGenre || showAdult;
    final bottomBadges = Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [
        // Episode pill first: it is the bottom-left anchor in the
        // reference; any caller tags follow and wrap below it.
        if (showEpisodePill)
          _PosterTag(episodePill!, maxWidth: widget.cellWidth - 12),
        for (final tag in visibleTags)
          _PosterTag(tag, maxWidth: widget.cellWidth - 22),
        if (showProgress)
          _PosterTag(widget.progressBadge!, maxWidth: widget.cellWidth - 22),
      ],
    );
    // Resolved once here, not inside networkArtwork: its error callback
    // re-enters networkArtwork outside a live build, where reading
    // MediaQuery through the captured context is not safe.
    final artFadeDuration = hutatsuMotionReducedFor(
      context,
      isTv: sl.isRegistered<AppMode>() && sl<AppMode>().isTv,
    )
        ? MotionDurations.instant
        : MotionDurations.standard;
    // CF5: no/failed artwork shows Hutatsu's own generic R2
    // placeholder cover (variant -> original -> local box).
    // Hardcoded key, no headers/title/profile in the request, so
    // Kids/incognito see the same impersonal asset; a dead
    // Worker lands back on the plain surface box.
    Widget placeholderArtwork() => PublicAssetImage(
          assetKey: PublicAssetImage.placeholderCoverKey,
          memCacheWidth: memW,
          fallback: ColoredBox(color: AppColors.surface2),
        );

    Widget networkArtwork(WebUrl url, [Set<WebUrl> failedUrls = const {}]) {
      // A custom URL gets exactly one silent retry with the real poster. The
      // retry runs inside the same CachedNetworkImage error callback, so the
      // layout never changes and a 404/timeout is invisible to the user.
      final fallbackUrl =
          originalArtUrl != null &&
              originalArtUrl != url &&
              !failedUrls.contains(originalArtUrl)
          ? originalArtUrl
          : null;
      return CachedNetworkImage(
        imageUrl: url,
        cacheManager: AppImageCache.manager,
        httpHeaders: url == WebUrl.fromNullable(widget.imageUrl) ? widget.headers : null,
        memCacheWidth: memW,
        fit: artFit,
        // The motion system's rule, whole: TV, platform reduced motion,
        // or the Appearance toggle off all land the art instantly.
        // Otherwise [MotionDurations.standard] matches [imageFadeIn] so
        // cached-network and native-image cards settle at the same
        // speed while scrolling a row.
        fadeInDuration: artFadeDuration,
        fadeInCurve: MotionCurves.enter,
        placeholder: (_, _) => ColoredBox(color: AppColors.surface2),
        errorWidget: (_, _, _) {
          final failed = {...failedUrls, url};
          if (fallbackUrl != null) {
            // Show the original art in this frame, then rebuild so its labels
            // come back and we stop retrying the broken custom URL.
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted && !_customArtFailed) {
                setState(() => _customArtFailed = true);
              }
            });
            return networkArtwork(WebUrl(fallbackUrl), failed);
          }
          final next = stremio && !usingCustomArt
              ? stremioPosterImage(
                  widget.logoItem!,
                  landscape: landscapeMode,
                  failedUrls: failed,
                )
              : null;
          return next == null
              ? placeholderArtwork()
              : networkArtwork(WebUrl(next), failed);
        },
      );
    }

    return RepaintBoundary(
      child: GestureDetector(
        // Opaque while interactive so the title/gap area under the poster
        // is part of the tap target, not a dead strip (P0 RB4 sweep:
        // tapping the title text did nothing). Defer when not interactive
        // so a parent TvFocusable still receives the touch (see above).
        behavior: interactive
            ? HitTestBehavior.opaque
            : HitTestBehavior.deferToChild,
        onTap: widget.onTap,
        onLongPress: widget.onLongPress,
        onTapDown: interactive ? _handleTapDown : null,
        onTapUp: interactive ? _handleTapUp : null,
        onTapCancel: interactive ? _handleTapCancel : null,
        child: AnimatedScale(
          scale: motion.pressScale(_pressed),
          duration: motion.duration(MotionDurations.press),
          curve: Curves.easeOut,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SharedPoster(
                  tag: posterHeroTagForItem(widget.logoItem),
                  child: ClipRSuperellipse(
                  borderRadius: BorderRadius.circular(12),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      if (artUrl == null)
                        placeholderArtwork()
                      else if (aniSrcId != null ||
                          mihonSrcId != null ||
                          kotaSrcKey != null)
                        // Aniyomi/Mihon path: fetch bytes through the source's own
                        // OkHttpClient (carries CF session cookies) instead of
                        // going through CachedNetworkImage which can't pass CF.
                        Image(
                          // Resize to the cell's pixel width so a big cover
                          // doesn't sit full-res in the image cache (matches the
                          // memCacheWidth the non-native path already uses).
                          image: ResizeImage(
                            aniSrcId != null
                                ? AniyomiImage(SourceNumericId(aniSrcId), WebUrl(artUrl))
                                : mihonSrcId != null
                                ? MihonImage(SourceNumericId(mihonSrcId), WebUrl(artUrl))
                                : KotatsuImage(kotaSrcKey!, WebUrl(artUrl)),
                            width: memW,
                          ),
                          fit: artFit,
                          frameBuilder: imageFadeIn,
                          loadingBuilder: (_, child, progress) =>
                              progress == null
                              ? child
                              : ColoredBox(color: AppColors.surface2),
                          errorBuilder: (context, error, stackTrace) =>
                              placeholderArtwork(),
                        )
                      else
                        networkArtwork(WebUrl(artUrl)),
                      if (overlayTitle || hasBottomBadges || hasRightBadges)
                        const DecoratedBox(
                          decoration: BoxDecoration(gradient: _posterTextScrim),
                        ),
                      if (showQuality || showScore || showSourceMark)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (showQuality)
                                _PosterTag(widget.qualityBadge!)
                              else if (showScore)
                                _ScoreTag(widget.scoreBadge!),
                              if (showSourceMark)
                                Padding(
                                  padding: const EdgeInsets.only(left: 4),
                                  child: IgnorePointer(
                                    child: widget.topRightBadge!,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      if (showBehind || showAudio)
                        Positioned(
                          top: 6,
                          left: 6,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (showBehind)
                                _CountChip(widget.topLeftBadge!),
                              if (showAudio)
                                Padding(
                                  padding: EdgeInsets.only(
                                    left: showBehind ? 4 : 0,
                                  ),
                                  child: _PosterTag(widget.dubBadge!),
                                ),
                            ],
                          ),
                        ),
                      if (overlayTitle || hasBottomBadges || hasRightBadges)
                        Positioned(
                          left: 6,
                          bottom: 6,
                          right: 6,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (overlayTitle || hasBottomBadges)
                                Expanded(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (hasBottomBadges) ...[
                                        bottomBadges,
                                        if (overlayTitle &&
                                            widget.title.isNotEmpty)
                                          const SizedBox(height: 4),
                                      ],
                                      if (overlayTitle &&
                                          widget.title.isNotEmpty)
                                        ExcludeSemantics(
                                          excluding: !widget.showTitle,
                                          child: PosterCardTitle(
                                            title: widget.title,
                                            logoItem: widget.logoItem,
                                            width: widget.cellWidth - 12,
                                            maxHeight: wide ? 34 : 54,
                                            addonOverlay:
                                                stremio && !titleInside,
                                          ),
                                        ),
                                    ],
                                  ),
                                )
                              else
                                const Spacer(),
                              if (hasRightBadges) ...[
                                if (overlayTitle || hasBottomBadges)
                                  const SizedBox(width: 4),
                                if (showGenre)
                                  _PosterTag(
                                    widget.genres.first,
                                    maxWidth: widget.cellWidth * 0.3,
                                  ),
                                if (showGenre && showAdult)
                                  const SizedBox(width: 3),
                                if (showAdult) const _PosterTag('18+'),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                  ),
                ),
              ),
              if (widget.showTitle && !titleInside) ...[
                const SizedBox(height: _kTitleGap),
                // A FIXED two-line box, even for a one-line title. The image
                // above is Expanded, so a shorter title used to hand it the
                // leftover space and posters came out different heights across
                // the same row. Pinning the text also pins the gap to whatever
                // follows the row.
                SizedBox(
                  height: titleBoxHeight,
                  child: PosterCardTitle(
                    title: widget.title,
                    logoItem: widget.logoItem,
                    width: widget.cellWidth,
                    maxHeight: titleBoxHeight,
                    inside: false,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class PosterCardTitle extends StatefulWidget {
  const PosterCardTitle({
    super.key,
    required this.title,
    this.logoItem,
    required this.width,
    required this.maxHeight,
    this.inside = true,
    this.maxLines = 2,
    this.textStyle,
    this.addonOverlay = false,
  });

  final String title;
  final MediaItem? logoItem;
  final double width;
  final double maxHeight;
  final bool inside;
  final int maxLines;
  final TextStyle? textStyle;
  final bool addonOverlay;

  @override
  State<PosterCardTitle> createState() => _PosterCardTitleState();
}

class _PosterCardTitleState extends State<PosterCardTitle> {
  ImageUrl? _logoUrl;
  String? _loadedTitle;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    PlaybackPrefs.posterRevision.addListener(_refresh);
    _loadLogo();
  }

  void _refresh() {
    if (!mounted) return;
    setState(() {});
    _loadLogo();
  }

  @override
  void didUpdateWidget(PosterCardTitle oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.title != widget.title ||
        oldWidget.logoItem?.id != widget.logoItem?.id ||
        oldWidget.logoItem?.tmdbId != widget.logoItem?.tmdbId ||
        oldWidget.logoItem?.englishTitle != widget.logoItem?.englishTitle ||
        oldWidget.logoItem?.titleLogo != widget.logoItem?.titleLogo) {
      _logoUrl = null;
      _loadedTitle = null;
      _loadLogo();
    }
  }

  Future<void> _loadLogo() async {
    if (_posterPrefs?.posterTitleStyle != PosterTitleStyle.artwork ||
        widget.logoItem == null ||
        _loadedTitle == widget.title ||
        !sl.isRegistered<TitleLogoService>()) {
      return;
    }
    final title = widget.title;
    final request = ++_request;
    _loadedTitle = title;
    try {
      final url = await sl<TitleLogoService>().logoForPoster(widget.logoItem!);
      if (mounted && request == _request && widget.title == title) {
        setState(() => _logoUrl = ImageUrl.fromNullable(url));
      }
    } catch (_) {
      // Title artwork is optional; the regular title remains visible.
    }
  }

  @override
  void dispose() {
    PlaybackPrefs.posterRevision.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final addonOverlay = widget.addonOverlay
        ? widget.logoItem?.titleLogo
        : null;
    final addonUri = Uri.tryParse(addonOverlay ?? '');
    final validAddonLogo =
        addonUri != null &&
        addonUri.host.isNotEmpty &&
        (addonUri.scheme == 'https' || addonUri.scheme == 'http');
    final logo = validAddonLogo
        ? addonOverlay
        : _posterPrefs?.posterTitleStyle == PosterTitleStyle.artwork
        ? _logoUrl
        : null;
    if (logo != null) {
      return CachedNetworkImage(
        imageUrl: logo,
        cacheManager: AppImageCache.manager,
        memCacheWidth: decodeWidthFor(
          logicalWidth: widget.width,
          devicePixelRatio: MediaQuery.devicePixelRatioOf(context),
          surface: ImageSurface.logo,
        ),
        width: widget.width,
        height: widget.maxHeight,
        fit: BoxFit.contain,
        alignment: Alignment.centerLeft,
        fadeInDuration: const Duration(milliseconds: 180),
        placeholder: (context, url) => _text(),
        errorWidget: (context, url, error) => _text(),
      );
    }
    return _text();
  }

  Widget _text() => Text(
    widget.title,
    maxLines: widget.maxLines,
    overflow: TextOverflow.ellipsis,
    style:
        widget.textStyle ??
        // UR11 one truncation contract: locale line height (Japanese
        // two-line titles reserve the same box as Indonesian ones).
        AppText.cardTitleFor(Localizations.maybeLocaleOf(context)).copyWith(
          fontWeight: widget.inside ? FontWeight.w700 : null,
        ),
  );
}

/// Height of exactly two lines of the poster title, derived from the style so a
/// change to the type scale carries here instead of silently clipping.
/// Round each line up because paragraph layout rounds fractional line heights.
double _posterTitleHeight(TextScaler textScaler, [Locale? locale]) =>
    AppText.cardTitleHeight(locale, textScaler: textScaler);

/// Gap between the poster art and its title.
const double _kTitleGap = 8;

/// Aspect ratio (width / height) for a grid cell holding a [PosterCard] of
/// [cellWidth]. The title area is reserved below the art unless placement puts
/// it inside the image.
///
/// Grids used to hardcode 0.62, which squashed the art to roughly 1.2:1 while
/// the horizontal rows drew a proper 1.5 — the same poster looked like a
/// different component depending on which screen you were on.
double posterCellHeight(
  double cellWidth, {
  TextScaler textScaler = TextScaler.noScaling,
  bool wide = false,
  bool titleInside = false,
  double? artAspectRatio,
  Locale? locale,
}) {
  final artHeight = artAspectRatio != null
      ? cellWidth / artAspectRatio
      : wide
      ? cellWidth * 9 / 16
      : cellWidth * 1.5;
  final titleHeight = titleInside
      ? 0.0
      : _kTitleGap + _posterTitleHeight(textScaler, locale);
  final height = artHeight + titleHeight;
  return titleHeight == 0 ? height : height.ceilToDouble();
}

double posterCellAspect(
  double cellWidth, {
  TextScaler textScaler = TextScaler.noScaling,
  bool wide = false,
  bool titleInside = false,
  Locale? locale,
}) =>
    cellWidth /
    posterCellHeight(
      cellWidth,
      textScaler: textScaler,
      wide: wide,
      titleInside: titleInside,
      locale: locale,
    );

/// [posterCellAspect] for the app's standard poster grid: three columns, 16px
/// page padding, 12px between cells. Depends on the screen width, so it cannot
/// be a constant — which is exactly why the hardcoded 0.62 drifted.
double posterGridAspect(BuildContext context) => posterCellAspect(
  posterGridCellWidth(context),
  textScaler: MediaQuery.textScalerOf(context),
  wide: posterLayout(context) == PosterCardLayout.wide,
  titleInside: posterTitleInside(
    context,
    wide: posterLayout(context) == PosterCardLayout.wide,
  ),
  locale: Localizations.maybeLocaleOf(context),
);

/// Label for the episode pill drawn at the bottom inside the poster art,
/// from the Home reference: "EP. 12 • SUB", "EP. 11 • SUB/DUB",
/// "NEW RELEASE".
///
/// A pure function (unit-testable without pumping a card) with a strict
/// real-data rule, per antislop R-17/R-18:
///
/// * [episodeNumber] > 0 — the latest episode number the caller knows
///   (e.g. `max(MediaItem.subCount, MediaItem.dubCount)`; the counts are
///   the provider's Sub/Dub episode counts). The audio suffix reuses the
///   provider-reported [dubBadge] ("SUB" / "DUB" / "SUB DUB"), so the pill
///   never claims audio the source didn't report. No episode number, no
///   pill — a null/zero episode never renders as "EP. 0" or a guess.
/// * Otherwise [isNewRelease] — only when the catalogue or source
///   genuinely marks the title a new release — renders "NEW RELEASE".
/// * Otherwise null: the pill is hidden entirely.
///
/// The "EP." prefix and "NEW RELEASE" are compact data-badge labels in
/// the reference's own wording, the same category as the existing
/// untranslated data badges (SUB/DUB, quality "4K", "18+"): no new l10n
/// key was added for them, because adding one needs the checked-in
/// generated localisations re-synced (`flutter gen-l10n`), which is a
/// coordinator step. If the pill ever needs translating, add a key then
/// and format here.
String? episodePillLabel({
  required int? episodeNumber,
  required String? dubBadge,
  required bool isNewRelease,
}) {
  if (episodeNumber != null && episodeNumber > 0) {
    final audio = dubBadge?.toUpperCase();
    var suffix = '';
    if (audio != null) {
      if (audio.contains('SUB') && audio.contains('DUB')) {
        suffix = ' • SUB/DUB';
      } else if (audio.contains('SUB')) {
        suffix = ' • SUB';
      } else if (audio.contains('DUB')) {
        suffix = ' • DUB';
      }
    }
    return 'EP. $episodeNumber$suffix';
  }
  if (isNewRelease) return 'NEW RELEASE';
  return null;
}

/// Every badge kind a [PosterCard] can draw, in UR3 priority order:
/// the age rating and the source/privacy mark outrank personal state
/// (behind count, progress), which outranks freshness (episode pill),
/// which outranks catalogue facts (quality, audio, caller tags,
/// score, genre). Declaration order IS the priority order.
enum PosterBadgeKind {
  adult,
  sourceMark,
  behind,
  progress,
  episode,
  quality,
  audio,
  tag,
  score,
  genre,
}

/// UR3: at most two badges are visible on a card. Given which kinds
/// are candidates (each already gated by its own setting), returns
/// the surviving kinds plus how many caller tags may show — every
/// tag spends one of the two slots, so three SUB/DUB/MOVIE tags
/// alone still render as two. Pure, so the hierarchy is unit-tested
/// without pumping a card.
({Set<PosterBadgeKind> kinds, int tagSlots}) visiblePosterBadges({
  bool adult = false,
  bool sourceMark = false,
  bool behind = false,
  bool progress = false,
  bool episode = false,
  bool quality = false,
  bool audio = false,
  int tagCount = 0,
  bool score = false,
  bool genre = false,
}) {
  final candidates = <PosterBadgeKind, bool>{
    PosterBadgeKind.adult: adult,
    PosterBadgeKind.sourceMark: sourceMark,
    PosterBadgeKind.behind: behind,
    PosterBadgeKind.progress: progress,
    PosterBadgeKind.episode: episode,
    PosterBadgeKind.quality: quality,
    PosterBadgeKind.audio: audio,
    PosterBadgeKind.tag: tagCount > 0,
    PosterBadgeKind.score: score,
    PosterBadgeKind.genre: genre,
  };
  var slots = 2;
  var tagSlots = 0;
  final kinds = <PosterBadgeKind>{};
  for (final kind in PosterBadgeKind.values) {
    if (slots <= 0) break;
    if (candidates[kind] != true) continue;
    if (kind == PosterBadgeKind.tag) {
      tagSlots = tagCount < slots ? tagCount : slots;
      slots -= tagSlots;
    } else {
      slots -= 1;
    }
    kinds.add(kind);
  }
  return (kinds: kinds, tagSlots: tagSlots);
}

/// Small frosted badge drawn over poster art (e.g. "SUB", "DUB", "MOVIE").
/// The score chip. A star rather than a bare number: "8.6" alone on a poster
/// reads as an episode count or a year just as easily as a rating.
///
/// Carried as 0-100 because that is what the catalogues agree on, shown out of
/// 10 because that is what people read a rating as.
class _ScoreTag extends StatelessWidget {
  const _ScoreTag(this.score);

  /// 0-100, as [MediaItem.score].
  final int score;

  String get _outOfTen => (score / 10).toStringAsFixed(1);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 2, 5, 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.star_rounded, size: 11, color: AppColors.star),
          const SizedBox(width: 2),
          Text(
            _outOfTen,
            style: TextStyle(
              fontFamily: AppText.fontFamily,
              fontFamilyFallback: AppText.fontFamilyFallback,
              fontSize: 10,
              height: 1.1,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.3,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

/// Proper rounded count chip (the behind badge, e.g. "3/12"): an accent pill
/// that hugs its text — width follows the label, height stays compact.
class _CountChip extends StatelessWidget {
  const _CountChip(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.35),
          width: 0.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.visible,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: AppText.fontFamily,
          fontFamilyFallback: AppText.fontFamilyFallback,
          fontSize: 11,
          height: 1,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.2,
          color: Colors.white,
        ),
      ),
    );
  }
}

class _PosterTag extends StatelessWidget {
  const _PosterTag(this.text, {this.maxWidth});
  final String text;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(6),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth ?? double.infinity),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: AppText.fontFamily,
            fontFamilyFallback: AppText.fontFamilyFallback,
            fontSize: 9,
            height: 1.1,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.5,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
