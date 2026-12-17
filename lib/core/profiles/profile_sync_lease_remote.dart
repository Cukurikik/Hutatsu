import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestClient, PostgrestException;
import 'package:hutatsu/core/environment.dart';

/// Cloudflare C4 client seam for the profile sync lease
/// (`profile_lease_*` RPCs, migration 20261218010000).
///
/// Honest scope: this is only the typed client. There is no UI and it
/// is NOT wired into sync yet — that is C5. Ordinary push sync does
/// not take this lock; a lease is only for genuinely exclusive
/// operations, and a protected server write must assert the fencing
/// token inside the same database transaction (a client-side
/// [ProfileSyncLeaseRemote.assertHeld] call is an advisory pre-check,
/// not protection for a later separate write).
///
/// This is unrelated to the profile PIN lock (`profile_lock` RPC in
/// profile_lock_remote.dart), whose semantics are untouched.
class ProfileSyncLease {
  const ProfileSyncLease({
    required this.profileId,
    required this.deviceId,
    required this.fencingToken,
    required this.expiresAt,
  });

  final String profileId;
  final String deviceId;

  /// Rises on every acquisition; a stale (lower) token is rejected by
  /// the server, so a previous holder cannot write after a takeover.
  final int fencingToken;
  final DateTime expiresAt;

  @override
  bool operator ==(Object other) =>
      other is ProfileSyncLease &&
      other.profileId == profileId &&
      other.deviceId == deviceId &&
      other.fencingToken == fencingToken &&
      other.expiresAt == expiresAt;

  @override
  int get hashCode =>
      Object.hash(profileId, deviceId, fencingToken, expiresAt);

  // Deliberately omits profile/device ids so a lease can be logged
  // without leaking request parameters.
  @override
  String toString() =>
      'ProfileSyncLease(fencingToken: $fencingToken, expiresAt: $expiresAt)';
}

class ProfileSyncLeaseException implements Exception {
  const ProfileSyncLeaseException(this.code, {this.retryAfter});

  final String code;

  /// Seconds to wait before retrying; only set for `lease_held`.
  final int? retryAfter;

  String get message => switch (code) {
    'lease_held' =>
      'This profile is in use on another device. Try again shortly.',
    'lease_lost' =>
      'This device no longer holds the profile lease. Acquire it again.',
    'sign_in_required' => 'Sign in to use a synced profile lease.',
    'sync_unavailable' =>
      'Synced profile leases are unavailable until a sync server '
          'for this sign-in is configured.',
    'invalid_request' => 'The profile lease request was not valid.',
    'online_required' =>
      'Connect to the internet to manage this profile lease.',
    _ => 'Could not manage the profile lease. Please try again.',
  };

  @override
  String toString() => 'ProfileSyncLeaseException($code)';
}

abstract interface class ProfileSyncLeaseRemote {
  Future<ProfileSyncLease> acquire({
    required String profileId,
    required String deviceId,
    int ttlSeconds = 90,
  });

  /// Extends [lease]; fails with `lease_lost` once it has expired
  /// (the caller must acquire again so the fencing token rises).
  Future<ProfileSyncLease> heartbeat(
    ProfileSyncLease lease, {
    int ttlSeconds = 90,
  });

  Future<void> release(ProfileSyncLease lease);

  /// Advisory pre-check that [lease] is still current. Protected
  /// writes still need the server-side assert in their transaction.
  Future<ProfileSyncLease> assertHeld(ProfileSyncLease lease);
}

class PostgrestProfileSyncLeaseRemote implements ProfileSyncLeaseRemote {
  PostgrestProfileSyncLeaseRemote(
    this._client,
    this._accessToken, {
    bool syncAvailable = Environment.cloudSyncAvailable,
    DateTime Function() now = DateTime.now,
  }) : _syncAvailable = syncAvailable,
       _now = now;

  final PostgrestClient _client;
  final String? Function() _accessToken;
  final bool _syncAvailable;
  final DateTime Function() _now;

  static const _knownErrors = {
    'lease_held',
    'lease_lost',
    'sign_in_required',
    'invalid_request',
  };

  @override
  Future<ProfileSyncLease> acquire({
    required String profileId,
    required String deviceId,
    int ttlSeconds = 90,
  }) async {
    final response = await _rpc('profile_lease_acquire', {
      'p_profile_id': profileId,
      'p_device_id': deviceId,
      'p_ttl_seconds': ttlSeconds,
    }, validate: () => _validateIds(profileId, deviceId, ttlSeconds));
    return _parseLease(response, profileId: profileId, deviceId: deviceId);
  }

  @override
  Future<ProfileSyncLease> heartbeat(
    ProfileSyncLease lease, {
    int ttlSeconds = 90,
  }) async {
    final response = await _rpc('profile_lease_heartbeat', {
      'p_profile_id': lease.profileId,
      'p_device_id': lease.deviceId,
      'p_fencing_token': lease.fencingToken,
      'p_ttl_seconds': ttlSeconds,
    }, validate: () => _validateLease(lease, ttlSeconds));
    return _parseLease(
      response,
      profileId: lease.profileId,
      deviceId: lease.deviceId,
      expectedToken: lease.fencingToken,
    );
  }

  @override
  Future<void> release(ProfileSyncLease lease) async {
    final response = await _rpc('profile_lease_release', {
      'p_profile_id': lease.profileId,
      'p_device_id': lease.deviceId,
      'p_fencing_token': lease.fencingToken,
    }, validate: () => _validateLease(lease, null));
    // A released lease is expired by definition, so unlike acquire /
    // heartbeat there is no future expires_at to demand here; only
    // the ok flag (checked in _rpc) and the echoed token.
    final token = response['fencing_token'];
    if (token != null && _asToken(token) != lease.fencingToken) {
      throw const ProfileSyncLeaseException('invalid_response');
    }
  }

  @override
  Future<ProfileSyncLease> assertHeld(ProfileSyncLease lease) async {
    final response = await _rpc('profile_lease_assert', {
      'p_profile_id': lease.profileId,
      'p_device_id': lease.deviceId,
      'p_fencing_token': lease.fencingToken,
    }, validate: () => _validateLease(lease, null));
    return _parseLease(
      response,
      profileId: lease.profileId,
      deviceId: lease.deviceId,
      expectedToken: lease.fencingToken,
    );
  }

  Future<Map<String, dynamic>> _rpc(
    String name,
    Map<String, dynamic> params, {
    required void Function() validate,
  }) async {
    // Same honest gate as the other cloud-sync remotes (R61): until a
    // sync server for this sign-in is configured, say so instead of
    // reporting sign_in_required for a signed-in user.
    if (!_syncAvailable) {
      throw const ProfileSyncLeaseException('sync_unavailable');
    }
    final token = _accessToken();
    if (token == null || token.isEmpty) {
      throw const ProfileSyncLeaseException('sign_in_required');
    }
    validate();
    final Object? result;
    try {
      result = await _client
          .setAuth(token)
          .rpc(name, params: params)
          .timeout(const Duration(seconds: 15));
    } on PostgrestException catch (error) {
      if (error.code == 'PGRST301' || error.code == 'PGRST303') {
        throw const ProfileSyncLeaseException('sign_in_required');
      }
      throw const ProfileSyncLeaseException('online_required');
    } catch (_) {
      // Never include RPC parameters or HTTP bodies in errors.
      throw const ProfileSyncLeaseException('online_required');
    }
    if (result is! Map) {
      throw const ProfileSyncLeaseException('invalid_response');
    }
    final response = Map<String, dynamic>.from(result);
    final ok = response['ok'];
    if (ok is! bool) {
      throw const ProfileSyncLeaseException('invalid_response');
    }
    if (!ok) {
      final error = response['error'];
      if (error is! String || !_knownErrors.contains(error)) {
        throw const ProfileSyncLeaseException('invalid_response');
      }
      int? retryAfter;
      if (error == 'lease_held') {
        final raw = response['retry_after'];
        if (raw is! num || raw <= 0 || raw != raw.roundToDouble()) {
          throw const ProfileSyncLeaseException('invalid_response');
        }
        retryAfter = raw.toInt();
      }
      // Extra server fields (if any) are dropped here, never surfaced.
      throw ProfileSyncLeaseException(error, retryAfter: retryAfter);
    }
    return response;
  }

  ProfileSyncLease _parseLease(
    Map<String, dynamic> response, {
    required String profileId,
    required String deviceId,
    int? expectedToken,
  }) {
    final token = _asToken(response['fencing_token']);
    if (token == null || (expectedToken != null && token != expectedToken)) {
      throw const ProfileSyncLeaseException('invalid_response');
    }
    final rawExpiry = response['expires_at'];
    final expiresAt = rawExpiry is String
        ? DateTime.tryParse(rawExpiry)
        : null;
    if (expiresAt == null || !expiresAt.isAfter(_now())) {
      throw const ProfileSyncLeaseException('invalid_response');
    }
    return ProfileSyncLease(
      profileId: profileId,
      deviceId: deviceId,
      fencingToken: token,
      expiresAt: expiresAt,
    );
  }

  static int? _asToken(Object? raw) {
    if (raw is int) return raw > 0 ? raw : null;
    if (raw is num && raw == raw.roundToDouble()) {
      final value = raw.toInt();
      return value > 0 ? value : null;
    }
    return null;
  }

  static void _validateIds(String profileId, String deviceId, int? ttl) {
    bool badId(String value) =>
        value.trim().isEmpty || value.length > 128;
    if (badId(profileId) ||
        badId(deviceId) ||
        (ttl != null && (ttl < 15 || ttl > 300))) {
      throw const ProfileSyncLeaseException('invalid_request');
    }
  }

  static void _validateLease(ProfileSyncLease lease, int? ttl) {
    _validateIds(lease.profileId, lease.deviceId, ttl);
    if (lease.fencingToken <= 0) {
      throw const ProfileSyncLeaseException('invalid_request');
    }
  }
}
