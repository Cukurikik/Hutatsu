// Relations tab for the detail screen.
// Extracted from detail_tabs.dart (god-file split round 2); behaviour unchanged.

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/zmode/season_chain.dart';
import '../../core/ui/poster_card.dart';
import '../../core/models/media_extras.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';

import '../../core/cache/detail_image_pipeline.dart';
import 'detail_tab_widgets.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Relations tab — related/recommended titles; tap searches the active source.
// ─────────────────────────────────────────────────────────────────────────────

class RelationsTab extends StatelessWidget {
  const RelationsTab({super.key, 
    required this.relations,
    required this.onOpen,
    this.seasons = const [],
    this.forcePortraitPosters = false,
  });
  final List<MediaRelation> relations;

  /// The franchise's seasons in order. Empty for most titles — and then this
  /// tab renders exactly as it always did, one grid of relations.
  final List<SeasonEntry> seasons;
  final void Function(MediaRelation) onOpen;

  final bool forcePortraitPosters;

  /// A season drawn as a relation card. Reusing [MediaRelation] is the whole
  /// trick: the card, the accent label and the tap handler are then the ones
  /// the tab already has, so a season behaves exactly like every other poster
  /// here — including opening its OWN title, with its own tracking.
  static MediaRelation asRelation(
    BuildContext context,
    SeasonEntry s,
  ) => MediaRelation(
    title: s.title,
    cover: s.cover,
    relation: s.isCurrent
        ? '${context.l10n.seasonNumber(s.number)} · ${context.l10n.statusWatching}'
        : context.l10n.seasonNumber(s.number),
    malId: s.malId,
    anilistId: s.anilistId,
  );

  /// The relations left once the seasons have been lifted out.
  ///
  /// A prequel is also season 2; showing it in both places is the same title
  /// twice on one screen. Everything that is NOT a season — films, the source
  /// manga, side stories, recaps — is untouched.
  List<MediaRelation> get restRelations {
    if (seasons.isEmpty) return relations;
    final taken = {
      for (final s in seasons) ...[
        if (s.anilistId != null) 'a:${s.anilistId}',
        if (s.malId != null) 'm:${s.malId}',
      ],
    };
    return [
      for (final r in relations)
        if (!taken.contains('a:${r.anilistId}') &&
            !taken.contains('m:${r.malId}'))
          r,
    ];
  }

  SliverGridDelegate _grid(BuildContext context) =>
      SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: posterGridColumns(context, tabletFit: true),
        mainAxisSpacing: 16,
        crossAxisSpacing: 12,
        childAspectRatio: posterLayout(context) == PosterCardLayout.wide
            ? 0.95
            : 0.47,
      );

  @override
  Widget build(BuildContext context) {
    if (relations.isEmpty && seasons.isEmpty) {
      return detailEmptyTab(
        Icons.account_tree_outlined,
        context.l10n.noRelatedTitles,
      );
    }
    // One grid and no headings when there are no seasons — byte-identical to
    // what this tab rendered before seasons existed.
    if (seasons.isEmpty) {
      return GridView.builder(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 40),
        gridDelegate: _grid(context),
        itemCount: relations.length,
        itemBuilder: (_, i) => card(context, relations[i], i),
      );
    }
    final rest = restRelations;
    return CustomScrollView(
      slivers: [
        _header(context, context.l10n.seasons),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
          sliver: SliverGrid(
            gridDelegate: _grid(context),
            delegate: SliverChildBuilderDelegate(
              (_, i) => card(
                context,
                asRelation(context, seasons[i]),
                i,
                overlayBadge: false,
              ),
              childCount: seasons.length,
            ),
          ),
        ),
        if (rest.isNotEmpty) ...[
          _header(context, context.l10n.relations),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
            sliver: SliverGrid(
              gridDelegate: _grid(context),
              delegate: SliverChildBuilderDelegate(
                (_, i) => card(context, rest[i], seasons.length + i),
                childCount: rest.length,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _header(BuildContext context, String text) => SliverToBoxAdapter(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
      child: Semantics(
        header: true,
        label: text,
        child: ExcludeSemantics(
          child: Text(
            text.toUpperCase(),
            style: AppText.caption.copyWith(
              color: AppColors.textSecondary,
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
            ),
          ),
        ),
      ),
    ),
  );

  Widget card(
    BuildContext context,
    MediaRelation r,
    int i, {
    // A relation type ("SEQUEL", "OTHER") reads as a poster badge; a season
    // label ("Season 1 · Watching") is a sentence, not a type, so seasons
    // keep the caption line below the poster instead.
    bool overlayBadge = true,
  }) {
    {
      final showBadge =
          overlayBadge && r.relation != null && r.relation!.isNotEmpty;
      final poster = ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: AspectRatio(
          aspectRatio:
              !forcePortraitPosters &&
                  posterLayout(context) == PosterCardLayout.wide
              ? 16 / 9
              : 2 / 3,
          child: (r.cover != null && r.cover!.isNotEmpty)
              ? CachedNetworkImage(
                  // Poster tier: derivative + bucketed decode sized to
                  // the grid card, in the poster disk tier so a grid
                  // of relations cannot evict the hero backdrop.
                  imageUrl: detailTierArtUrl(
                    r.cover!,
                    tier: DetailImageTier.poster,
                    neededPx: detailDecodeWidth(
                      logicalWidth:
                          (MediaQuery.sizeOf(context).width - 32) /
                          posterGridColumns(context, tabletFit: true),
                      dpr: MediaQuery.devicePixelRatioOf(context),
                      tier: DetailImageTier.poster,
                    ),
                  ),
                  cacheManager: DetailImageCache.managerFor(
                    DetailImageTier.poster,
                  ),
                  memCacheWidth: detailDecodeWidth(
                    logicalWidth:
                        (MediaQuery.sizeOf(context).width - 32) /
                        posterGridColumns(context, tabletFit: true),
                    dpr: MediaQuery.devicePixelRatioOf(context),
                    tier: DetailImageTier.poster,
                  ),
                  fit: BoxFit.cover,
                  placeholder: (_, _) =>
                      Container(color: AppColors.surface2),
                  errorWidget: (_, _, _) =>
                      Container(color: AppColors.surface2),
                )
              : Container(color: AppColors.surface2),
        ),
      );
      final visual = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (showBadge)
            Stack(
              children: [
                poster,
                // Poster badge: black 60% pill, white text (the _PosterTag
                // treatment) — never a coloured badge.
                Positioned(
                  top: 6,
                  left: 6,
                  child: Container(
                    padding: const EdgeInsets.fromLTRB(6, 3, 6, 3),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      r.relation!.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppText.caption.copyWith(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ],
            )
          else
            poster,
          const SizedBox(height: 6),
          if (!showBadge && r.relation != null && r.relation!.isNotEmpty)
            Text(
              r.relation!.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.caption.copyWith(
                color: AppColors.accent,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
              ),
            ),
          Text(
            r.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: AppText.caption.copyWith(color: AppColors.textPrimary),
          ),
        ],
      );
      return PressableCard(
        onTap: () => onOpen(r),
        semanticLabel: r.relation == null || r.relation!.isEmpty
            ? r.title
            : '${r.relation}, ${r.title}',
        child: visual,
      );
    }
  }
}

