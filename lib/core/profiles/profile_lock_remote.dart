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
      'Sidik jari belum aktif. Coba lagi atau batalkan.',
    'invalid_pin' => 'Pilih PIN 4 atau 6 digit.',
    'verification_failed' => 'PIN atau kode pemulihan salah.',
    'rate_limited' => 'Terlalu banyak percobaan. Coba lagi nanti.',
    'sign_in_required' => 'Masuk dulu untuk memakai kunci profil.',
    'sync_unavailable' =>
      'Kunci profil tersinkron belum tersedia di aplikasi ini. '
      'Kunci PIN lokal di perangkat ini tetap berlaku.',
    'online_required' =>
      'Sambungkan ke internet untuk memeriksa kunci profil ini.',
    'offline_pin_unavailable' =>
      'Sambungkan ke internet sekali lalu buka profil ini dengan '
      'PIN-nya untuk mengaktifkan akses offline di perangkat ini.',
    'device_limit' =>
      'Terlalu banyak perangkat sidik jari. Ganti PIN untuk '
      'mengatur ulangnya.',
    'profile_not_found' => 'Profil ini sudah tidak tersedia.',
    'profile_locked' =>
      'Buka semua profil terkunci sebelum mengakses cadangan penuh.',
    'backup_other_account' =>
      'Perangkat ini punya data profil dari akun lain. Cadangan '
      'penuh tidak bisa memeriksa kunci akun itu.',
    _ => 'Kunci profil belum bisa diperiksa. Coba lagi.',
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
