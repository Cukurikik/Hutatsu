import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';

import '../sync/sync_engine.dart';
import '../sync/sync_rows.dart';
import '../sync/sync_types.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// How a series group picks its grid cover.
enum SeriesCoverMode { auto, entry, custom }

SeriesCoverMode _coverModeFromString(Object? raw) {
  switch (raw) {
    case 'entry':
      return SeriesCoverMode.entry;
    case 'custom':
      return SeriesCoverMode.custom;
    default:
      return SeriesCoverMode.auto;
  }
}

/// A user-made group of My List titles ("Fate" seasons 1-5 as one card).
/// Membership is exclusive: a title key lives in at most one group — see
/// [SeriesGroupStore.addMember].
class SeriesGroup {
  const SeriesGroup({
    required this.id,
    required this.title,
    required this.position,
    this.memberKeys = const [],
    this.coverMode = SeriesCoverMode.auto,
    this.coverMemberKey,
  });

  final EntityId id;
  final String title;
  final int position;

  /// Title keys (`sourceId::id`) in hand-set order.
  final List<String> memberKeys;

  final SeriesCoverMode coverMode;

  /// Set only when [coverMode] is [SeriesCoverMode.entry].
  final String? coverMemberKey;

  Map<String, dynamic> toMap() => {
    'id': id,
    'title': title,
    'position': position,
    'member_keys': memberKeys,
    'cover_mode': coverMode.name,
    'cover_member_key': coverMemberKey,
  };

  static SeriesGroup? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final title = raw['title'];
    if (id is! String || title is! String || id.isEmpty || title.isEmpty) {
      return null;
    }
    final members = raw['member_keys'];
    // Junk position/cover (corrupt box row or cloud payload)
    // must fail closed, never crash all()/pull with a cast
    // TypeError: non-num position sorts as 0, non-String
    // cover means no pinned cover. Valid values round-trip.
    final position = raw['position'];
    final cover = raw['cover_member_key'];
    return SeriesGroup(
      id: EntityId(id),
      title: title,
      position: position is num ? position.toInt() : 0,
      memberKeys: members is List
          ? members.whereType<String>().toList()
          : const [],
      coverMode: _coverModeFromString(raw['cover_mode']),
      coverMemberKey: cover is String ? cover : null,
    );
  }
}

/// Random v4 UUID. Hand-rolled to avoid pulling in a package for one string
/// (same technique as other local-id generators in this codebase).
String _uuidV4() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  String hex(int i, int j) =>
      b.sublist(i, j).map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

/// Transport seam over the `series_groups` sync collection
/// (Cloudflare C5). Thin on purpose — the store owns the logic,
/// this owns the wire.
class SeriesGroupRemote {
  SeriesGroupRemote({SyncEngine? engine}) : _engine = engine;

  final SyncEngine? _engine;
  SyncEngine get _sync => requireSyncEngine(_engine);

  Future<List<Map<String, dynamic>>> groupsFor(String uid) async {
    final engine = _sync;
    await syncOrThrow(engine);
    return [
      for (final item in await engine.effectiveItems('series_groups'))
        if (!item.deleted && item.payload != null) item.payload!,
    ];
  }

  Future<void> upsertGroup(Map<String, dynamic> row) async {
    await _sync.enqueueUpsert(
      collection: 'series_groups',
      itemId: syncItemId(['${row['id']}']),
      payload: row,
    );
  }

  Future<void> deleteGroup(String uid, EntityId id) async {
    await _sync.enqueueDelete(
      collection: 'series_groups',
      itemId: syncItemId(['$id']),
    );
  }
}

/// The user's series groups for My List. The local box is the read source and
/// every write bumps [revision]; cloud sync is best-effort on top. Mirrors
/// every write persists locally first, cloud sync is best-effort on top.
class SeriesGroupStore {
  SeriesGroupStore({
    SeriesGroupRemote? remote,
    String? Function()? currentUserId,
  }) : _remote = remote,
       _currentUserId = currentUserId;

  final SeriesGroupRemote? _remote;
  final String? Function()? _currentUserId;

  String? get _uid => _currentUserId?.call();

  void _push(Future<void> Function(SeriesGroupRemote r, String uid) op) {
    final r = _remote, uid = _uid;
    if (r == null || uid == null) return;
    () async {
      try {
        await op(r, uid);
      } catch (e) {
        ErrorReporting.debug('[series_groups] cloud push failed: $e');
      }
    }();
  }

  void _pushGroup(SeriesGroup g) =>
      _push((r, uid) => r.upsertGroup(_rowFor(uid, g)));

  static Map<String, dynamic> _rowFor(String uid, SeriesGroup g) => {
    'id': g.id,
    'user_key': uid,
    'title': g.title,
    'position': g.position,
    'member_keys': g.memberKeys,
    'cover_mode': g.coverMode.name,
    'cover_member_key': g.coverMemberKey,
  };

  static const String boxName = 'my_list_series_groups';
  static const String _groupsKey = '__series_groups__';

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
  }

  // Null when closed (reads never reopen) or when the open box is
  // foreign-typed: a plain Hive.box would throw HiveError there, and
  // My List / series screens reading all()/groupOf() synchronously
  // during build must fail closed to no groups instead of crashing.
  WhitelistedBox? get _box {
    return WhitelistedBox.openOrNull(boxName);
  }

  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  List<SeriesGroup> all() {
    final raw = _box?.get(_groupsKey);
    if (raw is! List) return const [];
    final out = stableSorted(
      raw.map(SeriesGroup.fromMap).whereType<SeriesGroup>().toList(),
      (a, b) {
        final p = a.position.compareTo(b.position);
        if (p != 0) return p;
        final t = a.title.toLowerCase().compareTo(b.title.toLowerCase());
        return t != 0 ? t : a.id.compareTo(b.id);
      },
    );
    return out;
  }

  // False when the box is closed or foreign-typed: zero-write, so a
  // foreign box stays untouched and callers must not claim success.
  Future<bool> _writeAll(List<SeriesGroup> groups) async {
    final box = _box;
    if (box == null) return false;
    await box.put(_groupsKey, [for (final g in groups) g.toMap()]);
    revision.value++;
    return true;
  }

  SeriesGroup? _byId(List<SeriesGroup> groups, EntityId id) {
    for (final g in groups) {
      if (g.id == id) return g;
    }
    return null;
  }

  /// The group containing [key], or null when it's not grouped.
  SeriesGroup? groupOf(String key) {
    for (final g in all()) {
      if (g.memberKeys.contains(key)) return g;
    }
    return null;
  }

  Future<SeriesGroup?> create(String title) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return null;
    final groups = all();
    final group = SeriesGroup(
      id: EntityId(_uuidV4()),
      title: trimmed,
      position: groups.isEmpty ? 0 : groups.last.position + 1,
    );
    if (!await _writeAll([...groups, group])) return null;
    _pushGroup(group);
    return group;
  }

  Future<bool> rename(EntityId id, String title) async {
    final trimmed = title.trim();
    if (trimmed.isEmpty) return false;
    final groups = all();
    final existing = _byId(groups, id);
    if (existing == null) return false;
    final renamed = SeriesGroup(
      id: existing.id,
      title: trimmed,
      position: existing.position,
      memberKeys: existing.memberKeys,
      coverMode: existing.coverMode,
      coverMemberKey: existing.coverMemberKey,
    );
    await _writeAll([
      for (final g in groups)
        if (g.id == id) renamed else g,
    ]);
    _pushGroup(renamed);
    return true;
  }

  /// Removes the group. Titles are untouched — deleting a group loses the
  /// grouping, never anything from My List.
  Future<void> delete(EntityId id) async {
    final groups = all();
    if (_byId(groups, id) == null) return;
    await _writeAll(groups.where((g) => g.id != id).toList());
    _push((r, uid) => r.deleteGroup(uid, id));
  }

  /// Adds [key] to [groupId], first removing it from whichever other group
  /// holds it (membership is exclusive). Dup-into-same-group is a no-op.
  Future<void> addMember(GroupId groupId, String key) async {
    var groups = all();
    final target = _byId(groups, EntityId(groupId));
    if (target == null) return;
    if (target.memberKeys.contains(key)) return;

    final stripped = <SeriesGroup>[];
    groups = [
      for (final g in groups)
        if (g.id != EntityId(groupId) && g.memberKeys.contains(key))
          _withoutMember(g, key, into: stripped)
        else
          g,
    ];

    final updatedTarget = _byId(groups, EntityId(groupId))!;
    final withMember = SeriesGroup(
      id: updatedTarget.id,
      title: updatedTarget.title,
      position: updatedTarget.position,
      memberKeys: [...updatedTarget.memberKeys, key],
      coverMode: updatedTarget.coverMode,
      coverMemberKey: updatedTarget.coverMemberKey,
    );
    final result = [
      for (final g in groups)
        if (g.id == EntityId(groupId)) withMember else g,
    ];
    await _writeAll(result);
    _pushGroup(withMember);
    for (final g in stripped) {
      _pushGroup(g);
    }
  }

  SeriesGroup _withoutMember(
    SeriesGroup g,
    String key, {
    required List<SeriesGroup> into,
  }) {
    final updated = SeriesGroup(
      id: g.id,
      title: g.title,
      position: g.position,
      memberKeys: g.memberKeys.where((m) => m != key).toList(),
      coverMode: g.coverMode,
      coverMemberKey: g.coverMemberKey == key ? null : g.coverMemberKey,
    );
    into.add(updated);
    return updated;
  }

  Future<void> removeMember(GroupId groupId, String key) async {
    final groups = all();
    final group = _byId(groups, EntityId(groupId));
    if (group == null || !group.memberKeys.contains(key)) return;
    final updated = SeriesGroup(
      id: group.id,
      title: group.title,
      position: group.position,
      memberKeys: group.memberKeys.where((m) => m != key).toList(),
      coverMode: group.coverMode,
      coverMemberKey: group.coverMemberKey == key ? null : group.coverMemberKey,
    );
    await _writeAll([
      for (final g in groups)
        if (g.id == EntityId(groupId)) updated else g,
    ]);
    _pushGroup(updated);
  }

  Future<void> moveMember(GroupId groupId, String key, int toIndex) async {
    final groups = all();
    final group = _byId(groups, EntityId(groupId));
    if (group == null || !group.memberKeys.contains(key)) return;
    final members = group.memberKeys.where((m) => m != key).toList();
    members.insert(toIndex.clamp(0, members.length), key);
    final updated = SeriesGroup(
      id: group.id,
      title: group.title,
      position: group.position,
      memberKeys: members,
      coverMode: group.coverMode,
      coverMemberKey: group.coverMemberKey,
    );
    await _writeAll([
      for (final g in groups)
        if (g.id == EntityId(groupId)) updated else g,
    ]);
    _pushGroup(updated);
  }

  Future<void> setCoverAuto(GroupId groupId) async {
    final groups = all();
    final group = _byId(groups, EntityId(groupId));
    if (group == null) return;
    final updated = SeriesGroup(
      id: group.id,
      title: group.title,
      position: group.position,
      memberKeys: group.memberKeys,
      coverMode: SeriesCoverMode.auto,
    );
    await _writeAll([
      for (final g in groups)
        if (g.id == EntityId(groupId)) updated else g,
    ]);
    _pushGroup(updated);
  }

  Future<void> setCoverEntry(GroupId groupId, String key) async {
    final groups = all();
    final group = _byId(groups, EntityId(groupId));
    if (group == null || !group.memberKeys.contains(key)) return;
    final updated = SeriesGroup(
      id: group.id,
      title: group.title,
      position: group.position,
      memberKeys: group.memberKeys,
      coverMode: SeriesCoverMode.entry,
      coverMemberKey: key,
    );
    await _writeAll([
      for (final g in groups)
        if (g.id == EntityId(groupId)) updated else g,
    ]);
    _pushGroup(updated);
  }

  /// Drops [key] from whichever group holds it. A group left at 0 members is
  /// deleted outright; one left at 1+ members stays as-is (the user grouped
  /// it on purpose).
  Future<void> purgeTitle(String key) async {
    final groups = all();
    final holder = groups.where((g) => g.memberKeys.contains(key));
    if (holder.isEmpty) return;
    final group = holder.first;
    final remaining = group.memberKeys.where((m) => m != key).toList();
    if (remaining.isEmpty) {
      await delete(group.id);
      return;
    }
    final updated = SeriesGroup(
      id: group.id,
      title: group.title,
      position: group.position,
      memberKeys: remaining,
      coverMode: group.coverMode,
      coverMemberKey: group.coverMemberKey == key ? null : group.coverMemberKey,
    );
    await _writeAll([
      for (final g in groups)
        if (g.id == group.id) updated else g,
    ]);
    _pushGroup(updated);
  }

  // ── cloud ───────────────────────────────────────────────────────────────

  static const String syncMetaBox = 'library_sync_meta';
  static const String _lastPullKey = 'series_groups_last_pull';

  // Null when closed (never reopened here) or foreign-typed:
  // only the heterogeneous dynamic/Object?/Object boxes this
  // shared meta store can legitimately hold are whitelisted.
  // A plain Hive.box call would throw HiveError on a foreign
  // box and crash seed/pull-stale/clearLocal instead of
  // failing closed (seed incomplete, no pull, inert clear).
  Box? get _metaBox {
    if (!Hive.isBoxOpen(syncMetaBox)) return null;
    try {
      return Hive.box<dynamic>(syncMetaBox);
    } on HiveError {
      // fall through to the other whitelisted types
    }
    try {
      return Hive.box<Object?>(syncMetaBox);
    } on HiveError {
      // fall through
    }
    try {
      return Hive.box<Object>(syncMetaBox);
    } on HiveError {
      return null;
    }
  }

  Future<void> pushAll() async {
    final r = _remote, uid = _uid;
    if (r == null || uid == null) return;
    for (final g in all()) {
      try {
        await r.upsertGroup(_rowFor(uid, g));
      } catch (e) {
        ErrorReporting.debug('[series_groups] cloud push failed: $e');
      }
    }
  }

  /// One-time-per-account C5 seed, mirroring
  /// CategoryStore.seedCloudIfNeeded: absent-only push of local
  /// groups before the first replacing pull, so an empty C5 cloud
  /// cannot wipe them. False = seed incomplete, do not pull.
  Future<bool> seedCloudIfNeeded() async {
    final r = _remote, uid = _uid;
    if (r == null || uid == null) return false;
    if (!Hive.isBoxOpen(syncMetaBox)) {
      await openBoxSafely(syncMetaBox);
    }
    // Meta foreign-typed: seed tetap jalan, flag write inert
    // (semantik plum siklus212), box asing zero-write.
    final flag = 'series_groups_seeded_c5_$uid';
    if (_metaGetOrNull(flag) == true) return true;
    try {
      final cloudIds = {
        for (final row in await r.groupsFor(uid)) '${row['id']}',
      };
      for (final g in all()) {
        if (cloudIds.contains(g.id)) continue;
        await r.upsertGroup(_rowFor(uid, g));
      }
    } catch (e) {
      ErrorReporting.debug(
        'cloud seed failed: $e',
        context: 'series_groups',
      );
      return false;
    }
    await _metaPutOrFalse(flag, true);
    return true;
  }

  Future<void> pullFromCloud() async {
    final r = _remote, uid = _uid;
    if (r == null || uid == null) return;
    if (!await seedCloudIfNeeded()) return;
    final List<Map<String, dynamic>> rows;
    try {
      rows = await r.groupsFor(uid);
    } catch (e) {
      ErrorReporting.debug('[series_groups] cloud pull failed: $e');
      return;
    }
    final groups = <SeriesGroup>[];
    for (final row in rows) {
      final g = SeriesGroup.fromMap(row);
      if (g != null) groups.add(g);
    }
    await _writeAll(groups);
    await _metaBox?.put(
      _lastPullKey,
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  Future<void> pullFromCloudIfStale({
    Duration maxAge = const Duration(hours: 12),
  }) async {
    if (_remote == null || _uid == null) return;
    final meta = _metaBox;
    if (meta != null) {
      final rawLast = meta.get(_lastPullKey);
      final last = rawLast is int ? rawLast : null;
      if (last != null) {
        final age = DateTime.now().millisecondsSinceEpoch - last;
        if (age >= 0 && age < maxAge.inMilliseconds) return;
      }
    }
    await pullFromCloud();
  }

  /// Drop the local cache only (on logout) — see [WatchHistory.clearLocal].
  /// The cloud copy is the user's data and MUST survive, so this must never
  /// touch the cloud.
  Future<void> clearLocal() async {
    await _box?.clear();
    await _metaBox?.delete(_lastPullKey);
    revision.value++;
  }
  /// Adapter fail-closed box meta bersama [syncMetaBox]: tipe asing
  /// atau tertutup tidak boleh throw; baca null, tulis zero-write.
  /// Whitelist dynamic/Object?/Object saja, box asing utuh.
  Object? _metaGetOrNull(dynamic key) {
    if (!Hive.isBoxOpen(syncMetaBox)) return null;
    for (final open in <Object? Function(dynamic) Function()>[
      () => Hive.box<dynamic>(syncMetaBox).get,
      () => Hive.box<Object?>(syncMetaBox).get,
      () => Hive.box<Object>(syncMetaBox).get,
    ]) {
      try {
        return open()(key);
      } catch (_) {}
    }
    return null;
  }

  Future<bool> _metaPutOrFalse(dynamic key, Object value) async {
    if (!Hive.isBoxOpen(syncMetaBox)) return false;
    for (final open in <Future<void> Function(dynamic, Object) Function()>[
      () => Hive.box<dynamic>(syncMetaBox).put,
      () => Hive.box<Object?>(syncMetaBox).put,
      () => Hive.box<Object>(syncMetaBox).put,
    ]) {
      try {
        await open()(key, value);
        return true;
      } catch (_) {}
    }
    return false;
  }

}
