import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/models/media_item.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/stremio/stremio_poster_shape.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../core/ui/poster_card.dart';
import '../../core/poster_source/custom_poster_prefs.dart';
import '../../core/ui/reveal_item.dart';
import '../search/bloc/search_bloc.dart';
import '../search/bloc/search_state.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../../l10n/l10n.dart';
import '../../l10n/ui_strings.dart' show searchGroupDisplayName;

/// Max posters shown in a per-source section before it collapses to a "See all"
/// link. Picked to fill a few grid rows / a comfortable horizontal row without
/// the section dominating the screen.
const int kSearchSourcePreviewCap = 12;

/// Divider between per-source result sections, extracted with
/// [SearchSourceSection] (god-file split round 1).
class SearchSectionGap extends StatelessWidget {
  const SearchSectionGap({super.key});

  @override
  /// Space between two source sections.
  ///
  /// Two sources used to run together as one continuous mixed grid: the 18px
  /// gap was barely wider than the grid's own 16px row spacing, so there was no
  /// way to see where one source ended. The rule is what separates them.
  ///
  /// No bottom padding on purpose. [_sectionHeader] already brings its own
  /// space above the title — its Row is 36 tall because of the filter
  /// IconButton's minHeight, with the title vertically centred — so padding
  /// underneath here lands on top of that and pushes the rule visibly off
  /// centre (measured 32px above vs 73px below before this).
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
    child: Divider(height: 1, thickness: 1, color: AppColors.hairline),
  );
}

/// Header above a per-source results section, extracted with
/// [SearchSourceSection] (god-file split round 1).
class SearchSectionHeader extends StatelessWidget {
  const SearchSectionHeader({
    super.key,
    required this.name,
    required this.count,
    this.onSeeAll,
    this.onFilter,
    this.filterActive = false,
    this.pending = false,
    this.compact = false,
  });

  final String name;
  final int count;
  final VoidCallback? onSeeAll;
  final VoidCallback? onFilter;
  final bool filterActive;
  final bool pending;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, compact ? 4 : 10),
      // Every header the same height whether or not it has the filter /
      // "See all" controls.
      //
      // Without this a header with neither collapses to the title's own line
      // height and the section divider above it lands right on the text.
      // CloudStream sources have no filters and most sections aren't capped, so
      // theirs were the bare ones; the manga sources looked fine only because
      // their filter IconButton (minHeight 36) happened to hold the row open.
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: compact ? 30 : 36),
        child: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      style: AppText.body.copyWith(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: pending
                            ? AppColors.textTertiary
                            : AppColors.textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (pending || count > 0) ...[
                    const SizedBox(width: 8),
                    Text(
                      pending ? 'searching…' : '$count',
                      style: AppText.caption.copyWith(fontSize: 11.5),
                    ),
                  ],
                ],
              ),
            ),
            if (onFilter != null)
              IconButton(
                onPressed: onFilter,
                icon: Icon(
                  Icons.tune_rounded,
                  size: 20,
                  color: filterActive
                      ? AppColors.accent
                      : AppColors.textTertiary,
                ),
                tooltip: context.l10n.sourceFilters,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
              ),
            if (onSeeAll != null)
              GestureDetector(
                onTap: onSeeAll,
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.l10n.seeAll,
                        style: AppText.caption.copyWith(
                          color: AppColors.textTertiary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppColors.textTertiary,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Horizontal (CloudStream-style) poster row for one source. Capped to
  /// [kSearchSourcePreviewCap]; the header's "See all" opens the full grid.
}

/// One per-source results section (header + poster row or grid), extracted
/// from the search screen state as its own widget class (god-file split
/// round 1). Layout, focus order and text unchanged; state dependencies
/// arrive as fields/callbacks.
class SearchSourceSection extends StatelessWidget {
  const SearchSourceSection({
    super.key,
    required this.group,
    required this.cellWidth,
    required this.grid,
    required this.stremioSearch,
    required this.tagsFor,
    required this.openDetail,
    required this.showInfo,
    required this.openSourceSeeAll,
    required this.sourceFilterFor,
  });

  final SourceResultGroup group;
  final double cellWidth;
  final bool grid;
  final bool stremioSearch;
  final List<String> Function(MediaItem m) tagsFor;
  final void Function(MediaItem item) openDetail;
  final void Function(MediaItem item) showInfo;
  final void Function(SourceResultGroup g) openSourceSeeAll;
  final ({VoidCallback? onFilter, bool active}) Function(
      SourceId sourceId, SearchState state) sourceFilterFor;

  @override
  Widget build(BuildContext context) =>
      grid ? _sourceGrid(context) : _sourceRow(context);

  Widget _sourceRow(BuildContext context) {
    final g = group;
    final itemW = stremioSearch
        ? posterRowWidth(context)
        : (posterLayout(context) == PosterCardLayout.wide ? 184.0 : 124.0);
    final itemH = stremioSearch
        ? posterRowHeight(context)
        : (posterLayout(context) == PosterCardLayout.wide ? 146.0 : 210.0);
    final overflows = g.items.length > kSearchSourcePreviewCap;
    final preview = overflows
        ? g.items.take(kSearchSourcePreviewCap).toList(growable: false)
        : g.items;
    final aspects = [
      for (final item in preview)
        stremioPosterAspect(
          item,
          landscape: posterLayout(context) == PosterCardLayout.wide,
        ),
    ];
    final widths = [
      for (final aspect in aspects)
        aspect == null
            ? itemW
            : (aspect > 1
                      ? 184.0
                      : aspect == 1
                      ? 144.0
                      : 116.0) *
                  posterCardScale(context),
    ];
    final heights = [
      for (var i = 0; i < preview.length; i++)
        aspects[i] == null
            ? itemH
            : posterCellHeight(
                widths[i],
                artAspectRatio: aspects[i],
                textScaler: MediaQuery.textScalerOf(context),
                titleInside: posterTitleInside(
                  context,
                  wide: aspects[i]! > 1,
                  item: preview[i],
                ),
              ),
    ];
    final filter = sourceFilterFor(
      g.sourceId,
      context.read<SearchBloc>().state,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SearchSectionHeader(
          name: searchGroupDisplayName(context.l10n, g.provenance, g.sourceName),
          count: g.items.length,
          compact: stremioSearch,
          onSeeAll: overflows ? () => openSourceSeeAll(g) : null,
          onFilter: filter.onFilter,
          filterActive: filter.active,
        ),
        SizedBox(
          height: heights.isEmpty
              ? itemH
              : heights.fold<double>(0, (a, b) => a > b ? a : b),
          child: ListView.builder(
            // With a screen reader on, build every poster (not just the lazy
            // window) so TalkBack can reach each one and the row auto-scrolls to
            // it — otherwise swipe navigation stalls at the first few. Sighted
            // users keep the lazy 600px window unchanged.
            // `accessibleNavigationOf`, not `MediaQuery.of(...)`: the latter
            // subscribes to every aspect including viewInsets, so each row
            // rebuilt on every frame of the keyboard sliding in or out.
            scrollCacheExtent: ScrollCacheExtent.pixels(MediaQuery.accessibleNavigationOf(context)
                ? double.infinity
                : 600), scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: preview.length,
            itemBuilder: (context, i) {
              final item = preview[i];
              return Padding(
                padding: const EdgeInsetsDirectional.only(end: 12),
                child: Container(
                  width: widths[i],
                  alignment: Alignment.topLeft,
                  child: SizedBox(
                    height: heights[i],
                    child: RepaintBoundary(
                      child: RevealItem(
                        index: i,
                        child: PosterCard(
                          title: item.title,
                          logoItem: item,
                          surface: CustomPosterSurface.search,
                          imageUrl: item.cover,
                          wideImageUrl: item.banner,
                          genres: item.genres,
                          isAdult: item.isAdult,
                          headers: item.coverHeaders,
                          tags: tagsFor(item),
                          qualityBadge: item.quality,
                          scoreBadge: item.score,
                          dubBadge: item.dubBadge,
                          cellWidth: widths[i],
                          wideOverride: aspects[i] == null
                              ? null
                              : aspects[i]! > 1,
                          onTap: () => openDetail(item),
                          onLongPress: () => showInfo(item),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  /// Vertical grid for one source, under its header. Capped to
  /// [kSearchSourcePreviewCap]; the header's "See all" opens the full grid.
  Widget _sourceGrid(BuildContext context) {
    final g = group;
    final cellW = cellWidth;
    final overflows = g.items.length > kSearchSourcePreviewCap;
    final preview = overflows
        ? g.items.take(kSearchSourcePreviewCap).toList(growable: false)
        : g.items;
    final filter = sourceFilterFor(
      g.sourceId,
      context.read<SearchBloc>().state,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SearchSectionHeader(
          name: searchGroupDisplayName(context.l10n, g.provenance, g.sourceName),
          count: g.items.length,
          onSeeAll: overflows ? () => openSourceSeeAll(g) : null,
          onFilter: filter.onFilter,
          filterActive: filter.active,
        ),
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: posterGridColumns(context),
            childAspectRatio: posterGridAspect(context),
            crossAxisSpacing: 12,
            mainAxisSpacing: 16,
          ),
          itemCount: preview.length,
          itemBuilder: (context, i) {
            final item = preview[i];
            return RevealItem(
              index: i,
              child: PosterCard(
                title: item.title,
                logoItem: item,
                surface: CustomPosterSurface.search,
                imageUrl: item.cover,
                wideImageUrl: item.banner,
                genres: item.genres,
                isAdult: item.isAdult,
                headers: item.coverHeaders,
                tags: tagsFor(item),
                qualityBadge: item.quality,
                scoreBadge: item.score,
                dubBadge: item.dubBadge,
                cellWidth: cellW,
                onTap: () => openDetail(item),
                onLongPress: () => showInfo(item),
              ),
            );
          },
        ),
      ],
    );
  }
}
