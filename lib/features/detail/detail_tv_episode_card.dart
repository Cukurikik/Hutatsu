// Episode card for the TV detail page.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/cache/app_image_cache.dart';
import '../../core/models/episode.dart';
import '../../core/theme/app_colors.dart';
import '../../l10n/l10n.dart';
import 'detail_a11y.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import 'detail_thumbnail_progress.dart';

import 'detail_tv_backdrop.dart';

/// One episode as a 16:9 card: its still with the number, title, synopsis
/// and runtime / rating / air date over a shade, a watched mark or progress
/// bar, and a FILLER tag.
class TvDetailEpisodeCard extends StatelessWidget {
  const TvDetailEpisodeCard({
    super.key,
    required this.ep,
    required this.epNum,
    required this.title,
    required this.thumbUrl,
    required this.headers,
    required this.filler,
    required this.watched,
    required this.inProgress,
    required this.resume,
    required this.fraction,
    this.subtitleLabel,
    this.hasFavouriteSubtitle = false,
  });

  final Episode ep;

  /// The number shown on the card.
  final int epNum;

  /// The episode's own title, without the number.
  final String title;

  /// The episode still, or the show's cover when there is none.
  final ImageUrl thumbUrl;
  final Map<String, String>? headers;
  final bool filler;
  final bool watched;
  final bool inProgress;

  /// The episode Play continues from.
  final bool resume;

  /// Watched part of an in-progress episode, 0 to 1.
  final double fraction;

  /// Known subtitle languages for this episode, already localised and
  /// joined; null while unchecked or the matrix gate is closed.
  final String? subtitleLabel;

  /// Known to carry the viewer's favourite subtitle language.
  final bool hasFavouriteSubtitle;

  @override
  Widget build(BuildContext context) {
    const height = kTvEpisodeCardWidth * 9 / 16;
    final unavailable = !ep.available;
    final desc = (ep.description ?? '').trim();
    final meta = unavailable
        ? ep.unavailable!
        : [
            if (ep.runtimeMinutes != null) '${ep.runtimeMinutes} min',
            if (ep.rating != null) '★ ${ep.rating!.toStringAsFixed(1)}',
            if (ep.date != null && ep.date!.trim().isNotEmpty) ep.date!.trim(),
            // Exact progress next to the bar, from the real saved position.
            if (inProgress && fraction > 0)
              context.l10n.percentWatched(
                (fraction.clamp(0.0, 1.0) * 100).round(),
              ),
          ].join('   ');
    return SizedBox(
      width: kTvEpisodeCardWidth,
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Stack(
          fit: StackFit.expand,
          children: [
            ColoredBox(color: AppColors.surface2),
            if (thumbUrl.isNotEmpty)
              Opacity(
                opacity: watched || unavailable ? 0.5 : 1,
                child: CachedNetworkImage(
                  imageUrl: thumbUrl,
                  cacheManager: AppImageCache.cacheManagerOrDefault,
                  httpHeaders: headers,
                  fit: BoxFit.cover,
                  memCacheWidth:
                      (kTvEpisodeCardWidth *
                              MediaQuery.devicePixelRatioOf(context))
                          .round(),
                  errorWidget: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.05),
                    Colors.black.withValues(alpha: 0.88),
                  ],
                  stops: const [0.1, 0.85],
                ),
              ),
            ),
            if (subtitleLabel != null)
              Positioned(
                top: filler ? 34 : 8,
                left: 8,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 200),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(5),
                      border: hasFavouriteSubtitle
                          ? Border.all(color: AppColors.accent)
                          : null,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (hasFavouriteSubtitle) ...[
                            Icon(
                              Icons.star_rounded,
                              size: 11,
                              color: AppColors.accent,
                            ),
                            const SizedBox(width: 3),
                          ],
                          Flexible(
                            child: Text(
                              subtitleLabel!,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            if (filler)
              Positioned(
                top: 8,
                left: 8,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: detailAccentFill(AppColors.accent),
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    child: Text(
                      context.l10n.fillerBadge,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              top: 8,
              right: 8,
              child: watched
                  ? const Icon(
                      Icons.check_circle_rounded,
                      color: Colors.white,
                      size: 18,
                    )
                  : Icon(
                      Icons.circle_outlined,
                      color: Colors.white.withValues(alpha: 0.6),
                      size: 18,
                    ),
            ),
            Positioned(
              left: 12,
              right: 12,
              bottom: inProgress ? 12 : 10,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    resume
                        ? '${context.l10n.episodeLabel(epNum).toUpperCase()}  ·  ${context.l10n.continueWatching.toUpperCase()}'
                        : context.l10n.episodeLabel(epNum).toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: resume
                          ? AppColors.accent
                          : Colors.white.withValues(alpha: 0.7),
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (desc.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      desc,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 10.5,
                        height: 1.3,
                      ),
                    ),
                  ],
                  if (meta.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      meta,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.6),
                        fontSize: 9.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (inProgress)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ThumbnailProgressBar(fraction: fraction),
              ),
          ],
        ),
      ),
    );
  }
}
