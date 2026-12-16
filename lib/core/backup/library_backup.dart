import 'package:hive/hive.dart';
import 'package:hutatsu/core/collections/smart_collection_store.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Backs up the user's library — My List, watch history, and manga/novel
/// reading progress — and merges it back in on restore. Never deletes:
/// My List and the reading boxes merge by union (existing entries win),
/// watch history keeps whichever side was updated more recently.
class LibraryBackup {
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
    // Smart collection definitions (ronde 70), keyed by their
    // profile-scoped Hive key like the profile rows above. Restore
    // re-validates every definition through the store's import
    // gates; raw keys are never written back as-is.
    'smartCollections': _dumpKeyed(_smartBox, asMap: false),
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

  Future<void> merge(Map<String, dynamic> data) async {
    if (Hive.isBoxOpen(_myListBox)) {
      final box = Hive.box<Map>(_myListBox);
      for (final raw in (data['myList'] as List? ?? const [])) {
        final m = Map<String, dynamic>.from(raw as Map);
        final key = hiveKey('${m['sourceId']}::${m['id']}');
        if (!box.containsKey(key)) {
          await box.put(key, m); // union, never overwrite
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
    await _mergeSmartCollections(data['smartCollections']);
  }

  /// Restores smart collection definitions into the profile each
  /// key names — and only through [SmartCollectionStore.importInto],
  /// so caps, validation, id collisions and duplicate names get the
  /// same treatment as any import. A key naming no valid profile,
  /// or a payload of the wrong shape/version, is refused whole;
  /// existing definitions are never deleted. An old backup without
  /// the field restores normally (absence is not deletion).
  Future<SmartImportReport> _mergeSmartCollections(Object? raw) async {
    var report = const SmartImportReport();
    if (raw is! Map || !Hive.isBoxOpen(_smartBox)) return report;
    final store = SmartCollectionStore();
    for (final entry in raw.entries) {
      final profileId = _profileIdOfSmartKey(entry.key.toString());
      final payload = entry.value;
      if (profileId == null || payload is! Map) {
        report += const SmartImportReport(skippedInvalid: 1);
        continue;
      }
      final v = payload['v'];
      if (v is! num || v.toInt() != SmartCollectionStore.payloadVersion) {
        report += const SmartImportReport(skippedInvalid: 1);
        continue;
      }
      report += await store.importInto(profileId, payload['collections']);
    }
    return report;
  }

  /// The profile a smart-collections Hive key belongs to: the
  /// legacy unprefixed key is the default profile, `p:<id>::...`
  /// names its profile (guest bucket included). Anything else —
  /// a forged prefix, an invalid id charset — names nobody.
  static ProfileId? _profileIdOfSmartKey(String key) {
    const legacy = '__smart_collections__';
    if (key == legacy) return kDefaultProfileId;
    if (!key.startsWith('p:') || !key.endsWith('::$legacy')) return null;
    final id = key.substring(2, key.length - legacy.length - 2);
    if (id == kGuestProfileId) return kGuestProfileId;
    return isValidProfileId(id) ? ProfileId(id) : null;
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
        if (!keepNewer) continue;
        final currentMs = (current['updatedAt'] as num? ?? -1).toInt();
        final incomingMs = (row['updatedAt'] as num? ?? 0).toInt();
        if (incomingMs <= currentMs) continue;
      }
      await box.put(key, row);
    }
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
