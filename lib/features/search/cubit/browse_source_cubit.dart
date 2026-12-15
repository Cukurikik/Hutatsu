import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/error/result.dart';
import 'package:hutatsu/core/collections/dedupe.dart';
import '../../../core/models/home_section.dart';
import '../../../core/models/media_item.dart';
import '../../../core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// One source's catalogue screen, as a sealed phase hierarchy (ronde 23).
/// The old single class combined `loading`/`failed`/`searching`/
/// `searchFailed`/`searchResults` flags, so e.g. searching-while-failed
/// was representable and "browsing" was encoded as a null results list.
/// Now each phase carries only its own data; the catalogue [sections]
/// ride along in every post-load phase so clearing a search returns to
/// them without a refetch.
sealed class BrowseSourceState {
  const BrowseSourceState();
}

/// The catalogue fetch is in flight.
final class BrowseSourceLoading extends BrowseSourceState {
  const BrowseSourceLoading();
}

/// The catalogue fetch threw. Distinct from "returned nothing" — an empty
/// catalogue is a legitimate answer ([BrowseSourceCatalogue] with no
/// sections) and must not be dressed up as a failure.
final class BrowseSourceFailed extends BrowseSourceState {
  const BrowseSourceFailed();
}

/// Browsing the catalogue rows. Also the landing phase when a page fetch
/// that started from a search phase fails (or is still running): the old
/// flag state dropped `searching`/`searchFailed` and the results list
/// there, showing the catalogue with the search's [query]/[filtersJson]
/// retained — [loadingMore] marks that page fetch still in flight.
final class BrowseSourceCatalogue extends BrowseSourceState {
  const BrowseSourceCatalogue({
    required this.sections,
    this.filtersJson = '',
    this.query = '',
    this.page = 1,
    this.loadingMore = false,
    this.atEnd = false,
  });

  final List<HomeSection> sections;

  /// The source's own filter selection currently applied, as selection
  /// JSON. Empty means unfiltered. Kept so the sheet reopens on the last
  /// choice and the app bar can show the filter as active.
  final String filtersJson;

  /// The query behind the last search, kept so the next page can ask for
  /// the same thing.
  final String query;

  /// Last page fetched. The first request is page 1.
  final int page;
  final bool loadingMore;

  /// No more pages: an empty page, or one whose items we already had.
  /// Sources rarely report a total, so the end is something you discover.
  final bool atEnd;
}

/// A search (or filtered browse) request is in flight.
final class BrowseSourceSearching extends BrowseSourceState {
  const BrowseSourceSearching({
    required this.sections,
    required this.filtersJson,
    required this.query,
  });

  final List<HomeSection> sections;
  final String filtersJson;
  final String query;
}

/// The search itself threw. Distinct from results coming back empty, same
/// reasoning as [BrowseSourceFailed] vs. an empty catalogue.
final class BrowseSourceSearchFailed extends BrowseSourceState {
  const BrowseSourceSearchFailed({
    required this.sections,
    required this.filtersJson,
    required this.query,
  });

  final List<HomeSection> sections;
  final String filtersJson;
  final String query;
}

/// A search completed — the screen shows [results] instead of [sections]
/// until the query is cleared. An empty [results] means "searched and
/// found nothing", not "browsing".
final class BrowseSourceResults extends BrowseSourceState {
  const BrowseSourceResults({
    required this.sections,
    required this.results,
    required this.filtersJson,
    required this.query,
    this.page = 1,
    this.loadingMore = false,
    this.atEnd = false,
  });

  final List<HomeSection> sections;
  final List<MediaItem> results;
  final String filtersJson;
  final String query;

  /// Last page fetched. The first request is page 1.
  final int page;
  final bool loadingMore;

  /// No more pages: an empty page, or one whose items we already had.
  final bool atEnd;
}

/// One source's own catalogue. Deliberately holds a [CatalogueRepository] and
/// is constructed with `SourceRepository`, never the Z Mode router: this screen
/// browses a real source by definition.
class BrowseSourceCubit extends Cubit<BrowseSourceState> {
  BrowseSourceCubit({
    required CatalogueRepository repo,
    required this.sourceId,
    this.timeout = const Duration(seconds: 40),
  }) : _repo = repo,
       super(const BrowseSourceLoading());

  final CatalogueRepository _repo;
  final SourceId sourceId;

  /// How long a source gets before the screen gives up on it.
  ///
  /// A source that never answers used to leave the spinner turning forever
  /// with nothing to act on — no error, no retry, no way to tell a slow site
  /// from a dead one. Generous on purpose: a first visit to a Cloudflare host
  /// pays for the challenge solve before the real request even starts.
  final Duration timeout;

  /// The catalogue rows held by the current phase, empty before load.
  List<HomeSection> get _sections => switch (state) {
    BrowseSourceLoading() || BrowseSourceFailed() => const [],
    BrowseSourceCatalogue(:final sections) => sections,
    BrowseSourceSearching(:final sections) => sections,
    BrowseSourceSearchFailed(:final sections) => sections,
    BrowseSourceResults(:final sections) => sections,
  };

  /// The filter selection held by the current phase, empty before load.
  String get _filtersJson => switch (state) {
    BrowseSourceLoading() || BrowseSourceFailed() => '',
    BrowseSourceCatalogue(:final filtersJson) => filtersJson,
    BrowseSourceSearching(:final filtersJson) => filtersJson,
    BrowseSourceSearchFailed(:final filtersJson) => filtersJson,
    BrowseSourceResults(:final filtersJson) => filtersJson,
  };

  Future<void> load() async {
    emit(const BrowseSourceLoading());
    // Ronde 22: failures arrive as a typed Err, not a throw. The state
    // emitted for each case is exactly what the try/catch emitted, and —
    // as before — nothing is logged here; this screen's failure surface
    // is the failed phase, not the log file.
    final result = await _repo.homeResult(
      sourceId: sourceId,
      timeout: timeout,
    );
    if (isClosed) return;
    switch (result) {
      case Ok(:final value):
        emit(BrowseSourceCatalogue(sections: value));
      case Err():
        emit(const BrowseSourceFailed());
    }
  }

  /// Runs a search scoped to [sourceId]. An empty/blank [query] just clears
  /// back to the catalogue, same as [clearSearch].
  Future<void> search(String query) async {
    final q = query.trim();
    final filters = _filtersJson;
    if (q.isEmpty) {
      clearSearch();
      return;
    }
    emit(
      BrowseSourceSearching(
        sections: _sections,
        filtersJson: filters,
        query: q,
      ),
    );
    final result = filters.isNotEmpty && sourceId.startsWith('mg:')
        ? (await _repo.searchStatusResult(
            q,
            sourceId: sourceId,
            filtersJson: filters,
            timeout: timeout,
          )).map((res) => res.items)
        : await _repo.searchResult(q, sourceId: sourceId, timeout: timeout);
    if (isClosed) return;
    switch (result) {
      case Ok(:final value):
        emit(
          BrowseSourceResults(
            sections: _sections,
            results: value,
            filtersJson: filters,
            query: q,
          ),
        );
      case Err():
        emit(
          BrowseSourceSearchFailed(
            sections: _sections,
            filtersJson: filters,
            query: q,
          ),
        );
    }
  }

  /// Applies the source's own filters (genre, sort, status) with no query.
  ///
  /// [home] takes no filters, so a filtered browse has to go through search.
  /// That isn't a workaround: the extensions treat no-query-plus-filters as an
  /// ordinary search and implement it that way, so we ask for the same thing.
  Future<void> applyFilters(String filtersJson) async {
    if (filtersJson.isEmpty) {
      clearSearch();
      return;
    }
    emit(
      BrowseSourceSearching(
        sections: _sections,
        filtersJson: filtersJson,
        query: '',
      ),
    );
    final result = await _repo.searchStatusResult(
      '',
      sourceId: sourceId,
      filtersJson: filtersJson,
    );
    if (isClosed) return;
    switch (result) {
      case Ok(:final value):
        emit(
          BrowseSourceResults(
            sections: _sections,
            results: value.items,
            filtersJson: filtersJson,
            query: '',
          ),
        );
      case Err():
        emit(
          BrowseSourceSearchFailed(
            sections: _sections,
            filtersJson: filtersJson,
            query: '',
          ),
        );
    }
  }

  /// Appends the next page of whatever is on screen — a filtered browse or a
  /// text search, both of which the source pages the same way.
  ///
  /// Stops on an empty page OR one that adds nothing new: sources rarely say
  /// how many pages exist, and several answer an out-of-range page with the
  /// first one again, which would otherwise scroll forever.
  Future<void> loadMore() async {
    // Only a search phase pages. From searching/search-failed the old flag
    // state had no results list yet, so the page fetch ran over an empty
    // current list and the screen fell back to the catalogue meanwhile;
    // that is the BrowseSourceCatalogue(loadingMore: true) phase now.
    final start = _snapshot();
    if (!start.searchActive || start.loadingMore || start.atEnd) return;
    final current = start.results ?? const <MediaItem>[];
    emit(_copy(loadingMore: true));
    final result = await _repo.searchStatusResult(
      start.query,
      sourceId: sourceId,
      filtersJson: start.filtersJson.isEmpty ? null : start.filtersJson,
      page: start.page + 1,
    );
    if (isClosed) return;
    switch (result) {
      case Ok(:final value):
        // Canonical identity, not url: a changed url token is still
        // the same title, the same url under a new id is an edition.
        final fresh = appendDeduped(
          current,
          value.items,
          (i) => i.identityKey,
        );
        emit(
          _copy(
            results: [...current, ...fresh],
            page: _snapshot().page + 1,
            loadingMore: false,
            atEnd: fresh.isEmpty,
          ),
        );
      case Err():
        // A failed page is not the end — the next scroll may work.
        emit(_copy(loadingMore: false));
    }
  }

  /// The current phase flattened to the fields paging reads, with the old
  /// flag state's defaults for phases that do not carry a field.
  ({
    List<HomeSection> sections,
    List<MediaItem>? results,
    String filtersJson,
    String query,
    int page,
    bool loadingMore,
    bool atEnd,
    bool searchActive,
  }) _snapshot() => switch (state) {
    BrowseSourceLoading() || BrowseSourceFailed() => (
      sections: const [],
      results: null,
      filtersJson: '',
      query: '',
      page: 1,
      loadingMore: false,
      atEnd: false,
      searchActive: false,
    ),
    BrowseSourceCatalogue(
      :final sections,
      :final filtersJson,
      :final query,
      :final page,
      :final loadingMore,
      :final atEnd,
    ) =>
      (
        sections: sections,
        results: null,
        filtersJson: filtersJson,
        query: query,
        page: page,
        loadingMore: loadingMore,
        atEnd: atEnd,
        searchActive: false,
      ),
    BrowseSourceSearching(:final sections, :final filtersJson, :final query) =>
      (
        sections: sections,
        results: null,
        filtersJson: filtersJson,
        query: query,
        page: 1,
        loadingMore: false,
        atEnd: false,
        searchActive: true,
      ),
    BrowseSourceSearchFailed(
      :final sections,
      :final filtersJson,
      :final query,
    ) =>
      (
        sections: sections,
        results: null,
        filtersJson: filtersJson,
        query: query,
        page: 1,
        loadingMore: false,
        atEnd: false,
        searchActive: true,
      ),
    BrowseSourceResults(
      :final sections,
      :final results,
      :final filtersJson,
      :final query,
      :final page,
      :final loadingMore,
      :final atEnd,
    ) =>
      (
        sections: sections,
        results: results,
        filtersJson: filtersJson,
        query: query,
        page: page,
        loadingMore: loadingMore,
        atEnd: atEnd,
        searchActive: true,
      ),
  };

  /// Rebuilds the current phase with paging fields replaced — the old
  /// `_copy`, reading the state at emit time. A phase with a results list
  /// stays results; one without shows the catalogue.
  BrowseSourceState _copy({
    List<MediaItem>? results,
    int? page,
    bool? loadingMore,
    bool? atEnd,
  }) {
    final snap = _snapshot();
    final effectiveResults = results ?? snap.results;
    if (effectiveResults != null) {
      return BrowseSourceResults(
        sections: snap.sections,
        results: effectiveResults,
        filtersJson: snap.filtersJson,
        query: snap.query,
        page: page ?? snap.page,
        loadingMore: loadingMore ?? snap.loadingMore,
        atEnd: atEnd ?? snap.atEnd,
      );
    }
    return BrowseSourceCatalogue(
      sections: snap.sections,
      filtersJson: snap.filtersJson,
      query: snap.query,
      page: page ?? snap.page,
      loadingMore: loadingMore ?? snap.loadingMore,
      atEnd: atEnd ?? snap.atEnd,
    );
  }

  /// Drops the search results and returns to the already-loaded catalogue
  /// rows — never re-fetches [home].
  void clearSearch() {
    emit(switch (state) {
      BrowseSourceLoading() => const BrowseSourceLoading(),
      BrowseSourceFailed() => const BrowseSourceFailed(),
      BrowseSourceCatalogue(:final sections) ||
      BrowseSourceSearching(:final sections) ||
      BrowseSourceSearchFailed(:final sections) ||
      BrowseSourceResults(:final sections) =>
        BrowseSourceCatalogue(sections: sections),
    });
  }
}
