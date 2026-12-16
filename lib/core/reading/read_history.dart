import 'package:flutter/foundation.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestClient;

import '../di/injector.dart' show sl;
import '../kotatsu/kotatsu_manager.dart';
import '../models/provider_info.dart';
import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
import '../supabase/cloud_postgrest.dart';
import '../environment.dart';
import '../supabase/supabase_service.dart';
import '../zmode/zmode_ids.dart';
import 'package:json_annotation/json_annotation.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/keyset_cursor.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';
import '../stats/activity_ledger.dart';

part 'read_history.g.dart';

/// A missing/null chapter id or URL read as '' in the manual reader.
/// (A JsonKey defaultValue of ChapterId('') is emitted by the generator
/// as a plain '' string, which does not compile against the extension
/// type, hence explicit converters.)
ChapterId _chapterIdFromJson(String? value) => ChapterId(value ?? '');
ChapterUrl _chapterUrlFromJson(String? value) => ChapterUrl(value ?? '');

/// Parse a persisted [ReadEntry.type] name. Only 'manga'/'novel' are
/// meaningful here; anything else — including a row saved before this field
/// existed — falls back to [ProviderType.novel]. That's a deliberate,
/// backward-compatible default: every entry ever written before this field
/// existed was ALWAYS opened via NovelReaderScreen (that was true even after
/// MangaReaderScreen shipped — [ReadEntry] had no discriminator for
/// `_resumeReading` to route on), so defaulting a fieldless legacy row to
/// `novel` reproduces exactly the routing it already got. A legacy manga row
/// keeps today's (pre-existing) mis-routing instead of gaining a NEW failure
/// mode; only entries saved from this point on carry a real type and route
/// correctly.
ProviderType readEntryTypeFromName(String? name) =>
    name == ProviderType.manga.name ? ProviderType.manga : ProviderType.novel;

/// Show URL written onto new history rows. Prefers the metadata (zm://) URL
/// so a Continue Reading card reopens the metadata detail — streaming cards
/// already carry theirs, which is why those always land on metadata. Falls
/// back to the given url for pure-source titles, which keep today's
/// behaviour exactly.
WebUrl preferredHistoryUrl(
  ProviderType type, {
  MalId? malId,
  ShowId? showId,
  ShowUrl? showUrl,
}) {
  if (showUrl != null && ZmodeIds.isZ(WebUrl(showUrl))) return WebUrl(showUrl);
  final kind = switch (type) {
    ProviderType.manga => ZKind.manga,
    ProviderType.novel => ZKind.novel,
    _ => null,
  };
  if (kind != null) {
    if (malId != null) return WebUrl(ZmodeIds.showUrl(ZCanonical(kind, EntityId('mal:$malId'))));
    if (showId != null && RegExp(r'^(?:al|mal):\d+$').hasMatch(showId)) {
      return WebUrl(ZmodeIds.showUrl(ZCanonical(kind, EntityId(showId))));
    }
  }
  return WebUrl(showUrl ?? showId ?? '');
}

/// Only the reader is generated: [toJson] writes the computed
/// [detailUrl] as `showUrl`, which no per-field converter can reproduce,
/// so the writer stays manual below.
@JsonSerializable(createToJson: false)
class ReadEntry {
  ReadEntry({
    required this.sourceId,
    required this.showId,
    this.showUrl,
    required this.title,
    this.cover,
    required this.chapterId,
    this.chapterNumber,
    required this.chapterUrl,
    required this.pos,
    required this.total,
    required this.updatedMs,
    required this.type,
  });

  final SourceId sourceId;
  final ShowId showId;
  @JsonKey(defaultValue: '')
  final String title;
  @JsonKey(fromJson: _chapterIdFromJson)
  final ChapterId chapterId;
  @JsonKey(fromJson: _chapterUrlFromJson)
  final ChapterUrl chapterUrl;
  final ShowUrl? showUrl;
  final ImageUrl? cover;
  final double? chapterNumber;
  @JsonKey(defaultValue: 0)
  final int pos;
  @JsonKey(defaultValue: 0)
  final int total;
  @JsonKey(defaultValue: 0)
  final int updatedMs;

  /// manga or novel — which reader [showId]'s chapters open in. See
  /// [readEntryTypeFromName] for the missing/legacy-row default.
  @JsonKey(fromJson: readEntryTypeFromName)
  final ProviderType type;

  /// URL used to reopen the title's detail page. Metadata-backed titles have
  /// a stable ID such as `mal:42`/`al:42` but must be routed by their `zm://`
  /// URL. Older rows did not store that URL, so recover it from those canonical
  /// IDs; ordinary source rows keep their previous showId fallback.
  WebUrl get detailUrl {
    if (showUrl != null && showUrl!.isNotEmpty) return WebUrl(showUrl!);
    final kind = switch (type) {
      ProviderType.manga => ZKind.manga,
      ProviderType.novel => ZKind.novel,
      _ => null,
    };
    if (kind != null && RegExp(r'^(?:al|mal):\d+$').hasMatch(showId)) {
      return WebUrl(ZmodeIds.showUrl(ZCanonical(kind, EntityId(showId))));
    }
    return WebUrl(showId);
  }

  /// Same finished rule as [ReadStore]: total == 1000 is the novel
  /// scroll-permille convention (>=950 counts as done); otherwise last
  /// page/chapter (manga).
  bool get finished =>
      total > 0 && (total == 1000 ? pos >= 950 : pos >= total - 1);

  /// Reconstructs the internal native-image marker (`x-mihon-src` / `x-ani-src`)
  /// from the stored [sourceId], so Continue-Reading covers on a Cloudflare-gated
  /// image host route through the native, cf_clearance-carrying image path — the
  /// same way fresh browse covers do (see `mihon_mapping`/`aniyomi_mapping`). The
  /// marker is a UI-only key, never sent over the network. Null for JS/other
  /// sources, which fall back to CachedNetworkImage as before.
  Map<String, String>? get coverHeaders {
    if (sourceId.startsWith('mihon:')) {
      return {'x-mihon-src': sourceId.substring(6)};
    }
    if (sourceId.startsWith('ani:')) {
      return {'x-ani-src': sourceId.substring(4)};
    }
    if (sourceId.startsWith('kota:')) {
      // The marker is the full channel key, which only the
      // registered provider knows (ronde 57); unregistered
      // (plugin uninstalled) falls back to the network path.
      final key = sl.isRegistered<KotatsuManager>()
          ? sl<KotatsuManager>().get(SourceId(sourceId))?.info.channelKey
          : null;
      return key == null ? null : {'x-kota-src': key};
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
    'sourceId': sourceId,
    'showId': showId,
    'showUrl': detailUrl,
    'title': title,
    'cover': cover,
    'chapterId': chapterId,
    'chapterNumber': chapterNumber,
    'chapterUrl': chapterUrl,
    'pos': pos,
    'total': total,
    'updatedMs': updatedMs,
    'type': type.name,
  };

  factory ReadEntry.fromJson(Map<String, dynamic> m) =>
      _$ReadEntryFromJson(m);
}

/// Thin transport seam over the `reading_history` Supabase table, injectable
/// so [ReadHistory]'s throttle/flush logic is unit-testable without a live
/// Supabase project. Mirrors [HistoryRemote] in watch_history.dart.
class ReadingHistoryRemote {
  ReadingHistoryRemote(
    SupabaseService service, {
    PostgrestClient? vpsClient,
    String? Function()? accessToken,
    bool syncAvailable = Environment.cloudSyncAvailable,
  }) : _cloud = CloudPostgrest(
         service,
         vpsClient: vpsClient,
         accessToken: accessToken,
         syncAvailable: syncAvailable,
       );

  final CloudPostgrest _cloud;
  static const int pageSize = 200;
  static const int _seedPageSize = 1000;
  static const String _readingColumns =
      'source_id,show_id,title,cover,chapter_id,chapter_number,chapter_url,pos,total,updated_ms,type';

  Future<void> upsert(Map<String, dynamic> row) async {
    final profileId = row['profile_id'] as String?;
    final table = profileId == null
        ? 'reading_history'
        : 'profile_reading_history';
    final conflict = profileId == null
        ? 'user_key,source_id,show_id'
        : 'user_key,profile_id,source_id,show_id';
    await _cloud.from(table).upsert(row, onConflict: conflict);
  }

  Future<List<Map<String, dynamic>>> listFor(
    String userKey, {
    ProfileId? profileId,
  }) async {
    final table = profileId == null
        ? 'reading_history'
        : 'profile_reading_history';
    final rows = <Map<String, dynamic>>[];
    // Keyset over the primary key (source_id, show_id), as in
    // HistoryRemote.listFor: a drift-missed cloud row would look
    // absent and let a stale local row overwrite a newer cloud one.
    List<String>? after;
    while (true) {
      var query = _cloud
          .from(table)
          .select('source_id,show_id,updated_ms')
          .eq('user_key', userKey);
      if (profileId != null) query = query.eq('profile_id', profileId);
      if (after != null) {
        query = query.or(
          ascTupleOrFilter(const ['source_id', 'show_id'], after),
        );
      }
      final page =
          (await query
                      .order('source_id', ascending: true)
                      .order('show_id', ascending: true)
                      .limit(_seedPageSize)
                  as List)
              .cast<Map<String, dynamic>>();
      if (page.isEmpty) break;
      rows.addAll(page);
      if (page.length < _seedPageSize) break;
      final next = ascTupleFromRow(page.last, const ['source_id', 'show_id']);
      if (next == null || sameAscTuple(after, next)) {
        throw StateError('reading seed page has no usable cursor');
      }
      after = next;
    }
    return rows;
  }

  /// One page of cloud reading history in the total order
  /// `updated_ms DESC, source_id ASC, show_id ASC`, strictly after the
  /// keyset cursor [after] (null = first page). Manga and novel page
  /// independently; legacy rows with a null/foreign `type` read as
  /// novel. The novel type filter and the cursor filter are two
  /// separate `or` parameters, which PostgREST ANDs together — the
  /// URL-capture test in keyset_remote_vps_test.dart locks that both
  /// are sent, and neither overwrites the other. See
  /// `keyset_cursor.dart` for the mutation semantics.
  Future<List<Map<String, dynamic>>> pageFor(
    String userKey, {
    ProfileId? profileId,
    required ProviderType type,
    HistoryCursor? after,
  }) async {
    final table = profileId == null
        ? 'reading_history'
        : 'profile_reading_history';
    var query = _cloud
        .from(table)
        .select(_readingColumns)
        .eq('user_key', userKey);
    if (profileId != null) query = query.eq('profile_id', profileId);
    query = type == ProviderType.manga
        ? query.eq('type', type.name)
        : query.or('type.neq.manga,type.is.null');
    if (after != null) {
      query = query.or(historyCursorOrFilter('updated_ms', after));
    }
    final page =
        (await query
                    .order('updated_ms', ascending: false)
                    .order('source_id', ascending: true)
                    .order('show_id', ascending: true)
                    .limit(pageSize)
                as List)
            .cast<Map<String, dynamic>>();
    return page;
  }

  Future<Map<String, dynamic>?> getFor(
    String userKey, {
    ProfileId? profileId,
    required SourceId sourceId,
    required ShowId showId,
  }) async {
    final table = profileId == null
        ? 'reading_history'
        : 'profile_reading_history';
    var query = _cloud
        .from(table)
        .select(_readingColumns)
        .eq('user_key', userKey)
        .eq('source_id', sourceId)
        .eq('show_id', showId);
    if (profileId != null) query = query.eq('profile_id', profileId);
    final row = await query.maybeSingle();
    return (row as Map?)?.cast<String, dynamic>();
  }

  Future<void> deleteRow(
    String userKey,
    SourceId sourceId,
    ShowId showId, {
    ProfileId? profileId,
  }) async {
    final table = profileId == null
        ? 'reading_history'
        : 'profile_reading_history';
    await _cloud.from(table).delete().match({
      'user_key': userKey,
      'source_id': sourceId,
      'show_id': showId,
      'profile_id': ?profileId,
    });
  }

  /// Delete every reading-history row for [userKey] of one kind
  /// (`'manga'`/`'novel'`) — used by the per-tab "Clear history" so it can't
  /// sync back, and so clearing manga never touches novel (they share a table).
  Future<void> deleteAllForType(
    String userKey,
    String typeName, {
    ProfileId? profileId,
  }) async {
    final table = profileId == null
        ? 'reading_history'
        : 'profile_reading_history';
    var query = _cloud
        .from(table)
        .delete()
        .eq('user_key', userKey)
        .eq('type', typeName);
    if (profileId != null) query = query.eq('profile_id', profileId);
    await query;
  }
}

/// Continue Reading, backed by Hive for instant local reads and synced to
/// Supabase when signed in. The manga/novel sibling of [WatchHistory] — same
/// box/table/throttle/merge shape, ReadEntry fields instead of HistoryEntry.
class ReadHistory {
  ReadHistory(
    SupabaseService service,
    this._currentUserId, {
    ReadingHistoryRemote? remote,
    String? Function()? currentProfileId,
    String backendNamespace = '',
    ActivityLedger? activityLedger,
  }) : _remote = remote ?? ReadingHistoryRemote(service),
       _currentProfileId = currentProfileId,
       _backendNamespace = backendNamespace,
       _activityLedger = activityLedger;

  final ReadingHistoryRemote _remote;
  final String? Function() _currentUserId;
  final String? Function()? _currentProfileId;
  final String _backendNamespace;
  final ActivityLedger? _activityLedger;
  String _metadataKey(String key) =>
      _backendNamespace.isEmpty ? key : '${key}_$_backendNamespace';
  ProfileId get _profileId => ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);
  ProfileId? _remoteProfileId(EntityId id) => ProfileId.fromNullable(id == EntityId(kDefaultProfileId) ? null : id);

  static const String boxName = 'read_history';

  /// Bumped on every local history write through this store, so
  /// derived caches (smart-collection unwatched/stale tabs) can
  /// key on it instead of going stale (review R70 fix 2, N4).
  /// Static: instances are interchangeable views of the same box.
  /// Nobody listens — it is read into cache keys during build, so
  /// the player's per-second saves cause no rebuild storm.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);
  // Same rationale as WatchHistory's throttle: local saves stay instant, the
  // cloud push is throttled to 2 min and forced on flush (chapter change /
  // reader close) so cross-device resume stays accurate without hammering
  // free-tier write quotas.
  static const int _cloudThrottleMs = 120000;

  static const String syncMetaBox = 'library_sync_meta';
  static const String _syncMetaKey = 'reading_history_lastPullMs';
  static const String _seedFlagPrefix = 'reading_history_seeded_';
  static const String _cloudPagePrefix = 'reading_history_page:';
  static const String _pendingKey = 'reading_history_pending';

  /// Page-state generations per type scope, shared across instances
  /// so a pull on one instance still invalidates a loadMore on
  /// another (see [KeysetPageEpochs] for the protocol).
  static final KeysetPageEpochs _pageEpochs = KeysetPageEpochs();

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<Map>(boxName);
    }
    if (!Hive.isBoxOpen(syncMetaBox)) {
      await openBoxSafely(syncMetaBox);
    }
    // Same reasoning as [MyListStore.init]: an unreadable box reopens empty
    // while the pull throttle in [syncMetaBox] survives, which would skip the
    // very pull that puts the reading history back. Drop it.
    if (quarantinedBoxes.contains(boxName) && Hive.isBoxOpen(syncMetaBox)) {
      _pageEpochs.bumpAll();
      final meta = Hive.box(syncMetaBox);
      for (final key in meta.keys.toList()) {
        final value = '$key';
        if (value.contains(_syncMetaKey) ||
            value.contains(_cloudPagePrefix) ||
            value.contains(_pendingKey)) {
          await meta.delete(key);
        }
      }
      // Closing bump after the delete loop: a loadMore that
      // started mid-loop captured a still-current epoch and read
      // the deep cursor before its key was deleted; invalidate
      // it so its late write cannot resurrect the cleared state
      // (LOW-4, see KeysetPageEpochs).
      _pageEpochs.bumpAll();
    }
  }

  Box<Map> get _box => Hive.box<Map>(boxName);
  String _key(SourceId sourceId, ShowId showId, [ProfileId? profileId]) =>
      profileScopedKey(profileId ?? _profileId, hiveKey('$sourceId::$showId'));
  final Map<String, int> _lastCloudPush = {};

  String _pendingMetaKey([ProfileId? profileId]) =>
      profileScopedKey(profileId ?? _profileId, _pendingKey);

  Set<String> pendingKeys([ProfileId? profileId]) {
    if (!Hive.isBoxOpen(syncMetaBox)) return <String>{};
    final raw = Hive.box(syncMetaBox).get(_pendingMetaKey(profileId));
    return raw is List ? raw.map((value) => '$value').toSet() : <String>{};
  }

  Future<void> _markPending(String key, ProfileId profileId) async {
    if (!Hive.isBoxOpen(syncMetaBox)) return;
    final pending = pendingKeys(profileId)..add(key);
    await Hive.box(
      syncMetaBox,
    ).put(_pendingMetaKey(profileId), pending.toList());
  }

  Future<void> _clearPending(String key, ProfileId profileId) async {
    if (!Hive.isBoxOpen(syncMetaBox)) return;
    final pending = pendingKeys(profileId);
    if (pending.remove(key)) {
      await Hive.box(
        syncMetaBox,
      ).put(_pendingMetaKey(profileId), pending.toList());
    }
  }

  String _cloudPageKey(UserId userId, ProfileId profileId, ProviderType type) =>
      profileScopedKey(
        profileId,
        _metadataKey('$_cloudPagePrefix${hiveKey(userId)}:${type.name}'),
      );

  /// Stored paging state, decoded defensively: a legacy `{offset}`
  /// state, a corrupt value, or a state copied from another scope
  /// (profile, user, backend, or the other type) resets to the top
  /// instead of skipping rows or burying the rest of the history
  /// (see [decodeKeysetPageState]).
  KeysetPageState _cloudPageState(
    UserId userId,
    ProfileId profileId,
    ProviderType type,
  ) {
    final key = _cloudPageKey(userId, profileId, type);
    if (!Hive.isBoxOpen(syncMetaBox)) {
      return const KeysetPageState(cursor: null, hasMore: true, valid: true);
    }
    return decodeKeysetPageState(Hive.box(syncMetaBox).get(key), scope: key);
  }

  bool hasMoreCloudPages(ProviderType type, {ProfileId? forProfileId}) {
    final uid = _currentUserId();
    if (uid == null) return false;
    final profileId = forProfileId ?? _profileId;
    return _cloudPageState(UserId(uid), profileId, type).hasMore;
  }

  Future<void> _saveCloudPageState(
    UserId userId,
    ProfileId profileId,
    ProviderType type, {
    required HistoryCursor? cursor,
    required bool hasMore,
  }) async {
    if (!Hive.isBoxOpen(syncMetaBox)) return;
    final key = _cloudPageKey(userId, profileId, type);
    await Hive.box(syncMetaBox).put(
      key,
      encodeKeysetPageState(scope: key, cursor: cursor, hasMore: hasMore),
    );
  }

  /// Persist progress. The local write is ALWAYS immediate (instant resume);
  /// the cloud push is throttled unless [flush] is true.
  Future<void> save(ReadEntry e, {bool flush = false}) async {
    final profileId = _profileId;
    if (IncognitoMode.on) {
      // Don't record what's read; only reset the ledger's in-memory
      // baseline so this segment cannot leak into post-incognito credit.
      _activityLedger?.noteIncognitoRead(
        profileId: profileId,
        sourceId: e.sourceId,
        showId: e.showId,
        chapterId: e.chapterId,
        pos: e.pos,
        total: e.total,
      );
      return;
    }
    final key = _key(e.sourceId, ShowId(e.showId), profileId);
    final prev = _box.get(key);
    revision.value++;
    await _box.put(key, e.toJson());
    // Statistics credit is best-effort and must never break reading.
    // Cloud pull and backup restore write the box directly and never
    // reach this hook.
    try {
      await _activityLedger?.recordRead(
        profileId: profileId,
        sourceId: e.sourceId,
        showId: e.showId,
        showUrl: e.showUrl,
        title: e.title,
        chapterId: e.chapterId,
        pos: e.pos,
        total: e.total,
        typeName: e.type.name,
        prevChapterId: prev?['chapterId'] as String?,
        prevPos: (prev?['pos'] as num?)?.toInt(),
        prevTotal: (prev?['total'] as num?)?.toInt(),
        prevUpdatedMs: (prev?['updatedMs'] as num?)?.toInt(),
        flush: flush,
      );
    } catch (_) {}
    if (flush) {
      await _pushToCloud(key, e, profileId, force: true);
    } else {
      _pushToCloud(key, e, profileId);
    }
  }

  Map<String, dynamic> _rowFor(String uid, ReadEntry e, ProfileId profileId) => {
    'user_key': uid,
    if (profileId != kDefaultProfileId) 'profile_id': profileId,
    'source_id': e.sourceId,
    'show_id': e.showId,
    'title': e.title,
    'cover': e.cover,
    'chapter_id': e.chapterId,
    'chapter_number': e.chapterNumber,
    'chapter_url': e.chapterUrl,
    'pos': e.pos,
    'total': e.total,
    'updated_ms': e.updatedMs,
    'type': e.type.name,
  };

  Future<void> _pushToCloud(
    String key,
    ReadEntry e,
    ProfileId profileId, {
    bool force = false,
  }) async {
    final uid = _currentUserId();
    if (uid == null) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final last = _lastCloudPush[key] ?? 0;
    if (!force && now - last < _cloudThrottleMs) return;
    _lastCloudPush[key] = now;
    final pendingWrite = _markPending(key, profileId);
    try {
      await Future.wait([
        pendingWrite,
        _remote.upsert(_rowFor(uid, e, profileId)),
      ]);
      if (_matchesLocalEntry(key, e)) await _clearPending(key, profileId);
    } catch (_) {
      /* best-effort — missing table / offline degrades silently */
    }
  }

  bool _matchesLocalEntry(String key, ReadEntry entry) {
    final raw = _box.get(key);
    return raw != null &&
        raw['updatedMs'] == entry.updatedMs &&
        raw['chapterId'] == entry.chapterId &&
        raw['pos'] == entry.pos &&
        raw['total'] == entry.total;
  }

  /// Retry only progress rows whose last cloud upsert failed. Read the current
  /// Hive value so multiple saves for one title collapse to the newest row.
  Future<void> retryPending() async {
    final uid = _currentUserId();
    if (uid == null) return;
    final profileId = _profileId;
    for (final key in pendingKeys(profileId)) {
      final raw = _box.get(key);
      if (raw == null) {
        await _clearPending(key, profileId);
        continue;
      }
      try {
        final entry = _fromMap(raw);
        final cloud = await _remote.getFor(
          uid,
          profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
          sourceId: entry.sourceId,
          showId: ShowId(entry.showId),
        );
        final cloudUpdated = (cloud?['updated_ms'] as num?)?.toInt() ?? -1;
        if (cloud != null && cloudUpdated > entry.updatedMs) {
          await _mergeCloudRows([cloud], profileId);
          final currentUpdated =
              (_box.get(key)?['updatedMs'] as num?)?.toInt() ?? -1;
          if (currentUpdated == cloudUpdated) {
            await _clearPending(key, profileId);
          }
          continue;
        }
        await _remote.upsert(_rowFor(uid, entry, profileId));
        if (_matchesLocalEntry(key, entry)) await _clearPending(key, profileId);
      } catch (_) {
        /* keep pending for a later attempt */
      }
    }
  }

  ReadEntry _fromMap(Map raw) =>
      ReadEntry.fromJson(Map<String, dynamic>.from(raw));

  /// Newest first; equal timestamps break by title, then source/show
  /// id (same rule as watch history).
  static final Comparator<ReadEntry> _byUpdatedDesc =
      ((ReadEntry a, ReadEntry b) => b.updatedMs.compareTo(a.updatedMs))
          .thenBy((e) => e.title.toLowerCase())
          .thenBy((e) => e.sourceId)
          .thenBy((e) => e.showId);

  /// Newest-first, excluding finished chapters (the Continue Reading feed).
  /// [type] filters to one kind (manga or novel) — the box mixes both, so the
  /// Continue Reading row passes the current mode's type to avoid showing manga
  /// under Novel and vice versa. Filtering happens BEFORE [limit] so a busy
  /// other-kind history can't crowd this kind out of the row.
  List<ReadEntry> recent({int limit = 20, ProviderType? type}) {
    final all =
        _entriesFor(_profileId)
            .where((e) => !e.finished && (type == null || e.type == type))
            .toList()
          ;
    return stableSorted(all, _byUpdatedDesc).take(limit).toList();
  }

  /// Every read title, newest-first, including finished ones — backs both the
  /// full reading-History screen and [pushAllLocalToCloud]'s library backup,
  /// not just the unfinished subset [recent] surfaces. The box mixes manga and
  /// novel; callers filter on [ReadEntry.type].
  List<ReadEntry> all() {
    return stableSorted(_entriesFor(_profileId), _byUpdatedDesc);
  }

  List<ReadEntry> _entriesFor(ProfileId profileId) => [
    for (final key in _box.keys)
      if (profileOwnsKey(key, profileId)) _fromMap(_box.get(key)!),
  ];

  /// Notifies the Home "Continue Reading" row on any local change.
  ValueListenable<Box> listenable() => _box.listenable();

  /// Uploads local reading history to the cloud under the current account,
  /// newest-wins — see [WatchHistory.pushAllLocalToCloud] for the full
  /// rationale. Additive, never deletes.
  Future<({int pushed, int failed})> pushAllLocalToCloud() async {
    final uid = _currentUserId();
    if (uid == null) return (pushed: 0, failed: 0);
    final profileId = _profileId;
    final cloudTimes = <String, int>{};
    var readOk = true;
    try {
      for (final m in await _remote.listFor(
        uid,
        profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
      )) {
        cloudTimes[_key(SourceId('${m['source_id']}'), ShowId('${m['show_id']}'), profileId)] =
            (m['updated_ms'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {
      readOk = false;
    }
    var pushed = 0, failed = 0;
    for (final e in _entriesFor(profileId)) {
      final key = _key(e.sourceId, ShowId(e.showId), profileId);
      final cloudT = cloudTimes[key];
      if (cloudT != null && cloudT >= e.updatedMs) continue;
      try {
        await _remote.upsert(_rowFor(uid, e, profileId));
        pushed++;
        if (_matchesLocalEntry(key, e)) await _clearPending(key, profileId);
      } catch (_) {
        failed++;
      }
    }
    if (!readOk) failed++;
    return (pushed: pushed, failed: failed);
  }

  /// One-time-per-account backfill, run before the first (destructive) merge
  /// pull — see [WatchHistory.seedCloudIfNeeded].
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

  /// Merge the signed-in user's cloud reading history into the local cache,
  /// newest-wins, non-destructive — see [WatchHistory.pullFromCloud] for the
  /// full rationale (an empty/sparse cloud must never wipe local progress).
  Future<void> pullFromCloud({ProfileId? forProfileId}) async {
    final uid = _currentUserId();
    if (uid == null) return;
    final profileId = forProfileId ?? _profileId;
    // Claim a new page-state epoch per type BEFORE fetching: a
    // loadMore already in flight captured the old epoch, so its
    // late state write is discarded instead of overwriting this
    // reset with a deep cursor and hasMore=false (see
    // KeysetPageEpochs).
    final mangaClaim = _pageEpochs.bump(
      _cloudPageKey(UserId(uid), profileId, ProviderType.manga),
    );
    final novelClaim = _pageEpochs.bump(
      _cloudPageKey(UserId(uid), profileId, ProviderType.novel),
    );
    try {
      final profile = _remoteProfileId(EntityId(profileId));
      final pages = await Future.wait([
        _remote.pageFor(
          uid,
          profileId: ProfileId.fromNullable(profile),
          type: ProviderType.manga,
        ),
        _remote.pageFor(
          uid,
          profileId: ProfileId.fromNullable(profile),
          type: ProviderType.novel,
        ),
      ]);
      // Superseded while fetching (a newer pull or a clear started):
      // that operation owns the state now. Merging or resetting here
      // could resurrect cleared rows or bury rows behind a stale
      // hasMore=false.
      if (!_pageEpochs.isCurrent(mangaClaim) ||
          !_pageEpochs.isCurrent(novelClaim)) {
        return;
      }
      await _mergeCloudRows(pages.expand((page) => page).toList(), profileId);
      var wroteBoth = true;
      KeysetPageEpochToken? mangaWritten;
      KeysetPageEpochToken? novelWritten;
      for (final (type, rows, claim) in [
        (ProviderType.manga, pages[0], mangaClaim),
        (ProviderType.novel, pages[1], novelClaim),
      ]) {
        if (!_pageEpochs.isCurrent(claim)) {
          wroteBoth = false;
          continue;
        }
        // A pull RESETS each type's cursor to the end of its page
        // one, for the same reason as WatchHistory.pullFromCloud:
        // keeping a deeper cursor across a refresh would strand the
        // rows new arrivals pushed just past page one in front of
        // the old cursor, unreachable by loadMore and by later pulls.
        final next = keysetNextState(
          rows: rows,
          pageSize: ReadingHistoryRemote.pageSize,
          updatedColumn: 'updated_ms',
          previous: null,
        );
        // Bump this type again, synchronously with initiating its
        // write (the other type's save awaits in between): a
        // loadMore that started during this pull captured the claim
        // epoch and read the old deep cursor, so only this bump
        // invalidates its late write.
        final written = _pageEpochs.bump(claim.scope);
        await _saveCloudPageState(
          UserId(uid),
          profileId,
          type,
          cursor: next.cursor,
          hasMore: next.hasMore,
        );
        if (type == ProviderType.manga) {
          mangaWritten = written;
        } else {
          novelWritten = written;
        }
      }
      if (wroteBoth &&
          mangaWritten != null &&
          novelWritten != null &&
          _pageEpochs.isCurrent(mangaWritten) &&
          _pageEpochs.isCurrent(novelWritten)) {
        _markPulled(profileId);
      }
    } catch (_) {
      /* keep local — missing table / offline degrades silently */
    }
  }

  Future<bool> loadMoreFromCloud(
    ProviderType type, {
    ProfileId? forProfileId,
  }) async {
    final uid = _currentUserId();
    if (uid == null) return false;
    final profileId = forProfileId ?? _profileId;
    // Capture the epoch together with reading the stored state (one
    // synchronous segment): if a pull reset or a clear lands while
    // this page is in flight, the epoch check below drops the state
    // write instead of overwriting the reset (see KeysetPageEpochs).
    final epoch = _pageEpochs.capture(
      _cloudPageKey(UserId(uid), profileId, type),
    );
    final state = _cloudPageState(UserId(uid), profileId, type);
    if (state.valid && !state.hasMore) return false;
    try {
      final rows = await _remote.pageFor(
        uid,
        profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
        type: type,
        after: state.cursor,
      );
      // The merge is safe even when superseded: newest-wins and
      // idempotent. Only the state write below is epoch-guarded.
      await _mergeCloudRows(rows, profileId);
      final next = keysetNextState(
        rows: rows,
        pageSize: ReadingHistoryRemote.pageSize,
        updatedColumn: 'updated_ms',
        previous: state.cursor,
      );
      if (!next.advance) {
        // Full page whose last row names no cursor: keep the stored
        // state untouched so the next scroll retries this cursor.
        // If a pull reset landed meanwhile, report its hasMore.
        return _pageEpochs.isCurrent(epoch)
            ? true
            : _cloudPageState(UserId(uid), profileId, type).hasMore;
      }
      if (!_pageEpochs.isCurrent(epoch)) {
        // A pull reset (or clear) landed while this page was in
        // flight. Writing this deep cursor would strand the rows
        // pushed past page one; report the stored hasMore so the
        // caller keeps draining from the reset cursor.
        return _cloudPageState(UserId(uid), profileId, type).hasMore;
      }
      await _saveCloudPageState(
        UserId(uid),
        profileId,
        type,
        cursor: next.cursor,
        hasMore: next.hasMore,
      );
      return next.hasMore;
    } catch (_) {
      return true; // Keep the same cursor so the next scroll can retry.
    }
  }

  Future<void> _mergeCloudRows(
    List<Map<String, dynamic>> rows,
    ProfileId profileId,
  ) async {
    for (final m in rows) {
      final key = _key(SourceId('${m['source_id']}'), ShowId('${m['show_id']}'), profileId);
      final cloudUpdated = (m['updated_ms'] as num?)?.toInt() ?? 0;
      final localUpdated = (_box.get(key)?['updatedMs'] as num?)?.toInt() ?? -1;
      if (cloudUpdated <= localUpdated) continue;
      revision.value++;
      await _box.put(key, {
        'sourceId': m['source_id'],
        'showId': m['show_id'],
        'title': m['title'],
        'cover': m['cover'],
        'chapterId': m['chapter_id'],
        'chapterNumber': m['chapter_number'],
        'chapterUrl': m['chapter_url'],
        'pos': m['pos'],
        'total': m['total'],
        'updatedMs': m['updated_ms'],
        'type': m['type'],
      });
      await _clearPending(key, profileId);
    }
  }

  /// Pull from cloud only when the last successful pull is older than
  /// [maxAge] — see [WatchHistory.pullFromCloudIfStale]. Keeps app launches
  /// from re-downloading Continue Reading that's already cached locally.
  Future<void> pullFromCloudIfStale({
    Duration maxAge = const Duration(hours: 12),
  }) async {
    if (_currentUserId() == null) return;
    final profileId = _profileId;
    int? last;
    if (Hive.isBoxOpen(syncMetaBox)) {
      last =
          Hive.box(
                syncMetaBox,
              ).get(profileScopedKey(profileId, _metadataKey(_syncMetaKey)))
              as int?;
    }
    if (last != null) {
      final age = DateTime.now().millisecondsSinceEpoch - last;
      if (age >= 0 && age < maxAge.inMilliseconds) return; // still fresh
    }
    await pullFromCloud(forProfileId: profileId);
  }

  void _markPulled(ProfileId profileId) {
    if (Hive.isBoxOpen(syncMetaBox)) {
      Hive.box(syncMetaBox).put(
        profileScopedKey(profileId, _metadataKey(_syncMetaKey)),
        DateTime.now().millisecondsSinceEpoch,
      );
    }
  }

  /// Look up the saved entry for one title — the cloud-synced "last read
  /// chapter", which the Read button falls back to when [ReadStore] (this
  /// reader's own per-chapter positions, local-only) has no mark yet, e.g. a
  /// title read on another device. Same key as [remove].
  ReadEntry? get(SourceId sourceId, ShowId showId) {
    final raw = _box.get(_key(sourceId, showId));
    return raw == null ? null : _fromMap(raw);
  }

  Future<ReadEntry?> refreshFromCloud(SourceId sourceId, ShowId showId) async {
    final uid = _currentUserId();
    if (uid == null) return get(sourceId, showId);
    try {
      final row = await _remote.getFor(
        uid,
        profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(_profileId))),
        sourceId: sourceId,
        showId: showId,
      );
      if (row != null) await _mergeCloudRows([row], _profileId);
    } catch (_) {
      // A missing row or offline detail screen stays local-only.
    }
    return get(sourceId, showId);
  }

  /// Remove a single title from reading history, locally and (when signed in)
  /// from the cloud so it doesn't sync back — see [WatchHistory.remove].
  Future<void> remove(SourceId sourceId, ShowId showId) async {
    final profileId = _profileId;
    final key = _key(sourceId, showId, profileId);
    revision.value++;
    await _box.delete(key);
    _lastCloudPush.remove(key);
    await _clearPending(key, profileId);
    final uid = _currentUserId();
    if (uid == null) return;
    try {
      await _remote.deleteRow(
        uid,
        sourceId,
        showId,
        profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
      );
    } catch (_) {
      /* best-effort */
    }
  }

  /// User-initiated "Clear history" for ONE kind (manga or novel): wipe those
  /// rows everywhere — local AND cloud — so a later pull can't restore them,
  /// while leaving the other kind untouched (both live in this one box/table).
  /// Deletes the cloud rows first so even a racing pull sees nothing.
  Future<void> clearType(ProviderType type) async {
    final uid = _currentUserId();
    final profileId = _profileId;
    if (uid != null) {
      _pageEpochs.bump(_cloudPageKey(UserId(uid), profileId, type));
      try {
        await _remote.deleteAllForType(
          uid,
          type.name,
          profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
        );
      } catch (_) {
        /* best-effort — local still clears */
      }
    }
    final keys = _box.keys.where((k) {
      if (!profileOwnsKey(k, profileId)) return false;
      final raw = _box.get(k);
      return raw != null &&
          readEntryTypeFromName(raw['type'] as String?) == type;
    }).toList();
    for (final k in keys) {
      revision.value++;
      await _box.delete(k);
      _lastCloudPush.remove(k);
      await _clearPending('$k', profileId);
    }
    if (uid != null && Hive.isBoxOpen(syncMetaBox)) {
      _pageEpochs.bump(_cloudPageKey(UserId(uid), profileId, type));
      await Hive.box(syncMetaBox).delete(_cloudPageKey(UserId(uid), profileId, type));
    }
  }

  /// Drop the local cache only — see [WatchHistory.clearLocal]. The cloud
  /// copy is the user's data and MUST survive, so this must never touch the
  /// cloud.
  Future<void> clearLocal() async {
    // Invalidate in-flight page writes before, at the deletion,
    // and after the delete loop, so a loadMore landing after the
    // clear cannot resurrect the page state (see KeysetPageEpochs).
    _pageEpochs.bumpAll();
    revision.value++;
    await _box.clear();
    if (Hive.isBoxOpen(syncMetaBox)) {
      _pageEpochs.bumpAll();
      final meta = Hive.box(syncMetaBox);
      for (final key
          in meta.keys
              .where(
                (k) =>
                    '$k' == _metadataKey(_syncMetaKey) ||
                    '$k'.startsWith('p:') ||
                    '$k'.contains(_cloudPagePrefix) ||
                    '$k'.contains(_pendingKey),
              )
              .toList()) {
        await meta.delete(key);
      }
    }
    // Closing bump after the delete loop: a loadMore that
    // started mid-loop captured a still-current epoch and read
    // the deep cursor before its key was deleted; invalidate
    // it so its late write cannot resurrect the cleared state
    // (LOW-4, see KeysetPageEpochs).
    _pageEpochs.bumpAll();
  }
}
