import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestClient, PostgrestException;

/// Cloudflare C4 client seam for the profile sync lease
/// (`profile_lease_*` RPCs, migration 20261218010000).
///
/// Endpoint decision (explicit): the lease RPCs live on the owner's
/// own Supabase project and are called directly against that project,
/// where `auth.uid()` is the signed-in user. They are not served by
/// the VPS sync endpoint, so this seam deliberately has no VPS sync
/// availability gate. Wiring (C5) MUST pass a [PostgrestClient] for
/// the owner's Supabase project — the same project that issued the
/// access token returned by the token callback — never a client for
/// another backend, whose `auth.uid()` would be a different (or no)
/// user.
///
/// Honest scope: this is only the typed client. There is no UI and it
/// is NOT wired into sync yet — that is C5. Ordinary push sync does
/// not take this lock; a lease is only for genuinely exclusive
/// operations, and a protected server write must assert the fencing
/// token inside the same database transaction as the write (see
/// [ProfileSyncLeaseRemote.assertHeld]: a standalone client-side
/// assert is an advisory pre-check only, not protection for a later
/// separate write).
///
/// Per-device serialization: re-acquiring from the same device raises
/// the fencing token and thereby invalidates every other in-flight
/// operation from that same device. Callers must serialize lease
/// operations per (profile, device); concurrent operations from one
/// device are not independent holders.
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

  /// Estimated local deadline for this lease, NOT the server's
  /// wall-clock expiry timestamp. It is computed from the server's
  /// own remaining lifetime (`expires_at - server_now` in the RPC
  /// answer) anchored to the local clock when the answer arrived, so
  /// a skewed device clock neither extends nor kills the lease. It
  /// is still an estimate: network latency after the server stamped
  /// `server_now` eats into the real remaining time.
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
  /// Always clamped to 1..300 by the client.
  final int? retryAfter;

  String get message => switch (code) {
    'lease_held' =>
      'This profile is in use on another device. Try again shortly.',
    'lease_lost' =>
      'This device no longer holds the profile lease. Acquire it again.',
    'sign_in_required' => 'Sign in to use a synced profile lease.',
    'sync_unavailable' =>
      'Synced profile leases are unavailable right now. '
          'Try again later.',
    'invalid_request' => 'The profile lease request was not valid.',
    'online_required' =>
      'Connect to the internet to manage this profile lease.',
    _ => 'Could not manage the profile lease. Please try again.',
  };

  @override
  String toString() => 'ProfileSyncLeaseException($code)';
}

abstract interface class ProfileSyncLeaseRemote {
  /// Acquires the lease, or re-acquires it from the same device
  /// (which raises the fencing token and invalidates other in-flight
  /// operations from this device — serialize per device), or takes
  /// over an expired lease. Fails with `lease_held` (with
  /// [ProfileSyncLeaseException.retryAfter]) while another device —
  /// or a protected-write transaction asserting the lease — holds it.
  Future<ProfileSyncLease> acquire({
    required String profileId,
    required String deviceId,
    int ttlSeconds = 90,
  });

  /// Extends [lease]; never shortens it (a smaller TTL than the
  /// remaining lifetime keeps the later expiry). Fails with
  /// `lease_lost` once it has expired (the caller must acquire again
  /// so the fencing token rises), or `lease_held` with a retry delay
  /// while a protected-write transaction holds the row.
  Future<ProfileSyncLease> heartbeat(
    ProfileSyncLease lease, {
    int ttlSeconds = 90,
  });

  /// Releases [lease]. Fails with `lease_held` and a retry delay if a
  /// protected-write transaction still holds the row; the release has
  /// not happened in that case and must be retried.
  Future<void> release(ProfileSyncLease lease);

  /// Advisory pre-check that [lease] is still current.
  ///
  /// A standalone assert RPC is its own transaction: the server's
  /// row share lock is released with the response, so this result
  /// protects nothing by itself. Real protection exists only when
  /// the server-side protected-write RPC (C5) asserts the fencing
  /// token inside the same database transaction as the write; then a
  /// competing acquire/heartbeat/release waits for that transaction
  /// instead of interleaving with it.
  Future<ProfileSyncLease> assertHeld(ProfileSyncLease lease);
}

class PostgrestProfileSyncLeaseRemote implements ProfileSyncLeaseRemote {
  /// [client] must be a [PostgrestClient] for the owner's Supabase
  /// project — the same project that issued the access token from
  /// [accessToken] — because the lease RPCs live there and scope
  /// every row to that project's `auth.uid()`. Passing a client for
  /// any other backend (for example the VPS sync endpoint) would
  /// call RPCs that do not exist there or scope to the wrong user.
  ///
  /// [available] defaults to true because the endpoint is the owner
  /// Supabase project itself, not an optional sync server; it exists
  /// only as a degradation/test switch. When false, every call fails
  /// with `sync_unavailable` without contacting the server.
  PostgrestProfileSyncLeaseRemote(
    this._client,
    this._accessToken, {
    bool available = true,
    DateTime Function() now = DateTime.now,
  }) : _available = available,
       _now = now;

  final PostgrestClient _client;
  final String? Function() _accessToken;
  final bool _available;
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
    // Strict success shape: the echoed token must be exactly this
    // lease's token, and expires_at must be a real timestamp no
    // later than server_now (a released lease is expired by
    // definition). Anything else is not proof the release happened.
    final token = _asToken(response['fencing_token']);
    final expiresAt = _asTimestamp(response['expires_at']);
    final serverNow = _asTimestamp(response['server_now']);
    if (token != lease.fencingToken ||
        expiresAt == null ||
        serverNow == null ||
        expiresAt.isAfter(serverNow)) {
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
    // Degradation/test switch only; the lease endpoint is the owner
    // Supabase project itself, so there is no sync-server gate here.
    if (!_available) {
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
      // Never include RPC parameters or HTTP bodies in errors.
      throw switch (error.code) {
        // lock_not_available: a protected-write transaction (or a
        // competing lease writer) held the row past lock_timeout.
        // Contention, not loss: retry shortly.
        '55P03' => const ProfileSyncLeaseException(
          'lease_held',
          retryAfter: 2,
        ),
        // RPC missing from the schema cache, or execute not granted:
        // the lease service is not deployed for this client.
        'PGRST202' || '42501' => const ProfileSyncLeaseException(
          'sync_unavailable',
        ),
        'PGRST301' || 'PGRST303' => const ProfileSyncLeaseException(
          'sign_in_required',
        ),
        _ => const ProfileSyncLeaseException('online_required'),
      };
    } catch (_) {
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
        // Held answers carry server_now like successes do; without a
        // parseable one the answer is not the contract shape.
        if (_asTimestamp(response['server_now']) == null) {
          throw const ProfileSyncLeaseException('invalid_response');
        }
        final raw = response['retry_after'];
        if (raw is! num || raw != raw.roundToDouble()) {
          throw const ProfileSyncLeaseException('invalid_response');
        }
        // Clamp instead of trusting: a buggy or hostile answer must
        // not make the caller retry instantly or wait forever.
        retryAfter = raw.clamp(1, 300).toInt();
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
    final expiresAt = _asTimestamp(response['expires_at']);
    final serverNow = _asTimestamp(response['server_now']);
    if (expiresAt == null || serverNow == null) {
      throw const ProfileSyncLeaseException('invalid_response');
    }
    // Remaining lifetime on the server's clock, anchored to the
    // local clock: a device clock skewed by minutes must neither
    // reject a live lease nor believe it lives longer than it does.
    // The server caps TTL at 300s, so a remaining lifetime outside
    // (0, 300] seconds is not a lease this contract issued.
    final remaining = expiresAt.difference(serverNow);
    if (remaining <= Duration.zero ||
        remaining > const Duration(seconds: 300)) {
      throw const ProfileSyncLeaseException('invalid_response');
    }
    return ProfileSyncLease(
      profileId: profileId,
      deviceId: deviceId,
      fencingToken: token,
      expiresAt: _now().add(remaining),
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

  static DateTime? _asTimestamp(Object? raw) =>
      raw is String ? DateTime.tryParse(raw) : null;

  static void _validateIds(String profileId, String deviceId, int? ttl) {
    // Whitespace-padded ids are rejected, never trimmed into a
    // different id than the caller asked for; the server applies the
    // same rule (btrim(id) <> id is invalid_request).
    bool badId(String value) =>
        value.trim().isEmpty ||
        value != value.trim() ||
        value.length > 128;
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
