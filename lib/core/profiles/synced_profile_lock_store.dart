import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'profile_lock_remote.dart';
import 'profile_lock_store.dart';
import 'offline_profile_pin.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// The VPS authorizes cloud access. A device-only verifier permits local
/// access with the last PIN accepted here. Legacy PINs are migrated online.
class SyncedProfileLockStore extends ProfileLockStore {
  SyncedProfileLockStore({
    required ProfileLockRemote remote,
    required String? Function() currentUserId,
    super.storage,
    super.biometrics,
    this.onGrantsChanged,
    this.isolateGuestData,
    this.isOffline,
  }) : _remote = remote,
       _currentUserId = currentUserId,
       _secure = storage ?? const FlutterSecureStorage();

  final ProfileLockRemote _remote;
  final String? Function() _currentUserId;
  final FlutterSecureStorage _secure;
  final void Function(Map<String, String>)? onGrantsChanged;
  final Future<void> Function()? isolateGuestData;
  final bool Function()? isOffline;
  final _grants = <String, ({String token, int version, DateTime expires})>{};
  final _versions = <String, int>{};
  final _recoveryCodes = <String, String>{};
  final _offlineUnlocked = <String, int>{};
  // Profiles unlocked by their legacy local PIN while no sync
  // server is configured (sync_unavailable fallback in verify).
  final _localUnlocked = <String>{};
  late final _offlinePins = OfflineProfilePin(_secure);
  String? _owner;
  int _lockRevision = 0;

  Future<Map<String, dynamic>> _request(
    String action, {
    ProfileId? profileId,
    String? pin,
    String? newPin,
    String? secret,
  }) async {
    final owner = _checkOwner();
    if (owner == null) throw const ProfileLockException('sign_in_required');
    try {
      final result = await _remote.request(
        action,
        profileId: profileId,
        pin: pin,
        newPin: newPin,
        secret: secret,
      );
      if (_checkOwner() != owner) {
        throw const ProfileLockException('session_changed');
      }
      return result;
    } on ProfileLockException {
      rethrow;
    } catch (_) {
      throw const ProfileLockException('online_required');
    }
  }

  String? _checkOwner() {
    final owner = _currentUserId();
    if (owner != _owner) {
      _owner = owner;
      _lockRevision++;
      _grants.clear();
      _versions.clear();
      _recoveryCodes.clear();
      _offlineUnlocked.clear();
      _localUnlocked.clear();
      super.clearSwitchApprovals();
      onGrantsChanged?.call(const {});
    }
    return owner;
  }

  String _key(String kind, ProfileId profileId) {
    final owner = _checkOwner();
    if (owner == null) throw const ProfileLockException('sign_in_required');
    return 'synced_profile_${kind}_${Uri.encodeComponent(owner)}_${Uri.encodeComponent(profileId)}';
  }

  Map<String, String> get grantHeaders {
    _checkOwner();
    final now = DateTime.now().toUtc();
    return {
      for (final entry in _grants.entries)
        if (entry.value.expires.isAfter(now) &&
            entry.value.version == _versions[entry.key])
          entry.key: entry.value.token,
    };
  }

  Future<Map<String, dynamic>?> _read(String key) async {
    final raw = await _secure.read(key: key);
    if (raw == null) return null;
    final value = jsonDecode(raw);
    if (value is! Map) {
      throw const FormatException('Invalid profile lock status');
    }
    return Map<String, dynamic>.from(value);
  }

  Future<void> _cacheStatus(EntityId id, Map<String, dynamic> status) async {
    final owner = _checkOwner();
    _lockRevision++;
    final statusKey = _key('status', ProfileId(id));
    final deviceKey = _key('device', ProfileId(id));
    final offlineKey = _key('offline_pin', ProfileId(id));
    if (status['locked'] is! bool) {
      throw const ProfileLockException('invalid_response');
    }
    final version = (status['version'] as num?)?.toInt();
    if (status['locked'] == true && version == null) {
      throw const ProfileLockException('invalid_response');
    }
    _offlineUnlocked.remove(id);
    if (status['locked'] == false ||
        !await _offlinePins.hasVersion(offlineKey, version!)) {
      await _offlinePins.delete(offlineKey);
      if (_checkOwner() != owner) {
        throw const ProfileLockException('session_changed');
      }
    }
    if (status['locked'] == false) {
      _versions.remove(id);
      await _secure.delete(key: deviceKey);
      if (_checkOwner() != owner) {
        throw const ProfileLockException('session_changed');
      }
    }
    if (version != null) _versions[id] = version;
    if (status['locked'] == false || _grants[id]?.version != version) {
      _grants.remove(id);
      onGrantsChanged?.call(grantHeaders);
    }
    try {
      await _secure.write(
        key: statusKey,
        value: jsonEncode({'locked': status['locked'], 'version': version}),
      );
    } catch (_) {
      // A failed refresh must not leave an older unlocked status trusted.
      await _secure.delete(key: statusKey);
      rethrow;
    }
    if (_checkOwner() != owner) {
      throw const ProfileLockException('session_changed');
    }
  }

  Future<Map<String, dynamic>> _status(EntityId id) async {
    final owner = _checkOwner();
    if (owner == null) {
      throw const ProfileLockException('sign_in_required');
    }
    final result = await _request('status', profileId: ProfileId(id));
    await _cacheStatus(id, result);
    if (_checkOwner() != owner) {
      throw const ProfileLockException('session_changed');
    }
    return result;
  }

  Future<Map<String, dynamic>> _entryStatus(EntityId id) async {
    final owner = _checkOwner();
    if (owner == null) throw const ProfileLockException('sign_in_required');
    final statusKey = _key('status', ProfileId(id));
    // Boot already probed the network dead: the status RPC below would hang
    // ~15s before landing on this same cache fallback. Go straight there.
    if (isOffline?.call() == true) return _cachedStatus(id, owner, statusKey);
    try {
      return await _status(id);
    } on ProfileLockException catch (error) {
      if (error.code == 'online_required') {
        return _cachedStatus(id, owner, statusKey);
      }
      if (error.code == 'sync_unavailable') {
        // Shipped builds carry no VPS_SYNC_URL, so the synced-lock RPC
        // can never answer. That must degrade to whatever lock state
        // this device already knows (cached synced status, legacy
        // local PIN) instead of trapping every signed-in user on the
        // launch error screen. A cached locked status stays locked
        // and still demands its PIN below.
        return _cachedStatus(id, owner, statusKey, syncUnavailable: true);
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _cachedStatus(
    EntityId id,
    String owner,
    String statusKey, {
    bool syncUnavailable = false,
  }) async {
    final saved = await _read(statusKey);
    if (_checkOwner() != owner) {
      throw const ProfileLockException('session_changed');
    }
    if (saved == null) {
      // No synced lock was ever recorded on this device and no sync
      // server is configured to ask: there is no lock to enforce
      // here. (Offline with a configured server still fails closed.)
      if (syncUnavailable) return {'locked': false};
      throw const ProfileLockException('offline_pin_unavailable');
    }
    if (saved['locked'] is! bool ||
        (saved['locked'] == true && saved['version'] is! int)) {
      throw const ProfileLockException('invalid_response');
    }
    if (saved['version'] is int) _versions[id] = saved['version'] as int;
    return saved;
  }

  @override
  Future<int?> pinLength(ProfileId profileId) async {
    final owner = _checkOwner();
    final version = _versions[profileId];
    if (owner == null || version == null) return null;
    final length = await _offlinePins.pinLength(
      _key('offline_pin', profileId),
      version,
    );
    return _checkOwner() == owner && _versions[profileId] == version
        ? length
        : null;
  }

  Future<void> _rememberPin(EntityId id, String pin) async {
    final owner = _checkOwner();
    final key = _key('offline_pin', ProfileId(id));
    final version = _versions[id]!;
    try {
      await _offlinePins.save(key, pin, version);
    } catch (_) {
      lockEntry(ProfileId(id));
      rethrow;
    }
    if (_checkOwner() != owner || _versions[id] != version) {
      await _offlinePins.delete(key);
      throw const ProfileLockException('session_changed');
    }
  }

  Future<bool> _verifyOffline(EntityId id, String pin) async {
    final owner = _checkOwner();
    final revision = _lockRevision;
    final statusKey = _key('status', ProfileId(id));
    final pinKey = _key('offline_pin', ProfileId(id));
    final status = await _read(statusKey);
    if (_checkOwner() != owner || _lockRevision != revision) {
      throw const ProfileLockException('session_changed');
    }
    if (status?['locked'] != true || status?['version'] is! int) {
      throw const ProfileLockException('offline_pin_unavailable');
    }
    final version = status!['version'] as int;
    final valid = await _offlinePins.verify(pinKey, pin, version);
    if (_checkOwner() != owner || _lockRevision != revision) {
      throw const ProfileLockException('session_changed');
    }
    if (valid) {
      _versions[id] = version;
      _offlineUnlocked[id] = version;
    }
    return valid;
  }

  @override
  Future<bool> isLocked(ProfileId profileId) async {
    if (_checkOwner() == null) {
      final saved = await _secure.readAll();
      if (_checkOwner() != null) {
        throw const ProfileLockException('session_changed');
      }
      var protectedData = saved.containsKey('profile_lock_$profileId');
      for (final entry in saved.entries) {
        if (entry.key.startsWith('synced_profile_status_') &&
            entry.key.endsWith('_${Uri.encodeComponent(profileId)}')) {
          try {
            final status = jsonDecode(entry.value);
            if (status is! Map || status['locked'] != false) {
              protectedData = true;
            }
          } on FormatException {
            protectedData = true;
          }
        }
      }
      if (protectedData) {
        final isolate = isolateGuestData;
        if (isolate == null) {
          throw const ProfileLockException('sign_in_required');
        }
        await isolate();
        if (_checkOwner() != null) {
          throw const ProfileLockException('session_changed');
        }
      }
      return false;
    }
    final status = await _entryStatus(EntityId(profileId));
    return status['locked'] == true || await super.isLocked(profileId);
  }

  @override
  Future<Set<String>> lockedProfileIds(Iterable<EntityId> ids) async {
    final owner = _checkOwner();
    if (owner == null) return {};
    final requested = ids.toSet();
    if (requested.isEmpty) return {};
    final saved = await _secure.readAll();
    if (_checkOwner() != owner) return {};
    final legacy = {
      for (final id in requested)
        if (saved.containsKey('profile_lock_$id')) id,
    };
    if (isOffline?.call() != true) {
      try {
        final result = await _request('status');
        final profiles = result['profiles'];
        if (profiles is List) {
          return {
            ...legacy,
            for (final profile in profiles)
              if (profile is Map &&
                  profile['locked'] == true &&
                  requested.contains(profile['profile_id']))
                profile['profile_id'] as String,
          };
        }
      } on ProfileLockException catch (error) {
        // sync_unavailable: no sync server in this build — fall
        // through to legacy + cached lock badges instead of failing
        // the whole picker.
        if (error.code != 'online_required' &&
            error.code != 'sync_unavailable') {
          rethrow;
        }
      }
    }
    if (_checkOwner() != owner) return {};
    return {
      ...legacy,
      for (final id in requested)
        if (_hasCachedLockBadge(saved[_key('status', ProfileId(id))])) id,
    };
  }

  bool _hasCachedLockBadge(String? raw) {
    if (raw == null) return false;
    try {
      final status = jsonDecode(raw);
      return status is Map && status['locked'] == true;
    } on FormatException {
      return false;
    }
  }

  @override
  bool isUnlocked(ProfileId profileId) {
    final online = grantHeaders.containsKey(profileId);
    return online ||
        _localUnlocked.contains(profileId) ||
        (_offlineUnlocked.containsKey(profileId) &&
            _offlineUnlocked[profileId] == _versions[profileId]);
  }

  @override
  void lockEntry(ProfileId profileId) {
    _checkOwner();
    _lockRevision++;
    _grants.remove(profileId);
    _offlineUnlocked.remove(profileId);
    _localUnlocked.remove(profileId);
    super.lockEntry(profileId);
    onGrantsChanged?.call(grantHeaders);
  }

  @override
  Future<bool> needsLegacyPin(ProfileId profileId) async =>
      await super.isLocked(profileId) &&
      (await _entryStatus(EntityId(profileId)))['locked'] == true;

  Future<void> _accept(EntityId id, Map<String, dynamic> result) async {
    final owner = _checkOwner();
    await _cacheStatus(id, result);
    if (_checkOwner() != owner) {
      throw const ProfileLockException('session_changed');
    }
    final token = result['grant_token'] as String?;
    final expires = DateTime.tryParse(result['expires_at'] as String? ?? '');
    final version = (result['version'] as num?)?.toInt();
    if (token == null ||
        !RegExp(r'^[0-9a-f]{64}$').hasMatch(token) ||
        expires == null ||
        version == null ||
        !expires.isAfter(DateTime.now())) {
      throw const ProfileLockException('invalid_response');
    }
    _grants[id] = (token: token, version: version, expires: expires);
    final recovery = result['recovery_code'] as String?;
    if (recovery != null) _recoveryCodes[id] = recovery;
    onGrantsChanged?.call(grantHeaders);
  }

  @override
  Future<bool> verify(ProfileId profileId, String pin, {String? localPin}) async {
    var legacyVerified = false;
    try {
      final owner = _checkOwner();
      final hasLegacy = await super.isLocked(profileId);
      final originalPin = localPin == null || localPin.trim().isEmpty
          ? pin
          : localPin.trim();
      if (hasLegacy && !await super.verify(profileId, originalPin)) {
        return false;
      }
      legacyVerified = hasLegacy;
      if (_checkOwner() != owner) {
        throw const ProfileLockException('session_changed');
      }
      final result = hasLegacy && (await _status(EntityId(profileId)))['locked'] == false
          ? await _request('set', profileId: profileId, newPin: pin)
          : await _request('unlock', profileId: profileId, pin: pin);
      if (result['locked'] == false) {
        await _cacheStatus(EntityId(profileId), result);
        throw const ProfileLockException('not_locked');
      }
      await _accept(EntityId(profileId), result);
      await _rememberPin(EntityId(profileId), pin);
      if (hasLegacy) await super.clear(profileId);
      return true;
    } on ProfileLockException catch (error) {
      if (error.code == 'verification_failed') return false;
      if (error.code == 'online_required') {
        return _verifyOffline(EntityId(profileId), pin);
      }
      if (error.code == 'sync_unavailable') {
        // No sync server in this build: the local PIN is the lock.
        // A legacy PIN already verified above is sufficient proof;
        // otherwise fall back to the cached offline verifier, which
        // still rejects a wrong PIN.
        if (legacyVerified) {
          _localUnlocked.add(profileId);
          return true;
        }
        return _verifyOffline(EntityId(profileId), pin);
      }
      rethrow;
    } catch (_) {
      throw const ProfileLockException('online_required');
    }
  }

  @override
  Future<bool> setPin(
    ProfileId profileId,
    String pin, {
    String? currentPin,
  }) async {
    if (!ProfileLockStore.isValidNewPin(pin)) return false;
    if (_checkOwner() == null) {
      throw const ProfileLockException('sign_in_required');
    }
    if (await super.isLocked(profileId) &&
        !await super.verify(profileId, currentPin ?? '')) {
      throw const ProfileLockException('verification_failed');
    }
    try {
      final result = await _request(
        'set',
        profileId: profileId,
        pin: currentPin,
        newPin: pin,
      );
      await _accept(EntityId(profileId), result);
      await _rememberPin(EntityId(profileId), pin);
      await super.clear(profileId);
      await _secure.delete(key: _key('device', profileId));
      return true;
    } on ProfileLockException catch (error) {
      if (error.code != 'sync_unavailable') rethrow;
      // No sync server in this build: keep the lock working as a
      // device-local PIN. Replacing an existing lock still demands
      // the current PIN first (legacy check above, cached synced
      // lock verified here), never a silent takeover.
      if (await isLocked(profileId) && !isUnlocked(profileId)) {
        if (!await verify(profileId, currentPin ?? '')) {
          throw const ProfileLockException('verification_failed');
        }
      }
      await _forgetSyncedLock(profileId);
      final ok = await super.setPin(profileId, pin);
      if (ok) _localUnlocked.add(profileId);
      return ok;
    }
  }

  /// Drops cached synced-lock state so the legacy local PIN (if any)
  /// is the only lock left on this device.
  Future<void> _forgetSyncedLock(ProfileId profileId) async {
    _grants.remove(profileId);
    _versions.remove(profileId);
    _recoveryCodes.remove(profileId);
    _offlineUnlocked.remove(profileId);
    await _secure.delete(key: _key('status', profileId));
    await _secure.delete(key: _key('device', profileId));
    await _secure.delete(key: _key('offline_pin', profileId));
  }

  @override
  Future<void> clear(ProfileId profileId, {String? pin}) async {
    if (_checkOwner() == null) {
      throw const ProfileLockException('sign_in_required');
    }
    try {
      await _request('remove', profileId: profileId, pin: pin);
    } on ProfileLockException catch (error) {
      if (error.code != 'sync_unavailable') rethrow;
      // Local-only lock removal: still demands the PIN when locked.
      if (await isLocked(profileId) && !isUnlocked(profileId)) {
        if (!await verify(profileId, pin ?? '')) {
          throw const ProfileLockException('verification_failed');
        }
      }
      await _forgetSyncedLock(profileId);
      _localUnlocked.remove(profileId);
      await super.clear(profileId);
      return;
    }
    _grants.remove(profileId);
    _versions.remove(profileId);
    _recoveryCodes.remove(profileId);
    await _cacheStatus(EntityId(profileId), {'locked': false});
    await _secure.delete(key: _key('device', profileId));
    await super.clear(profileId);
  }

  @override
  String? takeRecoveryCode(ProfileId profileId) =>
      _recoveryCodes.remove(profileId);

  @override
  Future<bool> recover(
    ProfileId profileId,
    String code,
    String newPin, {
    String? localPin,
  }) async {
    if (!ProfileLockStore.isValidNewPin(newPin)) {
      throw const ProfileLockException('invalid_pin');
    }
    if (await super.isLocked(profileId) &&
        !await super.verify(profileId, localPin ?? '')) {
      throw const ProfileLockException('verification_failed');
    }
    if (_checkOwner() == null) {
      throw const ProfileLockException('sign_in_required');
    }
    final result = await _request(
      'recover',
      profileId: profileId,
      newPin: newPin,
      secret: code.trim().toLowerCase(),
    );
    await _accept(EntityId(profileId), result);
    await _rememberPin(EntityId(profileId), newPin);
    await super.clear(profileId);
    await _secure.delete(key: _key('device', profileId));
    return true;
  }

  @override
  Future<bool> biometricEnabled(ProfileId profileId) async {
    if (_checkOwner() == null) return false;
    final device = await _read(_key('device', profileId));
    return device?['token'] is String &&
        (!_versions.containsKey(profileId) ||
            device?['version'] == _versions[profileId]);
  }

  @override
  Future<bool> canUnlockWithBiometrics(ProfileId profileId) async =>
      !await super.isLocked(profileId) &&
      await biometricEnabled(profileId) &&
      await canUseBiometrics;

  @override
  Future<void> setBiometricEnabled(
    ProfileId profileId,
    bool enabled, {
    String? pin,
  }) async {
    final owner = _checkOwner();
    if (owner == null) {
      throw const ProfileLockException('sign_in_required');
    }
    final deviceKey = _key('device', profileId);
    if (!enabled) {
      final device = await _read(deviceKey);
      if (_checkOwner() != owner) {
        throw const ProfileLockException('session_changed');
      }
      await _secure.delete(key: deviceKey);
      if (_checkOwner() != owner) {
        throw const ProfileLockException('session_changed');
      }
      if (device?['token'] is String) {
        try {
          await _request(
            'device_remove',
            profileId: profileId,
            secret: device!['token'] as String,
          );
        } catch (_) {
          /* Local removal already disables this device. */
        }
      }
      return;
    }
    if (!await verify(profileId, pin ?? '')) {
      throw const ProfileLockException('verification_failed');
    }
    if (!await super.authenticateBiometric(
      'Konfirmasi sidik jari untuk profil ini',
      profileId: profileId,
    )) {
      throw const ProfileLockException('biometric_cancelled');
    }
    if (_checkOwner() != owner) {
      throw const ProfileLockException('session_changed');
    }
    final result = await _request(
      'device_enroll',
      profileId: profileId,
      pin: pin,
    );
    final token = result['device_token'] as String?;
    if (token == null || !RegExp(r'^[0-9a-f]{64}$').hasMatch(token)) {
      throw const ProfileLockException('invalid_response');
    }
    await _accept(EntityId(profileId), result);
    if (_checkOwner() != owner) {
      throw const ProfileLockException('session_changed');
    }
    await _secure.write(
      key: deviceKey,
      value: jsonEncode({'token': token, 'version': result['version']}),
      iOptions: const IOSOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
      ),
      mOptions: const MacOsOptions(
        accessibility: KeychainAccessibility.first_unlock_this_device,
      ),
    );
  }

  @override
  Future<bool> authenticateBiometric(String reason, {ProfileId? profileId}) async {
    final owner = _checkOwner();
    if (owner == null || profileId == null) return false;
    final deviceKey = _key('device', profileId);
    if (!await canUnlockWithBiometrics(profileId)) return false;
    if (_checkOwner() != owner) {
      throw const ProfileLockException('session_changed');
    }
    await _entryStatus(EntityId(profileId));
    final revision = _lockRevision;
    if (_checkOwner() != owner) {
      throw const ProfileLockException('session_changed');
    }
    if (!await canUnlockWithBiometrics(profileId)) return false;
    if (_checkOwner() != owner) {
      throw const ProfileLockException('session_changed');
    }
    if (!await super.authenticateBiometric(reason, profileId: profileId)) {
      return false;
    }
    if (_checkOwner() != owner || _lockRevision != revision) {
      throw const ProfileLockException('session_changed');
    }
    final device = await _read(deviceKey);
    if (_checkOwner() != owner) {
      throw const ProfileLockException('session_changed');
    }
    final Map<String, dynamic> result;
    try {
      result = await _request(
        'device_unlock',
        profileId: profileId,
        secret: device?['token'] as String?,
      );
    } on ProfileLockException catch (error) {
      if (error.code != 'online_required' &&
          error.code != 'sync_unavailable') {
        rethrow;
      }
      final pinKey = _key('offline_pin', profileId);
      final version = _versions[profileId];
      final available =
          version != null &&
          device?['version'] == version &&
          await _offlinePins.hasVersion(pinKey, version);
      if (_checkOwner() != owner || _lockRevision != revision) {
        throw const ProfileLockException('session_changed');
      }
      if (!available) {
        throw const ProfileLockException('offline_pin_unavailable');
      }
      _offlineUnlocked[profileId] = version;
      return true;
    }
    if (_checkOwner() != owner) {
      throw const ProfileLockException('session_changed');
    }
    await _accept(EntityId(profileId), result);
    return true;
  }

  @override
  Future<void> forgetDeletedProfile(String owner, ProfileId profileId) async {
    final suffix =
        '${Uri.encodeComponent(owner)}_${Uri.encodeComponent(profileId)}';
    await _secure.delete(key: 'synced_profile_status_$suffix');
    await _secure.delete(key: 'synced_profile_device_$suffix');
    await _secure.delete(key: 'synced_profile_offline_pin_$suffix');
    if (_checkOwner() == owner) {
      _versions.remove(profileId);
      _recoveryCodes.remove(profileId);
      lockEntry(profileId);
      await super.clear(profileId);
    }
  }

  Future<void> requireBackupAccess() async {
    final owner = _checkOwner();
    final saved = await _secure.readAll();
    final prefix = owner == null ? null : _key('status', ProfileId(''));
    for (final entry in saved.entries) {
      if (entry.key.startsWith('profile_lock_')) {
        throw const ProfileLockException('profile_locked');
      }
      if (!entry.key.startsWith('synced_profile_status_')) continue;
      final value = jsonDecode(entry.value);
      if (value is! Map || value['locked'] is! bool) {
        throw const ProfileLockException('invalid_response');
      }
      if (prefix == null || !entry.key.startsWith(prefix)) {
        throw const ProfileLockException('backup_other_account');
      }
    }
    if (owner == null) return;
    final status = await _request('status');
    final profiles = status['profiles'];
    if (profiles is! List) {
      throw const ProfileLockException('invalid_response');
    }
    for (final value in profiles) {
      if (value is! Map || value['profile_id'] is! String) {
        throw const ProfileLockException('invalid_response');
      }
      await _cacheStatus(
        EntityId(value['profile_id'] as String),
        Map<String, dynamic>.from(value),
      );
    }
    await _request('backup_access');
  }
}
