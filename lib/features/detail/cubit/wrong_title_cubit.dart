import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/async/latest_only.dart';
import 'package:hutatsu/core/collections/dedupe.dart';
import '../../../core/models/media_item.dart';
import '../../../core/repository/source_repository.dart';
import '../../../core/zmode/match_store.dart';
import '../../../core/zmode/source_matcher.dart';
import '../../../core/zmode/zmode_ids.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// The wrong-title correction sheet, as a sealed phase hierarchy
/// (ronde 23). The old single class combined a `loading` flag with the
/// results list, so "searching with stale results" and "done" differed
/// only by that flag. Now the phase is the type.
sealed class WrongTitleState {
  const WrongTitleState();
}

/// No search has run yet.
final class WrongTitleInitial extends WrongTitleState {
  const WrongTitleInitial();
}

/// A search is running. [results] keeps whatever is already on screen —
/// the previous search's hits, or the primary results while alias
/// retries run — so the grid does not blank under the spinner text.
final class WrongTitleSearching extends WrongTitleState {
  const WrongTitleSearching({required this.query, required this.results});

  /// What the running search is for. Shown while it runs, so a slow
  /// source says what it is doing instead of only spinning.
  final String query;
  final List<MediaItem> results;
}

/// A search finished (possibly with nothing, or after a failure cleared
/// the list — the sheet shows the same empty state either way, as
/// before).
final class WrongTitleResults extends WrongTitleState {
  const WrongTitleResults({required this.query, required this.results});

  final String query;
  final List<MediaItem> results;
}

/// Manual re-match against one source: search it and pin the right result.
/// The source can be changed from inside the sheet — a title missing from one
/// source is the most likely moment to want a different one, and backing out
/// to change it and coming back is the long way round.
class WrongTitleCubit extends Cubit<WrongTitleState> {
  WrongTitleCubit({
    required SourceRepository sources,
    required SourceMatcher matcher,
    required ZCanonical canonical,
    required SourceId sourceId,
  }) : _sources = sources,
       _matcher = matcher,
       _canonical = canonical,
       _sourceId = sourceId,
       super(const WrongTitleInitial());

  final SourceRepository _sources;
  final SourceMatcher _matcher;
  final ZCanonical _canonical;

  /// The title being corrected — the sheet needs it to ask the store which
  /// result is already pinned, so that one can be marked rather than offered
  /// again as if it were a different show.
  ZCanonical get canonical => _canonical;

  /// The source this correction currently applies to.
  SourceId _sourceId;
  SourceId get sourceId => _sourceId;
  String? _metadataRetryQuery;
  List<String> _metadataRetryAliases = const [];
  MalId? _metadataRetryMalId;

  /// Correct against a different source, re-running the same query against it.
  /// This only changes which source THIS correction searches — nothing is
  /// persisted until [choose] actually pins a result (see [pinManual]).
  /// Writing a kind-wide default just from browsing the dropdown was the bug
  /// this design fixes: every title started naming whichever source was last
  /// glanced at here.
  Future<void> setSource(EntityId id) async {
    if (id == EntityId(_sourceId)) return;
    _sourceId = SourceId(id);
    final query = switch (state) {
      WrongTitleInitial() => '',
      WrongTitleSearching(:final query) => query,
      WrongTitleResults(:final query) => query,
    };
    await search(
      query,
      retryWithMetadataAliases: query == _metadataRetryQuery,
      metadataAliases: _metadataRetryAliases,
      malId: _metadataRetryMalId,
    );
  }

  final _latestSearch = LatestOnly();

  Future<void> search(
    String query, {
    bool retryWithMetadataAliases = false,
    List<String> metadataAliases = const [],
    MalId? malId,
  }) async {
    final q = query.trim();
    if (retryWithMetadataAliases) {
      _metadataRetryQuery = q;
      _metadataRetryAliases = metadataAliases;
      _metadataRetryMalId = malId;
    } else if (q != _metadataRetryQuery) {
      _metadataRetryQuery = null;
      _metadataRetryAliases = const [];
      _metadataRetryMalId = null;
    }
    final generation = _latestSearch.next();
    emit(
      WrongTitleSearching(
        query: q,
        results: switch (state) {
          WrongTitleInitial() => const [],
          WrongTitleSearching(:final results) => results,
          WrongTitleResults(:final results) => results,
        },
      ),
    );
    try {
      var results = await _sources.search(q, sourceId: _sourceId);
      if (!_isCurrentSearch(generation)) return;
      results = _uniqueResults(results);
      emit(WrongTitleSearching(query: q, results: results));

      if (retryWithMetadataAliases &&
          !_hasClearMatch(results, [q, ...metadataAliases], malId)) {
        for (final alias in _distinctAliases(q, metadataAliases).take(3)) {
          try {
            final aliasResults = await _sources.search(
              alias,
              sourceId: _sourceId,
            );
            if (!_isCurrentSearch(generation)) return;
            results = _uniqueResults([...results, ...aliasResults]);
            emit(WrongTitleSearching(query: q, results: results));
            if (_hasClearMatch(results, [q, ...metadataAliases], malId)) break;
          } catch (e) {
            ErrorReporting.debug('manual alias search on $_sourceId failed: $e', context: 'zmode');
          }
        }
      }
    } catch (e) {
      ErrorReporting.debug('manual search on $_sourceId failed: $e', context: 'zmode');
      if (_isCurrentSearch(generation)) {
        emit(WrongTitleSearching(query: q, results: const []));
      }
    } finally {
      if (_isCurrentSearch(generation)) {
        emit(
          WrongTitleResults(
            query: q,
            results: switch (state) {
              WrongTitleInitial() => const [],
              WrongTitleSearching(:final results) => results,
              WrongTitleResults(:final results) => results,
            },
          ),
        );
      }
    }
  }

  bool _isCurrentSearch(LatestOnlyToken generation) =>
      !isClosed && _latestSearch.isCurrent(generation);

  static List<String> _distinctAliases(String query, List<String> aliases) {
    String key(String value) =>
        value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

    return appendDeduped(
      [query],
      [
        for (final alias in aliases)
          if (alias.trim().isNotEmpty) alias.trim(),
      ],
      key,
    );
  }

  bool _hasClearMatch(
    List<MediaItem> results,
    List<String> knownTitles,
    MalId? malId,
  ) {
    String key(String value) =>
        value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

    return results.any((result) {
      final resultTitles = [
        result.title,
        if (result.englishTitle != null) result.englishTitle!,
      ];
      return knownTitles.any(
        (title) =>
            titleIdentityMatches(result, title, wantedMalId: malId) ||
            resultTitles.any((resultTitle) => key(resultTitle) == key(title)),
      );
    });
  }

  static List<MediaItem> _uniqueResults(List<MediaItem> results) =>
      // Domain key kept exactly: (sourceId, url-else-id). A different
      // url is a different edition the user may pick, so the canonical
      // identityKey would wrongly collapse choices here.
      dedupeBy(
        results,
        (result) =>
            '${result.sourceId}\u0000${result.url.isEmpty ? result.id : result.url}',
      );

  Future<SourceMatch> choose(MediaItem item) =>
      _matcher.pinManual(_canonical, item);
}
