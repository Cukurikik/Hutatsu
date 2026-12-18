import '../../core/collections/smart_collection.dart';
import '../../core/collections/smart_collection_evaluator.dart';
import '../../core/models/media_item.dart';
import '../../core/di/injector.dart';
import '../../core/playback/watch_history.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/reading/read_history.dart';
import 'cubit/my_list_cubit.dart';

/// Assembles evaluator facts for own-list entries (ronde 70).
///
/// History joins use the ACTIVE profile's watch/read history only
/// (both stores are profile-scoped), matched by exact source+id,
/// plus MAL id for watch history (a catalogue-saved title played
/// from a source keeps its MAL identity). Title matching is NOT
/// used: two editions share titles, and a false "already watched"
/// is worse than an honest miss.
///
/// The tracker entry's updatedAt is deliberately not read here:
/// "unwatched" and "stale" are about watching/reading, and that
/// timestamp moves for other reasons. Year is the saved item's
/// explicit release year (validated); titles saved before items
/// carried one stay unknown — a year is never invented.
class SmartFactsBuilder {
  SmartFactsBuilder({
    required this.adultAllowed,
    List<HistoryEntry> watchHistory = const [],
    List<ReadEntry> readHistory = const [],
  }) {
    for (final h in watchHistory) {
      _watchByKey.putIfAbsent('${h.sourceId}::${h.showId}', () => h);
      final mal = h.malId;
      if (mal != null) _watchByMal.putIfAbsent(mal, () => h);
    }
    for (final r in readHistory) {
      _readByKey.putIfAbsent('${r.sourceId}::${r.showId}', () => r);
    }
  }

  /// From the registered stores, when present (widget tests may
  /// register none — then history is honestly empty and the kids
  /// gate FAILS CLOSED: with no profile store there is no evidence
  /// this viewer may see adult titles, so they stay gated).
  factory SmartFactsBuilder.fromStores() {
    return SmartFactsBuilder(
      adultAllowed: sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>().adultMetadataAllowed
          : false,
      watchHistory: sl.isRegistered<WatchHistory>()
          ? sl<WatchHistory>().all()
          : const [],
      readHistory: sl.isRegistered<ReadHistory>()
          ? sl<ReadHistory>().all()
          : const [],
    );
  }

  final bool adultAllowed;
  final _watchByKey = <String, HistoryEntry>{};
  final _watchByMal = <int, HistoryEntry>{};
  final _readByKey = <String, ReadEntry>{};

  static String keyOf(MyListEntry e) => '${e.item.sourceId}::${e.item.id}';

  /// Fingerprint of the history inputs an evaluation depends on,
  /// for the screens' cache keys (N4): watching/reading bumps the
  /// stores' revisions, so unwatched/stale tabs re-evaluate when
  /// the user returns instead of waiting for the hour bucket.
  /// Direct box writes (backup/transfer restore) do not bump —
  /// those flows rebuild the library entries, which also keys
  /// the cache.
  static String get historyRevisionKey =>
      '${WatchHistory.revision.value}|${ReadHistory.revision.value}';

  SmartFacts factsOf(MyListEntry entry) {
    final item = entry.item;
    final key = keyOf(entry);
    final watch =
        _watchByKey[key] ??
        (item.malId == null ? null : _watchByMal[item.malId!]);
    final read = _readByKey[key];
    int? lastActivity;
    for (final t in [watch?.updatedAt, read?.updatedMs]) {
      if (t == null || t <= 0) continue;
      if (lastActivity == null || t > lastActivity) lastActivity = t;
    }
    return SmartFacts(
      key: key,
      genres: item.genres,
      watchStatus: entry.status,
      publicationStatus: item.status,
      catalogueScore: item.score,
      userScore: entry.score,
      // The item's explicit catalogue/detail year, validated: a
      // corrupt value is unknown, never judged.
      year: validReleaseYear(item.releaseYear),
      sourceId: item.sourceId,
      savedFrom: item.savedFrom,
      type: item.type,
      isAdult: item.isAdult,
      adultAllowed: adultAllowed,
      // Twin identities for the kids gate: this row's member key
      // plus every tracker identity it carries, TMDB split by its
      // movie/TV namespace (the link kind wins over the flag — see
      // MediaItem.tmdbNamespaceIsTv). Corrupt non-positive ids and
      // a blank IMDb id state no identity and are left out.
      identityKeys: [
        key,
        if (item.malId != null && item.malId! > 0) 'mal:${item.malId}',
        if (item.anilistId != null && item.anilistId! > 0)
          'anilist:${item.anilistId}',
        if (item.tmdbId != null && item.tmdbId! > 0)
          'tmdb:${item.tmdbNamespaceIsTv ? 'tv' : 'movie'}:${item.tmdbId}',
        if (item.imdbId != null && item.imdbId!.trim().isNotEmpty)
          'imdb:${item.imdbId!.trim().toLowerCase()}',
      ],
      progress: entry.progress,
      hasHistory: watch != null || read != null,
      lastActivityMs: lastActivity,
      // savedAtMs 0/negative is corrupt, not a 1970 save date.
      savedAtMs: (item.savedAtMs ?? 0) > 0 ? item.savedAtMs : null,
    );
  }

  /// Evaluates [collection] over [entries] with this builder.
  SmartEvaluation<MyListEntry> evaluate(
    SmartCollection collection,
    List<MyListEntry> entries, {
    int? nowMs,
  }) {
    return evaluateSmartCollection(
      collection,
      entries,
      factsOf,
      nowMs: nowMs ?? DateTime.now().millisecondsSinceEpoch,
    );
  }
}

/// Memoised evaluations for the My List screens (review M4):
/// evaluating every collection over the whole library inside
/// build() re-read all watch/read history per frame. The cache key
/// names everything an evaluation depends on — profile, store
/// revision (rules/member order), mode, hidden-keys fingerprint,
/// viewer revision (kids gate), watch/read history revisions
/// (unwatched/stale) and an hour bucket (staleness crossing) —
/// plus the identity of the entries list, so a library change
/// (new list from the cubit) always re-evaluates. Repeated builds
/// with the same inputs reuse the result and never touch history.
class SmartEvaluationsCache {
  String? _key;
  List<MyListEntry>? _entries;
  Map<String, SmartEvaluation<MyListEntry>> _cached = const {};

  Map<String, SmartEvaluation<MyListEntry>> evaluate({
    required String cacheKey,
    required List<MyListEntry> entriesIdentity,
    required List<SmartCollection> collections,
    required List<MyListEntry> pool,
  }) {
    if (_key == cacheKey && identical(_entries, entriesIdentity)) {
      return _cached;
    }
    final facts = SmartFactsBuilder.fromStores();
    final out = <String, SmartEvaluation<MyListEntry>>{
      for (final c in collections) c.id: facts.evaluate(c, pool),
    };
    _key = cacheKey;
    _entries = entriesIdentity;
    _cached = out;
    return out;
  }

  void invalidate() {
    _key = null;
    _entries = null;
    _cached = const {};
  }
}
