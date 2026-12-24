import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Cloudflare C5 client sync types.
///
/// The wire contract is the C2 Worker (`hutatsu-sync`) in front of the
/// C3 Postgres RPCs `sync_push` / `sync_pull`. The one merge rule
/// the owner has approved (B3) is personal rating/note/tags,
/// opt-in per collection, field-level LWW with tombstones — see
/// personal_annotation_sync.dart. Everything else keeps the C5
/// rule: a stale `base_version` is an explicit, persisted
/// [SyncConflict], never a silent overwrite in either direction.

/// Collections the C3 RPC allowlists (8 remotes, 9 names: notify has
/// two). Anything else is rejected client-side before it can poison
/// a whole push batch server-side.
const Set<String> kSyncCollections = {
  'mylist',
  'history',
  'reading_history',
  'viewer_profiles',
  'categories',
  'series_groups',
  'subscriptions',
  'notifications',
  'backups',
};

/// Worker + RPC caps (C2/C3). A mutation over [maxMutationBytes] is
/// rejected explicitly at enqueue time — including `backups`, whose
/// payload is never truncated to fit.
abstract final class SyncLimits {
  static const int maxMutationsPerChunk = 50;
  static const int maxMutationBytes = 32 * 1024;
  static const int maxBodyBytes = 256 * 1024;

  /// Chunk body budget kept below the Worker cap so JSON framing can
  /// never push a legal chunk over it.
  static const int chunkBodyBudgetBytes = 240 * 1024;
  static const int pullPageSize = 100;
  static const int maxItemIdLength = 256;
  static const int maxMutationIdLength = 128;
}

/// Why sync refused to run. Every value is fail-closed: no traffic,
/// no enqueue, local data untouched.
enum SyncGateBlock {
  /// No signed-in session (or no access token for it).
  signInRequired,

  /// Incognito mode is on.
  incognito,

  /// Guest / isolated-guest data context.
  guest,

  /// Profile identity has not finished loading for this account, so
  /// guest state cannot be proven safe yet.
  identityNotLoaded,
}

/// Snapshot of everything the gate needs, read fresh at every
/// enqueue / push / pull so a profile switch or incognito toggle
/// mid-flight stops the next step instead of leaking through it.
class SyncGateState {
  const SyncGateState({
    required this.userId,
    required this.hasAccessToken,
    required this.identityLoaded,
    required this.incognito,
    required this.isGuest,
  });

  /// Signed-in account id, or null when signed out.
  final String? userId;
  final bool hasAccessToken;
  final bool identityLoaded;
  final bool incognito;
  final bool isGuest;

  /// The first blocking reason, or null when sync may run. Order is
  /// deliberate: identity problems are reported before mode blocks
  /// so diagnostics name the root cause.
  SyncGateBlock? get block {
    if (userId == null || userId!.isEmpty || !hasAccessToken) {
      return SyncGateBlock.signInRequired;
    }
    if (!identityLoaded) return SyncGateBlock.identityNotLoaded;
    if (isGuest) return SyncGateBlock.guest;
    if (incognito) return SyncGateBlock.incognito;
    return null;
  }

  bool get allowed => block == null;
}

/// Structured sync failure. [code] is stable for tests/UI mapping;
/// [message] never carries tokens, payloads, or server bodies.
class SyncException implements Exception {
  const SyncException(this.code, {this.retryAfter, this.block});

  final String code;
  final Duration? retryAfter;
  final SyncGateBlock? block;

  String get message => switch (code) {
    'sign_in_required' => 'Sign in to sync.',
    'gate_blocked' => 'Sync is paused in the current mode.',
    'payload_too_large' =>
      'This item is too large to sync (32 KB limit) and was not sent.',
    'invalid_request' => 'The sync request was not valid.',
    'sync_unavailable' => 'Cloud sync is unavailable right now.',
    'online_required' => 'Connect to the internet to sync.',
    'lease_held' => 'This profile is in use on another device.',
    // Not retryable in-run: the next trigger retries the same chunk,
    // so do not promise an automatic retry is already coming.
    'invalid_response' =>
      'Cloud sync failed. Your changes are still saved on this device.',
    _ => 'Cloud sync failed. It will retry automatically.',
  };

  @override
  String toString() => 'SyncException($code)';
}

/// One queued local mutation. Once [attempted] is true the mutation
/// is immutable: a retry resends it byte-for-byte (same
/// [clientMutationId], same `base_version` presence, same payload)
/// because the C3 ledger treats a reused id with different content
/// as `mutation_id_reused`. A newer local edit to the same item
/// queues behind it as its own mutation instead of rewriting it.
class SyncMutation {
  SyncMutation({
    required this.clientMutationId,
    required this.collection,
    required this.itemId,
    required this.baseVersion,
    required this.payload,
    required this.deleted,
    required this.enqueuedAtMs,
    this.attempted = false,
    this.leaseProfileId,
  });

  final String clientMutationId;
  final String collection;
  final String itemId;

  /// Server version this edit was based on. Mutable only while the
  /// mutation has never been attempted AND the rebase target is the
  /// version produced by this device's own queued predecessor (see
  /// SyncEngine); never rebased over another device's change.
  int baseVersion;

  /// Row payload for upserts; null for deletes (tombstones carry no
  /// payload on the wire).
  Map<String, dynamic>? payload;
  bool deleted;
  final int enqueuedAtMs;
  bool attempted;

  /// When set, pushing this mutation requires holding the C4
  /// profile lease for this profile (exclusive operations: viewer
  /// profile writes, backup upload).
  String? leaseProfileId;

  String get key => '$collection/$itemId';

  Map<String, dynamic> toWire() => {
    'client_mutation_id': clientMutationId,
    'collection': collection,
    'item_id': itemId,
    'base_version': baseVersion,
    if (deleted) 'deleted': true else 'payload': payload,
  };

  int get wireBytes => utf8.encode(jsonEncode(toWire())).length;

  Map<String, dynamic> toJson() => {
    'id': clientMutationId,
    'collection': collection,
    'item_id': itemId,
    'base_version': baseVersion,
    'payload': payload,
    'deleted': deleted,
    'enqueued_at_ms': enqueuedAtMs,
    'attempted': attempted,
    'lease_profile_id': leaseProfileId,
  };

  static SyncMutation? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = raw['id'];
    final collection = raw['collection'];
    final itemId = raw['item_id'];
    final base = raw['base_version'];
    final deleted = raw['deleted'];
    final enqueued = raw['enqueued_at_ms'];
    if (id is! String || id.isEmpty) return null;
    if (collection is! String || !kSyncCollections.contains(collection)) {
      return null;
    }
    if (itemId is! String || itemId.isEmpty) return null;
    // Non-finite numbers are corrupt entries too: they pass
    // `is num` but toInt() would throw and abort the whole
    // store load instead of dropping just this entry.
    if (base is! num ||
        !base.isFinite ||
        deleted is! bool ||
        enqueued is! num ||
        !enqueued.isFinite) {
      return null;
    }
    final payload = raw['payload'];
    if (!deleted && payload is! Map) return null;
    final lease = raw['lease_profile_id'];
    return SyncMutation(
      clientMutationId: id,
      collection: collection,
      itemId: itemId,
      baseVersion: base.toInt(),
      payload: payload is Map
          ? payload.map((k, v) => MapEntry('$k', v))
          : null,
      deleted: deleted,
      enqueuedAtMs: enqueued.toInt(),
      attempted: raw['attempted'] == true,
      leaseProfileId: lease is String && lease.isNotEmpty ? lease : null,
    );
  }
}

/// The client's mirror of one server item, fed by `sync_pull` and by
/// applied pushes. Tombstones stay in the mirror ([deleted] true,
/// payload null) so a stale local copy can never resurrect them and
/// `base_version` for a deliberate resurrect is known.
class SyncMirrorItem {
  const SyncMirrorItem({
    required this.collection,
    required this.itemId,
    required this.payload,
    required this.version,
    required this.serverSeq,
    required this.deleted,
  });

  final String collection;
  final String itemId;
  final Map<String, dynamic>? payload;
  final int version;
  final int serverSeq;
  final bool deleted;

  String get key => '$collection/$itemId';

  Map<String, dynamic> toJson() => {
    'collection': collection,
    'item_id': itemId,
    'payload': payload,
    'version': version,
    'server_seq': serverSeq,
    'deleted': deleted,
  };

  static SyncMirrorItem? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final collection = raw['collection'];
    final itemId = raw['item_id'];
    final version = raw['version'];
    final seq = raw['server_seq'];
    if (collection is! String || itemId is! String) return null;
    // Same non-finite guard as SyncMutation.fromJson: a corrupt
    // entry drops to null, it never throws out of the load.
    if (version is! num ||
        !version.isFinite ||
        seq is! num ||
        !seq.isFinite) {
      return null;
    }
    final payload = raw['payload'];
    return SyncMirrorItem(
      collection: collection,
      itemId: itemId,
      payload: payload is Map
          ? payload.map((k, v) => MapEntry('$k', v))
          : null,
      version: version.toInt(),
      serverSeq: seq.toInt(),
      deleted: raw['deleted'] == true,
    );
  }
}

/// An explicit, persisted conflict: the local edit and the server
/// truth are both kept, neither overwrites the other, and the item
/// stays in this state until a resolution is chosen
/// (SyncEngine.resolveConflictKeepLocal / KeepServer). The only
/// auto-resolution is the B3 personal-fields merge when the
/// non-personal payload parts are already identical.
class SyncConflict {
  const SyncConflict({
    required this.collection,
    required this.itemId,
    required this.localPayload,
    required this.localDeleted,
    required this.serverPayload,
    required this.serverVersion,
    required this.serverSeq,
    required this.serverDeleted,
    required this.error,
    required this.detectedAtMs,
  });

  final String collection;
  final String itemId;
  final Map<String, dynamic>? localPayload;
  final bool localDeleted;
  final Map<String, dynamic>? serverPayload;
  final int serverVersion;
  final int serverSeq;
  final bool serverDeleted;

  /// `base_version_conflict` or `mutation_id_reused`.
  final String error;
  final int detectedAtMs;

  String get key => '$collection/$itemId';

  Map<String, dynamic> toJson() => {
    'collection': collection,
    'item_id': itemId,
    'local_payload': localPayload,
    'local_deleted': localDeleted,
    'server_payload': serverPayload,
    'server_version': serverVersion,
    'server_seq': serverSeq,
    'server_deleted': serverDeleted,
    'error': error,
    'detected_at_ms': detectedAtMs,
  };

  static SyncConflict? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final collection = raw['collection'];
    final itemId = raw['item_id'];
    if (collection is! String || itemId is! String) return null;
    Map<String, dynamic>? asMap(Object? v) =>
        v is Map ? v.map((k, val) => MapEntry('$k', val)) : null;
    // A mistyped or non-finite stored number degrades to 0, same as
    // absent: a raw cast / toInt here would throw and abort the
    // whole HiveSyncStateStore.load(), trapping sync forever on one
    // corrupt entry instead of degrading it.
    int intOrZero(Object? v) => v is num && v.isFinite ? v.toInt() : 0;
    return SyncConflict(
      collection: collection,
      itemId: itemId,
      localPayload: asMap(raw['local_payload']),
      localDeleted: raw['local_deleted'] == true,
      serverPayload: asMap(raw['server_payload']),
      serverVersion: intOrZero(raw['server_version']),
      serverSeq: intOrZero(raw['server_seq']),
      serverDeleted: raw['server_deleted'] == true,
      error: raw['error'] is String
          ? raw['error'] as String
          : 'base_version_conflict',
      detectedAtMs: intOrZero(raw['detected_at_ms']),
    );
  }
}

/// Observable engine status for UI/diagnostics. Counts are exact,
/// read from the persisted queue/mirror/conflict state.
class SyncStatus {
  const SyncStatus({
    this.pending = 0,
    this.conflicts = 0,
    this.cursor = 0,
    this.running = false,
    this.lastErrorCode,
    this.block,
    this.lastSyncAtMs,
  });

  final int pending;
  final int conflicts;

  /// `server_seq` pull cursor for the current account.
  final int cursor;
  final bool running;
  final String? lastErrorCode;
  final SyncGateBlock? block;
  final int? lastSyncAtMs;

  SyncStatus copyWith({
    int? pending,
    int? conflicts,
    int? cursor,
    bool? running,
    String? lastErrorCode,
    bool clearError = false,
    SyncGateBlock? block,
    bool clearBlock = false,
    int? lastSyncAtMs,
  }) => SyncStatus(
    pending: pending ?? this.pending,
    conflicts: conflicts ?? this.conflicts,
    cursor: cursor ?? this.cursor,
    running: running ?? this.running,
    lastErrorCode: clearError ? null : (lastErrorCode ?? this.lastErrorCode),
    block: clearBlock ? null : (block ?? this.block),
    lastSyncAtMs: lastSyncAtMs ?? this.lastSyncAtMs,
  );
}

/// Encodes identity components into one `item_id`. Components are
/// URI-escaped so separators inside source/item ids can never alias
/// a different tuple onto the same sync item.
String syncItemId(List<String> components) {
  final encoded = components.map(Uri.encodeComponent).join('/');
  if (encoded.length <= SyncLimits.maxItemIdLength) return encoded;
  // Oversized identity (multi-KB source URLs): a deterministic hash
  // keeps the item addressable within the 256-char cap. The full
  // identity rides in the payload, and the engine retains the last
  // payload locally for tombstones, so deletes still map back.
  return 'h:${sha256.convert(utf8.encode(components.join('\u0000')))}';
}

/// Validates one mutation against the C2/C3 wire caps. Throws
/// [SyncException] with an explicit code; never truncates.
void validateSyncMutation(SyncMutation mutation) {
  if (!kSyncCollections.contains(mutation.collection)) {
    throw const SyncException('invalid_request');
  }
  final itemId = mutation.itemId;
  if (itemId.isEmpty ||
      itemId.length > SyncLimits.maxItemIdLength ||
      itemId.trim() != itemId) {
    throw const SyncException('invalid_request');
  }
  if (mutation.clientMutationId.isEmpty ||
      mutation.clientMutationId.length > SyncLimits.maxMutationIdLength) {
    throw const SyncException('invalid_request');
  }
  if (!mutation.deleted && mutation.payload == null) {
    throw const SyncException('invalid_request');
  }
  final int bytes;
  try {
    bytes = mutation.wireBytes;
  } catch (_) {
    // A payload that is not JSON-encodable can never sync; say so
    // explicitly instead of queueing a poison mutation.
    throw const SyncException('invalid_request');
  }
  if (bytes > SyncLimits.maxMutationBytes) {
    throw const SyncException('payload_too_large');
  }
}
