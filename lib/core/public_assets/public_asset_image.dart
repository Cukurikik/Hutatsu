import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../cache/app_image_cache.dart';
import 'public_asset_resolver.dart';

/// UI seam for Hutatsu's own public assets (Cloudflare R2/Images,
/// CF5): the first place the app actually calls
/// [PublicAssetResolver] to render something the user sees.
///
/// Fail-closed by construction:
/// - Only allowlisted keys resolve (see [PublicAssetResolver]); an
///   invalid/user-bound key, an unconfigured base URL, or a
///   non-https base renders [fallback] and makes no request.
/// - The URL carries nothing about the viewer: no title, profile,
///   identity, or credentials, and no http headers are ever sent.
///   The same generic asset is shown for every profile, so Kids
///   and incognito sessions leak nothing and see nothing personal.
/// - Errors walk the resolver chain (Images variant, then the
///   untransformed original) and finally land on [fallback];
///   a dead Worker/quota can never break the surface.
class PublicAssetImage extends StatelessWidget {
  const PublicAssetImage({
    super.key,
    required this.assetKey,
    required this.fallback,
    this.variant = PublicAssetVariant.w320,
    this.resolver = const PublicAssetResolver(),
    this.fit = BoxFit.cover,
    this.memCacheWidth,
  });

  /// Generic placeholder cover shown when a poster has no artwork
  /// or its artwork failed. Hardcoded: never derived from user data.
  static const String placeholderCoverKey = 'placeholder/placeholder-v1.png';

  final String assetKey;
  final Widget fallback;
  final PublicAssetVariant? variant;
  final PublicAssetResolver resolver;
  final BoxFit fit;
  final int? memCacheWidth;

  @override
  Widget build(BuildContext context) {
    final chain = resolver.fallbackChain(assetKey, variant: variant);
    if (chain.isEmpty) return fallback;
    return _chainImage(chain, 0);
  }

  Widget _chainImage(List<Uri> chain, int index) {
    return CachedNetworkImage(
      imageUrl: chain[index].toString(),
      cacheManager: AppImageCache.manager,
      memCacheWidth: memCacheWidth,
      fit: fit,
      fadeInDuration: const Duration(milliseconds: 250),
      placeholder: (_, _) => fallback,
      errorWidget: (_, _, _) =>
          index + 1 < chain.length ? _chainImage(chain, index + 1) : fallback,
    );
  }
}
