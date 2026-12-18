import 'package:hive/hive.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Backs up the user's library — My List, watch history, and manga/novel
/// reading progress — and merges it back in on restore. Never deletes:
/// My List and the reading boxes merge by union (existing entries win),
/// watch history keeps whichever side was updated more recently.
class LibraryBackup {
  LibraryBackup({String? Function()? currentProfileId})
    : _currentProfileId = currentProfileId;

  final String? Function()? _currentProfileId;

  /// The one profile a backup may read smart collections from and
  /// restore them into: the profile active right now, named by the
  /// caller — never a profile a backup file claims. The guest
  /// bucket is not a declared profile and is refused both ways.
  ProfileId get _activeProfileId =>
      ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);

  static const _myListBox = 'my_list';
  // Was 'history' — no box by that name is ever opened anywhere in the app,
  // so this silently backed up nothing. The real Continue Watching box is
  // 'watch_history' (see WatchHistory.boxName).
  static const _historyBox = 'watch_history';
  static const _readHistoryBox = 'read_history';
  static const _readPositionsBox = 'read_positions';
  static const _listStatusBox = 'list_status';
  static const _smartBox = SmartCollectionStore.boxName;

  Map<String, dynamic> build() => {
    'myList': _dump(_myListBox),
    'history': _dump(_historyBox),
    'profileMyList': _dumpProfileRows(_myListBox),
    'profileHistory': _dumpProfileRows(_historyBox),
    'readHistory': _dumpKeyed(_readHistoryBox, asMap: true),
    'readPositions': _dumpKeyed(_readPositionsBox, asMap: true),
    'listStatus': _dumpKeyed(_listStatusBox, asMap: false),
    // Smart collection definitions (ronde 70): ONLY the active
    // profile's bucket, under its exact profile-scoped Hive key
    // (the hashed form for long ids included). Restore re-validates
    // every definition through the store's import gates and refuses
    // any other key; a backup must not write into another profile.
    'smartCollections': _dumpSmartCollections(),
  };

  List<Map<String, dynamic>> _dump(String box) {
    if (!Hive.isBoxOpen(box)) return const [];
    final b = Hive.box<Map>(box);
    return [
      for (final key in b.keys)
        if (!key.toString().startsWith('p:'))
          Map<String, dynamic>.from(b.get(key) ?? const {}),
    ];
  }

  /// My List and watch-history records do not carry their Hive keys, unlike
  /// reading progress. Keep profile-scoped keys beside the legacy payload so
  /// restore cannot accidentally merge a private profile into the default.
  Map<String, dynamic> _dumpProfileRows(String box) {
    if (!Hive.isBoxOpen(box)) return const {};
    final b = Hive.box<Map>(box);
    return {
      for (final key in b.keys)
        if (key.toString().startsWith('p:'))
          key.toString(): Map<String, dynamic>.from(b.get(key) ?? const {}),
    };
  }

  /// Dumps [box] as a `{hiveKey: value}` map instead of a values list — for
  /// boxes whose stored VALUE doesn't carry its own key back (read_positions'
  /// value is bare `{pos, total}`; list_status' value is a bare status-name
  /// string), unlike [_dump]'s boxes where the key is rebuilt from fields
  /// inside the value on merge. [asMap] must match how the box was actually
  /// opened elsewhere (Box<Map> vs the untyped Box list_status uses) — Hive
  /// throws if you reopen a box under a different type parameter.
  Map<String, dynamic> _dumpKeyed(String box, {required bool asMap}) {
    if (!Hive.isBoxOpen(box)) return const {};
    if (asMap) {
      final b = Hive.box<Map>(box);
      return {
        for (final k in b.keys)
          k.toString(): Map<String, dynamic>.from(b.get(k) ?? const {}),
      };
    }
    final b = Hive.box(box);
    return {for (final k in b.keys) k.toString(): b.get(k)};
  }

  Map<String, dynamic> _dumpSmartCollections() {
    final profileId = _activeProfileId;
    if (profileId == kGuestProfileId || !Hive.isBoxOpen(_smartBox)) {
      return const {};
    }
    final key = profileScopedKey(
      profileId,
      SmartCollectionStore.payloadKey,
    );
    final value = Hive.box(_smartBox).get(key);
    return value == null ? const {} : {key: value};
  }

  /// Merges the backup in. Returns the smart-collection import
  /// report so the caller can show what landed and what was
  /// refused — refusals are never silently swallowed.
  Future<SmartImportReport> merge(Map<String, dynamic> data) async {
    if (Hive.isBoxOpen(_myListBox)) {
      final box = Hive.box<Map>(_myListBox);
      for (final raw in (data['myList'] as List? ?? const [])) {
        final m = Map<String, dynamic>.from(raw as Map);
        final key = hiveKey('${m['sourceId']}::${m['id']}');
        if (!box.containsKey(key)) {
          await box.put(key, m); // union, never overwrite
        } else {
          await _fillReleaseYear(box, key, m);
        }
      }
    }
    if (Hive.isBoxOpen(_historyBox)) {
      final box = Hive.box<Map>(_historyBox);
      for (final raw in (data['history'] as List? ?? const [])) {
        final h = Map<String, dynamic>.from(raw as Map);
        final key = hiveKey('${h['sourceId']}::${h['showId']}');
        final cur = box.get(key);
        final curTs = cur == null
            ? -1
            : (cur['updatedAt'] as num? ?? -1).toInt();
        final newTs = (h['updatedAt'] as num? ?? 0).toInt();
        if (newTs > curTs) await box.put(key, h); // keep-newer, never delete
      }
    }
    await _mergeProfileRows(_myListBox, data['profileMyList']);
    await _mergeProfileRows(
      _historyBox,
      data['profileHistory'],
      keepNewer: true,
    );
    await _mergeKeyed(_readHistoryBox, data['readHistory'], asMap: true);
    await _mergeKeyed(_readPositionsBox, data['readPositions'], asMap: true);
    await _mergeKeyed(_listStatusBox, data['listStatus'], asMap: false);
    return _mergeSmartCollections(data['smartCollections']);
  }

  /// Restores smart collection definitions into the ACTIVE
  /// profile only, through [SmartCollectionStore.importInto] so
  /// caps, validation, id collisions and duplicate names get the
  /// same treatment as any import. A key naming any other profile
  /// — victim, guest, ghost, or a forged prefix — is refused and
  /// counted per collection in the returned report; it is never
  /// written. The active key is compared exactly, so the hashed
  /// scoped key of a long profile id round-trips. Existing
  /// definitions are never deleted; an old backup without the
  /// field restores normally (absence is not deletion).
  Future<SmartImportReport> _mergeSmartCollections(Object? raw) async {
    var report = const SmartImportReport();
    if (raw == null) return report;
    if (raw is! Map) {
      return const SmartImportReport(skippedInvalid: 1);
    }
    final profileId = _activeProfileId;
    final expectedKey = profileId == kGuestProfileId
        ? null
        : profileScopedKey(profileId, SmartCollectionStore.payloadKey);
    final store = SmartCollectionStore();
    for (final entry in raw.entries) {
      final payload = entry.value;
      // Per refused collection, but a refused bucket counts at
      // least once even when its list is empty.
      final count = payload is Map && payload['collections'] is List
          ? ((payload['collections'] as List).length).clamp(1, 1 << 30)
          : 1;
      if (entry.key.toString() != expectedKey || payload is! Map) {
        report += SmartImportReport(skippedInvalid: count);
        continue;
      }
      final v = payload['v'];
      if (v is! num ||
          !v.isFinite ||
          v != SmartCollectionStore.payloadVersion) {
        report += SmartImportReport(skippedInvalid: count);
        continue;
      }
      if (!Hive.isBoxOpen(_smartBox)) {
        report += SmartImportReport(skippedInvalid: count);
        continue;
      }
      report += await store.importInto(profileId, payload['collections']);
    }
    return report;
  }

  Future<void> _mergeProfileRows(
    String boxName,
    Object? raw, {
    bool keepNewer = false,
  }) async {
    if (!Hive.isBoxOpen(boxName) || raw is! Map) return;
    final box = Hive.box<Map>(boxName);
    for (final entry in raw.entries) {
      final key = hiveKey(entry.key.toString());
      final value = entry.value;
      if (value is! Map) continue;
      final row = Map<String, dynamic>.from(value);
      final current = box.get(key);
      if (current != null) {
        if (!keepNewer) {
          // My List rows: existing wins whole, except a release year
          // the existing row lacks and the backup proves.
          if (boxName == _myListBox) await _fillReleaseYear(box, key, row);
          continue;
        }
        final currentMs = (current['updatedAt'] as num? ?? -1).toInt();
        final incomingMs = (row['updatedAt'] as num? ?? 0).toInt();
        if (incomingMs <= currentMs) continue;
      }
      await box.put(key, row);
    }
  }

  /// Fill-if-unknown release year on restore: the existing row wins
  /// whole (union merge), but a year it never recorded and the
  /// backup carries is patched in — only that key, so corrupt or
  /// future fields on the existing row survive, and an invalid
  /// backup year fills nothing. A stored valid year is never
  /// replaced, matching every other year path.
  Future<void> _fillReleaseYear(
    Box<Map> box,
    String key,
    Map<String, dynamic> incoming,
  ) async {
    final year = parseReleaseYear(incoming['releaseYear']);
    if (year == null) return;
    final current = box.get(key);
    if (current == null) return;
    if (parseReleaseYear(current['releaseYear']) != null) return;
    await box.put(key, Map<dynamic, dynamic>.from(current)
      ..['releaseYear'] = year);
  }

  /// Union-merges a `{hiveKey: value}` map (as dumped by [_dumpKeyed]) into
  /// [box]: adds only keys not already present, never overwrites the current
  /// session's data. No-op when the box is closed or [raw] is missing/not a
  /// Map — covers both an old backup that lacks the key and a malformed one.
  Future<void> _mergeKeyed(
    String box,
    Object? raw, {
    required bool asMap,
  }) async {
    if (!Hive.isBoxOpen(box) || raw is! Map) return;
    if (asMap) {
      final b = Hive.box<Map>(box);
      for (final e in raw.entries) {
        final key = hiveKey(e.key.toString());
        if (b.containsKey(key)) continue;
        final v = e.value;
        if (v is Map) await b.put(key, Map<String, dynamic>.from(v));
      }
      return;
    }
    final b = Hive.box(box);
    for (final e in raw.entries) {
      final key = hiveKey(e.key.toString());
      if (!b.containsKey(key)) await b.put(key, e.value);
    }
  }
}
