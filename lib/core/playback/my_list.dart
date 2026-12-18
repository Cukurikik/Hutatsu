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
import '../models/media_detail.dart';
import '../models/media_item.dart';
import '../supabase/supabase_service.dart';
import '../sync/sync_engine.dart';
import '../sync/sync_rows.dart';
import '../sync/sync_types.dart';
import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// The release year a loaded detail proves for [item], or null when
/// it proves none. Identity guard: the detail must be the item's own
/// source detail, or a metadata detail for a catalogue (`zm`) item —
/// a matched-source detail for a catalogue title still describes the
/// same work, but a detail from some other source than the saved
/// row's own must never stamp its year onto that row.
int? detailReleaseYearFor(MediaItem item, MediaDetail detail) {
  if (detail.sourceId != item.sourceId &&
      item.sourceId != ZmodeIds.sourceId) {
    return null;
  }
  return parseReleaseYear(detail.year) ??
      parseReleaseYear(detail.startDate?.year);
}

/// [item] carrying its own year, or the detail's proven year when the
/// item has none — what a save from the detail page should store.
MediaItem itemWithDetailYear(MediaItem item, MediaDetail detail) =>
    item.releaseYear != null
    ? item
    : item.copyWith(releaseYear: detailReleaseYearFor(item, detail));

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
    if (_currentUserId() == null) return;
    if (_box.containsKey(_key(m))) {
      // Already saved: a re-add carrying a year the stored row lacks
      // (saved before years were recorded) fills it in — and only
      // that. Membership, status and every other field stay put.
      await fillReleaseYearIfUnknown(m, m.releaseYear);
      return;
    }
    await toggle(m);
  }

  /// Backfills the release year of an already-saved title from a
  /// detail refresh, fill-if-unknown only: a stored valid year is
  /// never replaced (not by an unknown, not by a conflicting partial
  /// update — the first proven year wins deterministically on every
  /// device), an absent row is never created, and the patch rewrites
  /// only the year key of the stored map so fields this build does
  /// not understand survive untouched. Profile-scoped by the same key
  /// as every other write, so one profile's refresh cannot touch
  /// another's row. Returns whether a year was filled.
  ///
  /// [automatic] marks the detail-refresh backfill, as opposed to an
  /// explicit add/re-add: incognito pauses recording, so an
  /// automatic fill fail-closes while it is on — checked again
  /// immediately before the Hive write and before the sync push,
  /// so flipping it on mid-flight stops every write that has not
  /// landed yet. An explicit add is the user recording on purpose
  /// and still fills.
  Future<bool> fillReleaseYearIfUnknown(
    MediaItem m,
    int? year, {
    bool automatic = false,
  }) async {
    final valid = parseReleaseYear(year);
    if (valid == null) return false;
    if (automatic && IncognitoMode.on) return false;
    // Capture the account+profile identity up front: the Hive write
    // below awaits, and an account switch landing in that window
    // must not push this profile's row into the new account.
    final uid = _currentUserId();
    final profileId = _profileId;
    final k = _key(m, profileId);
    final stored = _box.get(k);
    if (stored == null) return false;
    if (parseReleaseYear(stored['releaseYear']) != null) return false;
    final patched = Map<dynamic, dynamic>.from(stored)
      ..['releaseYear'] = valid;
    // Last check before the write lands; no await between here and
    // the put being issued.
    if (automatic && IncognitoMode.on) return false;
    await _box.put(k, patched);
    revision.value++;
    if (uid == null) return true;
    if (_currentUserId() != uid || _profileId != profileId) {
      // Identity moved under us: the local fill stands (it is this
      // profile's row either way), but nothing is pushed to the new
      // account. Pending is the honest not-synced state, exactly as
      // for an offline failure; retry re-reads the local row then.
      _markPending(k, profileId);
      return true;
    }
    if (automatic && IncognitoMode.on) {
      // Incognito flipped on while the local write landed: do not
      // compound it with a sync push (or a pending-queue write).
      // The local year rides the next explicit/status push, whose
      // cloud row reads the stored year as fallback.
      return true;
    }
    // Push the filled year so other devices converge on it. The row
    // is rebuilt from the stored record when it parses; a record this
    // build cannot parse keeps its local fill and is left for a build
    // that understands it, exactly like _itemFromHive's contract.
    final item = _itemFromHive(patched);
    if (item == null) return true;
    try {
      await _remote.upsert(_cloudRow(uid, item, profileId));
      _clearPending(k, profileId);
    } catch (e) {
      ErrorReporting.error('mylist cloud release-year fill failed: $e');
      _markPending(k, profileId);
    }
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
    if (adding) {
      await _box.put(k, _stamped(m).toJson());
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
        await _remote.upsert(_cloudRow(uid, m, profileId));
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

  Map<String, dynamic> _cloudRow(String uid, MediaItem m, ProfileId profileId) => {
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
    // Release year rides the generic sync payload; older clients
    // ignore the extra key. Read the stored row as fallback so a
    // status push from a year-less in-memory item can never downgrade
    // a year another path already proved.
    // Parsed, not trusted: a MediaItem constructed past its assert
    // (release mode) with an absurd year must not send it.
    'release_year':
        parseReleaseYear(m.releaseYear) ??
        parseReleaseYear(_box.get(_key(m, profileId))?['releaseYear']),
    'added_at':
        (_box.get(_key(m, profileId))?['savedAtMs'] as num?)?.toInt() ??
        m.savedAtMs ??
        DateTime.now().millisecondsSinceEpoch,
  };

  /// Best-effort push of [m]'s current local watch status to its cloud row.
  /// Called after the user changes a status (the row already exists locally, so
  /// this just re-upserts it carrying the new status). Silent on failure — the
  /// next full sync re-sends it.
  Future<void> pushStatus(MediaItem m) async {
    final uid = _currentUserId();
    if (uid == null) return;
    final profileId = _profileId;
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
    final rawItem = <String, dynamic>{
      'id': row['item_id'],
      'title': row['title'],
      'cover': row['cover'],
      'coverHeaders': coverHeaders,
      'url': row['url'],
      'type': row['type'],
      'sourceId': row['source_id'],
      'savedAtMs':
          _box.get(
            _keyFromIds(row['source_id'], row['item_id'], profileId),
          )?['savedAtMs'] ??
          ((row['added_at'] as num?)?.toInt() == 0 ? null : row['added_at']),
      // A locally proven year wins over the cloud row (fill-if-
      // unknown, same rule as every other path); the cloud year only
      // fills a local unknown, and an invalid cloud value is unknown,
      // never a fabricated year.
      'releaseYear':
          parseReleaseYear(
            _box.get(
              _keyFromIds(row['source_id'], row['item_id'], profileId),
            )?['releaseYear'],
          ) ??
          parseReleaseYear(row['release_year']),
    };
    MediaItem item;
    try {
      item = MediaItem.fromJson(rawItem);
    } catch (_) {
      // Keep future/unknown types on disk so a later build can decode them.
      await _box.put(
        _keyFromIds(row['source_id'], row['item_id'], profileId),
        rawItem,
      );
      return;
    }
    final ids = trackerIdsFromItem(item);
    item = item.copyWith(
      malId: ids.malId,
      anilistId: ids.anilistId,
      tmdbId: ids.tmdbId,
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
