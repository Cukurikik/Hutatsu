// Episode/chapter rows, grid tile and per-chapter download icon.
// Extracted from detail_episodes.dart (god-file split round 2); behaviour unchanged.
import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../downloads/episode_download_icon.dart';
import '../../core/app_mode.dart';
import '../../core/cache/app_image_cache.dart';
import '../../core/di/injector.dart';
import '../../core/download/chapter_download.dart';
import '../../core/download/chapter_download_store.dart';
import '../../core/download/chapter_downloader.dart';
import '../../core/models/episode.dart';
import '../../core/models/episode_title.dart';
import 'chapter_meta.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/badge.dart';
import '../../l10n/l10n.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'detail_subtitle_matrix.dart';
import 'detail_subtitle_section.dart';
import 'detail_thumbnail_progress.dart';


// ─────────────────────────────────────────────────────────────────────────────
// Compact episode-number tile for the grid view — coral when it's the resume
// target, dimmed + ✓ when watched, a filler dot, and a resume bar when partly
// watched. Outlined briefly after a jump.
// ─────────────────────────────────────────────────────────────────────────────

class EpisodeGridTile extends StatelessWidget {
  const EpisodeGridTile({super.key, 
    required this.number,
    required this.isWatched,
    required this.isInProgress,
    required this.isResume,
    required this.isFiller,
    required this.highlight,
    required this.fraction,
    required this.onTap,
    this.onLongPress,
    this.available = true,
    this.bookmarked = false,
    this.hasFavouriteSubtitle = false,
    this.favouriteSubtitleLabel,
  });

  final int number;
  final bool isWatched;
  final bool isInProgress;
  final bool isResume;
  final bool isFiller;
  final bool highlight;
  final bool bookmarked;
  final double fraction;

  /// False when no matched source has this episode — see [Episode.available].
  final bool available;

  /// Known to carry the viewer's favourite subtitle language (the
  /// matrix section above the list explains the full picture).
  final bool hasFavouriteSubtitle;

  /// Display label of that favourite language (`ID · Indonesian`),
  /// so the star's semantics name the language that is present,
  /// not just that some favourite exists.
  final String? favouriteSubtitleLabel;
  final VoidCallback onTap;

  /// Long-press opens the "play this episode with" sheet. Optional so the
  /// reading path can leave it off — a chapter opens the reader, where a
  /// player picker has nothing to say.
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final bg = isResume
        ? AppColors.accent
        : (isWatched ? AppColors.surface : AppColors.surface2);
    // Nothing has this one yet — same dimming the list row uses, so the two
    // views agree about which numbers will actually open.
    final fg = !available
        ? AppColors.textTertiary
        : isResume
        ? Colors.white
        : (isWatched ? AppColors.textTertiary : AppColors.textPrimary);
    final side = highlight
        ? BorderSide(color: AppColors.accent, width: 2)
        : (isResume
              ? BorderSide.none
              : const BorderSide(color: AppColors.hairline, width: 0.5));

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: side,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Stack(
          children: [
            Center(
              child: Text(
                '$number',
                style: AppText.body.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (isWatched && !isResume)
              const Positioned(
                top: 4,
                right: 4,
                child: Icon(
                  Icons.check_rounded,
                  size: 13,
                  color: AppColors.textTertiary,
                ),
              ),
            if (bookmarked)
              PositionedDirectional(
                top: 4,
                start: 4,
                child: Icon(
                  Icons.bookmark_rounded,
                  size: 13,
                  color: AppColors.accent,
                  semanticLabel: context.l10n.bookmarked,
                ),
              )
            else if (isFiller)
              const Positioned(
                top: 6,
                left: 6,
                child: SizedBox(
                  width: 6,
                  height: 6,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: AppColors.textTertiary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
            if (hasFavouriteSubtitle)
              Positioned(
                left: 4,
                bottom: 6,
                child: Icon(
                  Icons.star_rounded,
                  size: 13,
                  color: isResume ? Colors.white : AppColors.accent,
                  semanticLabel: favouriteSubtitleLabel == null
                      ? context.l10n.detailSubtitleFavourite
                      : '${context.l10n.detailSubtitleFavourite}: '
                            '$favouriteSubtitleLabel',
                ),
              ),
            if (isInProgress && fraction > 0) ...[
              Positioned(
                right: 4,
                bottom: 6,
                child: Text(
                  '${(fraction.clamp(0.0, 1.0) * 100).round()}%',
                  style: TextStyle(
                    color: isResume ? Colors.white : AppColors.accent,
                    fontSize: 9,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: ThumbnailProgressBar(fraction: fraction),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// Small number-input dialog for "jump to episode".

// meta line, and a hairline accent bar while a chapter is part-read. No play
// glyph, no tick, no badges — none of that means anything for a chapter.
//
// Deliberately a separate widget rather than a flag inside EpisodeRow: it
// needs a third of EpisodeRow's inputs, and this way the streaming row's code
// is untouched.
// ─────────────────────────────────────────────────────────────────────────────

class ChapterRow extends StatelessWidget {
  const ChapterRow({super.key, 
    required this.ep,
    required this.number,
    required this.displayTitle,
    required this.coverUrl,
    required this.coverHeaders,
    required this.isRead,
    required this.isInProgress,
    required this.fraction,
    required this.onTap,
    this.onLongPress,
    required this.onDownload,
    required this.sourceId,
    required this.downloadSourceId,
    this.bookmarked = false,
    this.onToggleBookmark,
  });

  /// Key on the portrait cover — the one structural marker that tells a
  /// chapter row apart from an episode row (see chapter row tests).
  static const coverKey = Key('chapterCover');

  final Episode ep;
  final int number;
  final String displayTitle;
  final ImageUrl coverUrl;
  final Map<String, String>? coverHeaders;
  final bool isRead;
  final bool isInProgress;
  final double fraction;
  final VoidCallback onTap;

  /// The chapter actions menu — mark read, mark this and all above. A chapter
  /// row is NOT an episode row (that's the point of this class), so it needs
  /// its own: wiring the menu up to [EpisodeRow] alone left reading with no
  /// long-press at all.
  final VoidCallback? onLongPress;
  final VoidCallback onDownload;
  final bool bookmarked;
  final VoidCallback? onToggleBookmark;
  final SourceId sourceId;

  /// The source holding the chapter files — the matched extension for a
  /// metadata title, where [sourceId] is the pseudo-source.
  final SourceId downloadSourceId;

  @override
  Widget build(BuildContext context) {
    final title = displayTitle.trim().isNotEmpty
        ? displayTitle.trim()
        : context.l10n.chapterLabel(number);
    final meta = chapterMetaLine(context.l10n, ep);
    final art = (ep.thumbnail != null && ep.thumbnail!.isNotEmpty)
        ? ep.thumbnail!
        : coverUrl;

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      splashColor: AppColors.accentSoft,
      highlightColor: AppColors.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            SizedBox(
              key: coverKey,
              width: 44,
              height: 62,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Opacity(
                  opacity: isRead ? 0.45 : 1,
                  child: art.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: art,
                          cacheManager: AppImageCache.cacheManagerOrDefault,
                          httpHeaders: coverHeaders,
                          fit: BoxFit.cover,
                          memCacheWidth: 140,
                          placeholder: (c, u) =>
                              ColoredBox(color: AppColors.surface2),
                          errorWidget: (c, u, e) =>
                              ColoredBox(color: AppColors.surface2),
                        )
                      : ColoredBox(color: AppColors.surface2),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    style: AppText.body.copyWith(
                      color: isRead
                          ? AppColors.textTertiary
                          : AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  // Dropped entirely when the source gives us nothing to put
                  // here, so the row shrinks instead of holding blank space.
                  if (meta != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      meta,
                      style: AppText.caption.copyWith(
                        color: isRead
                            ? AppColors.textTertiary
                            : AppColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (isInProgress && fraction > 0) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: FractionallySizedBox(
                            widthFactor: fraction.clamp(0.0, 1.0),
                            alignment: AlignmentDirectional.centerStart,
                            child: Container(
                              height: 2,
                              decoration: BoxDecoration(
                                color: AppColors.accent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          context.l10n.percentRead(
                            (fraction.clamp(0.0, 1.0) * 100).round(),
                          ),
                          style: AppText.caption.copyWith(
                            color: AppColors.accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            if (onToggleBookmark != null)
              IconButton(
                tooltip: bookmarked
                    ? context.l10n.removeChapterBookmark
                    : context.l10n.bookmarkChapter,
                icon: Icon(
                  bookmarked
                      ? Icons.bookmark_rounded
                      : Icons.bookmark_border_rounded,
                  color: bookmarked
                      ? AppColors.accent
                      : AppColors.textSecondary,
                  size: 20,
                ),
                onPressed: onToggleBookmark,
              ),
            // Same rule as the episode row: phone only. Reading is phone-only
            // anyway, but a TV chapter list would still reach this.
            if (!sl<AppMode>().isTv) ...[
              const SizedBox(width: 8),
              ChapterDownloadIcon(
                sourceId: downloadSourceId,
                chapterUrl: ChapterUrl(ep.url),
                onDownload: onDownload,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Netflix episode block — a Column per episode (NO divider lines, whitespace
// instead):  Row[ rounded ~116px 16:9 thumb + centered play-circle (watched dim
// / ✓ / resume bar) | "N. Title" bold + date under + CONTINUE/FILLER badges |
// download icon ]  then, when the episode has a date, a muted line full-width
// below. Our model has no per-episode synopsis/duration, so we surface the air
// date in the below-row slot and omit it gracefully when absent (no faked data).
// ─────────────────────────────────────────────────────────────────────────────

class EpisodeRow extends StatelessWidget {
  const EpisodeRow({super.key, 
    this.isMovie = false,
    required this.ep,
    required this.epNum,
    required this.displayTitle,
    required this.coverUrl,
    required this.coverHeaders,
    required this.isWatched,
    required this.isInProgress,
    required this.isResume,
    required this.fraction,
    required this.onTap,
    this.onLongPress,
    required this.onDownload,
    required this.sourceId,
    required this.showId,
    this.filler = false,
    this.subtitleRow,
    this.subtitleFavouriteCode,
  });

  final bool isMovie;
  final Episode ep;
  final int epNum;
  final String displayTitle;
  final bool filler;
  final ImageUrl coverUrl;
  final Map<String, String>? coverHeaders;
  final bool isWatched;
  final bool isInProgress;
  final bool isResume;
  final double fraction;
  final VoidCallback onTap;

  /// Long-press opens the "play this episode with" sheet. Optional so the
  /// reading path can leave it off — a chapter opens the reader, where a
  /// player picker has nothing to say.
  final VoidCallback? onLongPress;
  final VoidCallback onDownload;
  final SourceId sourceId;
  final ShowId showId;

  /// Known subtitle languages for this episode, or null while the
  /// matrix gate is closed / the episode is unchecked.
  final DetailSubtitleEpisodeRow? subtitleRow;
  final String? subtitleFavouriteCode;

  @override
  Widget build(BuildContext context) {
    // Listed by the catalogue, absent from every matched source. Kept in the
    // list — an airing show's next episode genuinely exists — but dimmed and
    // labelled, so it reads as "not yet" rather than as a row that silently
    // does nothing.
    final unavailable = !ep.available;
    final titleColor = unavailable
        ? AppColors.textTertiary
        : isResume
        ? AppColors.accent
        : (isWatched ? AppColors.textSecondary : AppColors.textPrimary);

    final thumbUrl = (ep.thumbnail != null && ep.thumbnail!.isNotEmpty)
        ? ep.thumbnail!
        : coverUrl;

    // Air date stays as a small line next to the title; the episode synopsis
    // (AniZip/TMDB, ~3 lines) spans full width below the row — under the image
    // too, CloudStream-style.
    final desc = (ep.description != null && ep.description!.trim().isNotEmpty)
        ? ep.description!.trim()
        : null;
    // Runtime · air date. The rating now rides as a chip on the thumbnail
    // (always fully visible) instead of getting clipped on this cramped line.
    final metaLine = unavailable
        // Already worded by the catalogue layer — "Airs 12 Sep" when the
        // tracker knows it isn't out, else the one source we actually asked.
        // Anything stronger would be a claim nobody verified (see
        // Episode.unavailable).
        ? ep.unavailable!
        : [
            if (ep.runtimeMinutes != null) '${ep.runtimeMinutes} min',
            if (ep.date != null && ep.date!.trim().isNotEmpty) ep.date!.trim(),
            // The bar on the thumbnail says "partly watched"; the number
            // says how far. Only from a real saved position — a watched
            // check or nothing, never an invented percentage.
            if (isInProgress && fraction > 0)
              context.l10n.percentWatched(
                (fraction.clamp(0.0, 1.0) * 100).round(),
              ),
          ].join('  ·  ');

    // Prefer the real AniZip/TMDB title when the source only gave a generic
    // "Episode N" (or nothing); keep the source's own title when it has a real
    // one.
    final srcTitle = displayTitle.trim();
    final titleText =
        episodeDisplayTitle(ep, sourceTitle: srcTitle, number: epNum) ?? '';
    final heading = isMovie
        ? (srcTitle.isNotEmpty ? srcTitle : context.l10n.movie)
        : titleText.isNotEmpty
        ? '$epNum. $titleText'
        : context.l10n.episodeLabel(epNum);

    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      splashColor: AppColors.accentSoft,
      highlightColor: AppColors.surface,
      child: Padding(
        // Generous vertical spacing between episodes (whitespace, no dividers).
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Rounded 16:9 thumbnail with a centered play-circle.
                SizedBox(
                  width: 116,
                  child: AspectRatio(
                    aspectRatio: 16 / 9,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          thumbUrl.isNotEmpty
                              ? CachedNetworkImage(
                                  imageUrl: thumbUrl,
                                  cacheManager:
                                      AppImageCache.cacheManagerOrDefault,
                                  httpHeaders: coverHeaders,
                                  fit: BoxFit.cover,
                                  memCacheWidth: 320,
                                  placeholder: (c, u) =>
                                      ColoredBox(color: AppColors.surface2),
                                  errorWidget: (c, u, e) =>
                                      ColoredBox(color: AppColors.surface2),
                                )
                              : ColoredBox(color: AppColors.surface2),
                          if (isWatched)
                            const DecoratedBox(
                              decoration: BoxDecoration(
                                color: Color(0x73000000),
                              ),
                              child: SizedBox.expand(),
                            ),
                          // Centered play-circle (white ring like the ref).
                          Center(
                            child: DecoratedBox(
                              decoration: const BoxDecoration(
                                color: Color(0x59000000),
                                shape: BoxShape.circle,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(7),
                                child: Icon(
                                  unavailable
                                      ? Icons.hourglass_empty_rounded
                                      : Icons.play_arrow_rounded,
                                  color: unavailable
                                      ? Colors.white70
                                      : Colors.white,
                                  size: 22,
                                ),
                              ),
                            ),
                          ),
                          if (isWatched)
                            const Positioned(
                              top: 4,
                              right: 4,
                              child: Icon(
                                Icons.check_circle,
                                color: Colors.white,
                                size: 16,
                              ),
                            ),
                          // Rating chip — top-left so it never overlaps the
                          // watched check (top-right); always fully visible,
                          // unlike the old inline "★ 8.0" that got clipped.
                          if (ep.rating != null)
                            Positioned(
                              top: 4,
                              left: 4,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  color: const Color(0xB3000000),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 2,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.star_rounded,
                                        color: Color(0xFFFFC107),
                                        size: 11,
                                      ),
                                      const SizedBox(width: 2),
                                      Text(
                                        ep.rating!.toStringAsFixed(1),
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w700,
                                          height: 1.1,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          if (isInProgress)
                            Positioned(
                              left: 0,
                              right: 0,
                              bottom: 0,
                              child: ThumbnailProgressBar(fraction: fraction),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                // Title + date/duration under + badges.
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        heading,
                        style: AppText.body.copyWith(
                          color: titleColor,
                          fontWeight: isResume
                              ? FontWeight.w800
                              : FontWeight.w700,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (metaLine.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          metaLine,
                          style: AppText.caption.copyWith(
                            color: AppColors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      if (isResume || filler) ...[
                        const SizedBox(height: 6),
                        Row(
                          children: [
                            if (isResume)
                              TagBadge(text: context.l10n.continueBadge),
                            if (isResume && filler) const SizedBox(width: 6),
                            if (filler)
                              TagBadge(text: context.l10n.fillerBadge),
                          ],
                        ),
                      ],
                      DetailSubtitleEpisodeChips(
                        row: subtitleRow,
                        favouriteCode: subtitleFavouriteCode,
                      ),
                    ],
                  ),
                ),
                // Per-episode download icon (phone only). On TV it's redundant
                // clutter next to the main Download button + hard to focus, so
                // it's hidden — the TV path downloads via the Download action.
                if (!sl<AppMode>().isTv) ...[
                  const SizedBox(width: 8),
                  EpisodeDownloadIcon(
                    sourceId: sourceId,
                    showId: showId,
                    episodeId: EpisodeId(ep.id),
                    onTap: onDownload,
                  ),
                ],
              ],
            ),
            // Full-width synopsis under the whole row (under the image too).
            if (desc != null) ...[
              const SizedBox(height: 8),
              Text(
                desc,
                style: AppText.caption.copyWith(
                  color: AppColors.textSecondary,
                  fontStyle: FontStyle.italic,
                  height: 1.4,
                ),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// Per-chapter download icon (manga/novel). Watches the downloader for live
// progress and the store for what's already saved, so only this row rebuilds.
// A chapter that failed shows the plain download glyph again — enqueueing it
// again is the retry, and it picks up the pages already in the .part folder.
class ChapterDownloadIcon extends StatelessWidget {
  const ChapterDownloadIcon({super.key, 
    required this.sourceId,
    required this.chapterUrl,
    required this.onDownload,
  });

  final SourceId sourceId;
  final ChapterUrl chapterUrl;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final downloader = sl<ChapterDownloader>();
    final store = sl<ChapterDownloadStore>();
    final id = ChapterDownload.idFor(sourceId, chapterUrl);
    return ListenableBuilder(
      listenable: Listenable.merge([downloader, store.listenable()]),
      builder: (context, _) {
        final live = downloader.inFlight[id];
        if (live != null) {
          return _button(
            tooltip: context.l10n.cancelDownload,
            onPressed: () => unawaited(downloader.cancel(EntityId(id))),
            icon: SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                value: live.progress > 0 ? live.progress : null,
                strokeWidth: 2.4,
                color: AppColors.accent,
                backgroundColor: AppColors.surface2,
              ),
            ),
          );
        }
        if (store.isDownloaded(sourceId, chapterUrl)) {
          return _button(
            tooltip: context.l10n.downloaded,
            onPressed: () => _offerDelete(context, store, EntityId(id)),
            icon: Icon(
              Icons.check_circle_rounded,
              color: AppColors.accent,
              size: 24,
            ),
          );
        }
        return _button(
          tooltip: context.l10n.downloadChapter,
          onPressed: onDownload,
          icon: const Icon(
            Icons.file_download_outlined,
            color: AppColors.textPrimary,
            size: 24,
          ),
        );
      },
    );
  }

  Widget _button({
    required String tooltip,
    required VoidCallback onPressed,
    required Widget icon,
  }) => IconButton(
    onPressed: onPressed,
    visualDensity: VisualDensity.compact,
    splashRadius: 22,
    tooltip: tooltip,
    icon: icon,
  );

  void _offerDelete(
    BuildContext context,
    ChapterDownloadStore store,
    EntityId id,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      barrierColor: Colors.black54,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: Icon(
                Icons.delete_outline_rounded,
                color: AppColors.accent,
              ),
              title: Text(
                context.l10n.deleteDownload,
                style: AppText.body.copyWith(color: AppColors.accent),
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                unawaited(store.remove(id));
              },
            ),
          ],
        ),
      ),
    );
  }
}

// Per-episode download icon — self-updates from the DownloadManager so the
// row reflects live progress without the whole list rebuilding.
