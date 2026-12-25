import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/hive/hive_key.dart';

import '../models/media_item.dart';
import '../profiles/profile_scope.dart';
import '../sync/sync_engine.dart';
import '../sync/sync_rows.dart';
import '../sync/sync_types.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/reconcile_order.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';

/// One user-made category ("Persona", "Gym"). [id] is stable and never shown —
/// renaming changes [name] only, so assignments survive a rename.
class ListCategory {
  const ListCategory({
    required this.id,
    required this.name,
    required this.position,
    this.kind,
  });

  final EntityId id;
  final String name;
  final int position;

  /// Which mode this was made in ([ContentMode.name]), or null for the ones
  /// created before categories remembered. A kind means the category belongs
  /// to that mode alone; null keeps the old behaviour, where an empty category
  /// showed everywhere — those already exist on people's devices and quietly
  /// moving them into one mode would look like they had been deleted from the
  /// other two.
  ///
  /// Device-local on purpose: the cloud table has no such column, and sending
  /// one it does not know would fail the upsert and take category creation
  /// down with it.
  final String? kind;

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'position': position,
    if (kind != null) 'kind': kind,
  };

  static ListCategory? fromMap(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final name = raw['name'];
    if (id is! String || name is! String || id.isEmpty || name.isEmpty) {
      return null;
    }
    final kind = raw['kind'];
    return ListCategory(
      id: EntityId(id),
      name: name,
      position: (raw['position'] as num?)?.toInt() ?? 0,
      kind: kind is String && kind.isNotEmpty ? kind : null,
    );
  }
}

/// Random v4 UUID. Hand-rolled to avoid pulling in a package for one string.
String _uuidV4() {
  final r = Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40; // version 4
  b[8] = (b[8] & 0x3f) | 0x80; // variant 1
  String hex(int i, int j) =>
      b.sublist(i, j).map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
}

/// Reads and writes the two cloud tables that back categories. Thin on
/// purpose — the store owns the logic, this owns the wire.
/// Transport seam over the `categories` sync collection
/// (Cloudflare C5). Categories and title assignments share the
/// collection, distinguished by item-id prefix and a `_kind`
/// payload field; profile scope rides in the payload as before.
class CategoryRemote {
  CategoryRemote({SyncEngine? engine}) : _engine = engine;

  final SyncEngine? _engine;
  SyncEngine get _sync => requireSyncEngine(_engine);

  static String _categoryItemId(String? profileId, Object? id) =>
      syncItemId(['cat', profileId ?? '', '$id']);

  static String _assignmentItemId(
    String? profileId,
    Object? sourceId,
    Object? itemId,
    Object? categoryId,
  ) => syncItemId([
    'assign',
    profileId ?? '',
    '$sourceId',
    '$itemId',
    '$categoryId',
  ]);

  Future<List<Map<String, dynamic>>> categoriesFor(
    String uid, {
    ProfileId? profileId,
  }) async {
    final engine = _sync;
    await syncOrThrow(engine);
    return [
      for (final item in await engine.effectiveItems('categories'))
        if (!item.deleted &&
            item.payload != null &&
            item.payload!['_kind'] == 'category' &&
            syncRowInProfile(item.payload!, profileId))
          item.payload!,
    ];
  }

  Future<List<Map<String, dynamic>>> assignmentsFor(
    String uid, {
    ProfileId? profileId,
  }) async {
    final engine = _sync;
    await syncOrThrow(engine);
    return [
      for (final item in await engine.effectiveItems('categories'))
        if (!item.deleted &&
            item.payload != null &&
            item.payload!['_kind'] == 'assignment' &&
            syncRowInProfile(item.payload!, profileId))
          item.payload!,
    ];
  }

  Future<void> upsertCategory(Map<String, dynamic> row) async {
    await _sync.enqueueUpsert(
      collection: 'categories',
      itemId: _categoryItemId(row['profile_id'] as String?, row['id']),
      payload: {...row, '_kind': 'category'},
    );
  }

  Future<void> deleteCategory(
    String uid,
    EntityId id, {
    ProfileId? profileId,
  }) async {
    await _sync.enqueueDelete(
      collection: 'categories',
      itemId: _categoryItemId(profileId, id),
    );
  }

  Future<void> addAssignment(Map<String, dynamic> row) async {
    await _sync.enqueueUpsert(
      collection: 'categories',
      itemId: _assignmentItemId(
        row['profile_id'] as String?,
        row['source_id'],
        row['item_id'],
        row['category_id'],
      ),
      payload: {...row, '_kind': 'assignment'},
    );
  }

  Future<void> removeAssignment(
    String uid,
    SourceId sourceId,
    ItemId itemId,
    CategoryId categoryId, {
    ProfileId? profileId,
  }) async {
    await _sync.enqueueDelete(
      collection: 'categories',
      itemId: _assignmentItemId(profileId, sourceId, itemId, categoryId),
    );
  }
}

/// The user's own categories for My List, and which titles are in them.
///
/// A SEPARATE box from [MyListStore] for the same reason [ListStatusStore] is
/// one: the list box is cleared and repopulated by a cloud pull, and a category
/// must not be collateral damage. Nothing here writes to the saved list — a
/// category is a label beside a title, never a change to it.
///
/// A title can be in several categories at once, so assignments are a set per
/// title rather than a single value. Trackers never see any of this.
class CategoryStore {
  CategoryStore({
    CategoryRemote? remote,
    String? Function()? currentUserId,
    String? Function()? currentProfileId,
    String backendNamespace = '',
  }) : _remote = remote,
       _currentUserId = currentUserId,
       _currentProfileId = currentProfileId,
       _backendNamespace = backendNamespace;

  /// Null when the app runs without Supabase (tests) — everything still works,
  /// it just stays on the device.
  final CategoryRemote? _remote;
  final String? Function()? _currentUserId;
  final String? Function()? _currentProfileId;
  final String _backendNamespace;
  ProfileId get _profileId => ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);

  /// Scope of the current category reads, including derived UI caches.
  ProfileId get profileId => _profileId;
  ProfileId? _remoteProfileId(EntityId id) => ProfileId.fromNullable(id == EntityId(kDefaultProfileId) ? null : id);

  static const String boxName = 'list_categories';
  static const String _catsKey = '__categories__';
  String _categoriesKey([ProfileId? profileId]) =>
      profileScopedKey(profileId ?? _profileId, _catsKey);
  String _metaKey([ProfileId? profileId]) => profileScopedKey(
    profileId ?? _profileId,
    _backendNamespace.isEmpty
        ? _syncMetaKey
        : '${_syncMetaKey}_$_backendNamespace',
  );

  /// Shared with [MyListStore] / [WatchHistory] — last successful cloud-pull
  /// timestamps, kept out of [boxName] so they never appear in assignment
  /// iteration.
  static const String syncMetaBox = 'library_sync_meta';
  static const String _syncMetaKey = 'categories_lastPullMs';

  /// The signed-in user, or null when logged out / not wired up.
  String? get _uid => _currentUserId?.call();

  /// Cloud writes are best-effort and never block the UI: the local box is the
  /// read source, so a failed push just means this change syncs on the next
  /// pull rather than the user seeing an error for something that worked.
  void _push(Future<void> Function(CategoryRemote r, String uid) op) {
    final r = _remote, uid = _uid;
    if (r == null || uid == null) return;
    () async {
      try {
        await op(r, uid);
      } catch (e) {
        ErrorReporting.debug('[categories] cloud push failed: $e');
      }
    }();
  }

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) await openBoxSafely(boxName);
    if (!Hive.isBoxOpen(syncMetaBox)) await openBoxSafely(syncMetaBox);
  }

  // Null when closed (reads never reopen) or foreign-typed: plain
  // Hive.box throws HiveError there, and My List / picker screens
  // reading all() in build must fail closed, not crash.
  WhitelistedBox? get _box {
    return WhitelistedBox.openOrNull(boxName);
  }

  /// Bumped on every change so My List rebuilds.

  /// Adapter fail-closed box meta bersama [syncMetaBox]: tipe asing
  /// atau tertutup tidak boleh throw; baca null/kosong, tulis
  /// zero-write. Whitelist dynamic/Object?/Object saja, box asing utuh.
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




  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Same key shape as [ListStatusStore] so the two line up per title.
  String keyOf(MediaItem m) =>
      profileScopedKey(_profileId, hiveKey('${m.sourceId}::${m.id}'));

  // ── the categories themselves ────────────────────────────────────────────

  /// In display order. Ties fall back to name so the order is never arbitrary.
  List<ListCategory> all() => _allFor(_profileId);

  List<ListCategory> _allFor(ProfileId profileId) {
    final raw = _box?.get(_categoriesKey(profileId));
    if (raw is! List) return const [];
    final out = stableSorted(
      raw.map(ListCategory.fromMap).whereType<ListCategory>().toList(),
      (a, b) {
        final p = a.position.compareTo(b.position);
        if (p != 0) return p;
        final n = a.name.toLowerCase().compareTo(b.name.toLowerCase());
        return n != 0 ? n : a.id.compareTo(b.id);
      },
    );
    return out;
  }

  // False when closed/foreign-typed: zero-write, foreign box
  // untouched, callers must not claim success or push cloud.
  Future<bool> _writeAll(List<ListCategory> cats, [ProfileId? profileId]) async {
    final box = _box;
    if (box == null) return false;
    await box.put(_categoriesKey(profileId), [
      for (final c in cats) c.toMap(),
    ]);
    revision.value++;
    return true;
  }

  /// Creates a category and returns it, or null when [name] is blank or already
  /// taken (compared case-insensitively — two categories called "gym" and "Gym"
  /// would be indistinguishable on screen).
  Future<ListCategory?> create(String name, {String? kind}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return null;
    final profileId = _profileId;
    final cats = _allFor(profileId);
    if (cats.any((c) => c.name.toLowerCase() == trimmed.toLowerCase())) {
      return null;
    }
    final cat = ListCategory(
      // A real UUID, because the cloud column is one — an id shaped any other
      // way would need a mapping table to sync.
      id: EntityId(_uuidV4()),
      name: trimmed,
      position: cats.isEmpty ? 0 : cats.last.position + 1,
      kind: kind,
    );
    if (!await _writeAll([...cats, cat], profileId)) return null;
    _push(
      (r, uid) => r.upsertCategory({
        'id': cat.id,
        'user_key': uid,
        if (profileId != kDefaultProfileId) 'profile_id': profileId,
        'name': cat.name,
        'position': cat.position,
      }),
    );
    return cat;
  }

  /// Renames in place. Assignments are keyed by id, so they all survive.
  Future<bool> rename(EntityId id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return false;
    final profileId = _profileId;
    final cats = _allFor(profileId);
    if (cats.any(
      (c) => c.id != id && c.name.toLowerCase() == trimmed.toLowerCase(),
    )) {
      return false;
    }
    if (!cats.any((c) => c.id == id)) return false;
    if (!await _writeAll([
      for (final c in cats)
        if (c.id == id)
          ListCategory(
            id: c.id,
            name: trimmed,
            position: c.position,
            kind: c.kind,
          )
        else
          c,
    ], profileId)) {
      return false;
    }
    _push(
      (r, uid) => r.upsertCategory({
        'id': id,
        'user_key': uid,
        if (profileId != kDefaultProfileId) 'profile_id': profileId,
        'name': trimmed,
        'position': cats.firstWhere((c) => c.id == id).position,
      }),
    );
    return true;
  }

  /// Removes the category and every assignment to it. Titles are untouched —
  /// deleting a category loses the label, never anything from the list.
  Future<void> delete(EntityId id) async {
    final profileId = _profileId;
    if (_box == null) return;
    await _writeAll(
      _allFor(profileId).where((c) => c.id != id).toList(),
      profileId,
    );
    for (final key in (_box?.keys.toList() ?? const [])) {
      if (!profileOwnsKey(key, profileId) || key == _categoriesKey(profileId)) {
        continue;
      }
      final ids = _idsFor(key);
      if (!ids.remove(id)) continue;
      if (ids.isEmpty) {
        await _box?.delete(key);
      } else {
        await _box?.put(key, ids.toList());
      }
    }
    revision.value++;
    // The cloud cascades the assignments itself (foreign key on delete).
    _push(
      (r, uid) =>
          r.deleteCategory(uid, id, profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId)))),
    );
  }

  /// Persists a new order. [orderedIds] is the full list, first to last.
  Future<void> reorder(List<EntityId> orderedIds) async {
    final profileId = _profileId;
    // Named categories in the given order; anything not named keeps
    // its relative display order at the end, so a stale list can
    // never silently drop a category. Stale/duplicate ids collapse;
    // a duplicate category in storage now keeps its FIRST row (the
    // old byId map kept the last, R65). Positions are rewritten
    // 0..n-1 below either way.
    final reconciled = reconcileOrder(
      _allFor(profileId),
      orderedIds,
      (c) => c.id,
    );
    final out = <ListCategory>[
      for (var i = 0; i < reconciled.length; i++)
        ListCategory(
          id: reconciled[i].id,
          name: reconciled[i].name,
          position: i,
          kind: reconciled[i].kind,
        ),
    ];
    if (!await _writeAll(out, profileId)) return;
    for (final c in out) {
      _push(
        (r, uid) => r.upsertCategory({
          'id': c.id,
          'user_key': uid,
          if (profileId != kDefaultProfileId) 'profile_id': profileId,
          'name': c.name,
          'position': c.position,
        }),
      );
    }
  }

  // ── assignments ─────────────────────────────────────────────────────────

  Set<String> _idsFor(String key) {
    final raw = _box?.get(key);
    if (raw is! List) return <String>{};
    return raw.whereType<String>().toSet();
  }

  /// Category ids this title belongs to.
  Set<String> categoriesOf(MediaItem m) => _idsFor(keyOf(m));

  bool isIn(MediaItem m, CategoryId categoryId) =>
      _idsFor(keyOf(m)).contains(categoryId);

  Future<void> setMembership(
    MediaItem m,
    CategoryId categoryId,
    bool member,
  ) async {
    final profileId = _profileId;
    final key = keyOf(m);
    if (_box == null) return;
    final ids = _idsFor(key);
    if (member ? !ids.add(categoryId) : !ids.remove(categoryId)) return;
    if (ids.isEmpty) {
      await _box?.delete(key);
    } else {
      await _box?.put(key, ids.toList());
    }
    revision.value++;
    _push(
      (r, uid) => member
          ? r.addAssignment({
              'user_key': uid,
              if (profileId != kDefaultProfileId) 'profile_id': profileId,
              'source_id': m.sourceId,
              'item_id': m.id,
              'category_id': categoryId,
            })
          : r.removeAssignment(
              uid,
              m.sourceId,
              ItemId(m.id),
              categoryId,
              profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
            ),
    );
  }

  /// Drops every assignment for a title — for when it leaves My List entirely.
  Future<void> clearFor(MediaItem m) async {
    if (_box?.containsKey(keyOf(m)) ?? false) {
      await _box?.delete(keyOf(m));
      revision.value++;
    }
  }

  // ── cloud ───────────────────────────────────────────────────────────────

  /// Replaces the local copy with what the cloud holds.
  ///
  /// The cloud wins because every local change is pushed to it as it happens,
  /// so it's the newer copy by construction. Merging instead would resurrect a
  /// category deleted on another device — the classic two-way-sync trap.
  ///
  /// A pull that fails leaves the device exactly as it was: nothing is cleared
  /// until the read has succeeded.
  /// One-time-per-account C5 seed: push local categories and
  /// assignments the new sync backend has never seen BEFORE the
  /// first (replacing) [pullFromCloud], so an empty cloud cannot
  /// wipe them. Absent-only — a category already in the cloud is
  /// never overwritten. Returns false when the seed could not
  /// complete; the caller must not pull destructively then.
  Future<bool> seedCloudIfNeeded() async {
    final profileId = _profileId;
    final r = _remote, uid = _uid;
    if (r == null || uid == null) return false;
    if (!Hive.isBoxOpen(syncMetaBox)) {
      await openBoxSafely(syncMetaBox);
    }
    final flag = profileScopedKey(
      profileId,
      'categories_seeded_${uid}_${_backendNamespace.isEmpty ? 'c5' : _backendNamespace}',
    );
    if (_metaGetOrNull(flag) == true) return true;
    try {
      final remoteProfile = ProfileId.fromNullable(
        _remoteProfileId(EntityId(profileId)),
      );
      final cloudCats = await r.categoriesFor(uid, profileId: remoteProfile);
      final cloudCatIds = {for (final row in cloudCats) '${row['id']}'};
      for (final cat in _allFor(profileId)) {
        if (cloudCatIds.contains(cat.id)) continue;
        await r.upsertCategory({
          'id': cat.id,
          'user_key': uid,
          if (profileId != kDefaultProfileId) 'profile_id': profileId,
          'name': cat.name,
          'position': cat.position,
        });
      }
      final cloudLinks = await r.assignmentsFor(
        uid,
        profileId: remoteProfile,
      );
      final cloudLinkKeys = {
        for (final row in cloudLinks)
          '${row['source_id']}::${row['item_id']}::${row['category_id']}',
      };
      final prefix = profileId == kDefaultProfileId
          ? ''
          : profileScopePrefix(profileId);
      for (final rawKey in (_box?.keys.toList() ?? const [])) {
        final key = '$rawKey';
        if (!profileOwnsKey(key, profileId) ||
            key == _categoriesKey(profileId)) {
          continue;
        }
        final legacy = key.startsWith(prefix)
            ? key.substring(prefix.length)
            : key;
        // Hashed oversized keys cannot name their title back; they
        // were already unreadable as assignments and are skipped,
        // never guessed.
        if (legacy.startsWith('h:')) continue;
        final split = legacy.indexOf('::');
        if (split <= 0) continue;
        final sourceId = legacy.substring(0, split);
        final itemId = legacy.substring(split + 2);
        final ids = _box?.get(key);
        if (ids is! List) continue;
        for (final id in ids) {
          if (cloudLinkKeys.contains('$sourceId::$itemId::$id')) continue;
          await r.addAssignment({
            'user_key': uid,
            if (profileId != kDefaultProfileId) 'profile_id': profileId,
            'source_id': sourceId,
            'item_id': itemId,
            'category_id': '$id',
          });
        }
      }
    } catch (e) {
      ErrorReporting.debug('cloud seed failed: $e', context: 'categories');
      return false;
    }
    await _metaPutOrFalse(flag, true);
    return true;
  }

  Future<void> pullFromCloud() async {
    final profileId = _profileId;
    final r = _remote, uid = _uid;
    if (r == null || uid == null) return;
    // Never let a first pull against the C5 backend replace local
    // categories before the seed had its chance to push them.
    if (!await seedCloudIfNeeded()) return;
    final List<Map<String, dynamic>> catRows;
    final List<Map<String, dynamic>> linkRows;
    try {
      catRows = await r.categoriesFor(
        uid,
        profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
      );
      linkRows = await r.assignmentsFor(
        uid,
        profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
      );
    } catch (e) {
      ErrorReporting.debug('[categories] cloud pull failed: $e');
      return;
    }

    final localKinds = {for (final c in _allFor(profileId)) c.id: c.kind};
    final cats = <ListCategory>[];
    for (final row in catRows) {
      final id = row['id'], name = row['name'];
      if (id is! String || name is! String) continue;
      cats.add(
        ListCategory(
          id: EntityId(id),
          name: name,
          position: (row['position'] as num?)?.toInt() ?? 0,
          kind: localKinds[id],
        ),
      );
    }

    // Rebuild assignments from scratch, keyed the same way the local box is.
    final byKey = <String, Set<String>>{};
    final knownIds = {for (final c in cats) c.id};
    for (final row in linkRows) {
      final src = row['source_id'], item = row['item_id'];
      final cat = row['category_id'];
      if (src is! String || item is! String || cat is! String) continue;
      // Ignore a link to a category that no longer exists, so a half-deleted
      // row can't create a phantom tab.
      if (!knownIds.contains(cat)) continue;
      byKey
          .putIfAbsent(
            profileScopedKey(profileId, hiveKey('$src::$item')),
            () => <String>{},
          )
          .add(cat);
    }

    // Most pulls find exactly what's already here (nothing changed on another
    // device). Bailing out means no writes and no rebuild — which is what
    // stops the tabs flickering on every launch and resume.
    // Closed/foreign box cannot take the pull: leave last-pull
    // unset so a later pull retries, never claim a landed sync.
    if (_box == null) return;
    if (_sameAsLocal(cats, byKey, profileId)) {
      _markPulled(profileId);
      return;
    }

    // Write the new state BEFORE removing anything. Clearing first left a
    // window on every launch where the tabs vanished and came back a moment
    // later, and a crash inside that window emptied the device until the next
    // pull. Nothing is deleted until its replacement is already in place.
    for (final e in byKey.entries) {
      await _box?.put(e.key, e.value.toList());
    }
    for (final key in (_box?.keys.toList() ?? const [])) {
      if (!profileOwnsKey(key, profileId) || key == _categoriesKey(profileId)) {
        continue;
      }
      if (!byKey.containsKey(key)) await _box?.delete(key);
    }
    await _writeAll(cats, profileId); // bumps revision, so My List rebuilds
    _markPulled(profileId);
  }

  /// Pull from cloud only when the last successful pull is older than [maxAge]
  /// — same throttle as [MyListStore.pullFromCloudIfStale], so the foreground
  /// poll does not re-download categories every tick.
  Future<void> pullFromCloudIfStale({
    Duration maxAge = const Duration(hours: 12),
  }) async {
    if (_uid == null || _remote == null) return;
    final profileId = _profileId;
    final rawLast = _metaGetOrNull(_metaKey(profileId));
    final int? last = rawLast is int ? rawLast : null;
    if (last != null) {
      final age = DateTime.now().millisecondsSinceEpoch - last;
      if (age >= 0 && age < maxAge.inMilliseconds) return; // still fresh
    }
    if (_profileId == profileId) await pullFromCloud();
  }

  /// Drop the local cache only (on logout) — see [WatchHistory.clearLocal].
  /// The cloud copy is the user's data and MUST survive, so this must never
  /// touch the cloud. The last-pull marker is profile-scoped, so every key
  /// carrying it goes — a logout wipes all profiles on the device.
  Future<void> clearLocal() async {
    var changed = false;
    final box = _box;
    if (box != null) {
      await box.clear();
      changed = true;
    }
    if (Hive.isBoxOpen(syncMetaBox)) {
      final meta = WhitelistedBox.openOrNull(syncMetaBox);
      for (final key in meta?.keys.toList() ?? const []) {
        if ('$key'.contains(_syncMetaKey)) {
          await meta?.delete(key);
          changed = true;
        }
      }
    }
    if (changed) revision.value++;
  }

  void _markPulled(ProfileId profileId) {
    _metaPutOrFalse(
      _metaKey(profileId),
      DateTime.now().millisecondsSinceEpoch,
    );
  }

  /// True when the cloud copy already matches what's on the device, so a pull
  /// can skip the rebuild entirely.
  bool _sameAsLocal(
    List<ListCategory> cats,
    Map<String, Set<String>> byKey,
    ProfileId profileId,
  ) {
    final local = _allFor(profileId);
    if (local.length != cats.length) return false;
    for (var i = 0; i < local.length; i++) {
      if (local[i].id != cats[i].id || local[i].name != cats[i].name) {
        return false;
      }
    }
    for (final e in byKey.entries) {
      if (!setEquals(_idsFor(e.key), e.value)) return false;
    }
    return true;
  }

  /// How many titles are in a category, counted from the assignments so an
  /// empty category honestly reads 0.
  int countIn(CategoryId categoryId) {
    var n = 0;
    final profileId = _profileId;
    for (final key in (_box?.keys ?? const [])) {
      if (!profileOwnsKey(key, profileId) || key == _categoriesKey(profileId)) {
        continue;
      }
      if (_idsFor(key).contains(categoryId)) n++;
    }
    return n;
  }
}
