import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestClient, PostgrestException;
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class ProfileLockException implements Exception {
  const ProfileLockException(this.code, {this.retryAfter});
  final String code;
  final int? retryAfter;

  String get message => switch (code) {
    'biometric_cancelled' =>
      'Fingerprint was not enabled. Try again or cancel.',
    'invalid_pin' => 'Choose a 4 or 6 digit PIN.',
    'verification_failed' => 'Incorrect PIN or recovery code.',
    'rate_limited' => 'Too many attempts. Please try again later.',
    'sign_in_required' => 'Sign in to use a synced profile lock.',
    'sync_unavailable' =>
      'Synced profile locks are unavailable until a sync server '
      'for this sign-in is configured.',
    'online_required' =>
      'Connect to the internet to check this profile’s lock.',
    'offline_pin_unavailable' =>
      'Connect once and unlock this profile with its PIN to enable offline access on this device.',
    'device_limit' =>
      'Too many fingerprint devices. Change the PIN to reset them.',
    'profile_not_found' => 'This profile is no longer available.',
    'profile_locked' =>
      'Unlock every locked profile before accessing a full backup.',
    'backup_other_account' =>
      'This device has profile data from another account. A full backup cannot verify that account’s locks.',
    _ => 'Could not check the profile lock. Please try again.',
  };
  @override
  String toString() => 'ProfileLockException($code)';
}

abstract interface class ProfileLockRemote {
  Future<Map<String, dynamic>> request(
    String action, {
    ProfileId? profileId,
    String? pin,
    String? newPin,
    String? secret,
  });
}

class PostgrestProfileLockRemote implements ProfileLockRemote {
  PostgrestProfileLockRemote(
    this._client,
    this._accessToken, {
    bool syncAvailable = Environment.vpsSyncConfigured,
  }) : _syncAvailable = syncAvailable;
  final PostgrestClient _client;
  final String? Function() _accessToken;
  final bool _syncAvailable;

  @override
  Future<Map<String, dynamic>> request(
    String action, {
    ProfileId? profileId,
    String? pin,
    String? newPin,
    String? secret,
  }) async {
    // R61/C5: the profile PIN lock RPC still lives on the previous
    // VPS, which does not trust owner-project tokens; unless
    // VPS_SYNC_URL is explicitly configured, say sync_unavailable
    // instead of reporting sign_in_required for a signed-in user.
    // (Cloud data sync itself moved to the hutatsu-sync Worker.)
    if (!_syncAvailable) {
      throw const ProfileLockException('sync_unavailable');
    }
    final token = _accessToken();
    if (token == null || token.isEmpty) {
      throw const ProfileLockException('sign_in_required');
    }
    final Object? result;
    try {
      result = await _client
          .setAuth(token)
          .rpc(
            'profile_lock',
            params: {
              'p_action': action,
              'p_profile_id': profileId,
              'p_pin': pin,
              'p_new_pin': newPin,
              'p_secret': secret,
            },
          )
          .timeout(const Duration(seconds: 15));
    } on PostgrestException catch (error) {
      if (error.code == 'PT403') {
        throw const ProfileLockException('profile_locked');
      }
      if (error.code == 'PGRST301' || error.code == 'PGRST303') {
        throw const ProfileLockException('sign_in_required');
      }
      throw const ProfileLockException('online_required');
    } catch (_) {
      // Never include RPC parameters or HTTP bodies in errors: they contain credentials.
      throw const ProfileLockException('online_required');
    }
    if (result is! Map) throw const ProfileLockException('invalid_response');
    final response = Map<String, dynamic>.from(result);
    if (response['ok'] != true) {
      throw ProfileLockException(
        response['error'] as String? ?? 'invalid_response',
        retryAfter: (response['retry_after'] as num?)?.toInt(),
      );
    }
    return response;
  }
}
