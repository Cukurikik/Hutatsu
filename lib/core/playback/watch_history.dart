import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/hive/hive_key.dart';

import 'package:hive/hive.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestClient, PostgrestQueryBuilder;

import '../privacy/incognito_mode.dart';
import '../profiles/profile_scope.dart';
import '../supabase/cloud_postgrest.dart';
import '../environment.dart';
import '../supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/collections/keyset_cursor.dart';
import 'package:hutatsu/core/collections/stable_sort.dart';
import '../stats/activity_ledger.dart';

class HistoryEntry {
  HistoryEntry({
    required this.sourceId,
    required this.showId,
    required this.showTitle,
    this.cover,
    this.coverHeaders,
    this.thumbnail,
    required this.showUrl,
    required this.category,
    required this.episodeId,
    required this.episodeNumber,
    required this.episodeUrl,
    required this.position,
    required this.duration,
    required this.updatedAt,
    this.malId,
  });
  final SourceId sourceId;
  final ShowId showId;
  final String showTitle;
  final ShowUrl showUrl;
  final String category;
  final EpisodeId episodeId;
  final EpisodeUrl episodeUrl;
  final ImageUrl? cover;
  final Map<String, String>? coverHeaders;

  /// Landscape episode thumbnail (16:9) for the Continue Watching card. Local
  /// only (not cloud-synced) — a resumed entry from another device falls back
  /// to [cover]. Null for older entries and sources without episode thumbnails.
  final ImageUrl? thumbnail;
  final double? episodeNumber;

  /// MyAnimeList id (anime), carried so a resume from Continue Watching can
  /// still auto-scrobble to AniList.
  final MalId? malId;
  final Duration position, duration;
  final int updatedAt;
  bool get finished =>
      duration.inMilliseconds > 0 &&
      position.inMilliseconds >= duration.inMilliseconds * 0.92;
  double get progress => duration.inMilliseconds == 0
      ? 0
      : (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
}

/// Thin transport seam over the cloud `history` table, injectable so
/// [WatchHistory]'s throttle/flush logic is unit-testable without a live
/// backend. When no VPS client is supplied, it uses Supabase for rollback builds.
class HistoryRemote {
  HistoryRemote(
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

  PostgrestQueryBuilder _from(String table) => _cloud.from(table);

  static const int pageSize = 200;
  static const int _seedPageSize = 1000;
  static const String _historyColumns =
      'source_id,show_id,show_title,cover,cover_headers,show_url,category,episode_id,episode_number,episode_url,position_ms,duration_ms,updated_at,mal_id';

  Future<void> upsert(Map<String, dynamic> row) async {
    final profileId = row['profile_id'] as String?;
    final table = profileId == null ? 'history' : 'profile_history';
    final conflict = profileId == null
        ? 'user_key,source_id,show_id'
        : 'user_key,profile_id,source_id,show_id';
    await _from(table).upsert(row, onConflict: conflict);
  }

  Future<Map<String, dynamic>?> getFor(
    String userKey, {
    ProfileId? profileId,
    required SourceId sourceId,
    required ShowId showId,
  }) async {
    final table = profileId == null ? 'history' : 'profile_history';
    var query = _from(table)
        .select(_historyColumns)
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
    final table = profileId == null ? 'history' : 'profile_history';
    await _from(table).delete().match({
      'user_key': userKey,
      'source_id': sourceId,
      'show_id': showId,
      'profile_id': ?profileId,
    });
  }

  /// Delete EVERY history row for [userKey] — used by "Clear history" so it
  /// can't sync back on the next pull.
  Future<void> deleteAllFor(String userKey, {ProfileId? profileId}) async {
    final table = profileId == null ? 'history' : 'profile_history';
    var query = _from(table).delete().eq('user_key', userKey);
    if (profileId != null) query = query.eq('profile_id', profileId);
    await query;
  }

  Future<List<Map<String, dynamic>>> listFor(
    String userKey, {
    ProfileId? profileId,
  }) async {
    final table = profileId == null ? 'history' : 'profile_history';
    final rows = <Map<String, dynamic>>[];
    // Keyset over the primary key (source_id, show_id): offset drift
    // here would make a missed cloud row look absent, letting a stale
    // local row overwrite a newer cloud one during seeding.
    List<String>? after;
    while (true) {
      var query = _from(
        table,
      ).select('source_id,show_id,updated_at').eq('user_key', userKey);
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
      if (next == null || (after != null && sameAscTuple(after, next))) {
        // Cannot name the next position; failing loudly beats looping
        // or silently enumerating only part of the cloud.
        throw StateError('history seed page has no usable cursor');
      }
      after = next;
    }
    return rows;
  }

  /// One page of cloud history in the total order
  /// `updated_at DESC, source_id ASC, show_id ASC`, strictly after the
  /// keyset cursor [after] (null = first page). See
  /// `keyset_cursor.dart` for the mutation semantics: rows that move
  /// in front of the cursor wait for the next pull, stable rows are
  /// delivered exactly once, and concurrent edits can no longer make
  /// offset drift skip or duplicate the boundary row.
  Future<List<Map<String, dynamic>>> pageFor(
    String userKey, {
    ProfileId? profileId,
    HistoryCursor? after,
  }) async {
    final table = profileId == null ? 'history' : 'profile_history';
    var query = _from(table).select(_historyColumns).eq('user_key', userKey);
    if (profileId != null) query = query.eq('profile_id', profileId);
    if (after != null) {
      query = query.or(historyCursorOrFilter('updated_at', after));
    }
    final page =
        (await query
                    .order('updated_at', ascending: false)
                    .order('source_id', ascending: true)
                    .order('show_id', ascending: true)
                    .limit(pageSize)
                as List)
            .cast<Map<String, dynamic>>();
    return page;
  }
}

/// Continue Watching, backed by Hive for instant local reads and synced to
/// Supabase when signed in. Cloud writes are throttled per show (the player
/// persists every ~5s) so we don't hammer the backend.
class WatchHistory {
  WatchHistory(
    SupabaseService service,
    this._currentUserId, {
    HistoryRemote? remote,
    String? Function()? currentProfileId,
    String backendNamespace = '',
    ActivityLedger? activityLedger,
  }) : _remote = remote ?? HistoryRemote(service),
       _currentProfileId = currentProfileId,
       _backendNamespace = backendNamespace,
       _activityLedger = activityLedger;

  final HistoryRemote _remote;
  final String? Function() _currentUserId;
  final String? Function()? _currentProfileId;
  final String _backendNamespace;
  final ActivityLedger? _activityLedger;
  String _metadataKey(String key) =>
      _backendNamespace.isEmpty ? key : '${key}_$_backendNamespace';
  ProfileId get _profileId => ProfileId(_currentProfileId?.call() ?? kDefaultProfileId);
  ProfileId? _remoteProfileId(EntityId id) => ProfileId.fromNullable(id == EntityId(kDefaultProfileId) ? null : id);

  static const String boxName = 'watch_history';

  /// Bumped on every local history write through this store, so
  /// derived caches (smart-collection unwatched/stale tabs) can
  /// key on it instead of going stale (review R70 fix 2, N4).
  /// Static: instances are interchangeable views of the same box.
  /// Nobody listens — it is read into cache keys during build, so
  /// the player's per-second saves cause no rebuild storm.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);
  // Cloud progress-sync throttle. The player calls [save] every ~1s during
  // playback, but each of those was a cloud write every 15s per show — ~96
  // writes for one 24-min episode, which blows through free-tier database
  // write quotas fast. Local saves stay instant (resume is unaffected); the
  // CLOUD push is throttled to 2 min, and forced on pause/stop/episode
  // change/close (see [save]'s `flush`) so the resume point stays accurate.
  static const int _cloudThrottleMs = 120000;

  /// Shared box holding the last successful cloud-pull timestamp (see
  /// [MyListStore.syncMetaBox]) so app-launch pulls can be throttled.
  static const String syncMetaBox = 'library_sync_meta';
  static const String _syncMetaKey = 'history_lastPullMs';
  static const String _cloudPagePrefix = 'watch_history_page:';
  static const String _pendingKey = 'watch_history_pending';

  /// Page-state generations, shared across instances so a pull on
  /// one instance still invalidates a loadMore on another (see
  /// [KeysetPageEpochs] for the protocol).
  static final KeysetPageEpochs _pageEpochs = KeysetPageEpochs();

  static Future<void> init() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<Map>(boxName);
    }
    if (!Hive.isBoxOpen(syncMetaBox)) {
      await openBoxSafely(syncMetaBox);
    }
    // Same reasoning as MyListStore.init: an unreadable history box reopens
    // empty while the pull throttle in [syncMetaBox] survives, which would
    // skip the very pull that puts the history back. Drop it.
    if (quarantinedBoxes.contains(boxName) && Hive.isBoxOpen(syncMetaBox)) {
      _pageEpochs.bumpAll();
      final meta = Hive.box(syncMetaBox);
      await meta.delete(_syncMetaKey);
      for (final key in meta.keys.toList()) {
        final value = '$key';
        if (value.contains(_cloudPagePrefix) ||
            value.contains(_pendingKey) ||
            value.contains(_syncMetaKey)) {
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

  String _cloudPageKey(UserId userId, ProfileId profileId) => profileScopedKey(
    profileId,
    '$_cloudPagePrefix${_backendNamespace.isEmpty ? '' : 'vps:'}${hiveKey(userId)}',
  );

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

  /// Stored paging state, decoded defensively: a legacy `{offset}`
  /// state, a corrupt value, or a state copied from another scope
  /// resets to the top instead of skipping rows or burying the rest
  /// of the history (see [decodeKeysetPageState]).
  KeysetPageState _cloudPageState(UserId userId, ProfileId profileId) {
    final key = _cloudPageKey(userId, profileId);
    if (!Hive.isBoxOpen(syncMetaBox)) {
      return const KeysetPageState(cursor: null, hasMore: true, valid: true);
    }
    return decodeKeysetPageState(Hive.box(syncMetaBox).get(key), scope: key);
  }

  bool hasMoreCloudPages({ProfileId? forProfileId}) {
    final uid = _currentUserId();
    if (uid == null) return false;
    final profileId = forProfileId ?? _profileId;
    return _cloudPageState(UserId(uid), profileId).hasMore;
  }

  Future<void> _saveCloudPageState(
    UserId userId,
    ProfileId profileId, {
    required HistoryCursor? cursor,
    required bool hasMore,
  }) async {
    if (!Hive.isBoxOpen(syncMetaBox)) return;
    final key = _cloudPageKey(userId, profileId);
    await Hive.box(syncMetaBox).put(
      key,
      encodeKeysetPageState(scope: key, cursor: cursor, hasMore: hasMore),
    );
  }

  final Map<String, int> _lastCloudPush = {};

  /// Persist progress. The local write is ALWAYS immediate (instant resume);
  /// the cloud push is throttled unless [flush] is true, which forces it on the
  /// moments that matter for an accurate cross-device resume — pause, stop,
  /// episode change, and player close.
  /// [recordActivity] is false only for non-playback rewrites of an
  /// existing row (the canonical-history merge): moving a row must not
  /// credit statistics. Cloud pull and backup restore write the box
  /// directly and never reach this hook at all.
  Future<void> save(
    HistoryEntry e, {
    bool flush = false,
    bool recordActivity = true,
  }) async {
    final profileId = _profileId;
    if (IncognitoMode.on) {
      // Don't record what's watched; only reset the ledger's in-memory
      // baseline so this segment cannot leak into post-incognito credit.
      if (recordActivity) {
        _activityLedger?.noteIncognitoWatch(
          profileId: profileId,
          sourceId: e.sourceId,
          showId: e.showId,
          episodeId: e.episodeId,
          positionMs: e.position.inMilliseconds,
          durationMs: e.duration.inMilliseconds,
        );
      }
      return;
    }
    final key = _key(e.sourceId, ShowId(e.showId), profileId);
    final prev = recordActivity ? _box.get(key) : null;
    revision.value++;
    await _box.put(key, {
      'sourceId': e.sourceId,
      'showId': e.showId,
      'showTitle': e.showTitle,
      'cover': e.cover,
      'coverHeaders': e.coverHeaders,
      'thumbnail': e.thumbnail,
      'showUrl': e.showUrl,
      'category': e.category,
      'episodeId': e.episodeId,
      'episodeNumber': e.episodeNumber,
      'episodeUrl': e.episodeUrl,
      'positionMs': e.position.inMilliseconds,
      'durationMs': e.duration.inMilliseconds,
      'updatedAt': e.updatedAt,
      'malId': e.malId,
    });
    if (recordActivity) {
      // Statistics credit is best-effort and must never break playback.
      try {
        await _activityLedger?.recordWatch(
          profileId: profileId,
          sourceId: e.sourceId,
          showId: e.showId,
          showUrl: e.showUrl,
          title: e.showTitle,
          episodeId: e.episodeId,
          positionMs: e.position.inMilliseconds,
          durationMs: e.duration.inMilliseconds,
          prevEpisodeId: prev?['episodeId'] as String?,
          prevPositionMs: (prev?['positionMs'] as num?)?.toInt(),
          prevDurationMs: (prev?['durationMs'] as num?)?.toInt(),
          prevUpdatedAtMs: (prev?['updatedAt'] as num?)?.toInt(),
          flush: flush,
        );
      } catch (_) {}
    }
    if (flush) {
      await _pushToCloud(key, e, profileId, force: true);
    } else {
      _pushToCloud(key, e, profileId);
    }
  }

  /// Throttled, best-effort cloud upsert. [force] bypasses the throttle for
  /// the flush moments (see [save]).
  Map<String, dynamic> _rowFor(String uid, HistoryEntry e, ProfileId profileId) =>
      {
        'user_key': uid,
        if (profileId != kDefaultProfileId) 'profile_id': profileId,
        'source_id': e.sourceId,
        'show_id': e.showId,
        'show_title': e.showTitle,
        'cover': e.cover,
        'cover_headers': e.coverHeaders,
        'show_url': e.showUrl,
        'category': e.category,
        'episode_id': e.episodeId,
        'episode_number': e.episodeNumber,
        'episode_url': e.episodeUrl,
        'position_ms': e.position.inMilliseconds,
        'duration_ms': e.duration.inMilliseconds,
        'updated_at': e.updatedAt,
        'mal_id': e.malId?.toString(),
      };

  Future<void> _pushToCloud(
    String key,
    HistoryEntry e,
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
      /* best-effort */
    }
  }

  bool _matchesLocalEntry(String key, HistoryEntry entry) {
    final raw = _box.get(key);
    return raw != null &&
        raw['updatedAt'] == entry.updatedAt &&
        raw['episodeId'] == entry.episodeId &&
        raw['positionMs'] == entry.position.inMilliseconds &&
        raw['durationMs'] == entry.duration.inMilliseconds;
  }

  /// Retry only rows whose last cloud upsert failed. The local Hive row is the
  /// payload source so repeated player saves collapse to the newest progress.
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
        final cloudUpdated = (cloud?['updated_at'] as num?)?.toInt() ?? -1;
        if (cloud != null && cloudUpdated > entry.updatedAt) {
          await _mergeCloudRows([cloud], profileId);
          final currentUpdated =
              (_box.get(key)?['updatedAt'] as num?)?.toInt() ?? -1;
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

  HistoryEntry _fromMap(Map raw) {
    final m = Map<String, dynamic>.from(raw);
    return HistoryEntry(
      sourceId: SourceId(m['sourceId'] as String),
      showId: ShowId(m['showId'] as String),
      showTitle: m['showTitle'] as String? ?? '',
      cover: ImageUrl.fromNullable(m['cover'] as String?),
      coverHeaders: (m['coverHeaders'] as Map?)?.map(
        (k, v) => MapEntry('$k', '$v'),
      ),
      thumbnail: ImageUrl.fromNullable(m['thumbnail'] as String?),
      showUrl: ShowUrl(m['showUrl'] as String? ?? ''),
      category: m['category'] as String? ?? 'sub',
      episodeId: EpisodeId(m['episodeId'] as String? ?? ''),
      episodeNumber: (m['episodeNumber'] as num?)?.toDouble(),
      episodeUrl: EpisodeUrl(m['episodeUrl'] as String? ?? ''),
      position: Duration(milliseconds: (m['positionMs'] as num?)?.toInt() ?? 0),
      duration: Duration(milliseconds: (m['durationMs'] as num?)?.toInt() ?? 0),
      updatedAt: (m['updatedAt'] as num?)?.toInt() ?? 0,
      malId: MalId.fromNullable((m['malId'] as num?)?.toInt()),
    );
  }

  /// Newest first; equal timestamps (bulk restore, two devices)
  /// break by title, then source/show id — Hive key order is not a
  /// record of anything.
  static final Comparator<HistoryEntry> _byUpdatedDesc =
      ((HistoryEntry a, HistoryEntry b) => b.updatedAt.compareTo(a.updatedAt))
          .thenBy((e) => e.showTitle.toLowerCase())
          .thenBy((e) => e.sourceId)
          .thenBy((e) => e.showId);

  /// Newest-first, excluding finished episodes (the Continue Watching feed).
  List<HistoryEntry> recent({int limit = 20}) {
    final all = stableSorted(
      _entriesFor(_profileId).where((e) => !e.finished).toList(),
      _byUpdatedDesc,
    );
    return all.take(limit).toList();
  }

  /// Every watched show, newest-first, including finished ones — the full
  /// History screen (Continue Watching only surfaces the unfinished subset).
  List<HistoryEntry> all() {
    return stableSorted(_entriesFor(_profileId), _byUpdatedDesc);
  }

  List<HistoryEntry> _entriesFor(ProfileId profileId) => [
    for (final key in _box.keys)
      if (profileOwnsKey(key, profileId)) _fromMap(_box.get(key)!),
  ];

  static const String _seedFlagPrefix = 'history_seeded_';

  /// Uploads local history to the cloud under the CURRENT account, newest-wins:
  /// a row is pushed only when the cloud lacks it or the local copy is newer, so
  /// this can never regress progress that another device saved more recently.
  /// Additive — deletes nothing. Used to seed a fresh device or backfill a
  /// library orphaned by the Appwrite→Supabase move (rows kept their old id, so
  /// a new login couldn't read them). Returns (pushed, failed): `failed` counts
  /// upserts that errored (or a cloud read that failed), so the caller can tell
  /// whether the push was complete.
  Future<({int pushed, int failed})> pushAllLocalToCloud() async {
    final uid = _currentUserId();
    if (uid == null) return (pushed: 0, failed: 0);
    final profileId = _profileId;
    // What the cloud already has, and how fresh — so we don't clobber newer.
    final cloudTimes = <String, int>{};
    var readOk = true;
    try {
      for (final m in await _remote.listFor(
        uid,
        profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
      )) {
        cloudTimes[_key(SourceId('${m['source_id']}'), ShowId('${m['show_id']}'), profileId)] =
            (m['updated_at'] as num?)?.toInt() ?? 0;
      }
    } catch (_) {
      readOk = false; // couldn't read cloud — treat as incomplete below
    }
    var pushed = 0, failed = 0;
    for (final e in _entriesFor(profileId)) {
      final key = _key(e.sourceId, ShowId(e.showId), profileId);
      final cloudT = cloudTimes[key];
      if (cloudT != null && cloudT >= e.updatedAt) continue; // cloud same/newer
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

  /// One-time-per-account backfill: push the local history up BEFORE the first
  /// (destructive) [pullFromCloud] can run, so a sparse/orphaned cloud can't
  /// wipe a device's local Continue Watching. Guarded by a per-account flag in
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

  /// Merge the signed-in user's cloud history into the local cache, newest-wins.
  /// NON-destructive by design: a local-only row (not yet pushed to the cloud) is
  /// kept, and a cloud row only overwrites a local one when it's strictly newer.
  /// This is deliberately a MERGE, not a replace — an empty/sparse cloud (a fresh
  /// device, a not-yet-seeded library, a session that goes live mid-boot) must
  /// NEVER be able to wipe a device's Continue Watching. Deletions propagate
  /// through [remove]/[clearAll] deleting the cloud row directly, not through a
  /// pull observing an absence.
  Future<void> pullFromCloud({ProfileId? forProfileId}) async {
    final uid = _currentUserId();
    if (uid == null) return;
    final profileId = forProfileId ?? _profileId;
    // Claim a new page-state epoch BEFORE fetching: a loadMore
    // already in flight captured the old epoch, so its late state
    // write is discarded instead of overwriting this reset with a
    // deep cursor and hasMore=false (see KeysetPageEpochs).
    final claim = _pageEpochs.bump(_cloudPageKey(UserId(uid), profileId));
    try {
      final rows = await _remote.pageFor(
        uid,
        profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
      );
      // Superseded while fetching (a newer pull or a clear started):
      // that operation owns the state now. Merging or resetting here
      // could resurrect cleared rows or bury rows behind a stale
      // hasMore=false.
      if (!_pageEpochs.isCurrent(claim)) return;
      await _mergeCloudRows(rows, profileId);
      // A pull RESETS the cursor to the end of page one. Keeping a
      // deeper cursor across a refresh would strand the rows that
      // new arrivals pushed just past page one: they are in front of
      // the old cursor, so loadMore would never reach them and no
      // later pull would either. Scrolling deep again refetches
      // pages that are already local, which the idempotent merge
      // absorbs; bandwidth is the honest price of no gaps.
      final next = keysetNextState(
        rows: rows,
        pageSize: HistoryRemote.pageSize,
        updatedColumn: 'updated_at',
        previous: null,
      );
      if (!_pageEpochs.isCurrent(claim)) return;
      // Bump again, synchronously with initiating the write: a
      // loadMore that started during this pull captured the claim
      // epoch and read the old deep cursor, so only this bump
      // invalidates its late write.
      final written = _pageEpochs.bump(claim.scope);
      await _saveCloudPageState(
        UserId(uid),
        profileId,
        cursor: next.cursor,
        hasMore: next.hasMore,
      );
      if (_pageEpochs.isCurrent(written)) _markPulled(profileId);
    } catch (_) {
      /* keep local */
    }
  }

  Future<bool> loadMoreFromCloud({ProfileId? forProfileId}) async {
    final uid = _currentUserId();
    if (uid == null) return false;
    final profileId = forProfileId ?? _profileId;
    // Capture the epoch together with reading the stored state (one
    // synchronous segment): if a pull reset or a clear lands while
    // this page is in flight, the epoch check below drops the state
    // write instead of overwriting the reset (see KeysetPageEpochs).
    final epoch = _pageEpochs.capture(_cloudPageKey(UserId(uid), profileId));
    final state = _cloudPageState(UserId(uid), profileId);
    if (state.valid && !state.hasMore) return false;
    try {
      final rows = await _remote.pageFor(
        uid,
        profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))),
        after: state.cursor,
      );
      // The merge is safe even when superseded: newest-wins and
      // idempotent. Only the state write below is epoch-guarded.
      await _mergeCloudRows(rows, profileId);
      final next = keysetNextState(
        rows: rows,
        pageSize: HistoryRemote.pageSize,
        updatedColumn: 'updated_at',
        previous: state.cursor,
      );
      if (!next.advance) {
        // Full page whose last row names no cursor: keep the stored
        // state untouched so the next scroll retries this cursor
        // instead of guessing a position and skipping rows. If a
        // pull reset landed meanwhile, report its hasMore instead.
        return _pageEpochs.isCurrent(epoch)
            ? true
            : _cloudPageState(UserId(uid), profileId).hasMore;
      }
      if (!_pageEpochs.isCurrent(epoch)) {
        // A pull reset (or clear) landed while this page was in
        // flight. Writing this deep cursor would strand the rows
        // pushed past page one; report the stored hasMore so the
        // caller keeps draining from the reset cursor.
        return _cloudPageState(UserId(uid), profileId).hasMore;
      }
      await _saveCloudPageState(
        UserId(uid),
        profileId,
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
      final cloudUpdated = (m['updated_at'] as num?)?.toInt() ?? 0;
      final localUpdated = (_box.get(key)?['updatedAt'] as num?)?.toInt() ?? -1;
      if (cloudUpdated <= localUpdated) continue;
      final headers = m['cover_headers'];
      revision.value++;
      await _box.put(key, {
        'sourceId': m['source_id'],
        'showId': m['show_id'],
        'showTitle': m['show_title'],
        'cover': m['cover'],
        'coverHeaders': headers is String
            ? jsonDecode(headers)
            : headers is Map
            ? headers
            : null,
        'showUrl': m['show_url'],
        'category': m['category'],
        'episodeId': m['episode_id'],
        'episodeNumber': m['episode_number'],
        'episodeUrl': m['episode_url'],
        'positionMs': m['position_ms'],
        'durationMs': m['duration_ms'],
        'updatedAt': m['updated_at'],
        'malId': int.tryParse('${m['mal_id']}'),
      });
      await _clearPending(key, profileId);
    }
  }

  /// Remove a single show from Continue Watching, locally and (when signed in)
  /// from the cloud so it doesn't sync back. Best-effort on the cloud side.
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

  /// Pull from cloud only when the last successful pull is older than [maxAge]
  /// — see [MyListStore.pullFromCloudIfStale]. Keeps app launches from
  /// re-downloading Continue Watching that's already cached locally.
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

  /// Drop the local cache only. Used on LOGOUT — the cloud copy is the user's
  /// data and MUST survive, so this must never touch the cloud.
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
      await meta.delete(_syncMetaKey);
      for (final key in meta.keys.toList()) {
        final value = '$key';
        if (value.startsWith('p:') ||
            value.contains(_cloudPagePrefix) ||
            value.contains(_pendingKey)) {
          await meta.delete(key);
        }
      }
    }
    // Closing bump after the delete loop: a loadMore that
    // started mid-loop captured a still-current epoch and read
    // the deep cursor before its key was deleted; invalidate
    // it so its late write cannot resurrect the cleared state
    // (LOW-4, see KeysetPageEpochs).
    _pageEpochs.bumpAll();
  }

  /// User-initiated "Clear history": wipe Continue Watching EVERYWHERE — local
  /// AND the cloud — so a later pull can't restore it. (This is the difference
  /// from [clearLocal], which deliberately keeps the cloud copy on logout.)
  /// Deletes the cloud rows first so even a racing pull sees nothing.
  Future<void> clearAll() async {
    final uid = _currentUserId();
    final profileId = _profileId;
    if (uid != null) {
      _pageEpochs.bump(_cloudPageKey(UserId(uid), profileId));
      try {
        await _remote.deleteAllFor(uid, profileId: ProfileId.fromNullable(_remoteProfileId(EntityId(profileId))));
      } catch (_) {
        /* best-effort — local still clears */
      }
    }
    _lastCloudPush.clear();
    for (final key in _box.keys.toList()) {
      if (profileOwnsKey(key, profileId)) {
        revision.value++;
        await _box.delete(key);
      }
    }
    if (Hive.isBoxOpen(syncMetaBox)) {
      final meta = Hive.box(syncMetaBox);
      await meta.delete(
        profileScopedKey(profileId, _metadataKey(_syncMetaKey)),
      );
      await meta.delete(_pendingMetaKey(profileId));
      if (uid != null) {
        _pageEpochs.bump(_cloudPageKey(UserId(uid), profileId));
        await meta.delete(_cloudPageKey(UserId(uid), profileId));
      }
    }
  }
}
