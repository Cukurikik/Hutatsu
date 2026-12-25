import '../../core/collections/smart_collection.dart';
import '../../core/collections/smart_collection_evaluator.dart';
import '../../core/models/media_item.dart';
import '../../core/models/provider_info.dart';
import 'package:hive/hive.dart';

import '../../core/di/injector.dart';
import '../../core/playback/playback_prefs.dart';
import '../../core/playback/watch_history.dart';
import '../../core/profiles/viewer_profile.dart';
import '../../core/reading/read_history.dart';
import '../../core/tracker/tracker_item_url.dart';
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
      final key = _historyKey('${h.sourceId}', '${h.showId}');
      if (key != null) _watchByKey.putIfAbsent(key, () => h);
      final mal = h.malId;
      // A non-positive MAL id states no identity; indexing it
      // would join every corrupt malId<=0 title to this row.
      if (mal != null && mal > 0) _watchByMal.putIfAbsent(mal, () => h);
    }
    for (final r in readHistory) {
      final key = _historyKey('${r.sourceId}', '${r.showId}');
      if (key != null) _readByKey.putIfAbsent(key, () => r);
    }
  }

  /// From the registered stores, when present (widget tests may
  /// register none — then history is honestly empty and the adult
  /// gate FAILS CLOSED: with no profile store there is no evidence
  /// this viewer may see adult titles, so they stay gated).
  factory SmartFactsBuilder.fromStores() {
    // Fail closed: no profile store registered, a store registered
    // but not yet loaded for the current user (its active profile
    // may still be the previous account's), or the global
    // adult-metadata switch off/unavailable — either way there is
    // no evidence this viewer may see adult titles. The same
    // shape because-you and the metadata repository enforce:
    // switch AND loaded identity, no profile-kind leg.
    final profiles = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    final adultMetadata =
        sl.isRegistered<PlaybackPrefs>() &&
        Hive.isBoxOpen(PlaybackPrefs.boxName) &&
        sl<PlaybackPrefs>().adultMetadata;
    return SmartFactsBuilder(
      adultAllowed:
          adultMetadata &&
          profiles != null &&
          profiles.isLoadedForCurrentUser,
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

  /// Anti-forge member key: length-prefixed halves, so a source
  /// or id containing `::` can never impersonate another row
  /// (`a::b`+`c` vs `a`+`b::c` were the same `sourceId::id`
  /// string). Empty when either half is blank — that row states
  /// no identity and shares none.
  static String keyOf(MyListEntry e) {
    final source = '${e.item.sourceId}';
    final id = '${e.item.id}';
    if (source.trim().isEmpty || id.trim().isEmpty) return '';
    return 'mk1:${source.length}:$source:${id.length}:$id';
  }

  /// The pre-anti-forge `sourceId::id` spelling, read only as a
  /// member-order alias for orders saved before [keyOf] changed.
  static String legacyKeyOf(MyListEntry e) =>
      '${e.item.sourceId}::${e.item.id}';

  /// Exact history join key: length-prefixed halves, like
  /// [keyOf], so watch/read history for the forge twin
  /// (`a::b`+`c`) never reads as history for `a`+`b::c` the
  /// way the old `sourceId::showId` join allowed. Null when
  /// either half is blank — a blank half states no identity
  /// to join on.
  static String? _historyKey(String source, String id) {
    if (source.trim().isEmpty || id.trim().isEmpty) return null;
    return 'hk1:${source.length}:$source:${id.length}:$id';
  }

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
    // Tracker ids: the item's own fields win, but a saved row
    // whose fields were never persisted still carries its
    // identity in the zm url / catalogue id (`al:<n>` included)
    // — derive those, or an AniList-only title has no anilist
    // twin key and the kids veto misses its marked copy.
    final ids = trackerIdsFromItem(item);
    final historyKey = _historyKey('${item.sourceId}', '${item.id}');
    final watch =
        (historyKey == null ? null : _watchByKey[historyKey]) ??
        (ids.malId == null || ids.malId! <= 0
            ? null
            : _watchByMal[ids.malId!]);
    final read = historyKey == null ? null : _readByKey[historyKey];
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
      // plus every tracker identity it carries (fields first,
      // derived from the zm url / catalogue id when the fields
      // were never saved). MAL is split by its anime/manga/novel
      // namespace — MAL reuses numbers across anime vs manga, so
      // anime 21 and manga 21 are different titles and must not
      // veto each other. Manga and novel share MAL's manga id
      // space (one `mal:manga:<id>`): the same light novel saved
      // as manga on one row and novel on its twin is one title.
      // The zm link kind wins, the item type is the
      // fallback. TMDB likewise split movie/TV (link kind wins
      // over the flag — see MediaItem.tmdbNamespaceIsTv).
      // Corrupt non-positive ids and a blank IMDb id state no
      // identity and are left out.
      identityKeys: [
        if (key.isNotEmpty) key,
        if (ids.malId != null && ids.malId! > 0)
          'mal:${_malNamespace(item)}:${ids.malId}',
        if (ids.anilistId != null && ids.anilistId! > 0)
          'anilist:${ids.anilistId}',
        if (ids.tmdbId != null && ids.tmdbId! > 0)
          'tmdb:${item.tmdbNamespaceIsTv ? 'tv' : 'movie'}:${ids.tmdbId}',
        if (item.imdbId != null && item.imdbId!.trim().isNotEmpty)
          'imdb:${item.imdbId!.trim().toLowerCase()}',
      ],
      orderAliases: [if (key.isNotEmpty) legacyKeyOf(entry)],
      progress: entry.progress,
      hasHistory: watch != null || read != null,
      lastActivityMs: lastActivity,
      // savedAtMs 0/negative is corrupt, not a 1970 save date.
      savedAtMs: (item.savedAtMs ?? 0) > 0 ? item.savedAtMs : null,
    );
  }

  /// MAL namespace for [item]: the `zm://<kind>/...` link kind
  /// when it spells anime/manga/novel, else the item type.
  /// Novel folds into manga — MAL has one manga id space for
  /// both — while anime stays its own. Everything else is
  /// anime: MAL's anime catalogue is where a bare MAL id lives.
  static String _malNamespace(MediaItem item) {
    const prefix = 'zm://';
    final url = '${item.url}';
    if (url.startsWith(prefix)) {
      final rest = url.substring(prefix.length);
      final slash = rest.indexOf('/');
      if (slash > 0) {
        final kind = rest.substring(0, slash);
        if (kind == 'manga' || kind == 'novel') return 'manga';
        if (kind == 'anime') return 'anime';
      }
    }
    return switch (item.type) {
      ProviderType.manga || ProviderType.novel => 'manga',
      _ => 'anime',
    };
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
