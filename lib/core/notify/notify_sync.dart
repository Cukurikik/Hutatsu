import 'dart:async';

import 'package:hive/hive.dart';

import '../announce/announcement.dart';
import '../hive/hive_key.dart';
import '../mode/content_mode.dart';
import '../sync/sync_engine.dart';
import '../sync/sync_rows.dart';
import '../sync/sync_types.dart';
import 'subscription_store.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import '../time/clock.dart';

/// The wire to the two cloud tables (`subscriptions`, `notifications`). Thin on
/// purpose; [NotifySync] owns the rules.
abstract interface class NotifyRemote {
  Future<List<Map<String, dynamic>>> subscriptions(String uid);
  Future<List<Map<String, dynamic>>> notifications(String uid);
  Future<void> upsertSubscriptions(List<Map<String, dynamic>> rows);
  Future<void> upsertNotifications(List<Map<String, dynamic>> rows);
}

/// [NotifyRemote] over the `subscriptions` / `notifications` sync
/// collections (Cloudflare C5). Rows keep their in-payload
/// `deleted_at` tombstone spelling; the sync item itself is only
/// deleted by an explicit engine delete, which this remote never
/// issues — [NotifySync]'s merge rules are unchanged.
class CloudNotifyRemote implements NotifyRemote {
  CloudNotifyRemote({SyncEngine? engine}) : _engine = engine;

  final SyncEngine? _engine;
  SyncEngine get _sync => requireSyncEngine(_engine);

  Future<List<Map<String, dynamic>>> _rows(String collection) async {
    final engine = _sync;
    await syncOrThrow(engine);
    return [
      for (final item in await engine.effectiveItems(collection))
        if (!item.deleted && item.payload != null) item.payload!,
    ];
  }

  @override
  Future<List<Map<String, dynamic>>> subscriptions(String uid) =>
      _rows('subscriptions');

  @override
  Future<List<Map<String, dynamic>>> notifications(String uid) =>
      _rows('notifications');

  @override
  Future<void> upsertSubscriptions(List<Map<String, dynamic>> rows) async {
    final engine = _sync;
    for (final row in rows) {
      await engine.enqueueUpsert(
        collection: 'subscriptions',
        itemId: syncItemId(['${row['profile_id'] ?? ''}', '${row['id']}']),
        payload: row,
        kickFlush: false,
      );
    }
    await engine.syncNow();
  }

  @override
  Future<void> upsertNotifications(List<Map<String, dynamic>> rows) async {
    final engine = _sync;
    for (final row in rows) {
      await engine.enqueueUpsert(
        collection: 'notifications',
        itemId: syncItemId(['${row['id']}']),
        payload: row,
        kickFlush: false,
      );
    }
    await engine.syncNow();
  }
}

/// Keeps subscribed shows and the Notifications list in step with the account,
/// so they come back after a reinstall.
///
/// Both stores stay the source of truth on the phone; this only moves changes
/// both ways. It never deletes cloud rows: a removal is a row with `deleted_at`,
/// so a stale copy elsewhere can't bring it back. Best-effort: a failed request
/// leaves the difference in place and the next [reconcile] repairs it, so there
/// is no separate retry queue to get out of step.
class NotifySync {
  NotifySync({
    required NotifyRemote remote,
    required SubscriptionStore subscriptions,
    required AnnouncementStore announcements,
    required String? Function() currentUserId,
    this.onSubscriptionsChanged,
    this.sourceName,
    Clock? clock,
    this.pushDelay = const Duration(seconds: 2),
  }) : _remote = remote,
       _subs = subscriptions,
       _feed = announcements,
       _uid = currentUserId,
       _clock = clock ?? const SystemClock();

  final NotifyRemote _remote;
  final SubscriptionStore _subs;
  final AnnouncementStore _feed;
  final String? Function() _uid;
  final Clock _clock;
  final Duration pushDelay;

  /// Told after a reconcile changed subscriptions, so the CloudStream
  /// background job (native) learns about them.
  final Future<void> Function(List<Subscription> all)? onSubscriptionsChanged;

  /// The real name of a source on THIS phone, for shows saved before their name
  /// was kept. Null when the source isn't here or has no better name than its id.
  final String? Function(SourceId sourceId)? sourceName;

  static const String _metaBox = 'library_sync_meta';
  static const String _lastSyncKey = 'notify_last_sync';
  static const String _userKey = 'notify_sync_user';

  bool _running = false;

  // A foreign-typed open box must fail closed per box instead of
  // crashing HiveError on every sign-in/watch (siklus193): reads
  // see no box, writes are inert, the foreign box stays untouched
  // and a closed box is never reopened here.
  static Box<dynamic>? _boxOrNull(String name) {
    if (!Hive.isBoxOpen(name)) return null;
    try {
      return Hive.box(name);
    } on HiveError {
      return null;
    }
  }

  // ── account changes ─────────────────────────────────────────────────────

  /// Called whenever a user is signed in. If it is a DIFFERENT account from the
  /// one this phone last synced for, the local lists belong to the other person:
  /// they are wiped first, so nothing of theirs is uploaded into this account.
  /// A phone that was never signed in (a guest) keeps its lists, and they are
  /// uploaded by the reconcile that follows.
  Future<void> adoptUser(String uid) async {
    final meta = _boxOrNull(_metaBox);
    // A mistyped owner stamp (corrupt backup/meta) cannot
    // prove the local lists are this account's: it wipes
    // like a different account instead of throwing on every
    // sign-in (siklus169). Absent still means a guest. A
    // foreign-typed meta box is equally unreadable, so it
    // wipes too instead of crashing (siklus193).
    final Object? rawLast = meta != null
        ? meta.get(_userKey)
        : (Hive.isBoxOpen(_metaBox) ? const Object() : null);
    final last = rawLast is String ? rawLast : null;
    if (rawLast != null && last != uid) {
      await _subs.clearLocal();
      await _feed.clearLocal();
      await meta?.delete(_lastSyncKey);
      await _notifyChanged();
    }
    await meta?.put(_userKey, uid);
  }

  /// Signing out: the lists belong to the account that just left.
  Future<void> forgetUser() async {
    final meta = _boxOrNull(_metaBox);
    // A foreign-typed meta box can prove neither guest nor
    // never-synced, so it wipes like a synced account instead
    // of crashing on sign-out (siklus193).
    if (meta == null && !Hive.isBoxOpen(_metaBox)) return;
    if (meta != null && meta.get(_userKey) == null) {
      return; // a guest: nothing to wipe
    }
    // Never reached the account (offline, or the cloud tables aren't there yet):
    // this phone is the only copy, so keep it. If a different account signs in
    // next, [adoptUser] still keeps theirs apart.
    if (meta != null && meta.get(_lastSyncKey) == null) return;
    await _subs.clearLocal();
    await _feed.clearLocal();
    await meta?.delete(_userKey);
    await meta?.delete(_lastSyncKey);
    await _notifyChanged();
  }

  // ── reconcile: pull, merge into the phone, push what the account lacks ──

  Future<void> reconcileIfStale({
    Duration maxAge = const Duration(hours: 6),
  }) async {
    final meta = _boxOrNull(_metaBox);
    // A mistyped stamp (corrupt backup/meta) reads as absent
    // so sync still runs, instead of throwing on every boot
    // and never reconciling again (siklus168).
    final rawLast = meta?.get(_lastSyncKey);
    final last = rawLast is int ? rawLast : null;
    if (last != null) {
      final age = _clock.now().millisecondsSinceEpoch - last;
      if (age >= 0 && age < maxAge.inMilliseconds) return;
    }
    await reconcile();
  }

  Future<void> reconcile() async {
    final uid = _uid();
    if (uid == null || _running) return;
    _running = true;
    try {
      final subRows = await _remote.subscriptions(uid);
      final noteRows = await _remote.notifications(uid);
      final subPush = await _mergeSubscriptions(uid, subRows);
      final notePush = await _mergeNotifications(uid, noteRows);
      await _pushSubscriptions(subPush);
      await _pushNotifications(notePush);
      await _boxOrNull(
        _metaBox,
      )?.put(_lastSyncKey, _clock.now().millisecondsSinceEpoch);
    } catch (e) {
      ErrorReporting.debug('reconcile failed: $e', context: 'notify_sync');
    } finally {
      _running = false;
    }
  }

  Future<void> _notifyChanged() async {
    try {
      await onSubscriptionsChanged?.call(_subs.all());
    } catch (_) {}
  }

  // ── subscriptions ───────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> _mergeSubscriptions(
    String uid,
    List<Map<String, dynamic>> cloud,
  ) async {
    final push = <Map<String, dynamic>>[];
    final seen = <String>{};
    var changed = false;
    for (final row in cloud) {
      // A mistyped or blank cloud identity fails closed like
      // the local store's _text: toString() turned an int/map
      // payload value into a non-empty garbage string that
      // passed isEmpty and stored a phantom subscription the
      // seen/push loops then perpetuated (siklus171).
      final sourceId = _text(row['source_id']);
      final url = _text(row['url']);
      if (sourceId.isEmpty || url.isEmpty) continue;
      seen.add(subId(SourceId(sourceId), WebUrl(url)));
      final local = _local(SourceId(sourceId), WebUrl(url));
      final removedLocally = _subs.removedAt(SourceId(sourceId), WebUrl(url));
      final deletedAt = _ms(row['deleted_at']);
      final cloudAt = _ms(row['updated_at']) ?? 0;

      if (deletedAt != null) {
        // The account says unsubscribed. A subscribe made here AFTER that wins.
        if (local != null && (local.updatedAt ?? 0) > deletedAt) {
          push.add(_subRow(uid, local));
        } else {
          if (local != null) changed = true;
          if (local != null || removedLocally == null) {
            await _subs.applyRemovedAt(SourceId(sourceId), WebUrl(url), deletedAt);
          }
        }
        continue;
      }
      // The account says subscribed.
      if (removedLocally != null && removedLocally >= cloudAt) {
        // Unsubscribed here, after the account's copy: that wins.
        push.add(_removedRow(uid, SourceId(sourceId), WebUrl(url), removedLocally));
      } else if (local == null) {
        if (removedLocally != null) await _subs.clearRemoval(SourceId(sourceId), WebUrl(url));
        await _subs.put(_fromRow(row));
        changed = true;
      } else if (_count(row['last_count']) > local.lastCount) {
        // The larger count wins, so a reinstall can't announce old episodes.
        await _subs.setCount(
          SourceId(sourceId),
          WebUrl(url),
          _count(row['last_count']),
        );
        changed = true;
      } else if (local.lastCount > _count(row['last_count'])) {
        push.add(_subRow(uid, local));
      }
    }
    // Here but not in the account yet.
    for (final s in _subs.all()) {
      if (!seen.contains(subId(s.sourceId, s.url))) push.add(_subRow(uid, s));
    }
    for (final r in _subs.removals()) {
      if (!seen.contains(subId(r.sourceId, r.url))) {
        push.add(_removedRow(uid, r.sourceId, r.url, r.at));
      }
    }
    if (changed) await _notifyChanged();
    return push;
  }

  Subscription? _local(SourceId sourceId, WebUrl url) {
    for (final s in _subs.all()) {
      if (s.sourceId == sourceId && s.url == url) return s;
    }
    return null;
  }

  /// The row id for a show: the same safe key the local box uses.
  static SubtitleTrackId subId(SourceId sourceId, WebUrl url) => SubtitleTrackId(hiveKey('$sourceId|$url'));

  Map<String, dynamic> _subRow(String uid, Subscription s) => {
    'user_key': uid,
    'profile_id': '',
    'id': subId(s.sourceId, s.url),
    'source_id': s.sourceId,
    'source_name':
        s.sourceName ??
        sourceName?.call(s.sourceId) ??
        (s.sourceId.startsWith('cs:') ? s.sourceId.substring(3) : ''),
    'url': s.url,
    'title': s.title,
    'cover': s.cover,
    // AY18: extension coverHeaders can carry Cookie/API keys and
    // never ride sync (same rule as LAN transfer). Null also
    // purges headers a legacy build already uploaded.
    'cover_headers': null,
    'last_count': s.lastCount,
    'mode': s.mode.name,
    'updated_at': _iso(s.updatedAt),
    'deleted_at': null,
  };

  Map<String, dynamic> _removedRow(
    String uid,
    SourceId sourceId,
    WebUrl url,
    int at,
  ) => {
    'user_key': uid,
    'profile_id': '',
    'id': subId(sourceId, url),
    'source_id': sourceId,
    'url': url,
    'title': '',
    'updated_at': _iso(at),
    'deleted_at': _iso(at),
  };

  Subscription _fromRow(Map<String, dynamic> row) => Subscription(
    sourceId: SourceId(_text(row['source_id'])),
    url: WebUrl(_text(row['url'])),
    // A mistyped title is no title, never garbage text
    // (siklus171, same _text discipline as the store).
    title: _text(row['title']),
    // A mistyped cover fails closed to null per field; a
    // cast throw here aborted the whole reconcile on every
    // retry, so the poison row blocked sync forever
    // (siklus168, like siklus167).
    cover: ImageUrl.fromNullable(
      row['cover'] is String ? row['cover'] as String : null,
    ),
    // AY18: cover_headers from the cloud is never adopted.
    lastCount: _count(row['last_count']),
    mode: ContentMode.values.firstWhere(
      (m) => m.name == row['mode'],
      orElse: () => ContentMode.anime,
    ),
    updatedAt: _ms(row['updated_at']),
    // A blank source_name is absent, so it cannot block the
    // source-name fallback (siklus171).
    sourceName: _text(row['source_name']).isEmpty
        ? null
        : _text(row['source_name']),
  );

  // ── notifications ───────────────────────────────────────────────────────

  Future<List<Map<String, dynamic>>> _mergeNotifications(
    String uid,
    List<Map<String, dynamic>> cloud,
  ) async {
    final push = <Map<String, dynamic>>[];
    final seen = <String>{};
    // A mistyped or blank local id is no identity, never a
    // garbage key (siklus173, same _text discipline as the
    // cloud side in siklus172): toString() keyed corrupt rows
    // under junk the account never saw, so the push loop
    // below sent them as phantoms with an empty ref_id on
    // every reconcile.
    final localRows = {
      for (final r in _feed.rows())
        if (_text(r['id']).isNotEmpty) _text(r['id']): r,
    };
    for (final row in cloud) {
      // A mistyped ref_id is no identity, never garbage text
      // (siklus172, same _text discipline as siklus171).
      final refId = _text(row['ref_id']);
      if (refId.isEmpty) continue;
      seen.add(refId);
      final deletedAt = _ms(row['deleted_at']);
      if (deletedAt != null) {
        if (!_feed.isDeleted(EntityId(refId)) || localRows.containsKey(refId)) {
          await _feed.applyDeletedAt(EntityId(refId), deletedAt);
        }
        continue;
      }
      if (_feed.isDeleted(EntityId(refId))) {
        // Deleted here, and the account hasn't heard yet.
        push.add(_noteRemovedRow(uid, EntityId(refId), _deletedAtOf(EntityId(refId))));
        continue;
      }
      final local = localRows[refId];
      if (local == null) {
        // Download/extension rows are minted on-device only; a
        // cloud row claiming one is not restored (UX4).
        // A mistyped type never equals 'download'/'extension'
        // after toString(), so it bypassed this guard and the
        // junk row restored as info (siklus172).
        final rawType = row['type'];
        if (rawType != null && rawType is! String) continue;
        final type = _text(rawType);
        if (type == 'download' || type == 'extension') continue;
        await _feed.restoreRow(_noteFromRow(row));
      } else {
        final cloudSeen = row['seen'] == true;
        final localSeen = local['seen'] == true;
        if (cloudSeen && !localSeen) {
          await _feed.markSeen(EntityId(refId));
        } else if (localSeen && !cloudSeen) {
          push.add(_noteRow(uid, local));
        }
      }
    }
    for (final r in localRows.values) {
      // UX4 device-local rows (download/extension outcomes) never
      // leave this device: they describe its downloads and its
      // extensions, not the account.
      if (r['localOnly'] == true) continue;
      final id = _text(r['id']);
      if (id.isEmpty) continue;
      if (!seen.contains(id)) push.add(_noteRow(uid, r));
    }
    for (final d in _feed.deletions()) {
      if (!seen.contains(d.id)) push.add(_noteRemovedRow(uid, d.id, d.at));
    }
    return push;
  }

  int _deletedAtOf(EntityId id) {
    for (final d in _feed.deletions()) {
      if (d.id == id) return d.at;
    }
    return _clock.now().millisecondsSinceEpoch;
  }

  Map<String, dynamic> _noteRow(String uid, Map raw) => {
    'user_key': uid,
    // Mistyped local fields fail closed instead of pushing
    // garbage text to the account (siklus172).
    'id': hiveKey(_text(raw['id'])),
    'ref_id': _text(raw['id']),
    'title': _cappedText(
        raw['title'], AnnouncementCaps.maxTitleLength),
    'body':
        _cappedText(raw['body'], AnnouncementCaps.maxBodyLength),
    'type': _typeOrInfo(raw['type']),
    // Passthrough fields land in text columns: mistyped
    // local values fail closed to null instead of making
    // the upsert reject the whole batch every reconcile,
    // and raw headers never carry credential headers to
    // the account cloud (siklus174).
    'action_label': _cappedOrNull(
        raw['actionLabel'],
        AnnouncementCaps.maxActionLabelLength,
      ),
    'action_url': _webUrlOrNull(raw['actionUrl']),
    'date': _cappedOrNull(raw['date'], AnnouncementCaps.maxDateLength),
    'image_url': _webUrlOrNull(raw['imageUrl']),
    'image_headers': _headersOrNull(raw['imageHeaders']),
    // Identity/navigation fields fail closed exactly like
    // cleanRow cleans them on receipt: oversized or
    // whitespace/control junk pushed whole was stored on
    // the other device as a real episode alert and never
    // converged; identity is never truncated (siklus180).
    'source_id':
        _identityOrNull(raw['sourceId'], AnnouncementCaps.maxIdLength,
            allowSpace: true),
    'show_url':
        _identityOrNull(raw['showUrl'], AnnouncementCaps.maxUrlLength),
    // The profile stamp travels with the row (siklus179):
    // dropping it restored a personal row unstamped on
    // another device, visible to every profile there.
    'profile_id': _profileIdOrNull(raw['profileId']),
    'mode': _modeOrNull(raw['mode']),
    'seen': raw['seen'] == true,
    'received_at': _stampMs(raw['receivedAt']),
    'updated_at': _iso(null),
    'deleted_at': null,
  };

  Map<String, dynamic> _noteRemovedRow(String uid, EntityId id, int at) => {
    'user_key': uid,
    'id': hiveKey(id),
    'ref_id': id,
    'title': '',
    'updated_at': _iso(at),
    'deleted_at': _iso(at),
  };

  Map<String, dynamic> _noteFromRow(Map<String, dynamic> row) => {
    // Mistyped cloud fields fail closed per field, like the
    // subscription path (siklus172); restoreRow then rejects
    // the empty id/title instead of storing a phantom.
    'id': _text(row['ref_id']),
    'title': _text(row['title']),
    'body': _text(row['body']),
    'type': _text(row['type']),
    'actionLabel': row['action_label'],
    'actionUrl': row['action_url'],
    'date': row['date'],
    'imageUrl': row['image_url'],
    'imageHeaders': row['image_headers'],
    'sourceId': row['source_id'],
    'showUrl': row['show_url'],
    // cleanRow cleans the stamp on receipt; a legacy cloud
    // row without the field stays unstamped (siklus179).
    'profileId': row['profile_id'],
    'mode': row['mode'],
    'seen': row['seen'] == true,
    'receivedAt': _stampMs(row['received_at']),
  };

  // ── pushing ─────────────────────────────────────────────────────────────

  static const int _batch = 200;

  Future<void> _pushSubscriptions(List<Map<String, dynamic>> rows) async {
    for (var i = 0; i < rows.length; i += _batch) {
      await _remote.upsertSubscriptions(
        rows.sublist(i, (i + _batch).clamp(0, rows.length)),
      );
    }
  }

  Future<void> _pushNotifications(List<Map<String, dynamic>> rows) async {
    for (var i = 0; i < rows.length; i += _batch) {
      await _remote.upsertNotifications(
        rows.sublist(i, (i + _batch).clamp(0, rows.length)),
      );
    }
  }

  // ── pushing changes as they happen ──────────────────────────────────────

  final Set<String> _dirtySubs = {};
  final Set<String> _dirtyNotes = {};
  Timer? _timer;
  final List<StreamSubscription<BoxEvent>> _watches = [];

  /// Watches both boxes and sends each change a moment after it happens.
  /// Without this, a delete would only reach the account at the next reconcile.
  void start() {
    if (_watches.isNotEmpty) return;
    final subBox = _boxOrNull(SubscriptionStore.boxName);
    if (subBox != null) {
      _watches.add(
        subBox.watch().listen((e) {
          _dirtySubs.add('${e.key}');
          _schedule();
        }),
      );
    }
    final noteBox = _boxOrNull(AnnouncementStore.boxName);
    if (noteBox != null) {
      _watches.add(
        noteBox.watch().listen((e) {
          _dirtyNotes.add('${e.key}');
          _schedule();
        }),
      );
    }
  }

  void stop() {
    _timer?.cancel();
    for (final w in _watches) {
      w.cancel();
    }
    _watches.clear();
  }

  void _schedule() {
    _timer?.cancel();
    _timer = Timer(pushDelay, () => unawaited(_flush()));
  }

  Future<void> _flush() async {
    final uid = _uid();
    final subKeys = _dirtySubs.toList();
    final noteKeys = _dirtyNotes.toList();
    _dirtySubs.clear();
    _dirtyNotes.clear();
    if (uid == null || (subKeys.isEmpty && noteKeys.isEmpty)) return;
    try {
      final subs = <Map<String, dynamic>>[];
      final subBox = _boxOrNull(SubscriptionStore.boxName);
      if (subKeys.isNotEmpty && subBox != null) {
        final box = subBox;
        for (final k in subKeys) {
          final v = box.get(k);
          if (v is Map) {
            subs.add(_subRow(uid, Subscription.fromMap(v)));
          } else if (v is List && v.length >= 3 && v[0] is String) {
            subs.add(
              _removedRow(
                uid,
                SourceId(v[0] as String),
                WebUrl(v[1].toString()),
                _stampMs(v[2]),
              ),
            );
          }
        }
      }
      final notes = <Map<String, dynamic>>[];
      final noteBox = _boxOrNull(AnnouncementStore.boxName);
      if (noteKeys.isNotEmpty && noteBox != null) {
        final box = noteBox;
        for (final k in noteKeys) {
          final v = box.get(k);
          if (v is Map) {
            if (v['localOnly'] == true) continue;
            // Same fail-closed local identity as reconcile
            // (siklus173): a corrupt id never pushes a
            // phantom with an empty ref_id to the account.
            if (_text(v['id']).isEmpty) continue;
            notes.add(_noteRow(uid, v));
          } else if (v is List && v.length >= 2 && v[0] is String) {
            notes.add(
              _noteRemovedRow(
                uid,
                EntityId(v[0] as String),
                _stampMs(v[1]),
              ),
            );
          }
        }
      }
      if (subs.isNotEmpty) await _pushSubscriptions(subs);
      if (notes.isNotEmpty) await _pushNotifications(notes);
    } catch (e) {
      // Left for the next reconcile, which diffs against the account.
      ErrorReporting.debug('push failed: $e', context: 'notify_sync');
    }
  }

  // ── small helpers ───────────────────────────────────────────────────────

  // A corrupt cloud row fails closed per field, like the
  // local store (siklus166): a huge-but-finite last_count
  // toInt() saturates and would overwrite a sane local
  // count; a far-future/pre-epoch timestamp would poison
  // the later-action-wins comparison forever. Caps follow
  // siklus166 (count 1000000, ms 4102444800000 = 2100-01-01).
  // Mirrors Subscription.fromMap's _text: only a real string
  // with non-whitespace content survives, preserved exactly.
  static String _text(Object? v) =>
      v is String && v.trim().isNotEmpty ? v : '';

  static String? _textOrNull(Object? v) =>
      v is String && v.trim().isNotEmpty ? v : null;

  static String? _identityOrNull(Object? v, int max,
      {bool allowSpace = false}) {
    if (v is! String) return null;
    final trimmed = v.trim();
    if (trimmed.isEmpty || trimmed.length > max) return null;
    final banned = allowSpace
        ? RegExp(r'[\x00-\x1f\x7f]')
        : RegExp(r'[\s\x00-\x1f\x7f]');
    if (trimmed.contains(banned)) return null;
    return trimmed;
  }

  // A profile stamp pushed to the account is cleaned
  // exactly like _cleanProfileId cleans it on receipt:
  // control characters stripped, trimmed, verbatim up to
  // maxProfileIdLength, oversized folded to the stable
  // '~' marker (never truncated into a live profile id),
  // mistyped or blank absent, so the stamp that comes
  // back is the stamp that left (siklus179, siklus182).
  static String? _profileIdOrNull(Object? v) {
    if (v is! String) return null;
    final cleaned = v.replaceAll(RegExp(r'[\x00-\x1f\x7f]'), '').trim();
    if (cleaned.isEmpty) return null;
    if (cleaned.runes.length <= AnnouncementCaps.maxProfileIdLength) {
      return cleaned;
    }
    final head = String.fromCharCodes(
      cleaned.runes.take(AnnouncementCaps.maxProfileIdLength - 1),
    );
    return '$head~';
  }

  // Display text pushed to the account is capped exactly
  // like cleanRow caps it on receipt (rune-safe, never
  // splitting a surrogate pair): an oversized label/date
  // pushed whole was silently truncated on restore and
  // never converged (siklus177).
  static String? _cappedOrNull(Object? v, int max) {
    final t = _textOrNull(v);
    if (t == null || t.length <= max) return t;
    return String.fromCharCodes(t.runes.take(max));
  }

  // Title/body are non-nullable columns: same cap, with
  // the empty fallback _text always gave mistyped/blank
  // values, so oversized text converges with cleanRow
  // instead of truncating silently on restore (siklus178).
  static String _cappedText(Object? v, int max) =>
      _cappedOrNull(v, max) ?? '';

  // Only a stored type survives, normalised exactly like
  // _cleanType on receipt: a junk type string pushed to the
  // account folded to info on restore and never converged
  // (siklus176).
  static String _typeOrInfo(Object? v) {
    final t = v is String ? v.trim().toLowerCase() : '';
    return AnnouncementCaps.storedTypes.contains(t) ? t : 'info';
  }

  // Only a real web link survives, the _webUrlOrNull
  // discipline cleanRow applies on receipt: non-http
  // schemes, embedded credentials, hostless, oversized or
  // whitespace/control URLs pushed to the account vanished
  // on restore and never converged (siklus176). showUrl is
  // an internal scheme and stays a plain passthrough.
  static String? _webUrlOrNull(Object? v) {
    if (v is! String) return null;
    final u = v.trim();
    if (u.isEmpty || u.length > AnnouncementCaps.maxUrlLength) {
      return null;
    }
    final lower = u.toLowerCase();
    if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
      return null;
    }
    if (u.contains(RegExp(r'[\s\x00-\x1f\x7f]'))) return null;
    final uri = Uri.tryParse(u);
    if (uri == null || uri.host.isEmpty || uri.userInfo.isNotEmpty) {
      return null;
    }
    return u;
  }

  // Only an exact ContentMode name survives, the whitelist
  // cleanRow applies on receipt: a junk mode string pushed
  // to the account vanished silently on restore and never
  // converged (siklus175).
  static String? _modeOrNull(Object? v) =>
      v is String && ContentMode.values.any((m) => m.name == v) ? v : null;

  // Only a real string-to-string header map survives, with
  // the credential headers _cleanHeaders bans on receipt
  // dropped here too (siklus174), and the same name charset,
  // control-character and size discipline _cleanHeaders
  // applies on receipt, so CRLF/illegal/oversized headers
  // never reach the account cloud (siklus175). Sane entries
  // keep their exact name and value.
  static Map<String, String>? _headersOrNull(Object? v) {
    if (v is! Map) return null;
    const banned = {'authorization', 'cookie', 'proxy-authorization'};
    final out = <String, String>{};
    for (final e in v.entries) {
      if (out.length >= AnnouncementCaps.maxHeaders) break;
      final name = e.key;
      final value = e.value;
      if (name is! String || value is! String) continue;
      final trimmedName = name.trim();
      if (trimmedName.isEmpty || value.trim().isEmpty) continue;
      if (banned.contains(trimmedName.toLowerCase())) continue;
      if (trimmedName.length > AnnouncementCaps.maxHeaderNameLength ||
          value.length > AnnouncementCaps.maxHeaderValueLength ||
          trimmedName.contains(RegExp(r'[^A-Za-z0-9-]')) ||
          value.contains(RegExp(r'[\r\n\x00-\x1f\x7f]'))) {
        continue;
      }
      out[name] = value;
    }
    return out.isEmpty ? null : out;
  }

  static int _count(Object? v) {
    if (v is! num || !v.isFinite || v < 0 || v > 1000000) return 0;
    return v.toInt();
  }

  static int? _ms(Object? iso) {
    if (iso is! String || iso.isEmpty) return null;
    final ms = DateTime.tryParse(iso)?.millisecondsSinceEpoch;
    if (ms == null || ms < 0 || ms > 4102444800000) return null;
    return ms;
  }

  // A mistyped, non-finite or huge-but-finite stamp reads
  // as 0, the discipline the store's removals() already
  // applies: the raw cast threw and discarded the whole
  // flush batch after the dirty sets were cleared, and a
  // saturated toInt() would poison deleted_at far into
  // the future (siklus169). The received stamp shared the
  // unchecked toInt() in both directions: NaN/Infinity
  // discarded the flush batch and aborted reconcile, and
  // a saturated stamp poisoned history order (siklus170).
  static int _stampMs(Object? v) {
    if (v is! num || !v.isFinite || v < 0 || v > 4102444800000) {
      return 0;
    }
    return v.toInt();
  }

  String _iso(int? ms) => DateTime.fromMillisecondsSinceEpoch(
    ms ?? _clock.now().millisecondsSinceEpoch,
    isUtc: true,
  ).toIso8601String();
}
