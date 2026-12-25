import 'dart:math';

import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'profile_sync_lease_remote.dart';

import 'sync_store.dart';
import 'sync_types.dart';

/// C4 lease wiring for exclusive sync operations (viewer-profile
/// writes, backup upload). Ordinary push sync does not take a lease.
///
/// The engine acquires the lease immediately before pushing a chunk
/// that contains lease-marked mutations, asserts it (advisory
/// pre-check), pushes, then releases. Honest scope: the fencing
/// token is not yet asserted inside the `sync_push` transaction
/// itself — that needs a server RPC extension — so this serializes
/// cooperating clients around the actual push attempt and a stale
/// holder is fenced out of re-acquiring, but it is not yet the
/// in-transaction guarantee C4 designed for. Recorded as a C5
/// caveat, not silently claimed.
abstract interface class SyncLeaseGate {
  /// Runs [body] while holding the lease for [profileId]. Throws
  /// [SyncException] `lease_held` (with retry delay) when another
  /// device holds it; the caller keeps the mutations queued.
  Future<T> withLease<T>(String profileId, Future<T> Function() body);
}

class ProfileSyncLeaseGate implements SyncLeaseGate {
  ProfileSyncLeaseGate(this._remote, {String? deviceId})
    : _deviceIdOverride = deviceId;

  final ProfileSyncLeaseRemote _remote;
  final String? _deviceIdOverride;
  String? _deviceId;

  static const String _boxName = 'cloud_sync_v1';
  static const String _deviceKey = 'device_id';

  /// Stable per-install device id, generated once and persisted.
  /// Not an account identifier and never sent anywhere except the
  /// lease RPCs of the owner's own Supabase project and the
  /// viewer's own synced Detail handoff (to tell "this device"
  /// from "the other device").
  Future<String> deviceId() async {
    final override = _deviceIdOverride;
    if (override != null) return override;
    final cached = _deviceId;
    if (cached != null) return cached;
    return _deviceId = await persistedDeviceId();
  }

  static Future<String> persistedDeviceId() async {
    if (!Hive.isBoxOpen(_boxName)) await openBoxSafely(_boxName);
    // jarum140: shared box may be open under a foreign type; a
    // plain Hive.box throws HiveError and an ephemeral id would
    // break the stable-per-install contract, so fail explicitly.
    final box = HiveSyncStateStore.boxOrNull();
    if (box == null) {
      throw const SyncException('sync_unavailable');
    }
    final existing = box.get(_deviceKey);
    // S122 jarum122: bentuk yang ditolak lease remote
    // (spasi-saja/tepi/>128) jangan dipertahankan —
    // regenerasi di bawah menimpa, lease self-heal.
    if (existing is String &&
        existing.trim().isNotEmpty &&
        existing == existing.trim() &&
        existing.length <= 128) {
      return existing;
    }
    final random = Random.secure();
    final id =
        'dev-${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}-'
        '${List.generate(4, (_) => random.nextInt(1 << 32).toRadixString(36)).join()}';
    await box.put(_deviceKey, id);
    return id;
  }


  @override
  Future<T> withLease<T>(String profileId, Future<T> Function() body) async {
    final ProfileSyncLease lease;
    try {
      lease = await _remote.acquire(
        profileId: profileId,
        deviceId: await deviceId(),
      );
      // Advisory assert immediately before the protected push: if
      // the lease was already lost, fail before writing anything.
      await _remote.assertHeld(lease);
    } on ProfileSyncLeaseException catch (e) {
      throw SyncException(
        e.code == 'lease_held' ? 'lease_held' : e.code,
        retryAfter: e.retryAfter == null
            ? null
            : Duration(seconds: e.retryAfter!),
      );
    }
    try {
      return await body();
    } finally {
      try {
        await _remote.release(lease);
      } catch (_) {
        // Release failure leaves the lease to expire on its TTL;
        // the push result already decided the outcome, and a
        // release error must not mask it or trigger a re-push.
      }
    }
  }
}

