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
    this.cursor = 0,
    this.lastSyncAtMs,
  }) : queue = queue ?? [],
       mirror = mirror ?? {},
       conflicts = conflicts ?? {},
       blockedHashes = blockedHashes ?? {};

  final List<SyncMutation> queue;
  final Map<String, SyncMirrorItem> mirror;
  final Map<String, SyncConflict> conflicts;

  /// Hashes of edits made while incognito, by item key. An
  /// identical edit retried after incognito ends (store pending
  /// queues do exactly that) is still refused: incognito work must
  /// never sync. A genuinely new edit to the item clears the entry.
  final Map<String, String> blockedHashes;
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
  static const String boxName = 'cloud_sync_v1';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  Box get _box => Hive.box(boxName);

  String _key(String userId, String section) => '$userId:$section';

  @override
  Future<SyncPersistedState> load(String userId) async {
    await init();
    List<dynamic> listSection(String section) {
      final raw = _box.get(_key(userId, section));
      if (raw is! String) return const [];
      try {
        final decoded = jsonDecode(raw);
        return decoded is List ? decoded : const [];
      } catch (_) {
        return const [];
      }
    }

    final cursorRaw = _box.get(_key(userId, 'cursor'));
    return SyncPersistedState(
      queue: [
        for (final raw in listSection('queue')) ?SyncMutation.fromJson(raw),
      ],
      mirror: _mirrorByKey(listSection('mirror')),
      conflicts: _conflictsByKey(listSection('conflicts')),
      blockedHashes: _blockedHashes(_box.get(_key(userId, 'blocked'))),
      cursor: cursorRaw is num ? cursorRaw.toInt() : 0,
      lastSyncAtMs: switch (_box.get(_key(userId, 'last_sync'))) {
        final num v => v.toInt(),
        _ => null,
      },
    );
  }

  @override
  Future<void> save(String userId, SyncPersistedState state) async {
    await init();
    // Queue first: if the process dies mid-save, a queued mutation
    // surviving without its mirror update replays idempotently,
    // while the reverse could lose the only copy of a local edit.
    await _box.put(
      _key(userId, 'queue'),
      jsonEncode([for (final m in state.queue) m.toJson()]),
    );
    await _box.put(
      _key(userId, 'conflicts'),
      jsonEncode([for (final c in state.conflicts.values) c.toJson()]),
    );
    await _box.put(
      _key(userId, 'mirror'),
      jsonEncode([for (final i in state.mirror.values) i.toJson()]),
    );
    await _box.put(
      _key(userId, 'blocked'),
      jsonEncode(state.blockedHashes),
    );
    await _box.put(_key(userId, 'cursor'), state.cursor);
    final lastSync = state.lastSyncAtMs;
    if (lastSync == null) {
      await _box.delete(_key(userId, 'last_sync'));
    } else {
      await _box.put(_key(userId, 'last_sync'), lastSync);
    }
  }

  @override
  Future<void> clear(String userId) async {
    await init();
    for (final section in const [
      'queue',
      'mirror',
      'conflicts',
      'blocked',
      'cursor',
      'last_sync',
    ]) {
      await _box.delete(_key(userId, section));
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
      cursor: (decoded['cursor'] as num).toInt(),
      lastSyncAtMs: (decoded['last_sync'] as num?)?.toInt(),
    );
  }

  @override
  Future<void> save(String userId, SyncPersistedState state) async {
    _data[userId] = jsonEncode({
      'queue': [for (final m in state.queue) m.toJson()],
      'mirror': [for (final i in state.mirror.values) i.toJson()],
      'conflicts': [for (final c in state.conflicts.values) c.toJson()],
      'blocked': state.blockedHashes,
      'cursor': state.cursor,
      'last_sync': state.lastSyncAtMs,
    });
  }

  @override
  Future<void> clear(String userId) async {
    _data.remove(userId);
  }
}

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
