import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

import 'package:flutter/foundation.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

import 'personal_annotation_sync.dart';
import 'sync_collection_prefs.dart';
import 'sync_lease.dart';
import 'sync_store.dart';
import 'sync_transport.dart';
import 'sync_types.dart';

/// Outcome of one [SyncEngine.syncNow] run, for callers that must
/// distinguish "queued offline" from "applied" (backup upload).
class SyncRunResult {
  const SyncRunResult({
    required this.pushed,
    required this.pulled,
    required this.conflicts,
    required this.pending,
    this.errorCode,
    this.block,
  });

  final int pushed;
  final int pulled;
  final int conflicts;
  final int pending;
  final String? errorCode;
  final SyncGateBlock? block;

  bool get clean => errorCode == null && block == null && pending == 0;
}

/// Effective (mirror + queued + conflict-local) view of one item,
/// used by the remotes to answer their old row-list interfaces
/// without ever presenting a queued/conflicted local edit as if the
/// server had accepted it, and without a pull snapshot deleting a
/// local edit that has not reached the server yet.
class SyncEffectiveItem {
  const SyncEffectiveItem({
    required this.itemId,
    required this.payload,
    required this.deleted,
    required this.version,
    required this.serverSeq,
    required this.pending,
    required this.conflicted,
  });

  final String itemId;
  final Map<String, dynamic>? payload;
  final bool deleted;
  final int version;
  final int serverSeq;
  final bool pending;
  final bool conflicted;
}

/// Cloudflare C5 sync client engine: persistent mutation queue,
/// chunked idempotent push to the `hutatsu-sync` Worker, cursor
/// pull with tombstones, explicit conflicts, backoff with jitter,
/// and fail-closed gates (signed-in / identity / incognito / guest).
///
/// Invariants:
/// * A mutation is persisted before any network attempt and, once
///   attempted, is retried byte-for-byte under the same
///   `client_mutation_id` (C3 idempotency).
/// * Chunks hold 1–50 mutations, at most one per item, within the
///   Worker body budget.
/// * `base_version` is never rebased over another device's change:
///   a mismatch becomes a persisted [SyncConflict] holding both
///   sides. The one owner-approved merge rule (B3) is personal
///   rating/note/tags: when a collection is opted in and the
///   non-personal payload parts are already identical, personal
///   fields merge field-by-field LWW with tombstones. Every other
///   divergence stays an explicit conflict.
/// * The pull cursor is the server's `server_seq`, never a client
///   clock, and pulls are unfiltered so the cursor cannot skip
///   other collections.
/// * Gate state is re-read before enqueue, push, and pull.
class SyncEngine {
  SyncEngine({
    required SyncTransport transport,
    required SyncStateStore store,
    required SyncGateState Function() gate,
    SyncLeaseGate? leaseGate,
    bool Function(String collection)? personalSyncOptIn,
    bool Function(String collection)? collectionEnabled,
    String Function()? mutationIdGenerator,
    DateTime Function() now = DateTime.now,
    Future<void> Function(Duration) sleeper = _sleep,
    Random? random,
    int maxAttempts = 3,
  }) : _transport = transport,
       _store = store,
       _gate = gate,
       _leaseGate = leaseGate,
       _personalSyncOptIn = personalSyncOptIn,
       _collectionEnabled = collectionEnabled,
       _mutationIdGenerator = mutationIdGenerator,
       _now = now,
       _sleeper = sleeper,
       _random = random ?? Random(),
       _maxAttempts = maxAttempts;

  final SyncTransport _transport;
  final SyncStateStore _store;
  final SyncGateState Function() _gate;
  final SyncLeaseGate? _leaseGate;

  /// B3 opt-in answer for personal rating/note/tags, per
  /// collection, for the current account+profile. Null (the
  /// default) means never opted in: personal fields are stripped
  /// before enqueue/push and never auto-merged.
  final bool Function(String collection)? _personalSyncOptIn;
  /// Per-collection user opt-in (B3 UI). Null = every collection
  /// enabled, the pre-opt-out behaviour. When it returns false for
  /// a collection, new outbound mutations for it are dropped at
  /// enqueue: the local store keeps its row, nothing leaves the
  /// device, and no pending marker is left retrying forever.
  final bool Function(String collection)? _collectionEnabled;
  final String Function()? _mutationIdGenerator;
  final DateTime Function() _now;
  final Future<void> Function(Duration) _sleeper;
  final Random _random;
  final int _maxAttempts;

  /// The production engine installed by DI. Remotes constructed
  /// without an explicit engine use this; when it is null they fail
  /// closed with `sync_unavailable` instead of guessing a backend.
  static SyncEngine? shared;

  final ValueNotifier<SyncStatus> status = ValueNotifier(const SyncStatus());

  /// Why sync may not run right now, re-read fresh from the gate on
  /// every call (null = allowed). The sync center checks this before
  /// showing any count, timestamp, or conflict, so an incognito/
  /// guest/unloaded-identity session never sees another mode's sync
  /// state — [status] alone may still hold the previous mode's counts.
  SyncGateBlock? get gateBlock => _gate().block;

  SyncPersistedState? _state;
  String? _loadedUserId;

  // Consecutive run-stopped counts live in the persisted state
  // (SyncPersistedState.stopCounts, per error code): a
  // deterministic poison shape keeps returning retryable 502 ->
  // sync_unavailable, so info-only logging hid it forever
  // (jarum review44 #3/#4), and an in-memory single-code counter
  // reset on restart and when two codes alternated, so the
  // warning could still never fire (jarum review45 #2). A run
  // that reaches the server clears the counts: the clear sits
  // after push (a push error is rethrown first) and pull both
  // succeed, so a stop in any later phase of the same run
  // cannot be erased by an earlier phase (jarum review46 #2);
  // a lease-held run still clears, it did reach the server.
  // Keys are a closed set of literal/allowlisted error codes,
  // never raw server strings; the persisted loader bounds
  // what it trusts back. Two engines over the same store
  // object are cross-locked (jarum review54 #4): one shared
  // serialization tail per store plus a generation counter
  // that invalidates a peer engine's state cache after any
  // persist/clear, so counts and the queue cannot regress
  // last-writer-wins. Distinct HiveSyncStateStore
  // constructions are the same singleton instance over the
  // one Hive box, so they share this lock too (jarum
  // review55 #3); distinct custom store instances over a
  // shared backing are NOT covered. Production installs
  // one shared engine over one store (injector). A Hive
  // write failure in
  // _persist propagates, never swallowed.
  // In-run retries
  // stay bounded by [_maxAttempts] and the queue stays
  // persisted — no queue TTL, silently dropping user mutations
  // would be data loss.
  // Jarum review54 #4: kunci lintas-engine per objek store.
  static final Expando<_SyncStoreLock> _storeLocks =
      Expando<_SyncStoreLock>('syncEngineStoreLock');
  _SyncStoreLock get _lock =>
      _storeLocks[_store] ??= _SyncStoreLock();
  int _seenGeneration = 0;
  bool _disposed = false;

  /// True after [dispose]. Remotes resolve engines through
  /// `requireSyncEngine`, which fail-closes on a disposed
  /// engine instead of handing out a dead one forever
  /// (jarum review56 #3).
  bool get isDisposed => _disposed;

  /// Releases the status notifier (jarum review55 #3).
  /// Ops already serialized before dispose run to
  /// completion and still persist — including a sync run
  /// already inside the remote push/pull (jarum review56
  /// #3b); new ops after dispose are rejected explicitly
  /// with [StateError] instead of silently writing through
  /// a dead engine, so a non-trigger enqueue caller sees
  /// the failure and owns handling it. [syncNow] is the
  /// exception: its never-throws contract returns an
  /// explicit `sync_unavailable` result, keeping
  /// unawaited flush callers safe. A peer engine over the
  /// same store is unaffected. Idempotent. Disposing the
  /// shared engine clears [shared] (jarum review56 #3a):
  /// revive is DI installing a fresh engine, never
  /// resurrecting this one. The production shared engine
  /// is never disposed in normal operation; this is for
  /// lifecycle teardown/tests.
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (identical(shared, this)) shared = null;
    status.dispose();
  }
  Future<SyncRunResult>? _syncFuture;
  int _idCounter = 0;

  static Future<void> _sleep(Duration d) => Future<void>.delayed(d);

  // ── gate / state ────────────────────────────────────────────────

  SyncGateState _requireGate() {
    final gate = _gate();
    final block = gate.block;
    if (block != null) {
      _publish(block: block);
      throw SyncException(
        block == SyncGateBlock.signInRequired
            ? 'sign_in_required'
            : 'gate_blocked',
        block: block,
      );
    }
    return gate;
  }

  bool _personalOptedIn(String collection) =>
      _personalSyncOptIn?.call(collection) ?? false;

  /// Payload as remotes may see it: personal fields are visible
  /// only while the collection is opted in, so row stores never
  /// persist notes/tags into their own boxes or backups.
  Map<String, dynamic>? _visiblePayload(
    String collection,
    Map<String, dynamic>? payload,
  ) {
    if (payload == null || _personalOptedIn(collection)) return payload;
    return payloadHasPersonalFields(payload)
        ? stripPersonalFields(payload)
        : payload;
  }

  /// Enforces opt-in on already-queued/conflicted/mirrored state:
  /// unattempted mutations lose their personal fields, attempted
  /// mutations carrying them are dropped (rewriting an attempted
  /// mutation would break C3 idempotency, and resending it would
  /// break the opt-out — privacy wins; a server-applied copy
  /// returns via pull), conflicts and mirror are stripped so
  /// personal fields cannot re-export. Returns affected count.
  /// Runs before every push, which also covers opt-out or an
  /// identity change that happened while the app was closed.
  int _enforcePersonalOptIn(SyncPersistedState state, {String? collection}) {
    var affected = 0;
    bool inScope(String c) => collection == null || c == collection;
    for (final m in state.queue.toList()) {
      if (!inScope(m.collection) ||
          _personalOptedIn(m.collection) ||
          !payloadHasPersonalFields(m.payload)) {
        continue;
      }
      affected++;
      if (m.attempted) {
        state.queue.remove(m);
      } else {
        m.payload = stripPersonalFields(m.payload!);
      }
    }
    for (final entry in state.conflicts.entries.toList()) {
      final c = entry.value;
      if (!inScope(c.collection) || _personalOptedIn(c.collection)) continue;
      if (!payloadHasPersonalFields(c.localPayload) &&
          !payloadHasPersonalFields(c.serverPayload)) {
        continue;
      }
      affected++;
      state.conflicts[entry.key] = SyncConflict(
        collection: c.collection,
        itemId: c.itemId,
        localPayload: c.localPayload == null
            ? null
            : stripPersonalFields(c.localPayload!),
        localDeleted: c.localDeleted,
        serverPayload: c.serverPayload == null
            ? null
            : stripPersonalFields(c.serverPayload!),
        serverVersion: c.serverVersion,
        serverSeq: c.serverSeq,
        serverDeleted: c.serverDeleted,
        error: c.error,
        detectedAtMs: c.detectedAtMs,
      );
    }
    for (final entry in state.mirror.entries.toList()) {
      final item = entry.value;
      if (!inScope(item.collection) ||
          _personalOptedIn(item.collection) ||
          !payloadHasPersonalFields(item.payload)) {
        continue;
      }
      affected++;
      state.mirror[entry.key] = SyncMirrorItem(
        collection: item.collection,
        itemId: item.itemId,
        payload: stripPersonalFields(item.payload!),
        version: item.version,
        serverSeq: item.serverSeq,
        deleted: item.deleted,
      );
    }
    return affected;
  }

  /// Public opt-out / identity-change purge of queued personal
  /// fields. Works under a blocked gate (withdrawing consent is
  /// never gated); with no loaded account there is nothing this
  /// engine instance can reach, and the pre-push enforcement
  /// covers the persisted queue on the next signed-in run.
  Future<int> stripQueuedPersonalFields({String? collection}) {
    return _serialized(() async {
      final userId = _loadedUserId ?? _gate().userId;
      if (userId == null || userId.isEmpty) return 0;
      final state = await _ensureState(userId);
      final affected = _enforcePersonalOptIn(state, collection: collection);
      if (affected > 0) await _persist();
      return affected;
    });
  }

  /// B3 field-level auto-merge. Handles the conflict only when
  /// the collection is opted in, neither side is an item
  /// tombstone, and the non-personal payload parts are identical;
  /// otherwise returns false and the caller records the explicit
  /// conflict exactly as before. The mirror must already hold
  /// the server truth. Queued successors for the item are folded
  /// into [localPayload] by the caller and removed here.
  bool _tryAutoMergePersonal(
    SyncPersistedState state, {
    required String collection,
    required String itemId,
    required Map<String, dynamic>? localPayload,
    required bool localDeleted,
    required Map<String, dynamic>? serverPayload,
    required bool serverDeleted,
    required int serverVersion,
  }) {
    if (localDeleted || serverDeleted) return false;
    if (!_personalOptedIn(collection)) return false;
    final merged = mergePersonalPayloads(
      localPayload,
      serverPayload,
      nowMs: _now().millisecondsSinceEpoch,
    );
    if (merged == null) return false;
    final key = '$collection/$itemId';
    SyncMutation? followUp;
    if (!syncPayloadDeepEquals(merged, serverPayload)) {
      followUp = SyncMutation(
        clientMutationId: _nextMutationId(),
        collection: collection,
        itemId: itemId,
        baseVersion: serverVersion,
        payload: merged,
        deleted: false,
        enqueuedAtMs: _now().millisecondsSinceEpoch,
      );
      try {
        validateSyncMutation(followUp);
      } on SyncException {
        return false;
      }
    }
    state.queue.removeWhere((m) => m.key == key);
    state.conflicts.remove(key);
    if (followUp != null) state.queue.add(followUp);
    return true;
  }

  Future<SyncPersistedState> _ensureState(String userId) async {
    if (_state == null || _loadedUserId != userId) {
      _state = await _store.load(userId);
      _loadedUserId = userId;
      _publish();
    }
    return _state!;
  }

  Future<void> _persist() async {
    final userId = _loadedUserId;
    final state = _state;
    if (userId == null || state == null) return;
    await _store.save(userId, state);
    // Peer engines over this store must reload, not persist
    // their stale cache over this write.
    _seenGeneration = ++_lock.generation;
    _publish();
  }

  void _publish({String? errorCode, SyncGateBlock? block, bool? running}) {
    if (_disposed) return;
    final state = _state;
    final prev = status.value;
    status.value = SyncStatus(
      pending: state?.queue.length ?? 0,
      conflicts: state?.conflicts.length ?? 0,
      cursor: state?.cursor ?? 0,
      running: running ?? prev.running,
      lastErrorCode: errorCode ?? (block == null ? null : prev.lastErrorCode),
      block: block,
      // A gate-block publish happens before state is (re)loaded and
      // must not erase the known last-sync time; a publish with no
      // state and no block is the logout wipe and must clear it so
      // the next account never inherits it.
      lastSyncAtMs: state?.lastSyncAtMs ??
          (block != null ? prev.lastSyncAtMs : null),
    );
  }

  Future<T> _serialized<T>(Future<T> Function() op) {
    if (_disposed) {
      return Future<T>.error(StateError('SyncEngine disposed'));
    }
    final lock = _lock;
    final run = lock.tail.then((_) {
      if (_seenGeneration != lock.generation) {
        // A peer engine persisted/cleared since this engine
        // last ran: drop the stale cache (keep _loadedUserId
        // so clearLoadedUser still knows its account) and
        // let _ensureState reload from the store.
        _state = null;
        _seenGeneration = lock.generation;
      }
      return op();
    });
    lock.tail = run.then((_) {}, onError: (_) {});
    return run;
  }

  String _nextMutationId() {
    final custom = _mutationIdGenerator;
    if (custom != null) return custom();
    _idCounter++;
    final random = Random.secure();
    final suffix = List.generate(
      3,
      (_) => random.nextInt(1 << 32).toRadixString(36),
    ).join();
    return 'm${_now().millisecondsSinceEpoch.toRadixString(36)}'
        '-$_idCounter-$suffix';
  }

  // ── enqueue ─────────────────────────────────────────────────────

  /// Queues an upsert and kicks a flush. Returns once the mutation
  /// is persisted; delivery is the queue's job (offline edits sync
  /// on the next successful run). Throws [SyncException] when the
  /// gate blocks or the payload exceeds the 32 KB cap — explicitly,
  /// never truncated.
  Future<void> enqueueUpsert({
    required String collection,
    required String itemId,
    required Map<String, dynamic> payload,
    String? leaseProfileId,
    bool kickFlush = true,
  }) => _enqueue(
    collection: collection,
    itemId: itemId,
    payload: payload,
    deleted: false,
    leaseProfileId: leaseProfileId,
    kickFlush: kickFlush,
  );

  Future<void> enqueueDelete({
    required String collection,
    required String itemId,
    String? leaseProfileId,
    bool kickFlush = true,
  }) => _enqueue(
    collection: collection,
    itemId: itemId,
    payload: null,
    deleted: true,
    leaseProfileId: leaseProfileId,
    kickFlush: kickFlush,
  );

  Future<void> _enqueue({
    required String collection,
    required String itemId,
    required Map<String, dynamic>? payload,
    required bool deleted,
    required String? leaseProfileId,
    required bool kickFlush,
  }) async {
    // Explicit user opt-out for this collection: drop the outbound
    // mutation before any gate/incognito bookkeeping, so no
    // blocked-hash or pending state is recorded for an edit the
    // user told us never to send. Local data is untouched.
    final collectionEnabled = _collectionEnabled;
    if (collectionEnabled != null && !collectionEnabled(collection)) {
      return;
    }
    await _serialized(() async {
      final key = '$collection/$itemId';
      final editHash = sha256
          .convert(
            utf8.encode(jsonEncode([collection, itemId, deleted, payload])),
          )
          .toString();
      final gate = _gate();
      if (gate.block == SyncGateBlock.incognito && gate.userId != null) {
        // Remember this exact edit: store pending queues retry it
        // after incognito ends, and incognito work must never
        // sync. A later, different edit to the item clears this.
        final blockedState = await _ensureState(gate.userId!);
        blockedState.blockedHashes[key] = editHash;
        await _persist();
      }
      _requireGate();
      final state = await _ensureState(gate.userId!);
      if (state.blockedHashes[key] == editHash) {
        throw const SyncException(
          'gate_blocked',
          block: SyncGateBlock.incognito,
        );
      }
      state.blockedHashes.remove(key);

      // B3: personal fields leave the device only for an opted-in
      // collection. Stripping (not rejecting) keeps the rest of
      // the edit syncing; opted-in fields are validated strictly.
      final incoming = payload;
      if (incoming != null && payloadHasPersonalFields(incoming)) {
        if (_personalOptedIn(collection)) {
          validatePersonalFieldsInPayload(incoming);
        } else {
          payload = stripPersonalFields(incoming);
        }
      }

      // An item already in explicit conflict stays conflicted: the
      // newest local edit replaces the conflict's local side so it
      // is preserved, but nothing is pushed over the server truth
      // until a resolution is chosen.
      // Validate first: an oversized edit must be rejected
      // explicitly without poisoning the queued/conflicted state.
      validateSyncMutation(
        SyncMutation(
          clientMutationId: 'validate',
          collection: collection,
          itemId: itemId,
          baseVersion: 0,
          payload: payload,
          deleted: deleted,
          enqueuedAtMs: 0,
        ),
      );
      final conflict = state.conflicts[key];
      if (conflict != null) {
        state.conflicts[key] = SyncConflict(
          collection: collection,
          itemId: itemId,
          localPayload: payload,
          localDeleted: deleted,
          serverPayload: conflict.serverPayload,
          serverVersion: conflict.serverVersion,
          serverSeq: conflict.serverSeq,
          serverDeleted: conflict.serverDeleted,
          error: conflict.error,
          detectedAtMs: conflict.detectedAtMs,
        );
        await _persist();
        return;
      }

      // Coalesce into the last queued mutation for this item while
      // it has never been attempted: it has no server identity yet,
      // so replacing its payload cannot break idempotency.
      for (var i = state.queue.length - 1; i >= 0; i--) {
        final existing = state.queue[i];
        if (existing.key != key) continue;
        if (!existing.attempted) {
          existing.payload = payload;
          existing.deleted = deleted;
          // An exclusive-operation marker is never lost by
          // coalescing with an earlier plain edit.
          existing.leaseProfileId ??= leaseProfileId;
          await _persist();
          return;
        }
        break;
      }

      final mutation = SyncMutation(
        clientMutationId: _nextMutationId(),
        collection: collection,
        itemId: itemId,
        baseVersion: state.mirror[key]?.version ?? 0,
        payload: payload,
        deleted: deleted,
        enqueuedAtMs: _now().millisecondsSinceEpoch,
        leaseProfileId: leaseProfileId,
      );
      validateSyncMutation(mutation);
      state.queue.add(mutation);
      await _persist();
    });
    if (kickFlush) unawaited(syncNow());
  }

  // ── effective view for remotes ──────────────────────────────────

  /// Mirror overlaid with queued mutations (in order) and conflict
  /// local sides, for one collection. Callers filter by payload
  /// fields (profile scope etc.) exactly as they filtered table
  /// rows before.
  Future<List<SyncEffectiveItem>> effectiveItems(String collection) {
    return _serialized(() async {
      final gate = _requireGate();
      final state = await _ensureState(gate.userId!);
      final byId = <String, SyncEffectiveItem>{};
      for (final item in state.mirror.values) {
        if (item.collection != collection) continue;
        byId[item.itemId] = SyncEffectiveItem(
          itemId: item.itemId,
          payload: _visiblePayload(collection, item.payload),
          deleted: item.deleted,
          version: item.version,
          serverSeq: item.serverSeq,
          pending: false,
          conflicted: false,
        );
      }
      for (final m in state.queue) {
        if (m.collection != collection) continue;
        final prior = byId[m.itemId];
        byId[m.itemId] = SyncEffectiveItem(
          itemId: m.itemId,
          payload: _visiblePayload(collection, m.payload),
          deleted: m.deleted,
          version: prior?.version ?? 0,
          serverSeq: prior?.serverSeq ?? 0,
          pending: true,
          conflicted: false,
        );
      }
      for (final c in state.conflicts.values) {
        if (c.collection != collection) continue;
        byId[c.itemId] = SyncEffectiveItem(
          itemId: c.itemId,
          payload: _visiblePayload(collection, c.localPayload),
          deleted: c.localDeleted,
          version: c.serverVersion,
          serverSeq: c.serverSeq,
          pending: false,
          conflicted: true,
        );
      }
      return byId.values.toList();
    });
  }

  /// Applied server items of one collection (no overlay), for
  /// change-feed style remotes.
  Future<List<SyncMirrorItem>> mirrorItems(String collection) {
    return _serialized(() async {
      final gate = _requireGate();
      final state = await _ensureState(gate.userId!);
      return [
        for (final item in state.mirror.values)
          if (item.collection == collection)
            SyncMirrorItem(
              collection: item.collection,
              itemId: item.itemId,
              payload: _visiblePayload(collection, item.payload),
              version: item.version,
              serverSeq: item.serverSeq,
              deleted: item.deleted,
            ),
      ]..sort((a, b) => a.serverSeq.compareTo(b.serverSeq));
    });
  }

  Future<List<SyncConflict>> conflicts() {
    return _serialized(() async {
      final gate = _gate();
      // Fail-closed like every other read: an incognito, guest,
      // or not-yet-loaded identity must not learn that conflicts (or
      // their payloads) exist at all.
      if (gate.block != null) return const [];
      final userId = gate.userId;
      if (userId == null) return const [];
      final state = await _ensureState(userId);
      return state.conflicts.values.toList();
    });
  }

  /// Highest applied `server_seq` known for [collection] (or
  /// overall), the change-feed version the my-list remote exposes.
  Future<int> latestSeq([String? collection]) {
    return _serialized(() async {
      final gate = _requireGate();
      final state = await _ensureState(gate.userId!);
      var latest = 0;
      for (final item in state.mirror.values) {
        if (collection != null && item.collection != collection) continue;
        if (item.serverSeq > latest) latest = item.serverSeq;
      }
      return latest;
    });
  }

  // ── conflict resolution ─────────────────────────────────────────

  /// Keep the local side: re-queue it based on the current server
  /// version. This is an explicit user/owner resolution, the only
  /// path that overwrites a conflicted server item.
  Future<void> resolveConflictKeepLocal(String collection, String itemId) {
    return _serialized(() async {
      final gate = _requireGate();
      final state = await _ensureState(gate.userId!);
      final key = '$collection/$itemId';
      final conflict = state.conflicts[key];
      if (conflict == null) return;
      final mutation = SyncMutation(
        clientMutationId: _nextMutationId(),
        collection: collection,
        itemId: itemId,
        baseVersion: conflict.serverVersion,
        // Keeping the local side must not re-export personal
        // fields after an opt-out.
        payload: _visiblePayload(collection, conflict.localPayload),
        deleted: conflict.localDeleted,
        enqueuedAtMs: _now().millisecondsSinceEpoch,
      );
      // Validate before dropping the conflict: a resolution that
      // cannot sync (oversized) must leave the conflict intact.
      validateSyncMutation(mutation);
      state.conflicts.remove(key);
      state.queue.add(mutation);
      await _persist();
    }).then((_) => syncNow());
  }

  /// Keep the server side: drop the conflict; the mirror already
  /// holds the server truth and the next pull presents it.
  Future<void> resolveConflictKeepServer(String collection, String itemId) {
    return _serialized(() async {
      final gate = _requireGate();
      final state = await _ensureState(gate.userId!);
      state.conflicts.remove('$collection/$itemId');
      await _persist();
    });
  }

  /// Drop queued, never-attempted mutations for [collection]
  /// (user just opted the collection out). Attempted mutations
  /// keep their server identity and stay queued: they were sent
  /// before the opt-out and dropping them could break C3
  /// idempotency. Conflicts stay too — their local side is the
  /// only preserved copy of that edit. Returns how many queued
  /// mutations were dropped.
  Future<int> purgeQueuedCollection(String collection) {
    return _serialized(() async {
      final gate = _gate();
      final userId = gate.userId;
      if (userId == null || userId.isEmpty) return 0;
      final state = await _ensureState(userId);
      final before = state.queue.length;
      state.queue.removeWhere(
        (m) => m.collection == collection && !m.attempted,
      );
      final removed = before - state.queue.length;
      if (removed > 0) await _persist();
      return removed;
    });
  }

  /// Explicit user action: delete every known item of
  /// [collection] from the server (opt-out alone never does).
  ///
  /// Tombstones are queued for every non-deleted mirror item,
  /// every queued upsert, and every conflict whose local or server
  /// side is still live, bypassing the collection opt-out — the
  /// user asked for this traffic by name. Queued unattempted
  /// mutations and conflicts for the collection are superseded by
  /// the tombstones; attempted mutations stay ahead of their
  /// tombstone in the queue and the successor-rebase path keeps
  /// the tombstone's base version correct. Then a sync run pushes
  /// them; anything still pending (offline, lease, gate) is
  /// reported in the result, never claimed deleted.
  ///
  /// Only user-toggleable collections may be deleted this way:
  /// `viewer_profiles` and `backups` have their own flows.
  Future<({int tombstoned, SyncRunResult result})>
  deleteCollectionFromServer(String collection) async {
    if (!isUserSyncCollection(collection)) {
      throw const SyncException('invalid_request');
    }
    final tombstoned = await _serialized(() async {
      final gate = _requireGate();
      final state = await _ensureState(gate.userId!);
      final itemIds = <String>{};
      for (final item in state.mirror.values) {
        if (item.collection == collection && !item.deleted) {
          itemIds.add(item.itemId);
        }
      }
      for (final m in state.queue) {
        if (m.collection == collection && !m.deleted) {
          itemIds.add(m.itemId);
        }
      }
      for (final c in state.conflicts.values) {
        if (c.collection == collection &&
            (!c.localDeleted || !c.serverDeleted)) {
          itemIds.add(c.itemId);
        }
      }
      state.queue.removeWhere(
        (m) => m.collection == collection && !m.attempted,
      );
      state.conflicts.removeWhere((_, c) => c.collection == collection);
      var queued = 0;
      for (final itemId in itemIds) {
        final mutation = SyncMutation(
          clientMutationId: _nextMutationId(),
          collection: collection,
          itemId: itemId,
          baseVersion: state.mirror['$collection/$itemId']?.version ?? 0,
          payload: null,
          deleted: true,
          enqueuedAtMs: _now().millisecondsSinceEpoch,
        );
        validateSyncMutation(mutation);
        state.queue.add(mutation);
        queued++;
      }
      await _persist();
      return queued;
    });
    final result = await syncNow();
    return (tombstoned: tombstoned, result: result);
  }

  /// Logout wipe for the currently loaded account. Server data is
  /// untouched; queued-but-unsent edits of that account are dropped
  /// with the rest of its local cache, exactly like the stores'
  /// clearLocal.
  Future<void> clearLoadedUser() {
    return _serialized(() async {
      final userId = _loadedUserId;
      _state = null;
      _loadedUserId = null;
      if (userId != null) await _store.clear(userId);
      _seenGeneration = ++_lock.generation;
      _publish();
    });
  }

  // ── sync run ────────────────────────────────────────────────────

  /// Push queued mutations (chunked, backoff+jitter on transient
  /// failures), then pull by `server_seq` cursor. Concurrent calls
  /// coalesce. Never throws for network/gate failures — the result
  /// and [status] carry them, and the queue persists for the next
  /// run. Callers that need hard failure (backup) inspect the
  /// result.
  Future<SyncRunResult> syncNow() {
    final existing = _syncFuture;
    if (existing != null) return existing;
    if (_disposed) {
      // Jarum review56 #3c: never-throws contract — an
      // explicit error result, not a StateError escaping
      // into unawaited flush callers. The queue persists
      // for the revived engine.
      return Future<SyncRunResult>.value(
        SyncRunResult(
          pushed: 0,
          pulled: 0,
          conflicts: _state?.conflicts.length ?? 0,
          pending: _state?.queue.length ?? 0,
          errorCode: 'sync_unavailable',
        ),
      );
    }
    final future = _serialized(_syncOnce);
    _syncFuture = future;
    return future.whenComplete(() {
      if (identical(_syncFuture, future)) _syncFuture = null;
    });
  }

  Future<SyncRunResult> _syncOnce() async {
    final gate = _gate();
    final block = gate.block;
    if (block != null) {
      _publish(block: block);
      return SyncRunResult(
        pushed: 0,
        pulled: 0,
        conflicts: _state?.conflicts.length ?? 0,
        pending: _state?.queue.length ?? 0,
        block: block,
        errorCode: block == SyncGateBlock.signInRequired
            ? 'sign_in_required'
            : 'gate_blocked',
      );
    }
    final state = await _ensureState(gate.userId!);
    // Opt-out / identity drift while closed must not let queued
    // personal fields out on this run.
    _enforcePersonalOptIn(state);
    _publish(running: true);
    var pushed = 0;
    var pulled = 0;
    String? errorCode;
    SyncGateBlock? runBlock;
    var leaseHeld = false;
    try {
      SyncException? pushError;
      try {
        final pushOutcome = await _pushAll(state);
        pushed = pushOutcome.pushed;
        leaseHeld = pushOutcome.leaseHeld;
      } on SyncException catch (e) {
        // A transient push failure must not starve the pull: the
        // pull is independent, and it is also how concurrent edits
        // surface as explicit conflicts. Gate/sign-in failures are
        // re-checked below and still stop everything.
        pushError = e;
      }
      // Re-read the gate before pulling: a profile switch or
      // incognito toggle during push must stop the pull.
      _requireGate();
      pulled = await _pullAll(state);
      if (pushError != null) throw pushError;
      state.lastSyncAtMs = _now().millisecondsSinceEpoch;
      if (leaseHeld) {
        // Exclusive mutations remain queued behind another
        // device's lease; everything else synced. Report it
        // explicitly instead of claiming a clean run.
        errorCode = 'lease_held';
        _publish(errorCode: errorCode);
      }
      // A run that reached the server resets the repeated-stop
      // counters (jarum review44 #3).
      state.stopCounts.clear();
    } on SyncException catch (e) {
      errorCode = e.code;
      runBlock = e.block;
      // Non-retryable stops (poison batch: invalid_response etc.)
      // are operator-visible warnings, not info noise (jarum
      // review43 #5). Retryable stops start as info, but the
      // same code stopping run after run is a deterministic
      // poison shape, not weather: escalate to warning at the
      // 3rd consecutive stop and every 10th after that (dedupe,
      // not one warning per run — jarum review44 #3/#4). Every
      // line carries the consecutive count and pending queue
      // size so one poison batch is distinguishable from many.
      // No server metric/alert exists for app logs — that stays
      // a deploy/owner decision. Both info and warning here go
      // only to the on-device AppLogger file (ErrorReporting
      // info/warning); neither reaches Crashlytics or a server —
      // only ErrorReporting.reportError does, with type+stack
      // and no message (jarum review45 #5).
      final consecutive = (state.stopCounts[e.code] ?? 0) + 1;
      state.stopCounts[e.code] = consecutive;
      final detail =
          'consecutive=$consecutive pending=${state.queue.length}';
      if (!_retryable(e)) {
        ErrorReporting.warning(
            'run stopped (non-retryable): ${e.code} $detail',
            context: 'sync');
      } else if (consecutive == 3 || consecutive % 10 == 0) {
        ErrorReporting.warning(
            'run stopped (retryable, repeated): ${e.code} $detail',
            context: 'sync');
      } else {
        ErrorReporting.info('run stopped: ${e.code} $detail',
            context: 'sync');
      }
    } finally {
      await _persist();
      _publish(running: false, errorCode: errorCode, block: runBlock);
    }
    return SyncRunResult(
      pushed: pushed,
      pulled: pulled,
      conflicts: state.conflicts.length,
      pending: state.queue.length,
      errorCode: errorCode,
    );
  }

  Duration _backoff(int attempt) {
    // 500ms, 1s, 2s, … capped at 30s, ±50% jitter so a fleet of
    // devices recovering from the same outage does not retry in
    // lockstep.
    final baseMs = min(500 << attempt, 30000);
    final jitter = 0.5 + _random.nextDouble();
    return Duration(milliseconds: (baseMs * jitter).round());
  }

  bool _retryable(SyncException e) =>
      e.code == 'online_required' || e.code == 'sync_unavailable';

  Future<({int pushed, bool leaseHeld})> _pushAll(
    SyncPersistedState state,
  ) async {
    var pushed = 0;
    var leaseHeld = false;
    while (state.queue.isNotEmpty) {
      _requireGate();
      final chunk = _nextChunk(state);
      if (chunk.isEmpty) break;
      try {
        pushed += await _pushChunkWithRetry(state, chunk);
      } on SyncException catch (e) {
        if (e.code != 'lease_held') rethrow;
        // Exclusive mutations stay queued behind the other
        // device's lease — reported, never bypassed. Push what
        // does not need a lease, then stop pushing; the pull
        // still runs.
        leaseHeld = true;
        final rest = [
          for (final m in state.queue)
            if (m.leaseProfileId == null) m,
        ];
        if (rest.isNotEmpty) {
          pushed += await _pushChunkWithRetry(state, _chunkFrom(rest));
        }
        break;
      }
    }
    return (pushed: pushed, leaseHeld: leaseHeld);
  }

  /// Next chunk: queue order, at most one mutation per item, at
  /// most [SyncLimits.maxMutationsPerChunk], within the body
  /// budget, and lease-marked mutations of a single profile only.
  List<SyncMutation> _nextChunk(SyncPersistedState state) =>
      _chunkFrom(state.queue);

  List<SyncMutation> _chunkFrom(List<SyncMutation> queue) {
    final chunk = <SyncMutation>[];
    final seenItems = <String>{};
    String? leaseProfile;
    var bytes = 16; // {"mutations":[]} framing
    for (final m in queue) {
      if (chunk.length >= SyncLimits.maxMutationsPerChunk) break;
      if (!seenItems.add(m.key)) continue;
      if (m.leaseProfileId != null) {
        if (leaseProfile != null && leaseProfile != m.leaseProfileId) {
          continue;
        }
        leaseProfile = m.leaseProfileId;
      }
      final size = m.wireBytes + 1;
      if (chunk.isNotEmpty && bytes + size > SyncLimits.chunkBodyBudgetBytes) {
        continue;
      }
      bytes += size;
      chunk.add(m);
    }
    return chunk;
  }

  Future<int> _pushChunkWithRetry(
    SyncPersistedState state,
    List<SyncMutation> chunk,
  ) async {
    // Mark attempted and persist BEFORE the network call: a crash
    // after the server applied but before the answer arrived must
    // retry the identical mutation, which the C3 ledger replays.
    for (final m in chunk) {
      m.attempted = true;
    }
    await _persist();

    SyncException? lastError;
    for (var attempt = 0; attempt < _maxAttempts; attempt++) {
      try {
        final leaseProfile = chunk
            .map((m) => m.leaseProfileId)
            .whereType<String>()
            .firstOrNull;
        final response = leaseProfile == null || _leaseGate == null
            ? await _transport.push(chunk)
            : await _leaseGate.withLease(
                leaseProfile,
                () => _transport.push(chunk),
              );
        return _applyPushResults(state, chunk, response);
      } on SyncException catch (e) {
        lastError = e;
        if (e.code == 'invalid_request' && chunk.length > 1) {
          // Isolate a poison mutation instead of letting it block
          // the whole queue forever.
          return _pushOneByOne(state, chunk);
        }
        if (!_retryable(e) || attempt == _maxAttempts - 1) rethrow;
        await _sleeper(e.retryAfter ?? _backoff(attempt));
        _requireGate();
      }
    }
    throw lastError ?? const SyncException('sync_unavailable');
  }

  Future<int> _pushOneByOne(
    SyncPersistedState state,
    List<SyncMutation> chunk,
  ) async {
    var pushed = 0;
    for (final m in chunk) {
      try {
        pushed += await _pushChunkWithRetry(state, [m]);
      } on SyncException catch (e) {
        if (e.code == 'invalid_request' || e.code == 'payload_too_large') {
          // Explicit dead-letter as a conflict record: the local
          // edit is preserved and visible, never silently dropped,
          // and the rest of the queue keeps moving.
          _foldIntoConflict(
            state,
            m,
            error: e.code,
            serverPayload: state.mirror[m.key]?.payload,
            serverVersion: state.mirror[m.key]?.version ?? 0,
            serverSeq: state.mirror[m.key]?.serverSeq ?? 0,
            serverDeleted: state.mirror[m.key]?.deleted ?? false,
          );
          await _persist();
          continue;
        }
        rethrow;
      }
    }
    return pushed;
  }

  int _applyPushResults(
    SyncPersistedState state,
    List<SyncMutation> chunk,
    SyncPushResponse response,
  ) {
    final byId = {for (final r in response.results) r.clientMutationId: r};
    var pushed = 0;
    for (final m in chunk) {
      final result = byId[m.clientMutationId];
      if (result == null) {
        // Unknown outcome for this mutation: keep it queued,
        // attempted and unchanged; the idempotent retry decides.
        throw const SyncException('invalid_response');
      }
      state.queue.remove(m);
      if (result.applied) {
        pushed++;
        final version = result.version ?? m.baseVersion + 1;
        final seq = result.serverSeq ?? 0;
        state.mirror[m.key] = SyncMirrorItem(
          collection: m.collection,
          itemId: m.itemId,
          // Tombstones retain the last known payload locally so
          // hashed item ids still map back to their identity.
          payload: m.deleted ? state.mirror[m.key]?.payload : m.payload,
          version: version,
          serverSeq: seq,
          deleted: m.deleted,
        );
        _rebaseSuccessor(state, m, version);
      } else {
        // Explicit conflict: mirror takes the server truth (or
        // drops the item when the server has never seen it), the
        // local edit moves to the conflict record untouched.
        if ((result.serverVersion ?? 0) > 0) {
          state.mirror[m.key] = SyncMirrorItem(
            collection: m.collection,
            itemId: m.itemId,
            payload: result.serverDeleted
                ? (result.serverPayload ?? state.mirror[m.key]?.payload)
                : result.serverPayload,
            version: result.serverVersion!,
            serverSeq: result.serverSeq ?? 0,
            deleted: result.serverDeleted,
          );
        } else {
          state.mirror.remove(m.key);
        }
        final successors = [
          for (final q in state.queue)
            if (q.key == m.key) q,
        ];
        final handled =
            (result.error == null ||
                result.error == 'base_version_conflict') &&
            _tryAutoMergePersonal(
              state,
              collection: m.collection,
              itemId: m.itemId,
              localPayload: successors.lastOrNull?.payload ?? m.payload,
              localDeleted: successors.lastOrNull?.deleted ?? m.deleted,
              serverPayload: result.serverPayload,
              serverDeleted: result.serverDeleted,
              serverVersion: result.serverVersion ?? 0,
            );
        if (!handled) {
          _foldIntoConflict(
            state,
            m,
            error: result.error ?? 'base_version_conflict',
            serverPayload: result.serverPayload,
            serverVersion: result.serverVersion ?? 0,
            serverSeq: result.serverSeq ?? 0,
            serverDeleted: result.serverDeleted,
          );
        }
        ErrorReporting.info(
          'conflict ${m.collection} '
          '(${result.error ?? 'base_version_conflict'})',
          context: 'sync',
        );
      }
    }
    return pushed;
  }

  /// After our own queued predecessor applied at [version], the
  /// next queued edit for the same item may be rebased onto it —
  /// but only if the mirror still shows exactly that version. A
  /// newer mirror version means another device interleaved, and
  /// rebasing would silently overwrite it: conflict instead.
  void _rebaseSuccessor(
    SyncPersistedState state,
    SyncMutation applied,
    int version,
  ) {
    for (final next in state.queue) {
      if (next.key != applied.key || next.attempted) continue;
      final mirror = state.mirror[next.key];
      if (mirror != null && mirror.version == version) {
        next.baseVersion = version;
      } else if (mirror != null) {
        final queued = [
          for (final q in state.queue)
            if (q.key == next.key) q,
        ];
        final handled = _tryAutoMergePersonal(
          state,
          collection: next.collection,
          itemId: next.itemId,
          localPayload: queued.lastOrNull?.payload ?? next.payload,
          localDeleted: queued.lastOrNull?.deleted ?? next.deleted,
          serverPayload: mirror.payload,
          serverDeleted: mirror.deleted,
          serverVersion: mirror.version,
        );
        if (!handled) {
          _foldIntoConflict(
            state,
            next,
            error: 'base_version_conflict',
            serverPayload: mirror.payload,
            serverVersion: mirror.version,
            serverSeq: mirror.serverSeq,
            serverDeleted: mirror.deleted,
          );
        }
      }
      return;
    }
  }

  /// Moves [mutation] — and any later queued edits for the same
  /// item, whose newest payload supersedes it — into an explicit
  /// conflict record.
  void _foldIntoConflict(
    SyncPersistedState state,
    SyncMutation mutation, {
    required String error,
    required Map<String, dynamic>? serverPayload,
    required int serverVersion,
    required int serverSeq,
    required bool serverDeleted,
  }) {
    var localPayload = mutation.payload;
    var localDeleted = mutation.deleted;
    state.queue.remove(mutation);
    final successors = [
      for (final m in state.queue)
        if (m.key == mutation.key) m,
    ];
    for (final s in successors) {
      localPayload = s.payload;
      localDeleted = s.deleted;
      state.queue.remove(s);
    }
    state.conflicts[mutation.key] = SyncConflict(
      collection: mutation.collection,
      itemId: mutation.itemId,
      localPayload: localPayload,
      localDeleted: localDeleted,
      serverPayload: serverPayload,
      serverVersion: serverVersion,
      serverSeq: serverSeq,
      serverDeleted: serverDeleted,
      error: error,
      detectedAtMs: _now().millisecondsSinceEpoch,
    );
  }

  Future<int> _pullAll(SyncPersistedState state) async {
    var pulled = 0;
    while (true) {
      _requireGate();
      final since = state.cursor;
      SyncPullResponse response;
      var attempt = 0;
      while (true) {
        try {
          response = await _transport.pull(
            sinceSeq: since,
            limit: SyncLimits.pullPageSize,
          );
          break;
        } on SyncException catch (e) {
          if (!_retryable(e) || attempt >= _maxAttempts - 1) rethrow;
          await _sleeper(e.retryAfter ?? _backoff(attempt));
          attempt++;
          _requireGate();
        }
      }
      for (final item in response.items) {
        _applyPulledItem(state, item);
        pulled++;
      }
      if (response.nextCursor < since ||
          (response.hasMore && response.nextCursor == since)) {
        // A cursor that cannot advance would loop forever or skip
        // changes; fail the run and keep the old cursor.
        throw const SyncException('invalid_response');
      }
      state.cursor = response.nextCursor;
      // Persist mirror + cursor per page: a crash mid-pull resumes
      // from the last fully applied page, and re-applying a page
      // is idempotent.
      await _persist();
      if (!response.hasMore) break;
    }
    return pulled;
  }

  void _applyPulledItem(SyncPersistedState state, SyncMirrorItem item) {
    final known = state.mirror[item.key];
    if (known != null && item.serverSeq <= known.serverSeq) {
      return; // stale replay of a page already applied
    }

    // A queued, never-attempted edit based on an older version than
    // the one just pulled is a genuine concurrent edit: explicit
    // conflict, not a rebase. Attempted mutations are left alone —
    // their push decides against the ledger, byte-for-byte.
    final pending = [
      for (final m in state.queue)
        if (m.key == item.key) m,
    ];
    final firstPending = pending.firstOrNull;
    if (firstPending != null &&
        firstPending.baseVersion != item.version &&
        _sameEdit(pending.last, item)) {
      // The server already holds this exact edit (another device,
      // or our own attempt whose outcome was unknown); the queued
      // copy is reflected there and drops without a spurious
      // conflict.
      for (final m in pending) {
        state.queue.remove(m);
      }
    } else if (firstPending != null &&
        !firstPending.attempted &&
        firstPending.baseVersion != item.version) {
      state.mirror[item.key] = item.deleted && item.payload == null
          ? SyncMirrorItem(
              collection: item.collection,
              itemId: item.itemId,
              payload: known?.payload,
              version: item.version,
              serverSeq: item.serverSeq,
              deleted: true,
            )
          : item;
      final handled = _tryAutoMergePersonal(
        state,
        collection: item.collection,
        itemId: item.itemId,
        localPayload: pending.last.payload,
        localDeleted: pending.last.deleted,
        serverPayload: item.payload,
        serverDeleted: item.deleted,
        serverVersion: item.version,
      );
      if (!handled) {
        _foldIntoConflict(
          state,
          firstPending,
          error: 'base_version_conflict',
          serverPayload: item.payload,
          serverVersion: item.version,
          serverSeq: item.serverSeq,
          serverDeleted: item.deleted,
        );
        ErrorReporting.info(
          'conflict on pull ${item.collection}',
          context: 'sync',
        );
      }
      return;
    }

    // Tombstones retain the last known payload locally (identity
    // mapping for hashed item ids); the server copy is cleared.
    final effectiveItem = item.deleted && item.payload == null
        ? SyncMirrorItem(
            collection: item.collection,
            itemId: item.itemId,
            payload: known?.payload,
            version: item.version,
            serverSeq: item.serverSeq,
            deleted: true,
          )
        : item;

    // An existing conflict keeps its local side; only the server
    // truth refreshes — unless B3 field-level merge now applies
    // (opted in, non-personal parts identical), which resolves it.
    final conflict = state.conflicts[item.key];
    if (conflict != null &&
        _tryAutoMergePersonal(
          state,
          collection: item.collection,
          itemId: item.itemId,
          localPayload: conflict.localPayload,
          localDeleted: conflict.localDeleted,
          serverPayload: effectiveItem.payload,
          serverDeleted: item.deleted,
          serverVersion: item.version,
        )) {
      state.mirror[item.key] = effectiveItem;
      return;
    }
    if (conflict != null) {
      state.conflicts[item.key] = SyncConflict(
        collection: item.collection,
        itemId: item.itemId,
        localPayload: conflict.localPayload,
        localDeleted: conflict.localDeleted,
        serverPayload: effectiveItem.payload,
        serverVersion: item.version,
        serverSeq: item.serverSeq,
        serverDeleted: item.deleted,
        error: conflict.error,
        detectedAtMs: conflict.detectedAtMs,
      );
    }
    state.mirror[item.key] = effectiveItem;
  }

  bool _sameEdit(SyncMutation m, SyncMirrorItem item) {
    if (m.deleted || item.deleted) return m.deleted == item.deleted;
    return _deepEquals(m.payload, item.payload);
  }

  bool _deepEquals(Object? a, Object? b) => syncPayloadDeepEquals(a, b);

  /// Canonical JSON for diagnostics/tests; never logged with
  /// payload content in production paths.
  static String debugEncode(Object? value) => jsonEncode(value);
}

/// Shared serialization + cache-invalidation generation for
/// every engine over one store object (jarum review54 #4).
class _SyncStoreLock {
  Future<void> tail = Future.value();
  int generation = 0;
}
