import 'dart:ui' as ui;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../../core/cache/app_image_cache.dart';
import '../../core/platform/apple_tv.dart';
import '../../core/types/id_url_types.dart';

/// Detail image pipeline: which pixels a Detail picture is fetched and
/// decoded at, and which disk cache tier keeps it.
///
/// Before this, the Detail hero always asked TMDB for `original` art
/// (usually 3840 px wide) and decoded it up to 2400 px wide on every
/// phone, relation posters decoded at full source size, and posters and
/// backdrops shared one disk cache — a grid of relation posters could
/// evict the hero backdrop, which then re-downloaded at full size.
///
/// The rules here, per the image-caching skill:
/// * prefer a server derivative sized to the display over downloading
///   the original and only shrinking the decode;
/// * decode close to the display need, in stable buckets, so a resize
///   or a pull-to-zoom never re-decodes at a new size;
/// * bound each cache tier separately, so poster churn cannot evict
///   backdrops (and vice versa).
///
/// Nothing here decides *whether* a picture may be shown: Kids,
/// incognito and NSFW gating happen before a URL reaches Detail, and
/// this file only sizes art that is already on screen. Headers are
/// passed through unchanged, so Cloudflare-walled sources keep their
/// session; the native-provider covers never come through here.
enum DetailImageTier { poster, backdrop }

/// Stable decode-width buckets per tier. A needed width rounds up to
/// the next bucket; nothing decodes wider than the last bucket.
const List<int> detailPosterDecodeBuckets = [185, 342, 500, 780];
const List<int> detailBackdropDecodeBuckets = [780, 1280, 1600, 1920];

/// Effective-DPR caps. A backdrop sits behind a scrim and the title, so
/// decoding it past 2x buys pixels nobody can see; a poster is looked
/// at directly, so it keeps a little more.
const double detailBackdropMaxDpr = 2.0;
const double detailPosterMaxDpr = 2.5;

double _effectiveDpr(double dpr, DetailImageTier tier) {
  final cap = tier == DetailImageTier.backdrop
      ? detailBackdropMaxDpr
      : detailPosterMaxDpr;
  if (!dpr.isFinite || dpr <= 0) return 1.0;
  return dpr > cap ? cap : dpr;
}

int _bucketFor(double neededPx, List<int> buckets) {
  if (!neededPx.isFinite || neededPx <= 0) return buckets.first;
  for (final bucket in buckets) {
    if (neededPx <= bucket) return bucket;
  }
  return buckets.last;
}

/// Bucketed decode width for a picture shown [logicalWidth] dp wide.
int detailDecodeWidth({
  required double logicalWidth,
  required double dpr,
  required DetailImageTier tier,
}) {
  final buckets = tier == DetailImageTier.backdrop
      ? detailBackdropDecodeBuckets
      : detailPosterDecodeBuckets;
  return _bucketFor(logicalWidth * _effectiveDpr(dpr, tier), buckets);
}

/// Decode size for the Detail hero box.
///
/// A wide backdrop in the tall hero is scaled by height and cropped
/// sideways, so the width it needs follows the box height (16:9 art),
/// not the screen width. A poster fallback is scaled by width. The
/// height bound keeps a tall source from costing more than the hero.
({int width, int height}) detailHeroDecodeSize({
  required double boxWidth,
  required double boxHeight,
  required double dpr,
  required DetailImageTier tier,
}) {
  final eff = _effectiveDpr(dpr, tier);
  if (tier == DetailImageTier.backdrop) {
    final needed = boxHeight * eff * 16 / 9;
    final byWidth = boxWidth * eff;
    final width = _bucketFor(
      needed > byWidth ? needed : byWidth,
      detailBackdropDecodeBuckets,
    );
    return (width: width, height: (width * 9 / 16).ceil());
  }
  final width = detailDecodeWidth(
    logicalWidth: boxWidth,
    dpr: dpr,
    tier: tier,
  );
  final height = (boxHeight * eff * 1.15).ceil();
  return (width: width, height: height > 0 ? height : width);
}

/// The TMDB derivative for [neededPx], or [url] unchanged when it is
/// not TMDB art. Poster derivatives top out at w780 (the hero poster
/// never needs more); a backdrop past w1280 has only `original` above
/// it, so large screens still ask for that — but decode it bucketed.
String detailTierArtUrl(
  String url, {
  required DetailImageTier tier,
  required int neededPx,
}) {
  final trimmed = url.trim();
  if (!trimmed.contains('image.tmdb.org/t/p/')) return url;
  final String size;
  if (tier == DetailImageTier.poster) {
    size = neededPx <= 185
        ? 'w185'
        : neededPx <= 342
        ? 'w342'
        : neededPx <= 500
        ? 'w500'
        : 'w780';
  } else {
    size = neededPx <= 780
        ? 'w780'
        : neededPx <= 1280
        ? 'w1280'
        : 'original';
  }
  return trimmed.replaceFirst(
    RegExp(r'image\.tmdb\.org/t/p/[^/]+/'),
    'image.tmdb.org/t/p/$size/',
  );
}

/// Hero art URL at the tier this screen actually needs: the decode
/// size for the hero box decides which server derivative to ask for.
String detailHeroArtUrl(
  String url, {
  required double boxWidth,
  required double boxHeight,
  required double dpr,
  required DetailImageTier tier,
}) {
  final decode = detailHeroDecodeSize(
    boxWidth: boxWidth,
    boxHeight: boxHeight,
    dpr: dpr,
    tier: tier,
  );
  return detailTierArtUrl(url, tier: tier, neededPx: decode.width);
}

/// Tiny derivative shown blurred while the real art loads. TMDB art
/// gets its smallest useful derivative; anything else reuses the same
/// URL decoded tiny, so no new host is contacted and headers still
/// apply. The blur hides the low resolution; the geometry is the
/// hero's own, so nothing shifts when the real picture lands.
String detailBlurPlaceholderUrl(
  String url, {
  required DetailImageTier tier,
}) {
  final trimmed = url.trim();
  if (!trimmed.contains('image.tmdb.org/t/p/')) return url;
  final size = tier == DetailImageTier.backdrop ? 'w300' : 'w185';
  return trimmed.replaceFirst(
    RegExp(r'image\.tmdb\.org/t/p/[^/]+/'),
    'image.tmdb.org/t/p/$size/',
  );
}

/// Separate bounded disk tiers for Detail posters and backdrops.
///
/// Backdrops are few and expensive, so they are kept longer in a
/// smaller tier that poster grids cannot flush. Posters are many and
/// cheap, so their tier holds more objects for less time. On Apple TV
/// the sqflite-backed default cache is read-only, so both tiers fall
/// back to the one TV manager [AppImageCache] already prepared.
class DetailImageCache {
  DetailImageCache._();

  static CacheManager? _poster;
  static CacheManager? _backdrop;

  static CacheManager managerFor(DetailImageTier tier) {
    if (isAppleTv) {
      // Never throw from a build path if boot init has not landed.
      return AppImageCache.cacheManagerOrDefault ?? DefaultCacheManager();
    }
    return switch (tier) {
      DetailImageTier.poster => _poster ??= CacheManager(
        Config(
          'hutatsuDetailPosterCache',
          stalePeriod: const Duration(days: 14),
          maxNrOfCacheObjects: 300,
        ),
      ),
      DetailImageTier.backdrop => _backdrop ??= CacheManager(
        Config(
          'hutatsuDetailBackdropCache',
          stalePeriod: const Duration(days: 30),
          maxNrOfCacheObjects: 120,
        ),
      ),
    };
  }

  /// Empties both tiers. Called by the media-cache clear so the
  /// Settings "clear cache" action really removes Detail art too.
  /// Managers are created here even if this session never showed
  /// Detail art: their stores may hold files from a previous session.
  static Future<void> clear() async {
    if (isAppleTv) return; // the TV manager is cleared by MediaCache
    await managerFor(DetailImageTier.poster).emptyCache();
    await managerFor(DetailImageTier.backdrop).emptyCache();
  }
}

/// Blurred stand-in for hero art that has not decoded yet. Decoded at
/// 64 px wide regardless of screen: it is only ever seen blurred, so
/// more pixels would be waste. Fails to nothing — the surface colour
/// underneath remains the placeholder of last resort.
class DetailBlurPlaceholder extends StatelessWidget {
  const DetailBlurPlaceholder({
    super.key,
    required this.url,
    required this.tier,
    this.headers,
    this.alignment = Alignment.center,
  });

  final WebUrl url;
  final DetailImageTier tier;
  final Map<String, String>? headers;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Image(
          image: ResizeImage(
            CachedNetworkImageProvider(
              detailBlurPlaceholderUrl(url, tier: tier),
              headers: headers,
              cacheManager: DetailImageCache.managerFor(tier),
            ),
            width: 64,
          ),
          fit: BoxFit.cover,
          alignment: alignment,
          errorBuilder: (_, _, _) => const SizedBox.expand(),
        ),
      ),
    );
  }
}
