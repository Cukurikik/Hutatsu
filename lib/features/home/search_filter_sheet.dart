import 'dart:async' show unawaited;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../core/di/injector.dart';
import '../../core/mode/content_mode.dart';
import '../../core/mode/content_mode_cubit.dart';
import '../../core/models/media_detail.dart';
import '../../core/models/media_item.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/search_source_prefs.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/privacy/incognito_mode.dart';
import '../../core/search/search_facets.dart';
import '../../core/search/search_filter_preset.dart';
import '../../core/privacy/adult_genre.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text.dart';
import '../../l10n/l10n.dart';
import '../../l10n/ui_strings.dart';
import '../../core/ui/source_switcher.dart';
import '../../core/ui/states.dart';
import '../sources/hutatsu_sources_screen.dart';
import '../search/bloc/search_bloc.dart';
import '../search/bloc/search_event.dart';
import '../search/bloc/search_state.dart';
import 'package:hutatsu/core/routing/app_navigator.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// The filter sheet's "search in these sources" category list. Anime mode's
/// three categories (in this exact order) are the original hardcoded
/// literal, untouched; a reading mode gets its own single category (Manga or
/// Novel) instead of Anime/Movies & Series/NSFW, which are always empty for
/// it anyway. Mirrors `_SourcePickerSheetState._grouped()`'s categories in
/// source_switcher.dart. A top-level function (not inlined in
/// [SearchFilterSheet]) so it's unit-testable without a real [SearchBloc].
List<
  ({
    String title,
    List<({EntityId id, String label, String? repo, String? icon})> rows,
  })
>
searchFilterSections(
  SourceBuckets buckets,
  ContentMode mode,
  AppLocalizations l10n,
) {
  final readingBucket = mode == ContentMode.manga
      ? buckets.manga
      : buckets.novel;
  return [
    if (!mode.isReading && buckets.anime.isNotEmpty)
      (title: l10n.anime, rows: buckets.anime),
    if (!mode.isReading && buckets.movies.isNotEmpty)
      (title: l10n.moviesSeries, rows: buckets.movies),
    if (!mode.isReading && buckets.nsfw.isNotEmpty)
      (title: l10n.nsfw, rows: buckets.nsfw),
    if (mode.isReading && readingBucket.isNotEmpty)
      (title: contentModeLabel(l10n, mode), rows: readingBucket),
  ];
}

/// Whether the filter sheet's Type and Audio groups apply in [mode]. Both are
/// anime-only concepts — [SearchContentFilter] only distinguishes anime vs
/// movie (nothing manga/novel results ever are), and [SearchAudioFilter] keys
/// off [MediaItem.subCount]/[dubCount], which reading sources never set.
/// Showing either group outside anime mode used to let every option filter
/// out 100% of results. A top-level function (same pattern as
/// [searchFilterSections]) so it's unit-testable without pumping the sheet.
bool searchTypeAudioGroupsVisible(ContentMode mode) => !mode.isReading;

/// Which ecosystem's per-source filter sheet [sourceId] opens — Aniyomi for
/// `ani:` ids, Mihon for `mihon:` ids, or null for everything else (no
/// per-source filter button shown). Drives the filter icon on the
/// single-source control row ([_SearchViewState._sourceFilterAction]) and both
/// source-section headers. A top-level function (same pattern as
/// [searchFilterSections]) so it's unit-testable without pumping the sheet.
enum SourceFilterEcosystem { aniyomi, mihon }

SourceFilterEcosystem? sourceFilterEcosystemOf(SourceId sourceId) {
  if (sourceId.startsWith('ani:')) return SourceFilterEcosystem.aniyomi;
  // Tsundoku/IReader/Kotatsu share the Mihon filter type/sheet.
  if (sourceId.startsWith('mihon:') ||
      sourceId.startsWith('tsun:') ||
      sourceId.startsWith('kota:') ||
      sourceId.startsWith('iread:')) {
    return SourceFilterEcosystem.mihon;
  }
  return null;
}

/// The filter sheet's "no sources" state. Anime mode's wording (a bare,
/// button-less line) is unchanged; a reading mode gets a reading-specific
/// message and an install CTA — same wording/route as the source picker's
/// install CTA and Home's [HomeLoadedEmptyView].
class SearchSourcesEmptyView extends StatelessWidget {
  const SearchSourcesEmptyView({
    super.key,
    required this.mode,
    required this.onInstallSources,
  });

  final ContentMode mode;
  final VoidCallback onInstallSources;

  @override
  Widget build(BuildContext context) {
    if (!mode.isReading) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28),
        child: Center(
          child: Text(context.l10n.noSourcesInstalled, style: AppText.body),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: EmptyState(
        icon: Icons.source_outlined,
        message: context.l10n.noModeSourcesYet(
          contentModeLabel(context.l10n, mode),
        ),
        actionLabel: context.l10n.browseRepositories,
        onAction: onInstallSources,
      ),
    );
  }
}

/// The merged filter sheet: Sort · Type (anime only) · Audio (anime only) ·
/// Genre, plus a single "Search in sources" row that opens the categorised
/// source list as its own sub-sheet ([_openSourcesSheet]). Every group here
/// filters/sorts real data — see [SearchState] — and every selection applies
/// live via the bloc, so the footer's primary button always reads the
/// CURRENT result count rather than something computed after closing.
class SearchFilterSheet extends StatelessWidget {
  const SearchFilterSheet({super.key});

  /// Resets every group in this sheet back to its default, including
  /// [SearchSort] — sort now lives in the same sheet as the narrowing
  /// filters, so one Reset covers both.
  void _reset(BuildContext context, List<EntityId> allIds) {
    final state = context.read<SearchBloc>().state;
    if (!state.currentSourceOnly) {
      sl<SearchSourcePrefs>().setManyIncluded(allIds, true);
    }
    context.read<SearchBloc>()
      ..add(const SearchSortChanged(SearchSort.bestMatch))
      ..add(const SearchContentFilterChanged(SearchContentFilter.all))
      ..add(const SearchAudioFilterChanged(SearchAudioFilter.any))
      ..add(const SearchGenreFilterChanged(null))
      ..add(const SearchStatusFilterChanged(SearchStatusFilter.any))
      ..add(const SearchFacetsChanged(SearchFacets()));
  }

  bool _canReset(SearchState state, SearchSourcePrefs prefs) =>
      state.hasActiveFilter ||
      state.sort != SearchSort.bestMatch ||
      (!state.currentSourceOnly && prefs.excluded.isNotEmpty);

  @override
  Widget build(BuildContext context) {
    // bloc/widget tests don't always register ContentModeCubit — fall back to
    // anime, which shows every group (the pre-mode-awareness behaviour).
    final mode = sl.isRegistered<ContentModeCubit>()
        ? sl<ContentModeCubit>().state
        : ContentMode.anime;
    final buckets = filterBucketsForMode(categorizedSources(), mode);
    final prefs = sl<SearchSourcePrefs>();
    final sections = searchFilterSections(buckets, mode, context.l10n);
    final allIds = [for (final s in sections) ...s.rows.map((r) => r.id)];
    final showTypeAudio = searchTypeAudioGroupsVisible(mode);

    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.86,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 36,
              height: 4,
              margin: const EdgeInsets.fromLTRB(0, 12, 0, 12),
              decoration: BoxDecoration(
                color: AppColors.hairline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            _header(context, allIds, prefs),
            Flexible(
              child: ListenableBuilder(
                listenable: prefs,
                builder: (context, _) => ListView(
                  padding: const EdgeInsets.only(bottom: 8),
                  children: [
                    _sortSelector(context),
                    if (showTypeAudio) _contentTypeSelector(context),
                    // Audio needs BOTH anime mode and results that actually
                    // report sub/dub counts — movie sources never set them, so
                    // without the second test the group shows and either choice
                    // empties the list. Same rule Genre and Status already use.
                    if (showTypeAudio &&
                        context.watch<SearchBloc>().state.hasAnyAudio)
                      _audioSelector(context),
                    _genreSelector(context),
                    _PresetSection(adultAllowed: _adultAllowed),
                    _statusSelector(context),
                    _facetSections(context),
                    if (!context.read<SearchBloc>().state.currentSourceOnly)
                      _sourcesSummaryRow(context, sections, prefs, mode),
                  ],
                ),
              ),
            ),
            _footer(context, allIds, prefs),
          ],
        ),
      ),
    );
  }

  /// "Filters" + a live count badge + Reset (hidden while there's nothing to
  /// reset).
  Widget _header(
    BuildContext context,
    List<EntityId> allIds,
    SearchSourcePrefs prefs,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Row(
        children: [
          Text(context.l10n.filters, style: AppText.headline),
          const SizedBox(width: 8),
          BlocBuilder<SearchBloc, SearchState>(
            buildWhen: (p, c) =>
                p.sort != c.sort ||
                p.contentFilter != c.contentFilter ||
                p.audioFilter != c.audioFilter ||
                p.genreFilter != c.genreFilter ||
                p.statusFilter != c.statusFilter ||
                p.facets != c.facets,
            builder: (context, state) {
              final count = state.activeFilterCount;
              if (count == 0) return const SizedBox.shrink();
              return Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$count',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              );
            },
          ),
          const Spacer(),
          BlocBuilder<SearchBloc, SearchState>(
            buildWhen: (p, c) =>
                p.contentFilter != c.contentFilter ||
                p.audioFilter != c.audioFilter ||
                p.genreFilter != c.genreFilter ||
                p.statusFilter != c.statusFilter ||
                p.facets != c.facets ||
                p.sort != c.sort ||
                p.currentSourceOnly != c.currentSourceOnly,
            builder: (context, state) {
              if (!_canReset(state, prefs)) return const SizedBox.shrink();
              return TextButton(
                onPressed: () => _reset(context, allIds),
                child: Text(
                  context.l10n.reset,
                  style: AppText.body.copyWith(color: AppColors.accent),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  /// Reset (ghost, hidden while there's nothing to reset) + the primary
  /// action, which states the outcome ("Show N results") rather than just
  /// "Done" — N is [SearchState.totalCount], the SAME live, already-fetched
  /// count the "N results"/pill labels use elsewhere on this screen, so it
  /// updates the instant a pill is tapped without any re-search.
  Widget _footer(
    BuildContext context,
    List<EntityId> allIds,
    SearchSourcePrefs prefs,
  ) {
    return BlocBuilder<SearchBloc, SearchState>(
      buildWhen: (p, c) =>
          p.contentFilter != c.contentFilter ||
          p.audioFilter != c.audioFilter ||
          p.genreFilter != c.genreFilter ||
          p.statusFilter != c.statusFilter ||
          p.facets != c.facets ||
          p.sort != c.sort ||
          p.groups != c.groups ||
          p.ecosystem != c.ecosystem ||
          p.currentSourceOnly != c.currentSourceOnly,
      builder: (context, state) {
        final canReset = _canReset(state, prefs);
        final n = state.totalCount;
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
            child: Row(
              children: [
                if (canReset) ...[
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _reset(context, allIds),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: AppColors.hairline),
                        foregroundColor: AppColors.textSecondary,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(context.l10n.reset),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: FilledButton(
                    onPressed: () => Navigator.pop(context),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    child: Text(context.l10n.filterShowResults(n)),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// A small uppercase section label used above each filter group.
  static Widget _filterLabel(String text) {
    return Text(
      text,
      style: AppText.caption.copyWith(
        color: AppColors.textTertiary,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.5,
      ),
    );
  }

  /// A selectable pill (chip) used across the filter selectors. Unselected:
  /// quiet surface fill. Selected: a soft accent TINT (not a solid fill) with
  /// a matching subtle accent border, so the active pill reads as "on" without
  /// shouting.
  static Widget _pill({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
  }) {
    return GestureDetector(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.accentSoft : AppColors.surface2,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected
                ? AppColors.accent.withValues(alpha: 0.4)
                : Colors.transparent,
          ),
        ),
        child: Text(
          label,
          style: AppText.caption.copyWith(
            color: selected ? AppColors.accent : AppColors.textSecondary,
            fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
          ),
        ),
      ),
    );
  }

  /// Sort selector, merged in from the old standalone sort sheet. Applies
  /// immediately, same as every other pill here.
  Widget _sortSelector(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _filterLabel(context.l10n.sortUpper),
          const SizedBox(height: 10),
          BlocBuilder<SearchBloc, SearchState>(
            buildWhen: (p, c) => p.sort != c.sort,
            builder: (context, state) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final s in SearchSort.values)
                  _pill(
                    label: s.label,
                    selected: state.sort == s,
                    onTap: () =>
                        context.read<SearchBloc>().add(SearchSortChanged(s)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  /// The content-type segmented selector, wired to the bloc so the results
  /// filter updates the moment a chip is tapped. Anime mode only — see
  /// [searchTypeAudioGroupsVisible].
  Widget _contentTypeSelector(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _filterLabel(context.l10n.typeUpper),
          const SizedBox(height: 10),
          BlocBuilder<SearchBloc, SearchState>(
            buildWhen: (p, c) => p.contentFilter != c.contentFilter,
            builder: (context, state) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in SearchContentFilter.values)
                  _pill(
                    label: f.label,
                    selected: state.contentFilter == f,
                    onTap: () => context.read<SearchBloc>().add(
                      SearchContentFilterChanged(f),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  /// Audio (Subbed/Dubbed) selector — real data, see
  /// [MediaItem.subCount]/[dubCount]. Anime mode only.
  Widget _audioSelector(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _filterLabel(context.l10n.audioUpper),
          const SizedBox(height: 10),
          BlocBuilder<SearchBloc, SearchState>(
            buildWhen: (p, c) => p.audioFilter != c.audioFilter,
            builder: (context, state) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final f in SearchAudioFilter.values)
                  _pill(
                    label: f.label,
                    selected: state.audioFilter == f,
                    onTap: () => context.read<SearchBloc>().add(
                      SearchAudioFilterChanged(f),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  /// Genre selector, pills derived from the actual result set
  /// ([SearchState.availableGenres]) rather than a fixed list — a genre only
  /// appears here if some result can actually match it. "Any" clears it.
  /// Hidden entirely when there's nothing to offer AND no filter is active;
  /// kept visible (with just "Any") while a filter is active so a stale
  /// selection is always reachable to clear.
  Widget _genreSelector(BuildContext context) {
    return BlocBuilder<SearchBloc, SearchState>(
      buildWhen: (p, c) =>
          p.genreFilter != c.genreFilter ||
          p.facets != c.facets ||
          p.groups != c.groups,
      builder: (context, state) {
        // Adult genre chips only behind the 18+ gate (UX7): with the
        // gate closed they are never offered, fail-closed.
        final available = _adultAllowed
            ? state.availableGenres
            : state.availableGenres
                  .where((g) => !isAdultGenreName(g))
                  .toList();
        if (available.isEmpty &&
            state.genreFilter == null &&
            state.facets.genres.isEmpty &&
            state.facets.excludedGenres.isEmpty) {
          return const SizedBox.shrink();
        }
        final selectedLower = state.genreFilter?.trim().toLowerCase();
        bool isSelected(String g) =>
            g.toLowerCase() == selectedLower ||
            state.facets.genres.contains(g.toLowerCase());
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _filterLabel(context.l10n.genreUpper),
                  const SizedBox(width: 6),
                  Text(
                    '· from your results',
                    style: AppText.caption.copyWith(
                      color: AppColors.textTertiary,
                      fontWeight: FontWeight.w400,
                      letterSpacing: 0,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // AY11: AY31 genre operator, finally reachable —
              // Any = OR, All = AND; NOT is the second tap on a
              // selected genre chip below.
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _pill(
                    label: context.l10n.genreMatchAny,
                    selected: state.facets.genreMode == GenreOperator.or,
                    onTap: () => context.read<SearchBloc>().add(
                      SearchFacetsChanged(
                        state.facets.withGenreMode(GenreOperator.or),
                      ),
                    ),
                  ),
                  _pill(
                    label: context.l10n.genreMatchAll,
                    selected: state.facets.genreMode == GenreOperator.and,
                    onTap: () => context.read<SearchBloc>().add(
                      SearchFacetsChanged(
                        state.facets.withGenreMode(GenreOperator.and),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _pill(
                    label: context.l10n.any,
                    selected:
                        state.genreFilter == null &&
                        state.facets.genres.isEmpty &&
                        state.facets.excludedGenres.isEmpty,
                    onTap: () => context.read<SearchBloc>()
                      ..add(const SearchGenreFilterChanged(null))
                      ..add(
                        SearchFacetsChanged(
                          state.facets.copyWith(
                            genres: const {},
                            excludedGenres: const {},
                            genreMode: GenreOperator.or,
                          ),
                        ),
                      ),
                  ),
                  // Multi-select (UX7): each chip toggles one genre in the
                  // facet selection; the legacy persisted single genre
                  // still shows selected and tapping it clears that too.
                  for (final g in available)
                    _pill(
                      // AY11 NOT state reads as excluded, never as
                      // a plain selection.
                      label: state.facets.excludedGenres.contains(
                            g.toLowerCase(),
                          )
                          ? '\u2212 $g'
                          : g,
                      selected:
                          isSelected(g) ||
                          state.facets.excludedGenres.contains(
                            g.toLowerCase(),
                          ),
                      onTap: () {
                        final lower = g.toLowerCase();
                        if (lower == selectedLower) {
                          context.read<SearchBloc>().add(
                            const SearchGenreFilterChanged(null),
                          );
                        } else if (state.facets.excludedGenres.contains(
                          lower,
                        )) {
                          context.read<SearchBloc>().add(
                            SearchFacetsChanged(
                              state.facets.toggleExcludedGenre(g),
                            ),
                          );
                        } else if (state.facets.genres.contains(lower)) {
                          // Second tap: include -> exclude (NOT).
                          context.read<SearchBloc>().add(
                            SearchFacetsChanged(
                              state.facets
                                  .toggleGenre(g)
                                  .toggleExcludedGenre(g),
                            ),
                          );
                        } else {
                          context.read<SearchBloc>().add(
                            SearchFacetsChanged(state.facets.toggleGenre(g)),
                          );
                        }
                      },
                    ),
                ],
              ),
              if ((state.genreFilter != null ||
                      state.facets.genres.isNotEmpty) &&
                  state.hasItemsWithoutGenre) ...[
                const SizedBox(height: 6),
                Text(
                  "some sources don't provide genres",
                  style: AppText.caption.copyWith(
                    color: AppColors.textTertiary,
                  ),
                ),
              ],
              const SizedBox(height: 6),
            ],
          ),
        );
      },
    );
  }

  /// Status (Ongoing/Completed) selector — real data, see [MediaItem.status]
  /// (carried from Mihon/Aniyomi, same as [MediaDetail.status]). Not mode-
  /// gated like Type/Audio — both manga (Mihon) and anime (Aniyomi) sources
  /// report it — instead it self-hides via [SearchState.hasAnyStatus], same
  /// spirit as the genre selector self-hiding when there's nothing to offer;
  /// kept visible while a filter is active so a stale selection stays
  /// reachable to clear.
  Widget _statusSelector(BuildContext context) {
    return BlocBuilder<SearchBloc, SearchState>(
      buildWhen: (p, c) =>
          p.statusFilter != c.statusFilter ||
          p.facets != c.facets ||
          p.groups != c.groups,
      builder: (context, state) {
        if (!state.hasAnyStatus &&
            state.statusFilter == SearchStatusFilter.any &&
            state.facets.statuses.isEmpty) {
          return const SizedBox.shrink();
        }
        MediaStatus? legacyStatus() => switch (state.statusFilter) {
          SearchStatusFilter.ongoing => MediaStatus.ongoing,
          SearchStatusFilter.completed => MediaStatus.completed,
          SearchStatusFilter.any => null,
        };
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _filterLabel(context.l10n.status2),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _pill(
                    label: SearchStatusFilter.any.label,
                    selected:
                        state.statusFilter == SearchStatusFilter.any &&
                        state.facets.statuses.isEmpty,
                    onTap: () => context.read<SearchBloc>()
                      ..add(
                        const SearchStatusFilterChanged(
                          SearchStatusFilter.any,
                        ),
                      )
                      ..add(
                        SearchFacetsChanged(
                          state.facets.copyWith(statuses: const {}),
                        ),
                      ),
                  ),
                  // Multi-select (UX7), same pattern as genre: chips
                  // toggle facet statuses; the legacy persisted single
                  // status shows selected and tapping it clears it.
                  for (final f in const [
                    SearchStatusFilter.ongoing,
                    SearchStatusFilter.completed,
                  ])
                    _pill(
                      label: f.label,
                      selected:
                          state.statusFilter == f ||
                          state.facets.statuses.contains(
                            f == SearchStatusFilter.ongoing
                                ? MediaStatus.ongoing
                                : MediaStatus.completed,
                          ),
                      onTap: () {
                        if (state.statusFilter == f) {
                          context.read<SearchBloc>().add(
                            const SearchStatusFilterChanged(
                              SearchStatusFilter.any,
                            ),
                          );
                        } else {
                          context.read<SearchBloc>().add(
                            SearchFacetsChanged(
                              state.facets.toggleStatus(
                                f == SearchStatusFilter.ongoing
                                    ? MediaStatus.ongoing
                                    : MediaStatus.completed,
                              ),
                            ),
                          );
                        }
                      },
                    ),
                  // Statuses only the facet model knows (cancelled etc.)
                  // stay reachable to clear when selected.
                  for (final st in state.facets.statuses)
                    if (st != MediaStatus.ongoing &&
                        st != MediaStatus.completed &&
                        st != legacyStatus())
                      _pill(
                        label: st.name,
                        selected: true,
                        onTap: () => context.read<SearchBloc>().add(
                          SearchFacetsChanged(state.facets.toggleStatus(st)),
                        ),
                      ),
                ],
              ),
              const SizedBox(height: 6),
            ],
          ),
        );
      },
    );
  }

  /// Fail-closed adult gate for facet derivation: opt-in off or
  /// identity not loaded for the current user answers false, so adult
  /// rows count toward nothing and adult genre chips never appear.
  /// Same pattern the search screen uses for its adult toggle.
  bool get _adultAllowed =>
      sl.isRegistered<PlaybackPrefs>() &&
      sl<PlaybackPrefs>().adultMetadata &&
      (!sl.isRegistered<ViewerProfileStore>() ||
          sl<ViewerProfileStore>().isLoadedForCurrentUser);

  static String _cap(String v) =>
      v.isEmpty ? v : '${v[0].toUpperCase()}${v.substring(1)}';

  static String _formatLabel(String format) => switch (format) {
    'tv' => 'TV',
    'ova' => 'OVA',
    'ona' => 'ONA',
    'one_shot' => 'One-shot',
    _ => _cap(format),
  };

  /// One facet group: label + multi-select chips with live counts.
  /// Renders nothing when the current results offer no values and
  /// nothing is selected — a group that can only empty the list is
  /// never shown (same rule as status/audio).
  Widget _facetGroup<T>(
    BuildContext context, {
    required String label,
    required List<FacetOption<T>> options,
    required bool Function(T) selected,
    required String Function(T) labelOf,
    required void Function(T) onToggle,
    required bool anySelected,
    required VoidCallback onClear,
  }) {
    if (options.isEmpty && !anySelected) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _filterLabel(label),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _pill(
                label: context.l10n.any,
                selected: !anySelected,
                onTap: onClear,
              ),
              for (final o in options)
                _pill(
                  label: '${labelOf(o.value)} · ${o.count}',
                  selected: selected(o.value),
                  onTap: () => onToggle(o.value),
                ),
            ],
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  /// UX7 facet groups over the already-fetched results: year, season,
  /// format, minimum score, source. Values and counts are derived from
  /// the rows on screen; applying one never sends a new query anywhere.
  Widget _facetSections(BuildContext context) {
    return BlocBuilder<SearchBloc, SearchState>(
      buildWhen: (p, c) => p.facets != c.facets || p.groups != c.groups,
      builder: (context, state) {
        final available = state.availableFacets(adultAllowed: _adultAllowed);
        final facets = state.facets;
        void apply(SearchFacets next) =>
            context.read<SearchBloc>().add(SearchFacetsChanged(next));
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _facetGroup<int>(
              context,
              label: context.l10n.year.toUpperCase(),
              options: available.years.take(16).toList(),
              selected: facets.years.contains,
              labelOf: (y) => '$y',
              onToggle: (y) => apply(facets.toggleYear(y)),
              anySelected: facets.years.isNotEmpty,
              onClear: () => apply(facets.copyWith(years: const {})),
            ),
            _facetGroup<String>(
              context,
              label: context.l10n.season.toUpperCase(),
              options: available.seasons,
              selected: facets.seasons.contains,
              labelOf: _cap,
              onToggle: (s) => apply(facets.toggleSeason(s)),
              anySelected: facets.seasons.isNotEmpty,
              onClear: () => apply(facets.copyWith(seasons: const {})),
            ),
            _facetGroup<String>(
              context,
              label: context.l10n.format.toUpperCase(),
              options: available.formats,
              selected: facets.formats.contains,
              labelOf: _formatLabel,
              onToggle: (f) => apply(facets.toggleFormat(f)),
              anySelected: facets.formats.isNotEmpty,
              onClear: () => apply(facets.copyWith(formats: const {})),
            ),
            if (available.hasScore || facets.minScore != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _filterLabel(context.l10n.minimumScore.toUpperCase()),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _pill(
                          label: context.l10n.any,
                          selected: facets.minScore == null,
                          onTap: () =>
                              apply(facets.copyWith(clearMinScore: true)),
                        ),
                        for (final score in const [50, 60, 70, 80, 90])
                          _pill(
                            label: '$score+',
                            selected: facets.minScore == score,
                            onTap: () => apply(
                              facets.minScore == score
                                  ? facets.copyWith(clearMinScore: true)
                                  : facets.copyWith(minScore: score),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                  ],
                ),
              ),
            _facetGroup<(String, String)>(
              context,
              label: context.l10n.sources.toUpperCase(),
              options: available.sources,
              selected: (s) => facets.sourceIds.contains(s.$1),
              labelOf: (s) => s.$2,
              onToggle: (s) => apply(facets.toggleSource(s.$1)),
              anySelected: facets.sourceIds.isNotEmpty,
              onClear: () => apply(facets.copyWith(sourceIds: const {})),
            ),
          ],
        );
      },
    );
  }

  /// A single tappable row summarising the "search in these sources" list —
  /// "Search in sources · N of M ›" — that opens the exact same categorised
  /// switches as a sub-sheet ([_openSourcesSheet]), so the main sheet stays
  /// short instead of listing every source inline.
  Widget _sourcesSummaryRow(
    BuildContext context,
    List<
      ({
        String title,
        List<({EntityId id, String label, String? repo, String? icon})> rows,
      })
    >
    sections,
    SearchSourcePrefs prefs,
    ContentMode mode,
  ) {
    final allIds = [for (final s in sections) ...s.rows.map((r) => r.id)];
    final onCount = allIds.where(prefs.isIncluded).length;
    return InkWell(
      onTap: () => _openSourcesSheet(context, sections, prefs, mode),
      child: Container(
        margin: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: AppColors.hairline)),
        ),
        child: Row(
          children: [
            Text(
              context.l10n.searchInSources,
              style: AppText.body.copyWith(
                fontSize: 13.5,
                color: AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            Text(
              '$onCount of ${allIds.length}',
              style: AppText.caption.copyWith(color: AppColors.textTertiary),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppColors.textTertiary,
            ),
          ],
        ),
      ),
    );
  }

  /// The "search in these sources" sub-sheet — same categorised
  /// switches/"turn all on/off" behaviour as before, just moved off the main
  /// sheet. [filterSheetContext] is the MAIN sheet's context, kept so the
  /// empty-state's install CTA can close both sheets and push
  /// [HutatsuSourcesScreen], same as it always has.
  void _openSourcesSheet(
    BuildContext filterSheetContext,
    List<
      ({
        String title,
        List<({EntityId id, String label, String? repo, String? icon})> rows,
      })
    >
    sections,
    SearchSourcePrefs prefs,
    ContentMode mode,
  ) {
    showModalBottomSheet<void>(
      context: filterSheetContext,
      backgroundColor: AppColors.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (subCtx) => ListenableBuilder(
        listenable: prefs,
        builder: (subCtx, _) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(subCtx).size.height * 0.8,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.fromLTRB(0, 12, 0, 12),
                  decoration: BoxDecoration(
                    color: AppColors.hairline,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      subCtx.l10n.searchInSources,
                      style: AppText.headline,
                    ),
                  ),
                ),
                Flexible(
                  child: sections.isEmpty
                      ? SearchSourcesEmptyView(
                          mode: mode,
                          onInstallSources: () {
                            Navigator.of(subCtx).pop();
                            Navigator.of(filterSheetContext).pop();
                            Navigator.of(filterSheetContext).pushHutatsuSources<void>(HutatsuSourcesRouteArgs(openToRepos: true));
                          },
                        )
                      : ListView(
                          padding: const EdgeInsets.only(bottom: 8),
                          children: [
                            for (final sec in sections) ...[
                              _categoryHeader(
                                subCtx,
                                prefs,
                                sec.title,
                                sec.rows,
                              ),
                              for (final r in sec.rows) _sourceRow(prefs, r),
                            ],
                          ],
                        ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(subCtx),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.accent,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text(subCtx.l10n.done),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _categoryHeader(
    BuildContext context,
    SearchSourcePrefs prefs,
    String title,
    List<({EntityId id, String label, String? repo, String? icon})> rows,
  ) {
    final ids = rows.map((r) => r.id).toList();
    final onCount = ids.where(prefs.isIncluded).length;
    final allOn = onCount == ids.length;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${title.toUpperCase()}  ·  $onCount/${ids.length}',
              style: AppText.caption.copyWith(
                color: AppColors.textTertiary,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ),
          TextButton(
            onPressed: () => prefs.setManyIncluded(ids, !allOn),
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 32),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(
              allOn ? context.l10n.turnAllOff : context.l10n.turnAllOn,
              style: AppText.caption.copyWith(color: AppColors.accent),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sourceRow(
    SearchSourcePrefs prefs,
    ({EntityId id, String label, String? repo, String? icon}) r,
  ) {
    final on = prefs.isIncluded(r.id);
    return InkWell(
      onTap: () => prefs.setIncluded(r.id, !on),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 6, 12, 6),
        child: Row(
          children: [
            Expanded(
              child: Text(
                r.label,
                style: AppText.body.copyWith(
                  color: on ? AppColors.textPrimary : AppColors.textSecondary,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            Switch.adaptive(
              value: on,
              activeThumbColor: AppColors.accent,
              onChanged: (v) => prefs.setIncluded(r.id, v),
            ),
          ],
        ),
      ),
    );
  }
}

/// An active catalogue filter, with an × that removes just that one.
class SearchActiveFilterChip extends StatelessWidget {
  const SearchActiveFilterChip({super.key, required this.label, required this.onRemove});

  final String label;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: GestureDetector(
        onTap: onRemove,
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
          decoration: BoxDecoration(
            color: AppColors.accent.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: AppText.caption.copyWith(
                  color: AppColors.accent,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 4),
              Icon(Icons.close_rounded, size: 14, color: AppColors.accent),
            ],
          ),
        ),
      ),
    );
  }
}


/// AY11: named filter presets (AY31 store), per profile.
///
/// Fail-closed like the store: incognito, an unregistered profile
/// store, or identity not yet loaded renders nothing and offers no
/// save — a preset is the profile's own taste, never shown or
/// written under an unproven identity. Applying a preset strips
/// adult genres while the adult gate is closed, so a preset saved
/// with the gate open cannot filter (or name) adult genres in a
/// Kids / gate-closed session. Long-press deletes.
class _PresetSection extends StatefulWidget {
  const _PresetSection({required this.adultAllowed});

  final bool adultAllowed;

  @override
  State<_PresetSection> createState() => _PresetSectionState();
}

class _PresetSectionState extends State<_PresetSection> {
  final SearchFilterPresetStore _store = SearchFilterPresetStore();
  late bool _ready = _store.isReady;

  ProfileId? get _profileId {
    if (IncognitoMode.on) return null;
    if (!sl.isRegistered<ViewerProfileStore>()) return null;
    final profiles = sl<ViewerProfileStore>();
    if (!profiles.isLoadedForCurrentUser) return null;
    return profiles.dataProfileId;
  }

  @override
  void initState() {
    super.initState();
    // The preset box has no boot-time opener yet; open it lazily
    // here, the first surface that can read or write presets.
    if (!_ready) {
      SearchFilterPresetStore.init().then((_) {
        if (mounted) setState(() => _ready = true);
      });
    }
  }

  SearchFacets _gateAdult(SearchFacets facets) {
    if (widget.adultAllowed) return facets;
    return facets.copyWith(
      genres: {
        for (final g in facets.genres)
          if (!isAdultGenreName(g)) g,
      },
      excludedGenres: {
        for (final g in facets.excludedGenres)
          if (!isAdultGenreName(g)) g,
      },
    );
  }

  Future<void> _saveDialog(
    BuildContext context,
    ProfileId profileId,
    SearchFacets facets,
  ) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => const _PresetNameDialog(),
    );
    if (name == null || name.trim().isEmpty) return;
    // AY13 identity pin: the dialog awaited, so the profile (or
    // incognito) may have changed under it. Saving the captured
    // facets into the captured profile while another identity is
    // active is a cross-profile write — abort instead.
    if (!mounted || _profileId != profileId) return;
    // Optimistic: Hive's keystore reflects the put before the disk
    // write lands, so the chip appears at once; the refresh on
    // completion removes it again if the write was refused.
    final pending = _store.save(profileId, name, facets);
    if (mounted) setState(() {});
    unawaited(
      pending.then((_) {
        if (mounted) setState(() {});
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final profileId = _profileId;
    if (profileId == null) return const SizedBox.shrink();
    return BlocBuilder<SearchBloc, SearchState>(
      buildWhen: (p, c) => p.facets != c.facets,
      builder: (context, state) {
        final names = _ready ? _store.names(profileId) : const <String>[];
        if (names.isEmpty && state.facets.isEmpty) {
          return const SizedBox.shrink();
        }
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SearchFilterSheet._filterLabel(context.l10n.filterPresets),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final name in names)
                    SearchFilterSheet._pill(
                      label: name,
                      selected: _store.load(profileId, name) == state.facets,
                      onTap: () {
                        // AY13: re-derive identity at tap time; a
                        // profile/incognito flip since build must
                        // not apply or delete the old profile's
                        // preset under the new identity.
                        if (_profileId != profileId) return;
                        final stored = _store.load(profileId, name);
                        if (stored == null) return;
                        context.read<SearchBloc>()
                          ..add(const SearchGenreFilterChanged(null))
                          ..add(
                            SearchFacetsChanged(_gateAdult(stored)),
                          );
                      },
                      onLongPress: () {
                        if (_profileId != profileId) return;
                        final pending = _store.delete(profileId, name);
                        setState(() {});
                        unawaited(
                          pending.then((_) {
                            if (mounted) setState(() {});
                          }),
                        );
                      },
                    ),
                  if (state.facets.isNotEmpty)
                    SearchFilterSheet._pill(
                      label: context.l10n.saveFilterPreset,
                      selected: false,
                      onTap: () =>
                          _saveDialog(context, profileId, state.facets),
                    ),
                ],
              ),
              const SizedBox(height: 6),
            ],
          ),
        );
      },
    );
  }
}

/// Preset-name dialog; owns its controller so dispose happens with
/// the dialog element, never during its exit animation.
class _PresetNameDialog extends StatefulWidget {
  const _PresetNameDialog();

  @override
  State<_PresetNameDialog> createState() => _PresetNameDialogState();
}

class _PresetNameDialogState extends State<_PresetNameDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(context.l10n.saveFilterPreset),
      content: TextField(
        controller: _controller,
        autofocus: true,
        maxLength: SearchFilterPresetStore.maxNameLength,
        decoration: InputDecoration(labelText: context.l10n.presetName),
        onSubmitted: (value) => Navigator.of(context).pop(value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(context.l10n.cancel),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(_controller.text),
          child: Text(context.l10n.save),
        ),
      ],
    );
  }
}
