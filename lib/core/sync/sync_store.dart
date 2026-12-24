import 'dart:convert';

import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import 'sync_types.dart';

/// Persisted per-account sync state: the mutation queue, the server
/// mirror, explicit conflicts, and the `server_seq` pull cursor.
/// Everything is scoped by account id so signing into another
/// account can never push or pull the previous account's queue.
class SyncPersistedState {
  SyncPersistedState({
    List<SyncMutation>? queue,
    Map<String, SyncMirrorItem>? mirror,
    Map<String, SyncConflict>? conflicts,
    Map<String, String>? blockedHashes,
    Map<String, int>? stopCounts,
    this.cursor = 0,
    this.lastSyncAtMs,
  }) : queue = queue ?? [],
       mirror = mirror ?? {},
       conflicts = conflicts ?? {},
       blockedHashes = blockedHashes ?? {},
       stopCounts = stopCounts ?? {};

  final List<SyncMutation> queue;
  final Map<String, SyncMirrorItem> mirror;
  final Map<String, SyncConflict> conflicts;

  /// Hashes of edits made while incognito, by item key. An
  /// identical edit retried after incognito ends (store pending
  /// queues do exactly that) is still refused: incognito work must
  /// never sync. A genuinely new edit to the item clears the entry.
  final Map<String, String> blockedHashes;

  /// Consecutive run-stopped counts by error code, persisted so
  /// a deterministic poison shape that stops once per launch
  /// still escalates to a warning (jarum review45 #2). Cleared
  /// by the engine after a run that reaches the server.
  final Map<String, int> stopCounts;
  int cursor;

  /// Wall-clock ms of the last fully successful sync run for this
  /// account on this device, persisted so the sync center can show
  /// an honest "last synced" across restarts. Null = never (or a
  /// state written before this field existed).
  int? lastSyncAtMs;
}

abstract interface class SyncStateStore {
  Future<SyncPersistedState> load(String userId);
  Future<void> save(String userId, SyncPersistedState state);

  /// Drops one account's persisted sync state (logout wipe). The
  /// server copy is untouched.
  Future<void> clear(String userId);
}

/// Hive-backed store. State is JSON text, not nested Hive maps, so a
/// cold read can never hit Hive's `Map<dynamic, dynamic>` typing and
/// a corrupt entry degrades to an empty state for that section
/// instead of trapping sync forever.
class HiveSyncStateStore implements SyncStateStore {
  // Jarum review55 #3: store ini stateless di atas satu box
  // Hive tetap, jadi semua konstruksi adalah instance yang
  // sama (singleton). Dua engine yang masing-masing membuat
  // HiveSyncStateStore() sendiri tetap berbagi kunci
  // lintas-engine per objek store — instance beda di atas
  // box yang sama tidak lagi lolos serialisasi.
  factory HiveSyncStateStore() => _instance;
  HiveSyncStateStore._();
  static final HiveSyncStateStore _instance = HiveSyncStateStore._();

  static const String boxName = 'cloud_sync_v1';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  /// jarum140: this box is shared with the lease device id, so it
  /// may already be open as a typed box. A plain `Hive.box(boxName)`
  /// then throws HiveError, trapping sync instead of the documented
  /// corrupt-degrades-empty. Only the untyped / Object spellings can
  /// hold our JSON text + int sections; any other open type reads
  /// as absent and refuses writes (see load/save/clear).
  static Box<dynamic>? boxOrNull() {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box<dynamic>(boxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(boxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(boxName);
    } on HiveError {
      return null;
    }
  }

  Box<dynamic>? get _boxOrNull => boxOrNull();

  Box<dynamic> get _boxForWrite {
    final box = _boxOrNull;
    if (box == null) {
      // jarum140: never write into a foreign-typed shared box, and
      // never let a save/clear look persisted when it was not.
      throw const SyncException('sync_unavailable');
    }
    return box;
  }

  String _key(String userId, String section) => '$userId:$section';

  @override
  Future<SyncPersistedState> load(String userId) async {
    await init();
    final box = _boxOrNull;
    if (box == null) return SyncPersistedState();
    List<dynamic> listSection(String section) {
      final raw = box.get(_key(userId, section));
      if (raw is! String) return const [];
      try {
        final decoded = jsonDecode(raw);
        return decoded is List ? decoded : const [];
      } catch (_) {
        return const [];
      }
    }

    final cursorRaw = box.get(_key(userId, 'cursor'));
    return SyncPersistedState(
      queue: [
        for (final raw in listSection('queue')) ?SyncMutation.fromJson(raw),
      ],
      mirror: _mirrorByKey(listSection('mirror')),
      conflicts: _conflictsByKey(listSection('conflicts')),
      blockedHashes: _blockedHashes(box.get(_key(userId, 'blocked'))),
      stopCounts: _stopCounts(box.get(_key(userId, 'stop_counts'))),
      cursor: _cursor(cursorRaw),
      lastSyncAtMs: _lastSync(box.get(_key(userId, 'last_sync'))),
    );
  }

  @override
  Future<void> save(String userId, SyncPersistedState state) async {
    await init();
    final box = _boxForWrite;
    // Queue first: if the process dies mid-save, a queued mutation
    // surviving without its mirror update replays idempotently,
    // while the reverse could lose the only copy of a local edit.
    await box.put(
      _key(userId, 'queue'),
      jsonEncode([for (final m in state.queue) m.toJson()]),
    );
    await box.put(
      _key(userId, 'conflicts'),
      jsonEncode([for (final c in state.conflicts.values) c.toJson()]),
    );
    await box.put(
      _key(userId, 'mirror'),
      jsonEncode([for (final i in state.mirror.values) i.toJson()]),
    );
    await box.put(
      _key(userId, 'blocked'),
      jsonEncode(state.blockedHashes),
    );
    await box.put(
      _key(userId, 'stop_counts'),
      jsonEncode(state.stopCounts),
    );
    await box.put(_key(userId, 'cursor'), state.cursor);
    final lastSync = state.lastSyncAtMs;
    if (lastSync == null) {
      await box.delete(_key(userId, 'last_sync'));
    } else {
      await box.put(_key(userId, 'last_sync'), lastSync);
    }
  }

  @override
  Future<void> clear(String userId) async {
    await init();
    final box = _boxForWrite;
    for (final section in const [
      'queue',
      'mirror',
      'conflicts',
      'blocked',
      'stop_counts',
      'cursor',
      'last_sync',
    ]) {
      await box.delete(_key(userId, section));
    }
  }
}

/// In-memory store for tests.
class MemorySyncStateStore implements SyncStateStore {
  final Map<String, String> _data = {};

  @override
  Future<SyncPersistedState> load(String userId) async {
    final raw = _data[userId];
    if (raw == null) return SyncPersistedState();
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    return SyncPersistedState(
      queue: [
        for (final m in decoded['queue'] as List) ?SyncMutation.fromJson(m),
      ],
      mirror: _mirrorByKey(decoded['mirror'] as List),
      conflicts: _conflictsByKey(decoded['conflicts'] as List),
      blockedHashes: _blockedHashes(decoded['blocked']),
      stopCounts: _stopCounts(decoded['stop_counts']),
      cursor: _cursor(decoded['cursor']),
      lastSyncAtMs: _lastSync(decoded['last_sync']),
    );
  }

  @override
  Future<void> save(String userId, SyncPersistedState state) async {
    _data[userId] = jsonEncode({
      'queue': [for (final m in state.queue) m.toJson()],
      'mirror': [for (final i in state.mirror.values) i.toJson()],
      'conflicts': [for (final c in state.conflicts.values) c.toJson()],
      'blocked': state.blockedHashes,
      'stop_counts': state.stopCounts,
      'cursor': state.cursor,
      'last_sync': state.lastSyncAtMs,
    });
  }

  @override
  Future<void> clear(String userId) async {
    _data.remove(userId);
  }
}

/// Pull cursor loader (jarum review50 #2): non-num/non-finite
/// and negative finite values degrade to 0 (re-pull from the
/// start is idempotent); huge finite values clamp to 2^53-1
/// before toInt so a corrupt cursor cannot pin sync at
/// int64-max forever. Clamping the num first also avoids
/// relying on double.toInt saturation.
int _cursor(Object? raw) => switch (raw) {
      final num v when v.isFinite => v.clamp(0, 9007199254740991).toInt(),
      _ => 0,
    };

/// Last-sync loader, same class: negative finite is corrupt
/// (degrades to null = never), huge finite clamps to 2^53-1
/// (jarum review51 #2, dipin: masa depan absurd tidak
/// mengunci kesegaran sync), string/bool degrade to null,
/// fractions truncate.
int? _lastSync(Object? raw) => switch (raw) {
      final num v when v.isFinite && v >= 0 =>
        v.clamp(0, 9007199254740991).toInt(),
      _ => null,
    };

Map<String, SyncMirrorItem> _mirrorByKey(List<dynamic> rows) {
  final out = <String, SyncMirrorItem>{};
  for (final raw in rows) {
    final item = SyncMirrorItem.fromJson(raw);
    if (item != null) out[item.key] = item;
  }
  return out;
}

Map<String, SyncConflict> _conflictsByKey(List<dynamic> rows) {
  final out = <String, SyncConflict>{};
  for (final raw in rows) {
    final conflict = SyncConflict.fromJson(raw);
    if (conflict != null) out[conflict.key] = conflict;
  }
  return out;
}

Map<String, String> _blockedHashes(Object? raw) {
  final Object? decoded;
  if (raw is String) {
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return {};
    }
  } else {
    decoded = raw;
  }
  if (decoded is! Map) return {};
  return {
    for (final entry in decoded.entries)
      if (entry.value is String) '${entry.key}': entry.value as String,
  };
}

/// Bounded loader for persisted stop counts (jarum review46
/// #2): engine keys come from a closed error-code set, but
/// persisted JSON may be corrupt or written by a newer build
/// (downgrade), so entry count, key length, and count value
/// are capped instead of trusted. A corrupt section degrades
/// to empty counts; the queue and other sections are read
/// independently and survive.
Map<String, int> _stopCounts(Object? raw) {
  final Object? decoded;
  if (raw is String) {
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return {};
    }
  } else {
    decoded = raw;
  }
  if (decoded is! Map) return {};
  // Jarum review47 #2: keep the highest counts, not the
  // first 16 in map order — foreign low-count keys must not
  // evict an escalated legit code. If a future build ever
  // has >16 legit codes, the lowest counts drop (they are
  // the least escalated) instead of arbitrary ones.
  // Non-positive counts are corrupt and dropped. Duplicate
  // JSON keys resolve last-wins in jsonDecode; no case
  // normalisation (engine codes are a closed lowercase set).
  // Jarum review48 #2: no scan cap — a foreign-key flood
  // past any cap would evict a legit code behind it before
  // selection ran. The map is already decoded in memory, so
  // one linear pass keeping only the best 16 (count desc,
  // key asc on ties) is bounded work per entry and the
  // result never depends on iteration order. A foreign key
  // with a corrupt huge count is indistinguishable from an
  // escalated legit code: it clamps to 1,000,000 and takes
  // the lowest legit slot (pinned in tests); the cost is
  // only that code's escalation restarting. The same holds
  // for >16 foreign keys with legitimately high counts
  // (jarum review49 #2, pinned). Raw non-num entries
  // (string/bool) and non-finite doubles (NaN/Infinity,
  // which would throw in toInt) are dropped; fractions
  // truncate, 0.5 clamps to 1. Work is O(n) in decoded
  // entries with O(16) extra memory; n is bounded by the
  // already-decoded persisted map itself, so no scan cap
  // is reintroduced (that would re-open the flood hole).
  int compare(MapEntry<String, int> a, MapEntry<String, int> b) {
    final byCount = b.value.compareTo(a.value);
    return byCount != 0 ? byCount : a.key.compareTo(b.key);
  }

  final best = <MapEntry<String, int>>[];
  for (final entry in decoded.entries) {
    // Jarum review50 #2: keys are trimmed before every check
    // — whitespace-only keys are corrupt and dropped, padded
    // keys normalise to the engine code they name, and
    // duplicates after trim keep the max count (dedupe inside
    // the bounded best-16 list, so extra memory stays O(16);
    // an evicted key can only re-enter with a higher count).
    // Numeric strings are non-num and dropped on both the raw
    // box and JSON paths. Huge finite doubles (>2^53, 1e300)
    // clamp as num before toInt, never relying on saturation.
    // Jarum review51 #2: trim Dart membuang NBSP/BOM/
    // spasi Unicode lain, tetapi BUKAN zero-width
    // (U+200B-U+200D, U+2060) maupun soft-hyphen (U+00AD)
    // — kunci nyaris-sama lolos dedupe dan tidak pernah
    // cocok dengan kode mesin. Karakter tak terlihat itu
    // dibuang di mana pun dalam kunci sebelum trim/cap.
    // Jarum review52 #2: keluarga format tak terlihat
    // lain sama kelasnya — U+180E, U+034F, bidi
    // U+202A-U+202E, isolat U+2066-U+2069, variation
    // selector U+FE00-U+FE0F, mark U+200E/U+200F/U+061C
    // — ikut dibuang; JSON duplikat sesudah normalisasi
    // ini dedupe maks-menang sama jalur Hive mentah
    // (bukan terakhir-menang jsonDecode, yang hanya
    // berlaku kunci duplikat persis). Kapital TIDAK
    // dilipat: kunci beda kapital disengaja terpisah.
    // Jarum review53 #2: filler Hangul U+115F/U+1160/
    // U+3164/U+FFA0, U+17B4/U+17B5, U+206A-U+206F,
    // U+FFF0-U+FFF9, tag U+E0001/U+E0020-U+E007F dan VS
    // suplemen U+E0100-U+E01EF (pasangan surrogate
    // DB40 DC01/DC20-DC7F/DD00-DDEF) sama kelasnya, ikut
    // dibuang. Fullwidth/underscore fullwidth TIDAK
    // di-NFKC: disengaja terpisah seperti kapital (kode
    // mesin himpunan tertutup ASCII huruf kecil). Cap 64
    // diukur sesudah buang format; duplikat ternormalisasi
    // dedupe di daftar best-16, tidak memakan slot ekstra.
    // Jarum review54 #2: matematik/circled sama seperti
    // fullwidth/kapital — DISENGAJA terpisah, tanpa NFKC
    // (dinyatakan kode+test). U+FFFC + combining mark
    // (U+0300-036F/1AB0-1AFF/1DC0-1DFF/20D0-20FF/
    // FE20-FE2F) ikut dibuang; lone surrogate JSON dibuang
    // sesudahnya. Kunci mentah >512 code unit dibuang
    // SEBELUM normalisasi (cap byte membatasi kerja regex
    // payload format raksasa; 64 terlihat + 100 format
    // tetap hidup). Jarum review55 #2: tepi persis 512
    // hidup, 513 dibuang, kunci sah-terlihat >512 mentah
    // karena format dibuang eksplisit (dipin test).
    // Superscript/modifier + enclosed-supplement sama
    // seperti matematik/circled: DISENGAJA terpisah tanpa
    // NFKC. U+FFFD terlihat bukan format: terpisah, tidak
    // digabung ke kode mesin (fail-closed korup encoding).
    // Jarum review56 #2: tepi surrogate/combining di cap
    // dipin dua jalur — lone high surrogate unit ke-512
    // dibuang normalisasi (kunci sah hidup), unit ke-513
    // membuang seluruh kunci; combining sama; pasangan
    // utuh di dalam cap tetap terpisah tanpa NFKC.
    final rawKey = '${entry.key}';
    if (rawKey.length > 512) continue;
    var key = rawKey
        .replaceAll(
            RegExp('[\u200b-\u200d\u2060\u00ad\ufeff\u180e\u034f'
                '\u202a-\u202e\u2066-\u206f\ufe00-\ufe0f\u200e\u200f'
                '\u061c\u115f\u1160\u3164\uffa0\u17b4\u17b5'
                '\ufff0-\ufff9\ufffc\u0300-\u036f\u1ab0-\u1aff'
                '\u1dc0-\u1dff\u20d0-\u20ff\ufe20-\ufe2f]'
                '|\udb40[\udc01\udc20-\udc7f\udd00-\uddef]'),
            '')
        .trim();
    if (key.codeUnits.any((u) => u >= 0xD800 && u <= 0xDFFF)) {
      final units = <int>[];
      for (var i = 0; i < key.length; i++) {
        final u = key.codeUnitAt(i);
        if (u >= 0xD800 && u <= 0xDBFF) {
          if (i + 1 < key.length) {
            final v = key.codeUnitAt(i + 1);
            if (v >= 0xDC00 && v <= 0xDFFF) {
              units.addAll([u, v]);
              i++;
              continue;
            }
          }
          continue; // high surrogate tak berpasangan
        }
        if (u >= 0xDC00 && u <= 0xDFFF) continue;
        units.add(u);
      }
      key = String.fromCharCodes(units).trim();
    }
    final value = entry.value;
    if (key.isEmpty || key.length > 64) continue;
    if (value is! num || !value.isFinite || value <= 0) continue;
    final candidate = MapEntry(key, value.clamp(1, 1000000).toInt());
    final existing = best.indexWhere((e) => e.key == key);
    if (existing >= 0) {
      if (best[existing].value >= candidate.value) continue;
      best.removeAt(existing);
    }
    if (best.length < 16 || compare(candidate, best.last) < 0) {
      var i = best.length;
      while (i > 0 && compare(candidate, best[i - 1]) < 0) {
        i--;
      }
      best.insert(i, candidate);
      if (best.length > 16) best.removeLast();
    }
  }
  return {for (final e in best) e.key: e.value};
}
