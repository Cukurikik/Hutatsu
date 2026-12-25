import 'dart:async';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';

import '../locator/service_locator.dart';
import '../tracker/tracker_item_url.dart';
import '../identity/metadata_provider_prefs.dart';
import '../identity/zmode_ids.dart';
import '../models/media_detail.dart';
import '../models/media_item.dart';
import '../supabase/supabase_service.dart';
import '../sync/personal_annotation_sync.dart';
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
  return parseReleaseYear(year: detail.year, startDate: detail.startDate);
}

/// [item] carrying its own year, or the detail's proven year when the
/// item has none — what a save from the detail page should store.
/// The year stays identity-guarded ([detailReleaseYearFor]); the
/// adult mark only ever rises, so a detail stating adult raises the
/// row and a silent detail never lowers evidence it already carries.
MediaItem itemWithDetailYear(MediaItem item, MediaDetail detail) {
  final year =
      validReleaseYear(item.releaseYear) ??
      detailReleaseYearFor(item, detail);
  final adult = item.isAdult || detail.isAdult;
  if (year == item.releaseYear && adult == item.isAdult) return item;
  return item.copyWith(releaseYear: year, isAdult: adult);
}

/// Transport seam over the `mylist` sync collection (Cloudflare
/// C5): rows are sync items keyed by profile/source/item, pushed
/// and pulled through the `hutatsu-sync` Worker + C3 RPCs by
/// [SyncEngine]. The row interface is unchanged so [MyListStore]'s
/// pending-queue/pull-merge logic stays unit-testable with a fake.
class MyListRemote {
  MyListRemote({SyncEngine? engine, PersonalAnnotationStore? annotations})
    : _engine = engine,
      _annotations = annotations;

  final SyncEngine? _engine;
  final PersonalAnnotationStore? _annotations;
  SyncEngine get _sync => requireSyncEngine(_engine);
  PersonalAnnotationStore? get _personal =>
      _annotations ?? PersonalAnnotationStore.shared;

  static String _itemId(String? profileId, Object? sourceId, Object? itemId) =>
      syncItemId([profileId ?? '', '$sourceId', '$itemId']);

  /// Annotation-store key for one list item (B3). The store bucket
  /// is already account+profile scoped; this key only has to name
  /// the title inside it, and reusing the sync item id keeps the
  /// two identities from ever drifting apart.
  static String personalItemKey(
    String? profileId,
    Object? sourceId,
    Object? itemId,
  ) => _itemId(profileId, sourceId, itemId);

  /// Merges any personal fields riding on a pulled row into the
  /// annotation store (opt-in + gate enforced there) and returns
  /// the row stripped of them, so notes/tags never land in the
  /// my-list box, its backups, or the UI row shape.
  Future<Map<String, dynamic>> _absorbPersonal(
    Map<String, dynamic> row,
    String? profileId,
  ) async {
    final annotation = personalAnnotationOf(row);
    if (annotation != null) {
      await _personal?.mergeRemote(
        'mylist',
        personalItemKey(profileId, row['source_id'], row['item_id']),
        annotation,
      );
    }
    return stripPersonalFields(row);
  }

  Future<void> upsert(Map<String, dynamic> row) async {
    final profileId = row['profile_id'] as String?;
    // B3: personal rating/note/tags ride along only when the
    // mylist collection is opted in for this account+profile;
    // exportWire re-checks opt-in + gate, and the engine strips
    // again at enqueue/push as defence in depth.
    final payload = stripPersonalFields(row);
    final wire = await _personal?.exportWire(
      'mylist',
      personalItemKey(profileId, row['source_id'], row['item_id']),
    );
    if (wire != null) payload[kPersonalFieldsKey] = wire;
    await _sync.enqueueUpsert(
      collection: 'mylist',
      itemId: _itemId(profileId, row['source_id'], row['item_id']),
      payload: payload,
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
    final rows = <Map<String, dynamic>>[];
    for (final item in await engine.effectiveItems('mylist')) {
      if (item.deleted ||
          item.payload == null ||
          !syncRowInProfile(item.payload!, profileId)) {
        continue;
      }
      rows.add(await _absorbPersonal(syncRowOf(item), profileId));
    }
    return rows;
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
          'row': await _absorbPersonal(
            {...item.payload!, 'sync_version': item.serverSeq},
            profileId,
          ),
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
        keys.add(_exactIdKey('$sourceId', '$itemId'));
        continue;
      }
      final parts = item.itemId.split('/');
      if (parts.length < 3) continue;
      keys.add(
        _exactIdKey(
          Uri.decodeComponent(parts[1]),
          Uri.decodeComponent(parts[2]),
        ),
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

/// Length-prefixed exact identity (`ml1:<len>:<source>:<len>:<id>`):
/// a source or id containing `::` can never impersonate another
/// row the way the old `sourceId::id` join allowed (`a::b`+`c`
/// vs `a`+`b::c` were one string). Used for the Hive storage key
/// and for tombstone identity sets.
String _exactIdKey(String sourceId, String itemId) =>
    'ml1:${sourceId.length}:$sourceId:${itemId.length}:$itemId';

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

  // Siklus236: syncMeta bisa terbuka dynamic/Object?/Object
  // jalur lain (dibagi watch/read/my_list), tipe asing, atau
  // tertutup; Hive.box polos throw pada semuanya. Whitelist
  // tiga tipe sah saja; asing/tertutup inert zero-write, box
  // asing utuh tanpa reopen, pending/cursor/pull-ts
  // fail-closed default lalu tertimpa sah.
  static _SyncMetaBox get _meta {
    if (Hive.isBoxOpen(syncMetaBox)) {
      for (final open in <_SyncMetaBox Function()>[
        () => _SyncMetaBox.of(Hive.box<dynamic>(syncMetaBox)),
        () => _SyncMetaBox.of(Hive.box<Object?>(syncMetaBox)),
        () => _SyncMetaBox.of(Hive.box<Object>(syncMetaBox)),
      ]) {
        try {
          return open();
        } on HiveError {
          continue;
        }
      }
    }
    return const _SyncMetaBox.inert();
  }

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
      final meta = _meta;
      for (final key in meta.keys.toList()) {
        final value = '$key';
        if (_isMyListSyncMetaKey(value)) {
          await meta.delete(key);
        }
      }
    }
  }

  // Siklus131: box bisa sudah terbuka Box<dynamic>/
  // Box<Object?>/Box<Object> oleh jalur lain, atau tipe
  // asing (Box<String>/List/skalar) - Hive.box<Map> throw
  // HiveError dan abort all/contains/toggle/remove/
  // clearLocal (pola siklus118-130). Baca/tulis lewat tipe
  // yang benar-benar terbuka; tipe asing/tutup fail-closed
  // (keys kosong, get null, put/delete/clear no-op, box
  // asing utuh).
  _MyListBox get _box {
    if (!Hive.isBoxOpen(boxName)) {
      return const _MyListBox.unavailable();
    }
    for (final open in <_MyListBox Function()>[
      () => _MyListBox.of(Hive.box<Map>(boxName)),
      () => _MyListBox.of(Hive.box<dynamic>(boxName)),
      () => _MyListBox.of(Hive.box<Object?>(boxName)),
      () => _MyListBox.of(Hive.box<Object>(boxName)),
    ]) {
      try {
        return open();
      } on HiveError {
        continue;
      }
    }
    return const _MyListBox.unavailable();
  }

  /// Storage key: length-prefixed anti-forge spelling, profile
  /// scoped. Rows saved by older builds sit under the legacy
  /// `sourceId::id` join; every read below dual-reads that
  /// spelling, but only when the stored row's own sourceId/id
  /// match exactly — the legacy join is forgeable, so the row
  /// physically under it may be the forge twin (`a::b`+`c` vs
  /// `a`+`b::c`), and that twin is a different title. Writes
  /// land on the new key and migrate an exact legacy row over;
  /// deletes remove both spellings of the exact row and never
  /// the forge twin sharing the legacy key.
  String _key(MediaItem m, [ProfileId? profileId]) =>
      _keyFromIds(m.sourceId, m.id, profileId ?? _profileId);

  String _keyFromIds(Object? sourceId, Object? itemId, ProfileId profileId) =>
      profileScopedKey(
        profileId,
        hiveKey(_exactIdKey('$sourceId', '$itemId')),
      );

  String _legacyKeyFromIds(
    Object? sourceId,
    Object? itemId,
    ProfileId profileId,
  ) => profileScopedKey(profileId, hiveKey('$sourceId::$itemId'));

  /// The status store keys its own box by the legacy join, so
  /// status hydration callbacks keep that spelling even though
  /// the list box moved to the anti-forge key.
  String _statusKeyFromIds(
    Object? sourceId,
    Object? itemId,
    ProfileId profileId,
  ) => _legacyKeyFromIds(sourceId, itemId, profileId);

  static bool _rowMatches(Map? raw, Object? sourceId, Object? itemId) =>
      raw != null &&
      raw['sourceId'] is String &&
      raw['id'] is String &&
      raw['sourceId'] == '$sourceId' &&
      raw['id'] == '$itemId';

  /// Every stored row for the exact source+id in [profileId]'s
  /// bucket, new spelling first, then an exact legacy row. Both
  /// can exist at once (a restore or an older build wrote the
  /// legacy spelling beside the new one); callers that read
  /// evidence merge the duplicate instead of ignoring it.
  List<({String key, Map raw, bool isNew})> _exactRows(
    Object? sourceId,
    Object? itemId,
    ProfileId profileId,
  ) {
    final out = <({String key, Map raw, bool isNew})>[];
    final current = _keyFromIds(sourceId, itemId, profileId);
    final legacy = _legacyKeyFromIds(sourceId, itemId, profileId);
    final currentRaw = _box.get(current);
    if (_rowMatches(currentRaw, sourceId, itemId)) {
      out.add((key: current, raw: currentRaw!, isNew: true));
    }
    if (legacy != current) {
      final legacyRaw = _box.get(legacy);
      if (_rowMatches(legacyRaw, sourceId, itemId)) {
        out.add((key: legacy, raw: legacyRaw!, isNew: false));
      }
    }
    return out;
  }

  /// The stored row for the exact source+id in [profileId]'s
  /// bucket: new key first, then an exact legacy row.
  ({String key, Map raw})? _findRow(
    Object? sourceId,
    Object? itemId,
    ProfileId profileId,
  ) {
    final rows = _exactRows(sourceId, itemId, profileId);
    return rows.isEmpty ? null : (key: rows.first.key, raw: rows.first.raw);
  }

  /// Smart evidence from a duplicate row folded into [primary]:
  /// a valid year the primary lacks, adult OR, and the other
  /// smart fields only where the primary states none. Display
  /// fields stay the primary's — the new-spelling row is the
  /// live one, the legacy duplicate only contributes evidence
  /// it alone carries.
  Map<String, dynamic> _mergeSmartEvidenceRaw(
    Map primary,
    Map? secondary,
  ) {
    final out = Map<String, dynamic>.from(primary);
    if (secondary == null) return out;
    out['releaseYear'] =
        _cloudYear(out['releaseYear']) ??
        _cloudYear(secondary['releaseYear']) ??
        out['releaseYear'];
    if (secondary['isAdult'] == true) out['isAdult'] = true;
    out['imdbId'] =
        _cloudText(out['imdbId']) ??
        _cloudText(secondary['imdbId']) ??
        out['imdbId'];
    out['genres'] =
        _cloudGenres(out['genres']) ??
        _cloudGenres(secondary['genres']) ??
        out['genres'];
    out['score'] =
        _cloudScore(out['score']) ??
        _cloudScore(secondary['score']) ??
        out['score'];
    out['savedFrom'] =
        _cloudText(out['savedFrom']) ??
        _cloudText(secondary['savedFrom']) ??
        out['savedFrom'];
    return out;
  }

  /// Preserve a row that states no usable identity under a
  /// quarantine key in the same profile bucket, so a put over
  /// its key never destroys it. It stays visible in [all]
  /// exactly as it was under the occupied key.
  Future<void> _quarantineOccupant(
    String key,
    Map raw,
    ProfileId profileId,
  ) async {
    var n = 0;
    while (true) {
      final quarantine = profileScopedKey(
        profileId,
        hiveKey('mq1:${key.length}:$key:$n'),
      );
      if (quarantine != key && !_box.containsKey(quarantine)) {
        await _box.put(quarantine, raw);
        await _box.delete(key);
        return;
      }
      n++;
    }
  }

  /// Before a put lands on [key] for the exact source+id, move
  /// a mismatched occupant — a different title physically
  /// sitting under this spelling (cross-spelling restore,
  /// hashed-key collision) — to its own anti-forge key, so the
  /// put never clobbers it. An exact duplicate already at the
  /// occupant's home absorbs its evidence; a legacy duplicate
  /// of the occupant folds in too. Cycles and identity-less
  /// rows quarantine instead of looping or being destroyed.
  Future<void> _relocateMismatchOccupant(
    String key,
    Object? sourceId,
    Object? itemId,
    ProfileId profileId, [
    Set<String>? visited,
  ]) async {
    final raw = _box.get(key);
    if (raw == null || _rowMatches(raw, sourceId, itemId)) return;
    final occupantSource = raw['sourceId'];
    final occupantId = raw['id'];
    if (occupantSource is! String || occupantId is! String) {
      await _quarantineOccupant(key, raw, profileId);
      return;
    }
    final home = _keyFromIds(occupantSource, occupantId, profileId);
    final seen = visited ?? <String>{};
    if (home == key || seen.contains(home)) {
      await _quarantineOccupant(key, raw, profileId);
      return;
    }
    seen.add(key);
    await _relocateMismatchOccupant(
      home,
      occupantSource,
      occupantId,
      profileId,
      seen,
    );
    final legacy = _legacyKeyFromIds(occupantSource, occupantId, profileId);
    final legacyRaw = (legacy == key || legacy == home)
        ? null
        : _box.get(legacy);
    final hasLegacyDuplicate = _rowMatches(
      legacyRaw,
      occupantSource,
      occupantId,
    );
    final homeRaw = _box.get(home);
    if (homeRaw == null) {
      await _box.put(
        home,
        hasLegacyDuplicate
            ? _mergeSmartEvidenceRaw(raw, legacyRaw)
            : Map<String, dynamic>.from(raw),
      );
    } else if (_rowMatches(homeRaw, occupantSource, occupantId)) {
      var merged = _mergeSmartEvidenceRaw(homeRaw, raw);
      if (hasLegacyDuplicate) {
        merged = _mergeSmartEvidenceRaw(merged, legacyRaw);
      }
      await _box.put(home, merged);
    } else {
      await _quarantineOccupant(key, raw, profileId);
      return;
    }
    // Delete old keys only while they still hold this exact
    // row: cross-spelling (exact(A) == legacy(B)) relocation
    // can swap a different title onto either key meanwhile.
    if (hasLegacyDuplicate &&
        _rowMatches(_box.get(legacy), occupantSource, occupantId)) {
      await _box.delete(legacy);
    }
    if (_rowMatches(_box.get(key), occupantSource, occupantId)) {
      await _box.delete(key);
    }
  }

  bool _containsIds(Object? sourceId, Object? itemId, ProfileId profileId) =>
      _findRow(sourceId, itemId, profileId) != null;

  /// Move an exact legacy row onto the new key (a write just
  /// landed for this title). A legacy key holding the forge
  /// twin is left alone; an exact duplicate under both
  /// spellings collapses to the new key with the legacy row's
  /// smart evidence merged in (year the new row lacks, adult
  /// OR), never dropped. A mismatched occupant on the new key
  /// relocates to its own key first.
  Future<void> _migrateLegacyRow(
    Object? sourceId,
    Object? itemId,
    ProfileId profileId,
  ) async {
    final legacy = _legacyKeyFromIds(sourceId, itemId, profileId);
    final current = _keyFromIds(sourceId, itemId, profileId);
    if (legacy == current) return;
    final raw = _box.get(legacy);
    if (!_rowMatches(raw, sourceId, itemId)) return;
    await _relocateMismatchOccupant(current, sourceId, itemId, profileId);
    final existing = _box.get(current);
    if (existing == null) {
      await _box.put(current, raw!);
    } else if (_rowMatches(existing, sourceId, itemId)) {
      await _box.put(current, _mergeSmartEvidenceRaw(existing, raw));
    } else {
      return; // occupant could not move; never overwrite it
    }
    if (_rowMatches(_box.get(legacy), sourceId, itemId)) {
      await _box.delete(legacy);
    }
  }

  /// Delete both spellings of the exact row; a forge twin under
  /// the legacy key (or a mismatched row under the new key)
  /// survives.
  Future<void> _deleteRowBoth(
    Object? sourceId,
    Object? itemId,
    ProfileId profileId,
  ) async {
    for (final key in {
      _keyFromIds(sourceId, itemId, profileId),
      _legacyKeyFromIds(sourceId, itemId, profileId),
    }) {
      if (_rowMatches(_box.get(key), sourceId, itemId)) {
        await _box.delete(key);
      }
    }
  }

  /// Clear pending-add marks for the exact row after a
  /// successful push: the new spelling always, the legacy
  /// spelling only when it cannot belong to the forge twin
  /// (its row is absent or exact).
  void _clearPendingFor(
    Object? sourceId,
    Object? itemId,
    ProfileId profileId,
  ) {
    _clearPending(_keyFromIds(sourceId, itemId, profileId), profileId);
    // Cross-spelling: legacy(B) can spell exact(A) verbatim.
    // That pending entry is A's exact mark, never B's legacy
    // one — clearing it as B's would lose A's pending add.
    if (_legacyIsExactOfOther(sourceId, itemId)) return;
    final legacy = _legacyKeyFromIds(sourceId, itemId, profileId);
    final raw = _box.get(legacy);
    if (raw == null || _rowMatches(raw, sourceId, itemId)) {
      _clearPending(legacy, profileId);
    }
  }

  /// Whether the legacy join for this title verbatim spells
  /// the exact length-prefixed identity of a DIFFERENT title
  /// (legacy(B) == exact(A)). Such a string is read as A's
  /// exact spelling wherever pending marks are matched or
  /// cleared; B's legacy interpretation is skipped.
  bool _legacyIsExactOfOther(Object? sourceId, Object? itemId) {
    final parsed = _parseExactDeleteKey('$sourceId::$itemId');
    return parsed != null &&
        (parsed.sourceId != '$sourceId' || parsed.itemId != '$itemId');
  }

  /// Whether pending storage key [k] verbatim spells the
  /// exact key of a title other than source+id — including a
  /// foreign spelling that is neither this row's exact nor
  /// legacy key. Hashed keys cannot be parsed back; the
  /// legacy-spelling check at the call sites covers those.
  bool _pendingKeyIsExactOfOther(
    String k,
    Object? sourceId,
    Object? itemId,
    ProfileId profileId,
  ) {
    final prefix = profileId == kDefaultProfileId
        ? ''
        : profileScopePrefix(profileId);
    final rest = prefix.isNotEmpty && k.startsWith(prefix)
        ? k.substring(prefix.length)
        : k;
    final parsed = _parseExactDeleteKey(rest);
    return parsed != null &&
        (parsed.sourceId != '$sourceId' || parsed.itemId != '$itemId');
  }

  /// Exact pending identities from the rows the pending keys
  /// physically name. A key that verbatim spells another
  /// title's exact key names that other title's pending add,
  /// not this row's — skipped.
  Set<(String, String)> _pendingIdentities(
    Set<String> pending,
    ProfileId profileId,
  ) => {
    for (final k in pending)
      if (_box.get(k) case final Map raw
          when raw['sourceId'] is String &&
              raw['id'] is String &&
              !_pendingKeyIsExactOfOther(
                k,
                raw['sourceId'],
                raw['id'],
                profileId,
              ) &&
              !(k ==
                      _legacyKeyFromIds(
                        raw['sourceId'],
                        raw['id'],
                        profileId,
                      ) &&
                  _legacyIsExactOfOther(raw['sourceId'], raw['id'])))
        ('${raw['sourceId']}', '${raw['id']}'),
  };

  bool contains(MediaItem m) => _containsIds(m.sourceId, m.id, _profileId);

  List<MediaItem> all() => _allFor(EntityId(_profileId));

  List<MediaItem> _allFor(EntityId id) {
    final profileId = ProfileId(id);
    final out = <MediaItem>[];
    final raws = <Map>[];
    final indexByIdentity = <(String, String), int>{};
    final newSpelling = <bool>[];
    // Smart evidence from a duplicate row this build cannot
    // decode whole (raw genres as a JSON string, score as a
    // double, ...): the row itself stays skipped, but its
    // valid raw evidence still folds into the decoded twin.
    final undecodableEvidence = <(String, String), Map>{};
    void foldEvidence(int index, Map secondaryRaw) {
      final mergedRaw = _mergeSmartEvidenceRaw(raws[index], secondaryRaw);
      raws[index] = mergedRaw;
      out[index] = _itemFromHive(mergedRaw) ?? out[index];
    }

    for (final key in _box.keys) {
      if (!profileOwnsKey(key, profileId)) continue;
      final raw = _box.get(key);
      if (raw is! Map) continue;
      final item = _itemFromHive(raw);
      if (item == null) {
        if (raw['sourceId'] is String && raw['id'] is String) {
          final identity = ('${raw['sourceId']}', '${raw['id']}');
          final existing = indexByIdentity[identity];
          if (existing != null) {
            foldEvidence(existing, raw);
          } else {
            final stashed = undecodableEvidence[identity];
            undecodableEvidence[identity] = stashed == null
                ? raw
                : _mergeSmartEvidenceRaw(stashed, raw);
          }
        }
        continue;
      }
      final identity = ('${item.sourceId}', '${item.id}');
      final isNew = key == _key(item, profileId);
      final existing = indexByIdentity[identity];
      if (existing == null) {
        indexByIdentity[identity] = out.length;
        out.add(item);
        raws.add(raw);
        newSpelling.add(isNew);
        final stashed = undecodableEvidence.remove(identity);
        if (stashed != null) foldEvidence(out.length - 1, stashed);
      } else if (isNew && !newSpelling[existing]) {
        // Same exact title under both spellings: the new-key
        // row is the live one (display fields stay its), and
        // every smart field only the duplicate states validly
        // — year, adult, imdb, genres, score, savedFrom, read
        // from the raw rows so corrupt-typed evidence counts
        // exactly as the cloud validators judge it — folds in
        // instead of vanishing with the dedupe.
        final duplicateRaw = raws[existing];
        out[existing] = item;
        raws[existing] = raw;
        newSpelling[existing] = true;
        foldEvidence(existing, duplicateRaw);
      } else {
        foldEvidence(existing, raw);
      }
    }
    return out;
  }

  static const String _seedFlagPrefix = 'mylist_seeded_';

  /// Uploads local list items to the cloud under the CURRENT account.
  /// A title the cloud does not have is pushed whole. A title the
  /// cloud already has is normally left alone — its status and
  /// metadata are never overwritten — with one exception: when
  /// the cloud row's smart fields are still empty/false (written
  /// by an older build) and the local row carries that evidence,
  /// a merge upsert fills only the missing evidence in, keeping
  /// the cloud's title/status/added_at and any smart evidence it
  /// already has. No local evidence, no write. Additive —
  /// deletes nothing. Seeds a fresh device / backfills a list
  /// orphaned by the Appwrite→Supabase move. Returns
  /// (pushed, failed): `pushed` counts only upserts that actually
  /// landed (skips are not pushes), `failed` counts upserts that
  /// errored (or a cloud read that failed) so the caller can
  /// tell whether the push was complete.
  Future<({int pushed, int failed})> pushAllLocalToCloud() async {
    final uid = _currentUserId();
    if (uid == null) return (pushed: 0, failed: 0);
    final profileId = _profileId;
    final cloudRows = <(String, String), Map<String, dynamic>>{};
    final deletedKeys = <String>{};
    var readOk = true;
    try {
      for (final r in await _remote.listFor(
        uid,
        profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
      )) {
        cloudRows[('${r['source_id']}', '${r['item_id']}')] = r;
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
    final pending = pendingKeys(profileId);
    // Pending identities from the rows the pending keys (either
    // spelling) physically name, exactly: a legacy-spelled
    // pending add for the forge twin must not count as this
    // title's pending add and resurrect a cloud delete.
    final pendingIdentities = _pendingIdentities(pending, profileId);
    var pushed = 0, failed = 0;
    for (final m in _allFor(EntityId(profileId))) {
      final cloud = cloudRows[('${m.sourceId}', '${m.id}')];
      if (cloud != null && !_cloudNeedsSmartBackfill(cloud, m, profileId)) {
        // Already in cloud, nothing to fill — don't clobber.
        // A duplicate under both spellings still collapses
        // locally with its evidence merged into the new key.
        if (_exactRows(m.sourceId, m.id, profileId).length > 1) {
          await _migrateLegacyRow(m.sourceId, m.id, profileId);
        }
        continue;
      }
      if (cloud == null &&
          _pendingDeleteMatches(deletedKeys, m.sourceId, m.id) &&
          !pending.contains(_key(m, profileId)) &&
          !pendingIdentities.contains(('${m.sourceId}', '${m.id}'))) {
        continue; // don't resurrect a cloud delete from a stale local cache
      }
      try {
        await _remote.upsert(_cloudRow(uid, m, profileId, cloudRow: cloud));
        pushed++;
        await _migrateLegacyRow(m.sourceId, m.id, profileId);
        _clearPendingFor(m.sourceId, m.id, profileId);
        _clearExactPendingDelete(m.sourceId, m.id, profileId);
      } catch (_) {
        failed++;
      }
    }
    return (pushed: pushed, failed: failed);
  }

  /// Whether [cloud] is missing smart evidence the local row
  /// for [m] actually carries: a cloud year/imdb/genres/score/
  /// saved_from that reads as no evidence while local states
  /// one, or an unmarked cloud row for a locally adult title.
  /// Evidence the cloud already has (even a different year) is
  /// not "missing" and never triggers a rewrite on its own.
  bool _cloudNeedsSmartBackfill(
    Map<String, dynamic> cloud,
    MediaItem m,
    ProfileId profileId,
  ) {
    // Both spellings count: evidence only the legacy duplicate
    // carries still triggers (and fills) the backfill.
    final rows = _exactRows(m.sourceId, m.id, profileId);
    final storedRaw = rows.isEmpty ? null : rows.first.raw;
    final stored = storedRaw == null ? null : _itemFromHive(storedRaw);
    final altRaw = rows.length > 1 ? rows[1].raw : null;
    final alt = altRaw == null ? null : _itemFromHive(altRaw);
    bool missing(Object? cloudValue, Object? a, Object? b, Object? c) =>
        cloudValue == null && (a != null || b != null || c != null);
    return missing(
          _cloudYear(cloud['release_year']),
          validReleaseYear(m.releaseYear),
          validReleaseYear(stored?.releaseYear),
          validReleaseYear(alt?.releaseYear) ??
              _cloudYear(altRaw?['releaseYear']),
        ) ||
        (cloud['is_adult'] != true &&
            (m.isAdult ||
                (stored?.isAdult ?? false) ||
                (alt?.isAdult ?? altRaw?['isAdult'] == true))) ||
        missing(
          _cloudText(cloud['imdb_id']),
          _cloudText(m.imdbId),
          _cloudText(stored?.imdbId),
          _cloudText(alt?.imdbId) ?? _cloudText(altRaw?['imdbId']),
        ) ||
        missing(
          _cloudGenres(cloud['genres']),
          _cloudGenres(m.genres),
          _cloudGenres(stored?.genres),
          _cloudGenres(alt?.genres) ?? _cloudGenres(altRaw?['genres']),
        ) ||
        missing(
          _cloudScore(cloud['score']),
          _cloudScore(m.score),
          _cloudScore(stored?.score),
          _cloudScore(alt?.score) ?? _cloudScore(altRaw?['score']),
        ) ||
        missing(
          _cloudText(cloud['saved_from']),
          _cloudText(m.savedFrom),
          _cloudText(stored?.savedFrom),
          _cloudText(alt?.savedFrom) ?? _cloudText(altRaw?['savedFrom']),
        );
  }

  /// One-time-per-account backfill: push the local list up BEFORE the first
  /// (destructive) [pullFromCloud] can run, so a sparse/orphaned cloud can't
  /// wipe a device's local My List. Guarded by a per-account flag in
  /// [syncMetaBox]; the flag is only set once a push completes with no failures,
  /// so an offline attempt retries next launch. No-op after it succeeds once.
  Future<void> seedCloudIfNeeded() async {
    final uid = _currentUserId();
    if (uid == null || !Hive.isBoxOpen(syncMetaBox)) return;
    final box = _meta;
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
        // Only String/String entries survive: a mistyped or
        // legacy entry must not stringify into a junk header
        // ('123': 'true', 'X': 'null') sent on cover fetches.
        m['coverHeaders'] = {
          for (final e in h.entries)
            if (e.key is String && e.value is String)
              e.key as String: e.value as String,
        };
      }
      return MediaItem.fromJson(m);
    } catch (_) {
      return null;
    }
  }

  /// Ensure [m] is listed (status sheet implies membership). Guests
  /// save locally + pending; offline writes stay local and retry.
  Future<void> add(MediaItem m) async {
    final uid = _currentUserId();
    final profileId = _profileId;
    if (_containsIds(m.sourceId, m.id, profileId)) {
      // Already listed: merge new evidence (year/adult mark) into
      // the stored row, push best-effort; no evidence, no write.
      if (await _mergeEvidence(m, profileId)) {
        if (uid == null) return _markPending(_key(m, profileId), profileId);
        try {
          await _remote.upsert(_cloudRow(uid, m, profileId));
          _clearPendingFor(m.sourceId, m.id, profileId);
          _clearExactPendingDelete(m.sourceId, m.id, profileId);
        } catch (_) {
          _markPending(_key(m, profileId), profileId);
        }
      }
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
    var valid = validReleaseYear(year);
    if (valid == null) return false;
    if (automatic && IncognitoMode.on) return false;
    // Capture the account+profile identity up front: the Hive write
    // below awaits, and an account switch landing in that window
    // must not push this profile's row into the new account.
    final uid = _currentUserId();
    final profileId = _profileId;
    // Exact rows in either spelling (ml1 or legacy): a foreign
    // occupant under a colliding key is never patched.
    final rows = _exactRows(m.sourceId, m.id, profileId);
    if (rows.isEmpty) return false;
    final k = rows.first.key;
    final stored = rows.first.raw;
    if (parseReleaseYearValue(stored['releaseYear']) != null) return false;
    // A legacy duplicate that already proved a year outranks the
    // incoming one: fill with the proven year, never a conflict.
    if (rows.length > 1) {
      valid = parseReleaseYearValue(rows[1].raw['releaseYear']) ?? valid;
    }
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

  /// Merge incoming year/adult evidence into the stored row for
  /// [m]. The stored proven year wins (fill-if-unknown: a
  /// conflicting incoming year never replaces it); an incoming
  /// year only fills a stored unknown. Adult only rises (OR):
  /// an unmarked incoming copy never lowers a stored adult
  /// mark. Everything else — savedAtMs included — is the stored
  /// row's, untouched. Returns whether anything changed.
  Future<bool> _mergeEvidence(MediaItem m, ProfileId profileId) async {
    final rows = _exactRows(m.sourceId, m.id, profileId);
    if (rows.isEmpty) return false;
    final found = rows.first;
    final stored = _itemFromHive(found.raw);
    if (stored == null) return false;
    // A legacy duplicate beside the live row contributes its
    // evidence too, and collapses into the new key on this
    // write even when the incoming copy adds nothing new.
    final duplicateRaw = rows.length > 1 ? rows[1].raw : null;
    final base =
        _itemFromHive(_mergeSmartEvidenceRaw(found.raw, duplicateRaw)) ??
        stored;
    final year =
        validReleaseYear(base.releaseYear) ??
        validReleaseYear(m.releaseYear);
    final adult = base.isAdult || m.isAdult;
    final merged = base.copyWith(releaseYear: year, isAdult: adult);
    final changed =
        merged.releaseYear != stored.releaseYear ||
        merged.isAdult != stored.isAdult ||
        merged.imdbId != stored.imdbId ||
        merged.genres.join('\u0000') != stored.genres.join('\u0000') ||
        merged.score != stored.score ||
        merged.savedFrom != stored.savedFrom;
    if (!changed && duplicateRaw == null) return false;
    // The heal is a write, so an exact legacy row migrates to
    // the anti-forge key with its evidence merged in; a
    // mismatched occupant on that key relocates first.
    final key = _key(m, profileId);
    await _relocateMismatchOccupant(key, m.sourceId, m.id, profileId);
    await _box.put(key, merged.toJson());
    if (found.key != key &&
        _rowMatches(_box.get(found.key), m.sourceId, m.id)) {
      await _box.delete(found.key);
    }
    if (duplicateRaw != null &&
        rows[1].key != key &&
        _rowMatches(_box.get(rows[1].key), m.sourceId, m.id)) {
      await _box.delete(rows[1].key);
    }
    revision.value++;
    return changed;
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
    // Provider prefs are registered beside the catalogue repository
    // in injector_zmode, so this stamps the same name the repository
    // would, without playback importing zmode.
    final prefs = sl.isRegistered<MetadataProviderPrefs>()
        ? sl<MetadataProviderPrefs>()
        : null;
    final name = prefs == null
        ? null
        : metadataProviderNameForKind(c.kind,
            anime: prefs.anime, video: prefs.video);
    return name == null ? out : out.copyWith(savedFrom: name);
  }

  /// Remove [m] from the list (no-op if absent).
  Future<void> remove(MediaItem m) async {
    if (!contains(m)) return;
    await toggle(m);
  }

  Future<void> toggle(MediaItem m) async {
    final profileId = _profileId;
    final k = _key(m, profileId);
    final adding = !_containsIds(m.sourceId, m.id, profileId);
    final uid = _currentUserId();
    final stamped = adding ? _stamped(m) : m;
    if (adding) {
      // A mismatched occupant under this spelling is another
      // title; it relocates to its own key before the put.
      await _relocateMismatchOccupant(k, m.sourceId, m.id, profileId);
      await _box.put(k, stamped.toJson());
    } else {
      await _deleteRowBoth(m.sourceId, m.id, profileId);
    }
    revision.value++;
    if (uid == null) {
      // Guest add: pending shields + pushes after sign-in. Guest
      // remove: local-only, never a pending delete; drop add mark.
      if (adding) _markPending(k, profileId);
      if (!adding) _clearPendingFor(m.sourceId, m.id, profileId);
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
      _clearPendingFor(m.sourceId, m.id, profileId); // synced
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

  Map<String, dynamic> _cloudRow(
    String uid,
    MediaItem m,
    ProfileId profileId, {
    Map<String, dynamic>? cloudRow,
  }) {
    // Merge with the stored row so a push from a bare copy
    // (status push, heal — empty title/url, no cover/headers, a
    // default type) never clobbers what the saved row carries:
    // display fields are incoming non-empty else stored, type
    // is the stored row's whenever one exists (a bare copy's
    // type is a default, not evidence, and the stored row is
    // what the list shows), year is the incoming valid year
    // else the stored one, adult is OR, every other smart
    // field is incoming non-null else stored.
    //
    // With [cloudRow] (the pushAll backfill merge) the cloud
    // row is the base instead: its non-empty title/cover/
    // headers/url/type/status/added_at and any smart evidence
    // it already has win, and local values only fill what the
    // cloud is missing — filling evidence must not rewrite
    // the row another device saved.
    final localRows = _exactRows(m.sourceId, m.id, profileId);
    final localRaw = localRows.isEmpty ? null : localRows.first.raw;
    final local = localRaw == null ? null : _itemFromHive(localRaw);
    // A legacy duplicate beside the live row contributes the
    // smart evidence the live row lacks (year, adult OR, …).
    final altRaw = localRows.length > 1 ? localRows[1].raw : null;
    final alt = altRaw == null ? null : _itemFromHive(altRaw);
    String? text(Object? v) =>
        v is String && v.trim().isNotEmpty ? v : null;
    final cloudTitle = text(cloudRow?['title']);
    final cloudCover = text(cloudRow?['cover']);
    final cloudUrl = text(cloudRow?['url']);
    final cloudType = text(cloudRow?['type']);
    final localStatus = _statusOf?.call(m);
    final cloudAddedAt = (cloudRow?['added_at'] as num?)?.toInt();
    return {
      'user_key': uid,
      if (profileId != kDefaultProfileId) 'profile_id': profileId,
      'item_id': m.id,
      'source_id': m.sourceId,
      'title':
          cloudTitle ?? text(m.title) ?? text(local?.title) ?? m.title,
      'cover':
          cloudCover ??
          text(m.cover) ??
          text(local?.cover) ??
          m.cover ??
          local?.cover,
      // AY18: extension coverHeaders can carry Cookie/API keys and
      // never ride sync (same rule as LAN transfer); they stay in
      // the local row on this device. Null purges legacy uploads.
      'cover_headers': null,
      'url': cloudUrl ?? text(m.url) ?? text(local?.url) ?? m.url,
      'type': cloudType ?? local?.type.name ?? m.type.name,
      // Watch status (Watching/Completed/…) rides on the same
      // row so it survives reinstalls + syncs across devices.
      // Honest limit: without a cloud row to merge against,
      // this is exactly what the local status store says —
      // including null when the title has no local status (or
      // no status store is wired), and an upsert carrying null
      // clears the cloud status. Callers that must preserve a
      // cloud status they cannot see locally go through the
      // backfill merge above, which keeps the cloud's.
      'status':
          cloudRow == null
              ? localStatus
              : (text(cloudRow['status']) ?? localStatus),
      'added_at':
          (cloudAddedAt != null && cloudAddedAt > 0)
              ? cloudAddedAt
              : (localRaw?['savedAtMs'] as num?)?.toInt() ??
                    m.savedAtMs ??
                    DateTime.now().millisecondsSinceEpoch,
      // Smart-collection evidence, so a reinstall / second
      // device judges year rules and the kids gate from the
      // same facts instead of starting unknown/unmarked. In a
      // backfill merge, evidence the cloud already has wins;
      // local evidence only fills the gaps.
      'release_year':
          _cloudYear(cloudRow?['release_year']) ??
          validReleaseYear(m.releaseYear) ??
          validReleaseYear(local?.releaseYear) ??
          validReleaseYear(alt?.releaseYear) ??
          _cloudYear(altRaw?['releaseYear']),
      'is_adult':
          cloudRow?['is_adult'] == true ||
          m.isAdult ||
          (local?.isAdult ?? false) ||
          (alt?.isAdult ?? altRaw?['isAdult'] == true),
      'imdb_id':
          _cloudText(cloudRow?['imdb_id']) ??
          _cloudText(m.imdbId) ??
          _cloudText(local?.imdbId) ??
          _cloudText(alt?.imdbId) ??
          _cloudText(altRaw?['imdbId']),
      'genres':
          _cloudGenres(cloudRow?['genres']) ??
          _cloudGenres(m.genres) ??
          _cloudGenres(local?.genres) ??
          _cloudGenres(alt?.genres) ??
          _cloudGenres(altRaw?['genres']),
      'score':
          _cloudScore(cloudRow?['score']) ??
          _cloudScore(m.score) ??
          _cloudScore(local?.score) ??
          _cloudScore(alt?.score) ??
          _cloudScore(altRaw?['score']),
      'saved_from':
          _cloudText(cloudRow?['saved_from']) ??
          _cloudText(m.savedFrom) ??
          _cloudText(local?.savedFrom) ??
          _cloudText(alt?.savedFrom) ??
          _cloudText(altRaw?['savedFrom']),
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
      await _migrateLegacyRow(m.sourceId, m.id, profileId);
      _clearPendingFor(m.sourceId, m.id, profileId);
      _clearExactPendingDelete(m.sourceId, m.id, profileId);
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
    final raw = _meta.get(_metaKey(_pendingKey, profileId));
    return raw is List ? raw.map((e) => '$e').toSet() : <String>{};
  }

  void _markPending(String k, [ProfileId? profileId]) {
    if (!Hive.isBoxOpen(syncMetaBox)) return;
    final key = _metaKey(_pendingKey, profileId);
    final s = pendingKeys(profileId)..add(k);
    _meta.put(key, s.toList());
  }

  void _clearPending(String k, [ProfileId? profileId]) {
    if (!Hive.isBoxOpen(syncMetaBox)) return;
    final key = _metaKey(_pendingKey, profileId);
    final s = pendingKeys(profileId);
    if (s.remove(k)) _meta.put(key, s.toList());
  }

  /// Titles whose cloud DELETE failed. A later pull must not
  /// resurrect them, and [retryPending] re-sends the delete.
  /// New marks spell the exact length-prefixed identity
  /// (`ml1:<len>:<source>:<len>:<id>`), so the forge pair
  /// `a::b`+`c` / `a`+`b::c` never share one pending delete
  /// the way the old `sourceId::itemId` join allowed. Entries
  /// written before that spelling existed are read as-is:
  /// only a pre-update entry can still carry the legacy join,
  /// and it is parsed/matched exactly as the old build wrote
  /// it — its inherent ambiguity is not reinterpreted.
  Set<String> pendingDeleteKeys([ProfileId? profileId]) {
    if (!Hive.isBoxOpen(syncMetaBox)) return <String>{};
    final raw = _meta.get(_metaKey(_pendingDeleteKey, profileId));
    return raw is List ? raw.map((e) => '$e').toSet() : <String>{};
  }

  String _deleteKey(SourceId sourceId, ItemId itemId) =>
      _exactIdKey('$sourceId', '$itemId');

  String _legacyDeleteKey(Object? sourceId, Object? itemId) =>
      '$sourceId::$itemId';

  /// Whether [keys] holds a pending delete for the exact
  /// source+id, in either spelling: the exact mark, or a
  /// pre-update legacy entry spelling this title's old join.
  bool _pendingDeleteMatches(
    Set<String> keys,
    Object? sourceId,
    Object? itemId,
  ) =>
      keys.contains(_exactIdKey('$sourceId', '$itemId')) ||
      (!_legacyIsExactOfOther(sourceId, itemId) &&
          keys.contains(_legacyDeleteKey(sourceId, itemId)));

  /// Strict parse of an exact pending-delete mark: both
  /// length prefixes must be canonical and consume the whole
  /// string, so a legacy entry that merely starts with `ml1:`
  /// falls back to the legacy parse instead of misreading.
  ({String sourceId, String itemId})? _parseExactDeleteKey(String raw) {
    if (!raw.startsWith('ml1:')) return null;
    var pos = 4;
    String? readSegment() {
      final colon = raw.indexOf(':', pos);
      if (colon < 0) return null;
      final lengthText = raw.substring(pos, colon);
      if (lengthText.isEmpty || lengthText.length > 9) return null;
      final length = int.tryParse(lengthText);
      if (length == null || length < 0 || '$length' != lengthText) {
        return null;
      }
      final start = colon + 1;
      final end = start + length;
      if (end > raw.length) return null;
      pos = end;
      return raw.substring(start, end);
    }

    final sourceId = readSegment();
    if (sourceId == null) return null;
    if (pos >= raw.length || raw[pos] != ':') return null;
    pos++;
    final itemId = readSegment();
    if (itemId == null || pos != raw.length) return null;
    return (sourceId: sourceId, itemId: itemId);
  }

  void _markPendingDelete(SourceId sourceId, ItemId itemId, [ProfileId? profileId]) {
    if (!Hive.isBoxOpen(syncMetaBox)) return;
    final key = _metaKey(_pendingDeleteKey, profileId);
    final s = pendingDeleteKeys(profileId)..add(_deleteKey(sourceId, itemId));
    _meta.put(key, s.toList());
  }

  /// A successful automatic upsert (backfill/heal/status/
  /// retry-add) proves this exact title lives in the cloud,
  /// so its exact pending delete is stale. A legacy spelling
  /// is left alone here — it may be the forge twin's, and
  /// only an explicit toggle re-add clears both.
  void _clearExactPendingDelete(
    Object? sourceId,
    Object? itemId,
    ProfileId profileId,
  ) => _clearPendingDeleteRaw(
    _exactIdKey('$sourceId', '$itemId'),
    profileId,
  );

  void _clearPendingDeleteRaw(String raw, [ProfileId? profileId]) {
    if (!Hive.isBoxOpen(syncMetaBox)) return;
    final key = _metaKey(_pendingDeleteKey, profileId);
    final s = pendingDeleteKeys(profileId);
    if (s.remove(raw)) _meta.put(key, s.toList());
  }

  /// The title is synced again (re-added or delete landed):
  /// clear both spellings of its pending delete, so a
  /// pre-update legacy entry cannot block or re-delete it.
  void _clearPendingDelete(
    SourceId sourceId,
    ItemId itemId, [
    ProfileId? profileId,
  ]) {
    if (!Hive.isBoxOpen(syncMetaBox)) return;
    final key = _metaKey(_pendingDeleteKey, profileId);
    final s = pendingDeleteKeys(profileId);
    final removedExact = s.remove(_deleteKey(sourceId, itemId));
    // A legacy spelling that verbatim spells another title's
    // exact mark is that title's, never this one's to clear.
    final removedLegacy =
        !_legacyIsExactOfOther(sourceId, itemId) &&
        s.remove(_legacyDeleteKey(sourceId, itemId));
    if (removedExact || removedLegacy) {
      _meta.put(key, s.toList());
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
      // Exact marks parse by length prefix — a `::` inside
      // either half is data, not a separator. A pre-update
      // legacy entry parses as the old build wrote it (first
      // `::` splits), read as-is. An entry with no separator
      // at all names nothing and is dropped.
      final exact = _parseExactDeleteKey(raw);
      final String sourceId;
      final String itemId;
      if (exact != null) {
        sourceId = exact.sourceId;
        itemId = exact.itemId;
      } else {
        final split = raw.indexOf('::');
        if (split < 0) {
          _clearPendingDeleteRaw(raw, profileId);
          continue;
        }
        sourceId = raw.substring(0, split);
        itemId = raw.substring(split + 2);
      }
      try {
        await _remote.deleteRow(
          uid,
          SourceId(sourceId),
          ItemId(itemId),
          profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
        );
        // Clear this entry itself; a legacy entry also clears
        // the exact mark for the identity it parsed to (the
        // same title), while an exact entry leaves a legacy
        // spelling alone — that one may be the forge twin's.
        _clearPendingDeleteRaw(raw, profileId);
        if (exact == null) {
          _clearPendingDeleteRaw(
            _exactIdKey(sourceId, itemId),
            profileId,
          );
        }
      } catch (_) {
        /* keep pending, retry next launch */
      }
    }
    // Pending keys may still spell the legacy storage key (an
    // add that failed before the anti-forge key existed): the
    // row physically under that key is the title to push,
    // whatever its exact source+id, and a successful push
    // migrates it to the new key. Both spellings pending for
    // one title push once; a spelling whose row is gone
    // (removed, or already migrated and synced) just clears.
    final pushedIdentities = <(String, String)>{};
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
      // Cross-spelling: this key is the row's legacy spelling
      // but verbatim spells another title's exact key, so the
      // pending entry is that title's exact mark — pushing
      // this row under it (and clearing it) would lose the
      // other title's pending add. Leave it queued.
      if (_pendingKeyIsExactOfOther(k, m.sourceId, m.id, profileId) ||
          (k == _legacyKeyFromIds(m.sourceId, m.id, profileId) &&
              _legacyIsExactOfOther(m.sourceId, m.id))) {
        continue;
      }
      if (!pushedIdentities.add(('${m.sourceId}', '${m.id}'))) continue;
      try {
        await _remote.upsert(_cloudRow(uid, m, profileId));
        await _migrateLegacyRow(m.sourceId, m.id, profileId);
        _clearPending(k, profileId);
        _clearPendingFor(m.sourceId, m.id, profileId);
        _clearExactPendingDelete(m.sourceId, m.id, profileId);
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
      final meta = _meta;
      final cursorKey = _cursorKey(UserId(uid), profileId);
      final cursor = meta.getInt(cursorKey);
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

  Map<(String, String), Map<String, dynamic>> _mergeSnapshotAndChanges(
    List<Map<String, dynamic>> rows,
    List<Map<String, dynamic>> changes,
  ) {
    // Exact (source, id) records, never a joined string: the
    // forge pair `a::b`+`c` / `a`+`b::c` are two cloud rows.
    final activeRows = <(String, String), Map<String, dynamic>>{};
    final versions = <(String, String), int>{};
    for (final row in rows) {
      final key = ('${row['source_id']}', '${row['item_id']}');
      activeRows[key] = row;
      versions[key] = (row['sync_version'] as num?)?.toInt() ?? 0;
    }
    for (final change in changes) {
      final row = change['row'] as Map<String, dynamic>?;
      final sourceId = row?['source_id'] ?? change['source_id'];
      final itemId = row?['item_id'] ?? change['item_id'];
      final key = ('$sourceId', '$itemId');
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
    Map<(String, String), Map<String, dynamic>> rows,
    ProfileId profileId,
    String uid,
  ) async {
    final pendingDeletes = pendingDeleteKeys(profileId);
    final cloudKeys = <String>{};
    final cloudIdentities = <(String, String)>{};
    for (final row in rows.values) {
      cloudKeys.add(_keyFromIds(row['source_id'], row['item_id'], profileId));
      cloudIdentities.add(('${row['source_id']}', '${row['item_id']}'));
      await _applyCloudRow(row, profileId, pendingDeletes);
    }
    if (!_seededFor(uid, profileId)) return;
    final pending = pendingKeys(profileId);
    // Pending identities from the rows the pending keys (either
    // spelling) physically name, so a legacy-spelled pending
    // add protects its migrated new-key row and vice versa.
    final pendingIdentities = _pendingIdentities(pending, profileId);
    for (final raw in _box.keys.toList()) {
      final key = '$raw';
      if (!profileOwnsKey(key, profileId) || cloudKeys.contains(key)) {
        continue;
      }
      final row = _box.get(key);
      final identity =
          row != null && row['sourceId'] is String && row['id'] is String
              ? ('${row['sourceId']}', '${row['id']}')
              : null;
      // A pending entry at this key shields the row only when
      // it can be this row's: a legacy spelling that verbatim
      // spells another title's exact key is that title's mark.
      if (pending.contains(key) &&
          !(identity != null &&
              (_pendingKeyIsExactOfOther(
                    key,
                    identity.$1,
                    identity.$2,
                    profileId,
                  ) ||
                  (key ==
                          _legacyKeyFromIds(
                            identity.$1,
                            identity.$2,
                            profileId,
                          ) &&
                      _legacyIsExactOfOther(identity.$1, identity.$2))))) {
        continue;
      }
      if (identity != null &&
          (cloudIdentities.contains(identity) ||
              pendingIdentities.contains(identity))) {
        continue;
      }
      if (identity != null &&
          !_rowMatches(_box.get(key), identity.$1, identity.$2)) {
        continue; // swapped meanwhile; not this row's key to delete
      }
      await _box.delete(key);
      _onStatusPulled?.call(
        identity == null
            ? key
            : _statusKeyFromIds(identity.$1, identity.$2, profileId),
        null,
      );
    }
  }

  Future<void> _applyIncrementalChanges(
    List<Map<String, dynamic>> changes,
    ProfileId profileId,
  ) async {
    final pendingDeletes = pendingDeleteKeys(profileId);
    final pendingAdds = pendingKeys(profileId);
    // Pending identities exactly, from the rows the pending
    // keys physically name: a legacy-spelled pending add for
    // the forge twin does not shield this title from a cloud
    // delete.
    final pendingIdentities = _pendingIdentities(pendingAdds, profileId);
    for (final change in changes) {
      final row = change['row'] as Map<String, dynamic>?;
      final sourceId = '${row?['source_id'] ?? change['source_id']}';
      final itemId = '${row?['item_id'] ?? change['item_id']}';
      if (change['deleted'] == true) {
        final pendingEither =
            pendingAdds.contains(_keyFromIds(sourceId, itemId, profileId)) ||
            pendingIdentities.contains((sourceId, itemId));
        if (!pendingEither) {
          await _deleteRowBoth(sourceId, itemId, profileId);
          _onStatusPulled?.call(
            _statusKeyFromIds(sourceId, itemId, profileId),
            null,
          );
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
    if (_pendingDeleteMatches(pendingDeletes, sourceId, itemId)) return;
    // AY18: cover_headers from the cloud is never adopted; any
    // local coverHeaders in the base row survive untouched.
    // Merge, never clobber: a cloud row written by an older
    // build (null year/genres/score/…, is_adult false) must not
    // erase evidence this device already saved. Year is the
    // cloud's valid year else the local one; adult is OR
    // (cloud false never lowers a local mark); every other
    // field is cloud non-null/non-empty else local. The local
    // row is the base so fields the cloud never carried
    // (englishTitle, banner, tracker ids, …) survive the pull.
    // Dual-read: an exact legacy row is the local base (its
    // evidence merges in) and migrates to the new key below;
    // a forge twin under the legacy key is not this title and
    // is neither read nor touched. When both spellings hold
    // the exact row, the legacy duplicate's evidence folds in
    // as well and the duplicate collapses on this write.
    final localRows = _exactRows(sourceId, itemId, profileId);
    final localFound = localRows.isEmpty ? null : localRows.first;
    final localRaw = localFound?.raw;
    final local = localRaw == null ? null : _itemFromHive(localRaw);
    final duplicateRaw = localRows.length > 1 ? localRows[1].raw : null;
    final duplicate = duplicateRaw == null
        ? null
        : _itemFromHive(duplicateRaw);
    final newKey = _keyFromIds(sourceId, itemId, profileId);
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
    overlay('url', row['url']);
    overlay('type', row['type']);
    rawItem['savedAtMs'] =
        localRaw?['savedAtMs'] ??
        ((row['added_at'] as num?)?.toInt() == 0 ? null : row['added_at']);
    // A locally proven year wins over the cloud row (fill-if-
    // unknown, same rule as every other path); the cloud year only
    // fills a local unknown, and an invalid cloud value is unknown,
    // never a fabricated year.
    rawItem['releaseYear'] =
        validReleaseYear(local?.releaseYear) ??
        parseReleaseYearValue(localRaw?['releaseYear']) ??
        validReleaseYear(duplicate?.releaseYear) ??
        parseReleaseYearValue(duplicateRaw?['releaseYear']) ??
        _cloudYear(row['release_year']);
    rawItem['isAdult'] =
        row['is_adult'] == true ||
        (local?.isAdult ?? localRaw?['isAdult'] == true) ||
        (duplicate?.isAdult ?? duplicateRaw?['isAdult'] == true);
    rawItem['imdbId'] =
        _cloudText(row['imdb_id']) ??
        _cloudText(local?.imdbId) ??
        _cloudText(localRaw?['imdbId']) ??
        _cloudText(duplicate?.imdbId) ??
        _cloudText(duplicateRaw?['imdbId']);
    rawItem['genres'] =
        _cloudGenres(row['genres']) ??
        _cloudGenres(local?.genres) ??
        _cloudGenres(localRaw?['genres']) ??
        _cloudGenres(duplicate?.genres) ??
        _cloudGenres(duplicateRaw?['genres']) ??
        const <String>[];
    rawItem['score'] =
        _cloudScore(row['score']) ??
        _cloudScore(local?.score) ??
        _cloudScore(localRaw?['score']) ??
        _cloudScore(duplicate?.score) ??
        _cloudScore(duplicateRaw?['score']);
    rawItem['savedFrom'] =
        _cloudText(row['saved_from']) ??
        _cloudText(local?.savedFrom) ??
        _cloudText(localRaw?['savedFrom']) ??
        _cloudText(duplicate?.savedFrom) ??
        _cloudText(duplicateRaw?['savedFrom']);
    // Hive cold reads hand nested maps back as
    // Map<dynamic, dynamic>; normalise like _itemFromHive so
    // the generated decoder never throws on the local base.
    final rawHeaders = rawItem['coverHeaders'];
    if (rawHeaders is Map) {
      // Same String/String-only rule as _itemFromHive.
      rawItem['coverHeaders'] = {
        for (final e in rawHeaders.entries)
          if (e.key is String && e.value is String)
            e.key as String: e.value as String,
      };
    }
    MediaItem item;
    try {
      item = MediaItem.fromJson(rawItem);
    } catch (_) {
      // Keep future/unknown types on disk so a later build can
      // decode them — under the new key, migrating an exact
      // legacy row over with the merged raw shape. A
      // mismatched occupant relocates before the put.
      await _relocateMismatchOccupant(newKey, sourceId, itemId, profileId);
      await _box.put(newKey, rawItem);
      for (final old in localRows) {
        if (old.key != newKey &&
            _rowMatches(_box.get(old.key), sourceId, itemId)) {
          await _box.delete(old.key);
        }
      }
      _clearPendingFor(sourceId, itemId, profileId);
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
    await _relocateMismatchOccupant(key, sourceId, itemId, profileId);
    await _box.put(key, item.toJson());
    for (final old in localRows) {
      if (old.key != key &&
          _rowMatches(_box.get(old.key), sourceId, itemId)) {
        await _box.delete(old.key);
      }
    }
    _clearPendingFor(sourceId, itemId, profileId);
    final cloudStatus = row['status'] as String?;
    if (cloudStatus != null) {
      // Status store spelling, not the list storage key.
      _onStatusPulled?.call(
        _statusKeyFromIds(sourceId, itemId, profileId),
        cloudStatus,
      );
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
      last = _meta.getInt(
        _userSyncMetaKey(_syncMetaKey, UserId(uid), profileId),
      );
    }
    if (last != null) {
      final age = DateTime.now().millisecondsSinceEpoch - last;
      if (age >= 0 && age < maxAge.inMilliseconds) return; // still fresh
    }
    await pullFromCloud(forProfileId: profileId);
  }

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
    return _meta.get(
          profileScopedKey(profileId, _metadataKey('$_seedFlagPrefix$uid')),
        ) ==
        true;
  }

  void _markPulled(ProfileId profileId, String uid) {
    if (Hive.isBoxOpen(syncMetaBox)) {
      _meta.put(
        _userSyncMetaKey(_syncMetaKey, UserId(uid), profileId),
        DateTime.now().millisecondsSinceEpoch,
      );
    }
  }

  /// Wipe the local cache (on logout).
  Future<void> clearLocal() async {
    await _box.clear();
    if (Hive.isBoxOpen(syncMetaBox)) {
      final meta = _meta;
      for (final key in meta.keys.toList()) {
        final value = '$key';
        // Pending queues are profile-scoped
        // (`p:<profile>::mylist_pending[_delete]`); a logout
        // wipe must not leave another profile's pending
        // deletes behind to block the next account's pull.
        if (_isMyListSyncMetaKey(value) ||
            value == _pendingKey ||
            value == _pendingDeleteKey ||
            value.endsWith('::$_pendingKey') ||
            value.endsWith('::$_pendingDeleteKey')) {
          await meta.delete(key);
        }
      }
    }
    revision.value++;
  }
}

class _MyListBox {
  const _MyListBox.unavailable()
    : _keys = null,
      _get = null,
      _put = null,
      _delete = null,
      _clear = null,
      _containsKey = null;

  _MyListBox.of(Box<dynamic> box)
    : _keys = (() => box.keys),
      _get = ((dynamic k) => box.get(k)),
      _put = ((dynamic k, Map v) => box.put(k, v)),
      _delete = ((dynamic k) => box.delete(k)),
      _clear = (() => box.clear()),
      _containsKey = ((dynamic k) => box.containsKey(k));

  final Iterable<dynamic> Function()? _keys;
  final dynamic Function(dynamic)? _get;
  final Future<void> Function(dynamic, Map)? _put;
  final Future<void> Function(dynamic)? _delete;
  final Future<void> Function()? _clear;
  final bool Function(dynamic)? _containsKey;

  Iterable<dynamic> get keys => _keys?.call() ?? const <dynamic>[];

  Map? get(dynamic key) {
    final v = _get?.call(key);
    return v is Map ? v : null;
  }

  bool containsKey(dynamic key) => _containsKey?.call(key) ?? false;

  Future<void> put(dynamic key, Map value) async {
    await _put?.call(key, value);
  }

  Future<void> delete(dynamic key) async {
    await _delete?.call(key);
  }

  Future<void> clear() async {
    await _clear?.call();
  }
}

/// Fail-closed adapter over an already-open Hive box whose
/// dynamic/Object?/Object shape is whitelisted by the caller;
/// the inert form reads defaults and writes nothing.
class _SyncMetaBox {
  const _SyncMetaBox(this._get, this._put, this._delete, this._keys);
  const _SyncMetaBox.inert()
      : _get = null,
        _put = null,
        _delete = null,
        _keys = null;
  factory _SyncMetaBox.of(Box<dynamic> box) => _SyncMetaBox(
        (k) => box.get(k),
        (k, v) => box.put(k, v),
        (k) => box.delete(k),
        () => box.keys,
      );
  final Object? Function(String)? _get;
  final Future<void> Function(String, Object?)? _put;
  final Future<void> Function(Object?)? _delete;
  final Iterable<dynamic> Function()? _keys;
  Object? get(String key) => _get?.call(key);
  int? getInt(String key) {
    final raw = get(key);
    return raw is int ? raw : null;
  }

  Iterable<dynamic> get keys => _keys?.call() ?? const [];
  Future<void> put(String key, Object? value) async {
    await _put?.call(key, value);
  }

  Future<void> delete(Object? key) async {
    await _delete?.call(key);
  }
}
