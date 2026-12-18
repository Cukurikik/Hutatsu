import 'dart:async';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../di/injector.dart';
import '../tracker/tracker_item_url.dart';
import '../zmode/metadata_repository.dart';
import '../zmode/zmode_ids.dart';
import '../models/media_item.dart';
import '../supabase/supabase_service.dart';
import '../sync/sync_engine.dart';
import '../sync/sync_rows.dart';
import '../sync/sync_types.dart';
import '../profiles/profile_scope.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Transport seam over the `mylist` sync collection (Cloudflare
/// C5): rows are sync items keyed by profile/source/item, pushed
/// and pulled through the `hutatsu-sync` Worker + C3 RPCs by
/// [SyncEngine]. The row interface is unchanged so [MyListStore]'s
/// pending-queue/pull-merge logic stays unit-testable with a fake.
class MyListRemote {
  MyListRemote({SyncEngine? engine}) : _engine = engine;

  final SyncEngine? _engine;
  SyncEngine get _sync => requireSyncEngine(_engine);

  static String _itemId(String? profileId, Object? sourceId, Object? itemId) =>
      syncItemId([profileId ?? '', '$sourceId', '$itemId']);

  Future<void> upsert(Map<String, dynamic> row) async {
    final profileId = row['profile_id'] as String?;
    await _sync.enqueueUpsert(
      collection: 'mylist',
      itemId: _itemId(profileId, row['source_id'], row['item_id']),
      payload: row,
    );
  }

  Future<void> deleteRow(
    String userKey,
    SourceId sourceId,
    ItemId itemId, {
    ProfileId? profileId,
  }) async {
    await _sync.enqueueDelete(
      collection: 'mylist',
      itemId: _itemId(profileId, sourceId, itemId),
    );
  }

  Future<List<Map<String, dynamic>>> listFor(
    String userKey, {
    ProfileId? profileId,
  }) async {
    final engine = _sync;
    await syncOrThrow(engine);
    return [
      for (final item in await engine.effectiveItems('mylist'))
        if (!item.deleted &&
            item.payload != null &&
            syncRowInProfile(item.payload!, profileId))
          syncRowOf(item),
    ];
  }

  /// Highest applied `server_seq` in the mylist collection — the
  /// change-feed version under the C3 contract.
  Future<int> currentVersion(String userKey, {ProfileId? profileId}) async {
    final engine = _sync;
    await syncOrThrow(engine);
    var latest = 0;
    for (final item in await engine.mirrorItems('mylist')) {
      if (item.payload != null &&
          !syncRowInProfile(item.payload!, profileId)) {
        continue;
      }
      if (item.deleted && !_tombstoneInProfile(item, profileId)) {
        continue;
      }
      if (item.serverSeq > latest) latest = item.serverSeq;
    }
    return latest;
  }

  Future<List<Map<String, dynamic>>> changesFor(
    String userKey, {
    ProfileId? profileId,
    required int afterVersion,
    required int throughVersion,
  }) async {
    if (throughVersion <= afterVersion) return const [];
    final engine = _sync;
    await syncOrThrow(engine);
    final changes = <Map<String, dynamic>>[];
    for (final item in await engine.mirrorItems('mylist')) {
      if (item.serverSeq <= afterVersion ||
          item.serverSeq > throughVersion) {
        continue;
      }
      if (item.deleted) {
        if (!_tombstoneInProfile(item, profileId)) continue;
        final parts = item.itemId.split('/');
        changes.add({
          'sync_version': item.serverSeq,
          'deleted': true,
          // Retained tombstone payload names the item even when
          // its sync id is a hash of an oversized identity.
          'source_id':
              item.payload?['source_id'] ??
              (parts.length > 1 ? Uri.decodeComponent(parts[1]) : ''),
          'item_id':
              item.payload?['item_id'] ??
              (parts.length > 2 ? Uri.decodeComponent(parts[2]) : ''),
        });
      } else if (item.payload != null &&
          syncRowInProfile(item.payload!, profileId)) {
        changes.add({
          'sync_version': item.serverSeq,
          'deleted': false,
          'row': {...item.payload!, 'sync_version': item.serverSeq},
        });
      }
    }
    changes.sort(
      (a, b) => (a['sync_version'] as num).compareTo(b['sync_version'] as num),
    );
    return changes;
  }

  Future<Set<String>> deletedKeysFor(
    String userKey, {
    ProfileId? profileId,
  }) async {
    final engine = _sync;
    await syncOrThrow(engine);
    final keys = <String>{};
    for (final item in await engine.mirrorItems('mylist')) {
      if (!item.deleted || !_tombstoneInProfile(item, profileId)) {
        continue;
      }
      final sourceId = item.payload?['source_id'];
      final itemId = item.payload?['item_id'];
      if (sourceId != null && itemId != null) {
        keys.add('$sourceId::$itemId');
        continue;
      }
      final parts = item.itemId.split('/');
      if (parts.length < 3) continue;
      keys.add(
        '${Uri.decodeComponent(parts[1])}::${Uri.decodeComponent(parts[2])}',
      );
    }
    return keys;
  }

  /// Tombstone profile scope: the retained local payload when
  /// known, else the item id's first component.
  bool _tombstoneInProfile(SyncMirrorItem item, ProfileId? profileId) {
    if (item.payload != null) {
      return syncRowInProfile(item.payload!, profileId);
    }
    final first = item.itemId.split('/').first;
    return Uri.decodeComponent(first) == (profileId ?? '');
  }
}

/// My List, backed by Hive for instant local reads and synced to the cloud when
/// the user is signed in. The local box is the read source (so the UI stays
/// synchronous + offline-friendly); writes go through to the cloud best-effort.
class MyListStore {
  MyListStore(
    SupabaseService service,
    this._currentUserId, {
    MyListRemote? remote,
    String? Function(MediaItem)? statusOf,
    void Function(String key, String? statusName)? onStatusPulled,
    String? Function()? currentProfileId,
    String backendNamespace = '',
  }) : _remote = remote ?? MyListRemote(),
       _statusOf = statusOf,
       _onStatusPulled = onStatusPulled,
       _currentProfileId = currentProfileId,
       _backendNamespace = backendNamespace;

  final MyListRemote _remote;
  final String _backendNamespace;
  String _metadataKey(String key) =>
      _backendNamespace.isEmpty ? key : '${key}_$_backendNamespace';

  /// Returns the signed-in user id, or null when logged out. Injected so the
  /// store doesn't depend on the auth feature directly.
  final String? Function() _currentUserId;

  /// Reads an item's current local watch-status name (or null). Injected so
  /// the store can carry the status on its cloud row without importing the
  /// (deliberately local) status store. See [ListStatusStore].
  final String? Function(MediaItem)? _statusOf;

  /// Hydrates the local status store from a pulled cloud row's status. Injected
  /// for the same decoupling reason as [_statusOf].
  final void Function(String key, String? statusName)? _onStatusPulled;
  final String? Function()? _currentProfileId;
  ProfileId get _profileId => ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);
  ProfileId? _remoteProfileId(EntityId id) => ProfileId.fromNullable(id == EntityId(kDefaultProfileId) ? null : id);

  /// Bumped whenever the contents change (toggle / cloud pull / clear) so
  /// listeners like MyListCubit can refresh — needed because a cloud pull
  /// lands asynchronously after login.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static const String boxName = 'my_list';

  /// Shared box holding pull timestamps and server cursors per account/profile, so
  /// app-launch pulls can be throttled — the full list is already in the local
  /// cache and our own writes push to cloud immediately. Kept OUT of [boxName]
  /// so it never appears in [all]'s value iteration.
  static const String syncMetaBox = 'library_sync_meta';
  static const String _syncMetaKey = 'mylist_lastPullMs';
  static const String _syncCursorPrefix = 'mylist_sync_cursor';

  static bool _isMyListSyncMetaKey(String key) =>
      key.contains(_syncMetaKey) || key.contains(_syncCursorPrefix);

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<Map>(boxName);
    }
    if (!Hive.isBoxOpen(syncMetaBox)) {
      await openBoxSafely(syncMetaBox);
    }
    // An unreadable list box reopens EMPTY, but the pull throttle lives in
    // [syncMetaBox] and survives — so the next launch would see a fresh
    // timestamp, skip the pull, and leave the list empty until the next stale pull
    // even though the cloud still has every item. Drop the timestamp so the
    // next [pullFromCloudIfStale] actually pulls.
    if (quarantinedBoxes.contains(boxName) && Hive.isBoxOpen(syncMetaBox)) {
      final meta = Hive.box(syncMetaBox);
      for (final key in meta.keys.toList()) {
        final value = '$key';
        if (_isMyListSyncMetaKey(value)) {
          await meta.delete(key);
        }
      }
    }
  }

  Box<Map> get _box => Hive.box<Map>(boxName);

  String _key(MediaItem m, [ProfileId? profileId]) => profileScopedKey(
    profileId ?? _profileId,
    hiveKey('${m.sourceId}::${m.id}'),
  );

  bool contains(MediaItem m) => _box.containsKey(_key(m));

  List<MediaItem> all() => _allFor(EntityId(_profileId));

  List<MediaItem> _allFor(EntityId id) {
    return [
      for (final key in _box.keys)
        if (profileOwnsKey(key, ProfileId(id))) _box.get(key),
    ].whereType<Map>().map(_itemFromHive).whereType<MediaItem>().toList();
  }

  static const String _seedFlagPrefix = 'mylist_seeded_';

  /// Uploads local list items to the cloud under the CURRENT account,
  /// absent-only: an item is pushed only when the cloud doesn't already have it,
  /// so an existing cloud row (and its watch status) is never overwritten.
  /// Additive — deletes nothing. Seeds a fresh device / backfills a list
  /// orphaned by the Appwrite→Supabase move. Returns (pushed, failed): `failed`
  /// counts upserts that errored (or a cloud read that failed) so the caller can
  /// tell whether the push was complete.
  Future<({int pushed, int failed})> pushAllLocalToCloud() async {
    final uid = _currentUserId();
    if (uid == null) return (pushed: 0, failed: 0);
    final profileId = _profileId;
    final cloudKeys = <String>{};
    final deletedKeys = <String>{};
    var readOk = true;
    try {
      for (final r in await _remote.listFor(
        uid,
        profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
      )) {
        cloudKeys.add(_keyFromIds(r['source_id'], r['item_id'], profileId));
      }
      deletedKeys.addAll(
        await _remote.deletedKeysFor(
          uid,
          profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
        ),
      );
    } catch (_) {
      readOk = false;
    }
    if (!readOk) return (pushed: 0, failed: 1);
    var pushed = 0, failed = 0;
    for (final m in _allFor(EntityId(profileId))) {
      final key = _key(m, profileId);
      if (cloudKeys.contains(key)) continue; // already in cloud — don't clobber
      if (deletedKeys.contains(_deleteKey(m.sourceId, ItemId(m.id))) &&
          !pendingKeys(profileId).contains(key)) {
        continue; // don't resurrect a cloud delete from a stale local cache
      }
      try {
        await _remote.upsert(_cloudRow(uid, m, profileId));
        pushed++;
      } catch (_) {
        failed++;
      }
    }
    return (pushed: pushed, failed: failed);
  }

  /// One-time-per-account backfill: push the local list up BEFORE the first
  /// (destructive) [pullFromCloud] can run, so a sparse/orphaned cloud can't
  /// wipe a device's local My List. Guarded by a per-account flag in
  /// [syncMetaBox]; the flag is only set once a push completes with no failures,
  /// so an offline attempt retries next launch. No-op after it succeeds once.
  Future<void> seedCloudIfNeeded() async {
    final uid = _currentUserId();
    if (uid == null || !Hive.isBoxOpen(syncMetaBox)) return;
    final box = Hive.box(syncMetaBox);
    final profileId = _profileId;
    final flag = profileScopedKey(
      profileId,
      _metadataKey('$_seedFlagPrefix$uid'),
    );
    if (box.get(flag) == true) return;
    final r = await pushAllLocalToCloud();
    if (r.failed == 0) await box.put(flag, true);
  }

  /// Deserialise a stored [MediaItem]. Hive returns nested maps (here,
  /// `coverHeaders`) as `Map<dynamic, dynamic>` on a cold read from disk, but
  /// [MediaItem]'s generated `fromJson` casts `coverHeaders` to
  /// `Map<String, dynamic>` — which throws on that runtime type. That crash
  /// only surfaced AFTER an app restart (in-session, Hive returns the original
  /// in-memory object with types intact), and rendered My List as a blank grey
  /// error box. Normalise the nested map to string keys/values first so the
  /// read can never throw. `coverHeaders` is the only nested field on
  /// [MediaItem]; every other field is a scalar.
  ///
  /// Returns null for a record this build can't read, rather than throwing.
  /// Records outlive the schema that wrote them: a list saved by a build with
  /// extra `ProviderType` values (e.g. `manga`) decodes to an ArgumentError
  /// here, and because [all] maps over the whole box, one such row used to take
  /// down the entire screen and both directions of cloud sync with it. Skipping
  /// costs that one row; throwing costs the list.
  ///
  /// Deliberately NOT deleted — if a later build understands the value again,
  /// the row decodes and syncs as normal. Dropping it would be silent data loss.
  static MediaItem? _itemFromHive(Map raw) {
    try {
      final m = Map<String, dynamic>.from(raw);
      final h = m['coverHeaders'];
      if (h is Map) {
        m['coverHeaders'] = h.map((k, v) => MapEntry('$k', '$v'));
      }
      return MediaItem.fromJson(m);
    } catch (_) {
      return null;
    }
  }

  /// Ensure [m] is in the list (no-op if already present). Used by the status
  /// sheet, where picking any status implies membership. My List belongs to a
  /// signed-in account; signed-in offline writes still stay local and retry.
  Future<void> add(MediaItem m) async {
    final uid = _currentUserId();
    if (uid == null) return;
    final profileId = _profileId;
    if (_box.containsKey(_key(m, profileId))) {
      // Already listed is not a no-op when the incoming copy
      // carries new evidence (a catalogue/detail year or adult
      // mark the saved row predates): merge it into the stored
      // row and push best-effort, without touching savedAt or
      // the watch status. No new evidence, no write at all.
      if (await _mergeEvidence(m, profileId)) {
        try {
          await _remote.upsert(_cloudRow(uid, m, profileId));
          _clearPending(_key(m, profileId), profileId);
        } catch (_) {
          _markPending(_key(m, profileId), profileId);
        }
      }
      return;
    }
    await toggle(m);
  }

  /// Merge incoming year/adult evidence into the stored row for
  /// [m]. A valid incoming year is newer evidence and wins; no
  /// incoming year keeps the stored one. Adult only rises (OR):
  /// an unmarked incoming copy never lowers a stored adult
  /// mark. Everything else — savedAtMs included — is the stored
  /// row's, untouched. Returns whether anything changed.
  Future<bool> _mergeEvidence(MediaItem m, ProfileId profileId) async {
    final key = _key(m, profileId);
    final raw = _box.get(key);
    if (raw == null) return false;
    final stored = _itemFromHive(raw);
    if (stored == null) return false;
    final year =
        validReleaseYear(m.releaseYear) ??
        validReleaseYear(stored.releaseYear);
    final adult = stored.isAdult || m.isAdult;
    if (year == stored.releaseYear && adult == stored.isAdult) {
      return false;
    }
    await _box.put(
      key,
      stored.copyWith(releaseYear: year, isAdult: adult).toJson(),
    );
    revision.value++;
    return true;
  }

  /// Records which catalogue a metadata title came from, once, on the way in.
  ///
  /// Done here rather than at the four call sites that add to the list, so no
  /// path can forget. A saved title then keeps its origin: change the Settings
  /// provider later and the list still opens each entry where it came from.
  /// Source titles are left alone — [MediaItem.sourceId] already names theirs.
  MediaItem _stamped(MediaItem m) {
    // The date goes on everything, including source titles: "recently added"
    // has to mean something for those too.
    var out = m.savedAtMs != null
        ? m
        : m.copyWith(savedAtMs: DateTime.now().millisecondsSinceEpoch);
    if (out.savedFrom != null || out.sourceId != ZmodeIds.sourceId) return out;
    final c = ZmodeIds.parseShow(out.url);
    if (c == null) return out;
    final name = sl.isRegistered<MetadataRepository>()
        ? sl<MetadataRepository>().nameForKind(c.kind)
        : null;
    return name == null ? out : out.copyWith(savedFrom: name);
  }

  /// Remove [m] from the list (no-op if absent).
  Future<void> remove(MediaItem m) async {
    if (!_box.containsKey(_key(m))) return;
    await toggle(m);
  }

  Future<void> toggle(MediaItem m) async {
    final profileId = _profileId;
    final k = _key(m, profileId);
    final adding = !_box.containsKey(k);
    final uid = _currentUserId();
    if (adding && uid == null) return;
    final stamped = adding ? _stamped(m) : m;
    if (adding) {
      await _box.put(k, stamped.toJson());
    } else {
      await _box.delete(k);
    }
    revision.value++;
    if (uid == null) {
      ErrorReporting.warning(
        'mylist cloud remove skipped: no signed-in account');
      return;
    }
    try {
      if (adding) {
        // The stamped copy, so saved_from / savedAt reach the
        // cloud row too, not just the local box.
        await _remote.upsert(_cloudRow(uid, stamped, profileId));
        _clearPendingDelete(m.sourceId, ItemId(m.id), profileId);
      } else {
        await _remote.deleteRow(
          uid,
          m.sourceId,
          ItemId(m.id),
          profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
        );
        _clearPendingDelete(m.sourceId, ItemId(m.id), profileId);
      }
      _clearPending(k, profileId); // synced — nothing to retry
    } catch (e) {
      // Cloud write failed (offline, or the backend is unreachable). The
      // local box already reflects the change; remember the unsynced write
      // so [retryPending] pushes it up once writes are available again.
      ErrorReporting.error(
        'mylist cloud ${adding ? "add" : "remove"} failed: $e');
      if (adding) {
        _markPending(k, profileId);
      } else {
        _markPendingDelete(m.sourceId, ItemId(m.id), profileId);
      }
    }
  }

  // ── cloud field validation ─────────────────────────────────────
  // Cloud columns are typed (see the mylist smart-fields
  // migrations); a corrupt local value must read as "no
  // evidence" (null) on the wire, never as a value the column
  // check would reject or a later pull would judge by.

  static String? _cloudText(Object? v) {
    if (v is! String) return null;
    final t = v.trim();
    return t.isEmpty ? null : t;
  }

  static int? _cloudScore(Object? v) {
    if (v is! num || !v.isFinite || v != v.truncate()) return null;
    final n = v.toInt();
    return (n >= 0 && n <= 100) ? n : null;
  }

  /// Strict cloud year: an integral number or plain four-digit
  /// string inside 1900..2100. A date string in the year column
  /// is corrupt, not metadata to re-parse.
  static int? _cloudYear(Object? v) {
    if (v is int) return validReleaseYear(v);
    if (v is double) {
      return (v.isFinite && v == v.truncateToDouble())
          ? validReleaseYear(v.toInt())
          : null;
    }
    if (v is String && RegExp(r'^\d{4}$').hasMatch(v.trim())) {
      return validReleaseYear(int.parse(v.trim()));
    }
    return null;
  }

  static List<String>? _cloudGenres(Object? v) {
    Object? raw = v;
    if (raw is String) {
      try {
        raw = jsonDecode(raw);
      } catch (_) {
        return null;
      }
    }
    if (raw is! List) return null;
    final out = <String>[
      for (final g in raw)
        if (g is String && g.trim().isNotEmpty) g.trim(),
    ];
    return out.isEmpty ? null : out;
  }

  Map<String, dynamic> _cloudRow(String uid, MediaItem m, ProfileId profileId) {
    // Merge with the stored row so a push from a bare copy
    // (status push, heal) never clobbers evidence the saved
    // row already carries with null/false: year is the
    // incoming valid year else the stored one, adult is OR,
    // every other field is incoming non-null else stored.
    final localRaw = _box.get(_key(m, profileId));
    final local = localRaw == null ? null : _itemFromHive(localRaw);
    return {
      'user_key': uid,
      if (profileId != kDefaultProfileId) 'profile_id': profileId,
      'item_id': m.id,
      'source_id': m.sourceId,
      'title': m.title,
      'cover': m.cover,
      'cover_headers': m.coverHeaders,
      'url': m.url,
      'type': m.type.name,
      // Watch status (Watching/Completed/…) rides on the same row so it survives
      // reinstalls + syncs across devices. Null when the item has no status. Every
      // upsert carries the CURRENT local status so a re-sync never wipes it.
      'status': _statusOf?.call(m),
      'added_at':
          (localRaw?['savedAtMs'] as num?)?.toInt() ??
          m.savedAtMs ??
          DateTime.now().millisecondsSinceEpoch,
      // Smart-collection evidence, so a reinstall / second
      // device judges year rules and the kids gate from the
      // same facts instead of starting unknown/unmarked.
      'release_year':
          validReleaseYear(m.releaseYear) ??
          validReleaseYear(local?.releaseYear),
      'is_adult': m.isAdult || (local?.isAdult ?? false),
      'imdb_id': _cloudText(m.imdbId) ?? _cloudText(local?.imdbId),
      'genres': _cloudGenres(m.genres) ?? _cloudGenres(local?.genres),
      'score': _cloudScore(m.score) ?? _cloudScore(local?.score),
      'saved_from': _cloudText(m.savedFrom) ?? _cloudText(local?.savedFrom),
    };
  }

  /// Best-effort push of [m]'s current local watch status to its cloud row.
  /// Called after the user changes a status (the row already exists locally, so
  /// this just re-upserts it carrying the new status). Silent on failure — the
  /// next full sync re-sends it.
  Future<void> pushStatus(MediaItem m) async {
    final uid = _currentUserId();
    if (uid == null) return;
    final profileId = _profileId;
    // A status change from a detail page carries that page's
    // year/adult evidence: heal the stored row first so local
    // and cloud agree, still without touching savedAt/status
    // beyond the status change the caller already made.
    await _mergeEvidence(m, profileId);
    try {
      await _remote.upsert(_cloudRow(uid, m, profileId));
    } catch (_) {
      /* best-effort */
    }
  }

  // ── pending-sync retry queue ───────────────────────────────────────────────
  // Keys of local adds whose cloud write failed (offline / quota). Persisted in
  // [syncMetaBox] so they survive restarts and self-heal via [retryPending].
  static const String _pendingKey = 'mylist_pending';
  static const String _pendingDeleteKey = 'mylist_pending_delete';

  String _metaKey(String key, [ProfileId? profileId]) =>
      profileScopedKey(profileId ?? _profileId, key);

  String _userSyncMetaKey(String key, UserId userId, ProfileId profileId) =>
      profileScopedKey(profileId, '${_metadataKey(key)}:${hiveKey(userId)}');

  String _cursorKey(UserId userId, ProfileId profileId) =>
      _userSyncMetaKey(_syncCursorPrefix, userId, profileId);

  Set<String> pendingKeys([ProfileId? profileId]) {
    if (!Hive.isBoxOpen(syncMetaBox)) return <String>{};
    final raw = Hive.box(syncMetaBox).get(_metaKey(_pendingKey, profileId));
    return raw is List ? raw.map((e) => '$e').toSet() : <String>{};
  }

  void _markPending(String k, [ProfileId? profileId]) {
    if (!Hive.isBoxOpen(syncMetaBox)) return;
    final key = _metaKey(_pendingKey, profileId);
    final s = pendingKeys(profileId)..add(k);
    Hive.box(syncMetaBox).put(key, s.toList());
  }

  void _clearPending(String k, [ProfileId? profileId]) {
    if (!Hive.isBoxOpen(syncMetaBox)) return;
    final key = _metaKey(_pendingKey, profileId);
    final s = pendingKeys(profileId);
    if (s.remove(k)) Hive.box(syncMetaBox).put(key, s.toList());
  }

  /// `sourceId::itemId` pairs whose cloud DELETE failed. A later pull must
  /// not resurrect them, and [retryPending] re-sends the delete.
  Set<String> pendingDeleteKeys([ProfileId? profileId]) {
    if (!Hive.isBoxOpen(syncMetaBox)) return <String>{};
    final raw = Hive.box(
      syncMetaBox,
    ).get(_metaKey(_pendingDeleteKey, profileId));
    return raw is List ? raw.map((e) => '$e').toSet() : <String>{};
  }

  String _deleteKey(SourceId sourceId, ItemId itemId) => '$sourceId::$itemId';

  void _markPendingDelete(SourceId sourceId, ItemId itemId, [ProfileId? profileId]) {
    if (!Hive.isBoxOpen(syncMetaBox)) return;
    final key = _metaKey(_pendingDeleteKey, profileId);
    final s = pendingDeleteKeys(profileId)..add(_deleteKey(sourceId, itemId));
    Hive.box(syncMetaBox).put(key, s.toList());
  }

  void _clearPendingDelete(
    SourceId sourceId,
    ItemId itemId, [
    ProfileId? profileId,
  ]) {
    if (!Hive.isBoxOpen(syncMetaBox)) return;
    final key = _metaKey(_pendingDeleteKey, profileId);
    final s = pendingDeleteKeys(profileId);
    if (s.remove(_deleteKey(sourceId, itemId))) {
      Hive.box(syncMetaBox).put(key, s.toList());
    }
  }

  /// Push up any local adds that never reached the cloud (a past write outage),
  /// so they self-heal once writes are available. Only touches items that
  /// actually failed — items that synced normally are never in the queue, so in
  /// steady state this makes ZERO writes.
  Future<void> retryPending() async {
    final uid = _currentUserId();
    if (uid == null) return;
    final profileId = _profileId;
    final pending = pendingKeys(profileId);
    final pendingDeletes = pendingDeleteKeys(profileId);
    if (pending.isEmpty && pendingDeletes.isEmpty) return;
    for (final raw in pendingDeletes) {
      final split = raw.indexOf('::');
      if (split <= 0) {
        _clearPendingDelete(SourceId(raw), ItemId(''), profileId);
        continue;
      }
      final sourceId = raw.substring(0, split);
      final itemId = raw.substring(split + 2);
      try {
        await _remote.deleteRow(
          uid,
          SourceId(sourceId),
          ItemId(itemId),
          profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
        );
        _clearPendingDelete(SourceId(sourceId), ItemId(itemId), profileId);
      } catch (_) {
        /* keep pending, retry next launch */
      }
    }
    for (final k in pending) {
      final raw = _box.get(k);
      if (raw == null) {
        _clearPending(k, profileId); // removed locally since — nothing to sync
        continue;
      }
      final m = _itemFromHive(raw);
      // Unreadable on this build — can't build a cloud row for it. Left pending
      // rather than cleared, so it still syncs if a later build can decode it.
      if (m == null) continue;
      try {
        await _remote.upsert(_cloudRow(uid, m, profileId));
        _clearPending(k, profileId);
      } catch (_) {
        /* keep pending, retry next launch */
      }
    }
  }

  /// Merge the signed-in user's cloud list into the local cache.
  ///
  /// Cloud rows are added/refreshed and their watch status hydrated. After the
  /// one-time [seedCloudIfNeeded] backfill, the cloud is treated as the
  /// membership source of truth: a title deleted on another device is dropped
  /// here. Unsynced local adds (the pending queue) and a pull that happens
  /// *before* seed still keep local-only rows, so an empty/orphaned cloud
  /// cannot wipe a device that has never successfully pushed.
  Future<void> pullFromCloud({ProfileId? forProfileId}) async {
    final uid = _currentUserId();
    if (uid == null) return;
    final profileId = forProfileId ?? _profileId;
    final remoteProfileId = _remoteProfileId(EntityId(profileId));
    try {
      final meta = Hive.box(syncMetaBox);
      final cursorKey = _cursorKey(UserId(uid), profileId);
      final cursor = meta.get(cursorKey) as int?;
      final currentVersion = await _remote.currentVersion(
        uid,
        profileId: ProfileId.fromNullable(remoteProfileId),
      );

      if (cursor != null && cursor <= currentVersion) {
        if (cursor < currentVersion) {
          final changes = await _remote.changesFor(
            uid,
            profileId: ProfileId.fromNullable(remoteProfileId),
            afterVersion: cursor,
            throughVersion: currentVersion,
          );
          await _applyIncrementalChanges(changes, profileId);
          await meta.put(cursorKey, currentVersion);
          revision.value++;
        }
        _markPulled(profileId, uid);
        return;
      }

      // First sync for this account/profile (or a reset server clock): read a
      // complete, paged snapshot, then replay writes made while it was loading.
      final rows = await _remote.listFor(uid, profileId: ProfileId.fromNullable(remoteProfileId));
      final throughVersion = await _remote.currentVersion(
        uid,
        profileId: ProfileId.fromNullable(remoteProfileId),
      );
      final changes = await _remote.changesFor(
        uid,
        profileId: ProfileId.fromNullable(remoteProfileId),
        afterVersion: currentVersion,
        throughVersion: throughVersion,
      );
      final snapshot = _mergeSnapshotAndChanges(rows, changes);
      await _applyFullSnapshot(snapshot, profileId, uid);
      await meta.put(cursorKey, throughVersion);
      revision.value++;
      _markPulled(profileId, uid);
    } catch (_) {
      /* keep whatever is local */
    }
  }

  Map<String, Map<String, dynamic>> _mergeSnapshotAndChanges(
    List<Map<String, dynamic>> rows,
    List<Map<String, dynamic>> changes,
  ) {
    final activeRows = <String, Map<String, dynamic>>{};
    final versions = <String, int>{};
    for (final row in rows) {
      final key = _deleteKey(SourceId('${row['source_id']}'), ItemId('${row['item_id']}'));
      activeRows[key] = row;
      versions[key] = (row['sync_version'] as num?)?.toInt() ?? 0;
    }
    for (final change in changes) {
      final row = change['row'] as Map<String, dynamic>?;
      final sourceId = row?['source_id'] ?? change['source_id'];
      final itemId = row?['item_id'] ?? change['item_id'];
      final key = _deleteKey(SourceId('$sourceId'), ItemId('$itemId'));
      final version = (change['sync_version'] as num).toInt();
      if (version <= (versions[key] ?? -1)) continue;
      versions[key] = version;
      if (change['deleted'] == true) {
        activeRows.remove(key);
      } else if (row != null) {
        activeRows[key] = row;
      }
    }
    return activeRows;
  }

  Future<void> _applyFullSnapshot(
    Map<String, Map<String, dynamic>> rows,
    ProfileId profileId,
    String uid,
  ) async {
    final pendingDeletes = pendingDeleteKeys(profileId);
    final cloudKeys = <String>{};
    for (final row in rows.values) {
      cloudKeys.add(_keyFromIds(row['source_id'], row['item_id'], profileId));
      await _applyCloudRow(row, profileId, pendingDeletes);
    }
    if (!_seededFor(uid, profileId)) return;
    final pending = pendingKeys(profileId);
    for (final raw in _box.keys.toList()) {
      final key = '$raw';
      if (!profileOwnsKey(key, profileId) ||
          cloudKeys.contains(key) ||
          pending.contains(key)) {
        continue;
      }
      await _box.delete(key);
      _onStatusPulled?.call(key, null);
    }
  }

  Future<void> _applyIncrementalChanges(
    List<Map<String, dynamic>> changes,
    ProfileId profileId,
  ) async {
    final pendingDeletes = pendingDeleteKeys(profileId);
    final pendingAdds = pendingKeys(profileId);
    for (final change in changes) {
      final row = change['row'] as Map<String, dynamic>?;
      final sourceId = '${row?['source_id'] ?? change['source_id']}';
      final itemId = '${row?['item_id'] ?? change['item_id']}';
      if (change['deleted'] == true) {
        final key = _keyFromIds(sourceId, itemId, profileId);
        if (!pendingAdds.contains(key)) {
          await _box.delete(key);
          _onStatusPulled?.call(key, null);
        }
      } else if (row != null) {
        await _applyCloudRow(row, profileId, pendingDeletes);
      }
    }
  }

  Future<void> _applyCloudRow(
    Map<String, dynamic> row,
    ProfileId profileId,
    Set<String> pendingDeletes,
  ) async {
    final sourceId = '${row['source_id']}';
    final itemId = '${row['item_id']}';
    if (pendingDeletes.contains(_deleteKey(SourceId(sourceId), ItemId(itemId)))) return;
    final headers = row['cover_headers'];
    Object? coverHeaders;
    try {
      coverHeaders = headers is String
          ? jsonDecode(headers)
          : headers is Map
          ? headers
          : null;
    } catch (_) {
      coverHeaders = null;
    }
    // Merge, never clobber: a cloud row written by an older
    // build (null year/genres/score/…, is_adult false) must not
    // erase evidence this device already saved. Year is the
    // cloud's valid year else the local one; adult is OR
    // (cloud false never lowers a local mark); every other
    // field is cloud non-null/non-empty else local. The local
    // row is the base so fields the cloud never carried
    // (englishTitle, banner, tracker ids, …) survive the pull.
    final localKey = _keyFromIds(row['source_id'], row['item_id'], profileId);
    final localRaw = _box.get(localKey);
    final local = localRaw == null ? null : _itemFromHive(localRaw);
    final rawItem = <String, dynamic>{
      if (localRaw != null) ...Map<String, dynamic>.from(localRaw),
      'id': row['item_id'],
      'sourceId': row['source_id'],
    };
    void overlay(String key, Object? value) {
      if (value == null) return;
      if (value is String && value.isEmpty) return;
      rawItem[key] = value;
    }

    overlay('title', row['title']);
    overlay('cover', row['cover']);
    overlay('coverHeaders', coverHeaders);
    overlay('url', row['url']);
    overlay('type', row['type']);
    rawItem['savedAtMs'] =
        localRaw?['savedAtMs'] ??
        ((row['added_at'] as num?)?.toInt() == 0 ? null : row['added_at']);
    rawItem['releaseYear'] =
        _cloudYear(row['release_year']) ??
        validReleaseYear(local?.releaseYear) ??
        _cloudYear(localRaw?['releaseYear']);
    rawItem['isAdult'] =
        row['is_adult'] == true ||
        (local?.isAdult ?? localRaw?['isAdult'] == true);
    rawItem['imdbId'] =
        _cloudText(row['imdb_id']) ??
        _cloudText(local?.imdbId) ??
        _cloudText(localRaw?['imdbId']);
    rawItem['genres'] =
        _cloudGenres(row['genres']) ??
        _cloudGenres(local?.genres) ??
        _cloudGenres(localRaw?['genres']) ??
        const <String>[];
    rawItem['score'] =
        _cloudScore(row['score']) ??
        _cloudScore(local?.score) ??
        _cloudScore(localRaw?['score']);
    rawItem['savedFrom'] =
        _cloudText(row['saved_from']) ??
        _cloudText(local?.savedFrom) ??
        _cloudText(localRaw?['savedFrom']);
    // Hive cold reads hand nested maps back as
    // Map<dynamic, dynamic>; normalise like _itemFromHive so
    // the generated decoder never throws on the local base.
    final rawHeaders = rawItem['coverHeaders'];
    if (rawHeaders is Map) {
      rawItem['coverHeaders'] = rawHeaders.map(
        (k, v) => MapEntry('$k', '$v'),
      );
    }
    MediaItem item;
    try {
      item = MediaItem.fromJson(rawItem);
    } catch (_) {
      // Keep future/unknown types on disk so a later build can decode them.
      await _box.put(localKey, rawItem);
      return;
    }
    final ids = trackerIdsFromItem(item);
    item = item.copyWith(
      malId: ids.malId,
      anilistId: ids.anilistId,
      tmdbId: ids.tmdbId,
      tmdbIsTv: item.tmdbNamespaceIsTv,
    );
    final key = _key(item, profileId);
    await _box.put(key, item.toJson());
    _clearPending(key, profileId);
    final cloudStatus = row['status'] as String?;
    if (cloudStatus != null) {
      _onStatusPulled?.call(key, cloudStatus);
    } else if (_statusOf?.call(item) != null) {
      unawaited(_pushStatusForProfile(item, profileId));
    }
  }

  /// Pull from cloud only when the last successful pull is older than [maxAge].
  /// Used on app launch (restoring a session) so the whole list isn't
  /// re-downloaded on every cold start — it's already in the local Hive cache,
  /// and our own writes push to cloud immediately. Login + pull-to-refresh call
  /// [pullFromCloud] directly to force a fresh sync.
  Future<void> pullFromCloudIfStale({
    Duration maxAge = const Duration(hours: 12),
  }) async {
    final uid = _currentUserId();
    if (uid == null) return;
    final profileId = _profileId;
    int? last;
    if (Hive.isBoxOpen(syncMetaBox)) {
      last =
          Hive.box(
                syncMetaBox,
              ).get(_userSyncMetaKey(_syncMetaKey, UserId(uid), profileId))
              as int?;
    }
    if (last != null) {
      final age = DateTime.now().millisecondsSinceEpoch - last;
      if (age >= 0 && age < maxAge.inMilliseconds) return; // still fresh
    }
    await pullFromCloud(forProfileId: profileId);
  }

  String _keyFromIds(Object? sourceId, Object? itemId, ProfileId profileId) =>
      profileScopedKey(profileId, hiveKey('$sourceId::$itemId'));

  Future<void> _pushStatusForProfile(MediaItem item, ProfileId profileId) async {
    final uid = _currentUserId();
    if (uid == null) return;
    try {
      await _remote.upsert(_cloudRow(uid, item, profileId));
    } catch (_) {
      /* best-effort */
    }
  }

  bool _seededFor(String uid, ProfileId profileId) {
    if (!Hive.isBoxOpen(syncMetaBox)) return false;
    return Hive.box(syncMetaBox).get(
          profileScopedKey(profileId, _metadataKey('$_seedFlagPrefix$uid')),
        ) ==
        true;
  }

  void _markPulled(ProfileId profileId, String uid) {
    if (Hive.isBoxOpen(syncMetaBox)) {
      Hive.box(syncMetaBox).put(
        _userSyncMetaKey(_syncMetaKey, UserId(uid), profileId),
        DateTime.now().millisecondsSinceEpoch,
      );
    }
  }

  /// Wipe the local cache (on logout).
  Future<void> clearLocal() async {
    await _box.clear();
    if (Hive.isBoxOpen(syncMetaBox)) {
      final meta = Hive.box(syncMetaBox);
      for (final key in meta.keys.toList()) {
        final value = '$key';
        if (_isMyListSyncMetaKey(value)) {
          await meta.delete(key);
        }
      }
      await meta.delete(_pendingKey);
      await meta.delete(_pendingDeleteKey);
    }
    revision.value++;
  }
}
