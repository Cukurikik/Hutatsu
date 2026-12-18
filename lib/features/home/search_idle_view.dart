import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'stremio_discover_sheet.dart';
import '../../core/di/injector.dart';
import '../../core/models/media_item.dart';
import '../../core/playback/search_history.dart';
import '../../core/repository/catalogue_repository.dart';
import '../../core/stremio/stremio_provider.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import '../../core/ui/poster_card.dart';
import '../../core/poster_source/custom_poster_prefs.dart';
import '../../core/ui/reveal_item.dart';
import '../search/bloc/search_bloc.dart';
import '../search/bloc/search_event.dart';
import '../search/bloc/search_state.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'search_discover_grid.dart';

/// The 18+ toggle, extracted from the search screen state as its own
/// widget class (god-file split round 1). Text and behaviour unchanged.
class SearchAdultToggle extends StatelessWidget {
  const SearchAdultToggle({
    super.key,
    required this.adult,
    required this.onToggle,
  });

  final bool adult;
  final VoidCallback onToggle;

  @override
  /// The 18+ toggle. Visible only once Settings → Privacy allows it, and the
  /// repository re-checks that on every request, so turning Privacy off while
  /// this is on cannot leak results.
  Widget build(BuildContext context) {
    final on = adult;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 10),
      child: GestureDetector(
        onTap: onToggle,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: on
                ? AppColors.accent.withValues(alpha: 0.16)
                : AppColors.surface,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: on ? AppColors.accent : Colors.transparent,
            ),
          ),
          child: Text(
            'NSFW',
            style: AppText.caption.copyWith(
              fontSize: 10.5,
              letterSpacing: 0.3,
              color: on ? AppColors.accent : AppColors.textSecondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
  }

  /// How many metadata filters are set, for the icon's badge. Sort is excluded
  /// unless moved off its default — every search has a sort, so counting it
  /// would badge an untouched screen.
}

/// Schedule shortcut card shown on the idle search screen, extracted from
/// the search screen state as its own widget class (god-file split
/// round 1). Text and behaviour unchanged.
class SearchScheduleShortcut extends StatelessWidget {
  const SearchScheduleShortcut({super.key, required this.focusNode});

  final FocusNode focusNode;

  @override
  // Full-width hub-style card (same furniture as the Lists hub row), not the
  // old centered pill — it reads as a destination in the idle list.
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Tooltip(
      message: context.l10n.schedule,
      child: Material(
        key: const ValueKey('search_schedule_action'),
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            focusNode.unfocus();
            Navigator.of(context).pushSchedule<void>();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppColors.surface2,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.calendar_month_rounded,
                    color: AppColors.accent,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.l10n.schedule,
                        style: AppText.headline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        context.l10n.scheduleHubDesc,
                        style: AppText.caption,
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

}

/// Idle search body (recent searches + trending + Stremio discover),
/// extracted from the search screen state as its own widget class
/// (god-file split round 1). Layout, focus order and text unchanged;
/// state dependencies arrive as fields/callbacks.
class SearchIdleView extends StatelessWidget {
  const SearchIdleView({
    super.key,
    required this.state,
    required this.stremioSearch,
    required this.metadataStyle,
    required this.stremioDiscover,
    required this.history,
    required this.repo,
    required this.tagsFor,
    required this.openDetail,
    required this.showInfo,
    required this.runQuery,
    required this.scheduleShortcut,
    required this.onHistoryChanged,
  });

  final SearchState state;
  final bool stremioSearch;
  final bool metadataStyle;
  final StremioDiscoverSelection? stremioDiscover;
  final SearchHistory history;
  final CatalogueRepository repo;
  final List<String> Function(MediaItem m) tagsFor;
  final void Function(MediaItem item) openDetail;
  final void Function(MediaItem item) showInfo;
  final void Function(String q) runQuery;
  final Widget scheduleShortcut;
  final VoidCallback onHistoryChanged;

  @override
  Widget build(BuildContext context) => _idleView(context);


  /// Idle-screen section heading — the app's usual quiet label.
  // Not const: AppText's styles follow the user's font choice now.
  static TextStyle get _idleSectionTitle => AppText.overline;

  // ── Idle view: recent searches + trending ─────────────────────────────────
  Widget _idleView(BuildContext context) {
    final discover = stremioDiscover;
    if (stremioSearch && discover != null && state.query.trim().isEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
            child: Text(
              [
                discover.addon.name,
                discover.catalog.name,
                if (discover.genre != null) discover.genre!,
              ].join(' · '),
              style: AppText.caption,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            child: StremioDiscoverGrid(
              key: ValueKey(discover.key),
              selection: discover,
              provider: sl<StremioProvider>(),
              itemBuilder: (item) => PosterCard(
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
                cellWidth: posterGridCellWidth(context),
                onTap: () => openDetail(item),
                onLongPress: () => showInfo(item),
              ),
            ),
          ),
        ],
      );
    }
    // Recent searches are hidden during a filtered browse — the screen is
    // showing filter results, not a search landing page, and the chips would
    // push them below the fold.
    final recent = state.hasFilteredBrowse
        ? const <String>[]
        : history.recent();
    // A filters-only browse (source filters set with an empty search box)
    // replaces "Top picks" — those results ARE what the filters asked for.
    // Falls back to trending the moment the filters are cleared.
    final browsing = state.hasFilteredBrowse;
    // Filter results still render here — those ARE what the filters asked for,
    // not filler. Only the unasked-for picks strip is gone.
    final trending = browsing
        ? state.filteredBrowse
        : metadataStyle
        ? const <MediaItem>[]
        : state.trending;

    if (recent.isEmpty && trending.isEmpty) {
      return ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          if (!browsing) scheduleShortcut,
          const SizedBox(height: 32),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.search_rounded,
                  size: 48,
                  color: AppColors.textTertiary,
                ),
                const SizedBox(height: 12),
                Text(
                  context.l10n.searchForSomethingToWatch,
                  textAlign: TextAlign.center,
                  style: AppText.headline,
                ),
              ],
            ),
          ),
        ],
      );
    }

    final cellW = posterGridCellWidth(context);
    return NotificationListener<ScrollNotification>(
      // Infinite scroll for a filtered browse, the way Aniyomi keeps paging one.
      // The bloc ignores the event unless a browse is active and idle, so this
      // costs nothing on the normal idle screen.
      onNotification: (n) {
        if (browsing &&
            state.canLoadMoreFilteredBrowse &&
            n.metrics.axis == Axis.vertical &&
            n.metrics.pixels >= n.metrics.maxScrollExtent - 600) {
          context.read<SearchBloc>().add(const SearchFilteredBrowseMore());
        }
        return false;
      },
      child: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          4,
          16,
          MediaQuery.paddingOf(context).bottom,
        ),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          if (recent.isNotEmpty) ...[
            Row(
              children: [
                Expanded(
                  child: Text(
                    context.l10n.recentSearches,
                    style: _idleSectionTitle,
                  ),
                ),
                GestureDetector(
                  onTap: () async {
                    await history.clear();
                    onHistoryChanged();
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 4,
                    ),
                    child: Text(
                      metadataStyle
                          ? context.l10n.clearAll
                          : context.l10n.clear,
                      style: AppText.caption.copyWith(color: AppColors.accent),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final q in recent) SearchRecentChip(q: q, metadataStyle: metadataStyle, history: history, runQuery: runQuery, onHistoryChanged: onHistoryChanged)],
            ),
            const SizedBox(height: 20),
            const Divider(
              key: ValueKey('recent_search_divider'),
              height: 1,
              thickness: 1,
              color: AppColors.hairline,
            ),
            const SizedBox(height: 12),
          ],
          if (!browsing) scheduleShortcut,
          if (trending.isNotEmpty) ...[
            if (browsing)
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.l10n.filteredSource(
                        repo.displayName(state.filteredBrowseSourceId),
                      ),
                      style: AppText.overline,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  GestureDetector(
                    onTap: () => context.read<SearchBloc>().add(
                      SearchSourceFiltersApplied(
                        state.filteredBrowseSourceId,
                        '',
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Text(
                        context.l10n.clear,
                        style: TextStyle(
                          color: AppColors.accent,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ],
              )
            else
              Text(context.l10n.topPicks, style: _idleSectionTitle),
            const SizedBox(height: 12),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: posterGridColumns(context),
                childAspectRatio: posterGridAspect(context),
                crossAxisSpacing: 12,
                mainAxisSpacing: 16,
              ),
              itemCount: trending.length,
              itemBuilder: (context, i) {
                final item = trending[i];
                // The result grids already fade their cards in; this one was
                // the odd grid out, so a filtered browse appeared without the
                // animation the rest of the app uses.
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
            if (browsing && state.filteredBrowseLoadingMore)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

}

/// Type-ahead suggestion list, extracted from the search screen state as
/// its own widget class (god-file split round 1). Layout and text
/// unchanged; state dependencies arrive as fields/callbacks.
class SearchSuggestionList extends StatelessWidget {
  const SearchSuggestionList({
    super.key,
    required this.suggestions,
    required this.historyStore,
    required this.metadataStyle,
    required this.controller,
    required this.runQuery,
  });

  final List<String> suggestions;
  final SearchHistory historyStore;
  final bool metadataStyle;
  final TextEditingController controller;
  final void Function(String q) runQuery;

  @override
  Widget build(BuildContext context) => _suggestionList(context);

  // ── Type-ahead suggestion list (history + live titles) ────────────────────
  Widget _suggestionList(BuildContext context) {
    final history = historyStore.recent().map((e) => e.toLowerCase()).toSet();
    return ListView.builder(
      padding: EdgeInsets.only(
        top: 4,
        bottom: MediaQuery.paddingOf(context).bottom,
      ),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: suggestions.length,
      itemBuilder: (context, i) {
        final s = suggestions[i];
        final fromHistory = history.contains(s.toLowerCase());
        return _suggestionRow(context, s, fromHistory: fromHistory);
      },
    );
  }

  Widget _suggestionRow(BuildContext context, String q, {required bool fromHistory}) {
    return InkWell(
      onTap: () => runQuery(q),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
        child: Row(
          children: [
            Icon(
              fromHistory ? Icons.history_rounded : Icons.search_rounded,
              size: 18,
              color: AppColors.textTertiary,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                q,
                style: AppText.body.copyWith(color: AppColors.textPrimary),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            // Tap to fill the field without running yet (CloudStream-style).
            GestureDetector(
              onTap: () {
                controller.value = TextEditingValue(
                  text: q,
                  selection: TextSelection.collapsed(offset: q.length),
                );
                context.read<SearchBloc>().add(SearchQueryChanged(q));
              },
              child: const Padding(
                padding: EdgeInsets.all(4),
                child: Icon(
                  Icons.north_west_rounded,
                  size: 16,
                  color: AppColors.textTertiary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

}

/// One recent-search chip, extracted with [SearchIdleView] (god-file
/// split round 1). Text and behaviour unchanged.
class SearchRecentChip extends StatelessWidget {
  const SearchRecentChip({
    super.key,
    required this.q,
    required this.metadataStyle,
    required this.history,
    required this.runQuery,
    required this.onHistoryChanged,
  });

  final String q;
  final bool metadataStyle;
  final SearchHistory history;
  final void Function(String q) runQuery;
  final VoidCallback onHistoryChanged;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => runQuery(q),
      child: Container(
        padding: metadataStyle
            ? const EdgeInsets.fromLTRB(12, 7, 6, 7)
            : const EdgeInsets.fromLTRB(12, 7, 12, 7),
        decoration: BoxDecoration(
          color: AppColors.surface2,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.history_rounded,
              size: 15,
              color: AppColors.textTertiary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                q,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.body.copyWith(
                  fontSize: 13,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            // Drop one term without clearing the lot. The store has always
            // had `remove`; nothing on screen ever called it, so a single bad
            // search stuck until you wiped the whole history.
            if (metadataStyle)
              GestureDetector(
                onTap: () async {
                  await history.remove(q);
                  onHistoryChanged();
                },
                behavior: HitTestBehavior.opaque,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  child: Icon(
                    Icons.close_rounded,
                    size: 14,
                    color: AppColors.textTertiary,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

