import 'package:flutter/material.dart';

import '../../core/models/home_row.dart';
import '../../core/models/media_item.dart';
import '../../core/playback/playback_prefs.dart' show PosterCardLayout;
import '../../core/poster_source/custom_poster_prefs.dart';
import '../../core/stremio/stremio_poster_shape.dart';
import '../../core/theme/app_colors.dart';
import '../../core/ui/content_row.dart';
import '../../core/ui/poster_card.dart';
import '../../l10n/l10n.dart';

/// The localized reason line for one pick: the seed that actually
/// contributed most, and the genres this title genuinely shares
/// with it. Shared by phone and TV so the two can never explain a
/// pick differently.
String becauseYouReasonText(BuildContext context, BecauseYouReason reason) {
  final l10n = context.l10n;
  final genres = reason.genres.join(', ');
  // The signal is what the seed actually proves: a finished ledger
  // unit reads watched/read, never finished.
  return switch (reason.signal) {
    BecauseYouSignal.finished =>
      l10n.becauseYouFinished(reason.seedTitle, genres),
    BecauseYouSignal.watching =>
      l10n.becauseYouWatching(reason.seedTitle, genres),
    BecauseYouSignal.reading =>
      l10n.becauseYouReading(reason.seedTitle, genres),
    BecauseYouSignal.watched =>
      l10n.becauseYouWatched(reason.seedTitle, genres),
    BecauseYouSignal.read => l10n.becauseYouRead(reason.seedTitle, genres),
  };
}

/// The phone "Because You…" row (ronde 71): the same poster cards
/// as every catalogue row, each with its reason under the title.
/// The row only exists when the scorer returned picks — cold start
/// is absence, handled by the composer, never a placeholder here.
class BecauseYouRow extends StatelessWidget {
  const BecauseYouRow({
    super.key,
    required this.picks,
    required this.onTap,
    this.onLongPress,
    this.onSeeAll,
  });

  final List<BecauseYouPick> picks;
  final ValueChanged<MediaItem> onTap;
  final ValueChanged<MediaItem>? onLongPress;
  final VoidCallback? onSeeAll;

  @override
  Widget build(BuildContext context) {
    final width = posterRowWidth(context);
    final textScaler = MediaQuery.textScalerOf(context);
    // Two reason lines at the caption size, scaled with the user's
    // text size so 2x text wraps instead of clipping.
    final reasonHeight = textScaler.scale(11) * 1.25 * 2 + 6;
    final heights = [
      for (final pick in picks)
        posterCellHeight(
          width,
          textScaler: textScaler,
          wide: posterLayout(context) == PosterCardLayout.wide,
          titleInside: posterTitleInside(
            context,
            wide: posterLayout(context) == PosterCardLayout.wide,
            item: pick.item,
          ),
          artAspectRatio: stremioPosterAspect(
            pick.item,
            landscape: posterLayout(context) == PosterCardLayout.wide,
          ),
        ) +
            reasonHeight,
    ];
    return ContentRow(
      title: context.l10n.becauseYou,
      itemCount: picks.length,
      itemWidth: width,
      itemHeight: heights.fold<double>(0, (a, b) => a > b ? a : b),
      prefetchUrl: (i) => picks[i].item.cover,
      prefetchHeaders: (i) => picks[i].item.coverHeaders,
      onSeeAll: onSeeAll,
      itemBuilder: (context, i) {
        final pick = picks[i];
        final reason = becauseYouReasonText(context, pick.reason);
        return SizedBox(
          width: width,
          height: heights[i],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: width,
                height: heights[i] - reasonHeight,
                child: PosterCard(
                title: pick.item.title,
                logoItem: pick.item,
                surface: CustomPosterSurface.home,
                imageUrl: pick.item.cover,
                headers: pick.item.coverHeaders,
                cellWidth: width,
                genres: pick.item.genres,
                isAdult: pick.item.isAdult,
                qualityBadge: pick.item.quality,
                scoreBadge: pick.item.score,
                dubBadge: pick.item.dubBadge,
                onTap: () => onTap(pick.item),
                  onLongPress: onLongPress == null
                      ? null
                      : () => onLongPress!(pick.item),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(top: 4, right: 4),
                child: Text(
                    reason,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.textTertiary,
                      fontSize: 11,
                      height: 1.25,
                    ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
