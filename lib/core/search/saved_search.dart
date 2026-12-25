/// Saved searches with typo-tolerant new-match alerts (audit B9).
///
/// A saved search is the user's own words, so it is profile data:
/// storage is profile-scoped (one profile's saved queries are
/// never read under another profile), incognito saves live only
/// in memory for the session and are never written to disk, and
/// under Kids / adult-off a saved query that names adult content
/// is hidden rather than shown, and adult candidates never count
/// as new matches. Matching itself is [typoMatchScoreAny] — local,
/// no network, no new service.
library;

import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import '../models/media_item.dart' show MediaItem;
import '../privacy/adult_genre.dart';
import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
import '../types/id_url_types.dart';
import 'typo_tolerant_match.dart';

/// One saved search.
final class SavedSearch {
  const SavedSearch({
    required this.id,
    required this.query,
    required this.createdAtMs,
    this.alertEnabled = true,
    this.seenIds = const [],
  });

  final EntityId id;

  /// The query exactly as the user saved it (display spelling).
  final String query;
  final int createdAtMs;
  final bool alertEnabled;

  /// Candidate ids already reported for this search, newest last,
  /// capped by the store so the record cannot grow without bound.
  final List<String> seenIds;

  SavedSearch copyWith({bool? alertEnabled, List<String>? seenIds}) =>
      SavedSearch(
        id: id,
        query: query,
        createdAtMs: createdAtMs,
        alertEnabled: alertEnabled ?? this.alertEnabled,
        seenIds: seenIds ?? this.seenIds,
      );

  Map<String, dynamic> toMap() => {
    'id': id,
    'query': query,
    'createdAtMs': createdAtMs,
    'alertEnabled': alertEnabled,
    'seenIds': seenIds,
  };

  /// Fail-closed decode: any wrong-typed field drops the record
  /// instead of guessing — a corrupt saved search must not turn
  /// into a query the user never saved.
  static SavedSearch? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final query = raw['query'];
    final createdAtMs = raw['createdAtMs'];
    final alertEnabled = raw['alertEnabled'];
    final seenIds = raw['seenIds'];
    if (id is! String || id.isEmpty) return null;
    if (query is! String || query.trim().isEmpty) return null;
    if (createdAtMs is! int || createdAtMs < 0) return null;
    if (alertEnabled != null && alertEnabled is! bool) return null;
    if (seenIds != null &&
        (seenIds is! List || seenIds.any((e) => e is! String))) {
      return null;
    }
    return SavedSearch(
      id: EntityId(id),
      query: query,
      createdAtMs: createdAtMs,
      alertEnabled: alertEnabled ?? true,
      seenIds: seenIds == null
          ? const []
          : List<String>.unmodifiable(seenIds.cast<String>()),
    );
  }
}

/// Whether [query] names adult content, using the same genre
/// marker rule the rest of the app gates on. Checked per token
/// and on the whole phrase so "hentai" and "adult animation"
/// both count.
bool savedQueryNamesAdult(String query) {
  if (isAdultGenreName(query)) return true;
  // Per-token for strong markers a phrase check can miss, but a
  // bare "adult" token is judged by the phrase check above only:
  // "young adult" is an innocent genre, while "adult animation"
  // and a lone "adult" already fail the phrase check.
  return searchTokens(query).any((t) => t != 'adult' && isAdultGenreName(t));
}

/// Saved searches visible under the current gate. When adult is
/// not allowed (Kids profile or adult metadata off) a saved query
/// naming adult content is hidden — the query text itself is the
/// leak, so filtering candidates alone would not be enough.
List<SavedSearch> visibleSavedSearches(
  List<SavedSearch> all, {
  required bool adultAllowed,
}) {
  if (adultAllowed) return List.unmodifiable(all);
  return List.unmodifiable(all.where((s) => !savedQueryNamesAdult(s.query)));
}

/// New typo-tolerant matches for [saved] among [candidates]:
/// matches the query, not already seen, and — when adult is not
/// allowed — neither adult-flagged nor adult-genred. Ranked best
/// first by [rankTypoTolerant]. Pure: the caller decides what an
/// alert does with the result.
List<MediaItem> newSavedSearchMatches(
  SavedSearch saved,
  List<MediaItem> candidates, {
  required bool adultAllowed,
  int cap = 20,
}) {
  if (!saved.alertEnabled) return const [];
  if (!adultAllowed && savedQueryNamesAdult(saved.query)) {
    return const [];
  }
  final seen = saved.seenIds.toSet();
  final pool = [
    for (final item in candidates)
      if (!seen.contains('${item.sourceId}|${item.id}'))
        if (adultAllowed ||
            (!item.isAdult && !item.genres.any(isAdultGenreName)))
          item,
  ];
  return [
    for (final ranked in rankTypoTolerant<MediaItem>(
      saved.query,
      pool,
      titlesOf: (item) => [
        item.title,
        if (item.englishTitle != null) item.englishTitle!,
      ],
      cap: cap,
    ))
      ranked.item,
  ];
}

/// Profile-scoped saved-search storage.
///
/// Incognito: [save] keeps the search in a session-only in-memory
/// list and writes nothing; [all] then returns the session list
/// only, so an incognito session neither records a new query nor
/// surfaces the profile's saved ones. [clearSession] drops the
/// in-memory list (call when incognito turns off / profile ends).
class SavedSearchStore {
  SavedSearchStore({ProfileId Function()? currentProfileId})
    : _currentProfileId = currentProfileId;

  static const String boxName = 'saved_searches';
  static const String _key = 'searches';
  static const int maxSaved = 50;
  static const int maxSeenIds = 200;
  static const int maxQueryLength = 120;

  final ProfileId Function()? _currentProfileId;
  final List<SavedSearch> _session = [];

  ProfileId get _profileId => _currentProfileId?.call() ?? kDefaultProfileId;

  String get _scopedKey => profileScopedKey(_profileId, _key);

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely(boxName);
    }
  }

  /// Adapter baca fail-closed: box saved_searches yang terbuka
  /// dengan tipe asing (mis. Box of List) atau tertutup tidak boleh
  /// throw dan membatalkan pencarian; baca jatuh ke kosong.
  /// Whitelist dynamic/Object?/Object saja, tanpa menyentuh box
  /// asing dan tanpa membuka box dari sini (dibuka saat boot).
  Object? _getOrNull(String key) {
    if (!Hive.isBoxOpen(boxName)) return null;
    for (final open in <Object? Function(String) Function()>[
      () => Hive.box<dynamic>(boxName).get,
      () => Hive.box<Object?>(boxName).get,
      () => Hive.box<Object>(boxName).get,
    ]) {
      try {
        return open()(key);
      } catch (_) {}
    }
    return null;
  }

  /// Pasangan tulis [_getOrNull]: whitelist dynamic/Object?/Object
  /// saja; tipe asing/tertutup fail-closed (false, zero write).
  Future<bool> _putOrFalse(String key, Object value) async {
    if (!Hive.isBoxOpen(boxName)) return false;
    for (final open in <Future<void> Function(String, Object) Function()>[
      () => Hive.box<dynamic>(boxName).put,
      () => Hive.box<Object?>(boxName).put,
      () => Hive.box<Object>(boxName).put,
    ]) {
      try {
        await open()(key, value);
        return true;
      } catch (_) {}
    }
    return false;
  }

  /// Saved searches for the active profile, newest first. In
  /// incognito, only this session's in-memory saves.
  List<SavedSearch> all() {
    if (IncognitoMode.on) return List.unmodifiable(_session);
    final raw = _getOrNull(_scopedKey);
    if (raw is! List) return const [];
    final out = <SavedSearch>[];
    for (final entry in raw) {
      final decoded = SavedSearch.fromMap(entry);
      if (decoded != null) out.add(decoded);
    }
    return List.unmodifiable(out);
  }

  /// Save [query]; returns the stored record, or null when the
  /// query is empty/overlong after trimming. Saving the same
  /// query again (folded comparison) moves it to the front
  /// instead of duplicating it, keeping its seen-id memory.
  Future<SavedSearch?> save(String query, {required int nowMs}) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty || trimmed.length > maxQueryLength) return null;
    final folded = searchTokens(trimmed).join(' ');
    if (folded.isEmpty) return null;
    final existing = all();
    SavedSearch? prior;
    for (final s in existing) {
      if (searchTokens(s.query).join(' ') == folded) {
        prior = s;
        break;
      }
    }
    final record =
        prior ??
        SavedSearch(
          id: EntityId('ss:$nowMs:${folded.hashCode & 0x7fffffff}'),
          query: trimmed,
          createdAtMs: nowMs,
        );
    final next = <SavedSearch>[
      record,
      for (final s in existing)
        if (s.id != record.id) s,
    ];
    if (next.length > maxSaved) next.removeRange(maxSaved, next.length);
    if (IncognitoMode.on) {
      _session
        ..clear()
        ..addAll(next);
    } else if (!await _putOrFalse(_scopedKey, [
      for (final s in next) s.toMap(),
    ])) {
      return null;
    }
    return record;
  }

  Future<void> remove(EntityId id) async {
    final next = [
      for (final s in all())
        if (s.id != id) s,
    ];
    if (IncognitoMode.on) {
      _session
        ..clear()
        ..addAll(next);
    } else {
      await _putOrFalse(_scopedKey, [for (final s in next) s.toMap()]);
    }
  }

  /// Remember [items] as already reported for [id], so the next
  /// sweep does not alert on them again. Capped, oldest dropped.
  Future<void> markSeen(EntityId id, List<MediaItem> items) async {
    if (items.isEmpty) return;
    final next = <SavedSearch>[];
    for (final s in all()) {
      if (s.id != id) {
        next.add(s);
        continue;
      }
      final seen = [
        ...s.seenIds,
        for (final item in items) '${item.sourceId}|${item.id}',
      ];
      final deduped = <String>[];
      final seenSet = <String>{};
      for (final entry in seen.reversed) {
        if (seenSet.add(entry)) deduped.add(entry);
      }
      final capped = deduped.reversed.toList();
      if (capped.length > maxSeenIds) {
        capped.removeRange(0, capped.length - maxSeenIds);
      }
      next.add(s.copyWith(seenIds: List.unmodifiable(capped)));
    }
    if (IncognitoMode.on) {
      _session
        ..clear()
        ..addAll(next);
    } else {
      await _putOrFalse(_scopedKey, [for (final s in next) s.toMap()]);
    }
  }

  /// Drop the incognito session list. Disk state is untouched.
  void clearSession() => _session.clear();
}
