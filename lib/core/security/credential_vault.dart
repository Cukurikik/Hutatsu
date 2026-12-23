import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Backend for [CredentialVault]: the platform keystore in production,
/// a fake in tests. Implementations must throw on failure; the vault
/// never falls back to plaintext storage.
abstract interface class SecureKeyValueBackend {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<Map<String, String>> readAll();
}

/// [SecureKeyValueBackend] over flutter_secure_storage (Android
/// Keystore RSA-OAEP + AES-GCM by default in v10+, iOS/macOS
/// Keychain). Same options as DiscordTokenStore.
class FlutterSecureStorageBackend implements SecureKeyValueBackend {
  const FlutterSecureStorageBackend([
    this._storage = const FlutterSecureStorage(aOptions: AndroidOptions()),
  ]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<Map<String, String>> readAll() => _storage.readAll();
}

/// AY58: account-scoped credential storage outside plaintext Hive.
///
/// OAuth/tracker tokens historically lived in untyped Hive boxes
/// (`anilist`, `mal`, `simkl`, `betaseries`, `mangabaka`), readable
/// by anything with the box file and carried by Auto Backup until
/// the backup-rule exclusion landed. New writes go here instead:
/// keys are scoped per account so switching accounts, logging out
/// or deleting an account can wipe exactly that account's secrets
/// ([wipeAccount]) with no cross-account leak, and [migrateLegacy]
/// moves an existing plaintext token in, verifies the readback,
/// and only then deletes the legacy copy. A failed vault write
/// throws and keeps the legacy value: fail-closed, never a silent
/// plaintext fallback.
///
/// Wiring each tracker service to this vault is board work owned
/// by the tracker territory; this class is the proven foundation.
class CredentialVault {
  CredentialVault(this._backend);

  final SecureKeyValueBackend _backend;

  static const String _prefix = 'cred:v1:';
  static final RegExp _segment = RegExp(r'^[A-Za-z0-9._-]+$');

  /// The storage key for [name] under [accountId]. Both segments are
  /// restricted to a colon-free alphabet so one account can never
  /// forge another account's prefix (scope injection).
  static String scopedKey(String accountId, String name) {
    if (!_segment.hasMatch(accountId)) {
      throw ArgumentError.value(accountId, 'accountId', 'invalid segment');
    }
    if (!_segment.hasMatch(name)) {
      throw ArgumentError.value(name, 'name', 'invalid segment');
    }
    return '$_prefix$accountId:$name';
  }

  Future<String?> read({required String accountId, required String name}) =>
      _backend.read(scopedKey(accountId, name));

  Future<void> write({
    required String accountId,
    required String name,
    required String value,
  }) => _backend.write(scopedKey(accountId, name), value);

  Future<void> delete({required String accountId, required String name}) =>
      _backend.delete(scopedKey(accountId, name));

  /// Deletes every credential of [accountId] (logout, account
  /// switch, account deletion) and returns how many were removed.
  /// Other accounts and unrelated keys are untouched. A backend
  /// failure throws instead of reporting a clean wipe.
  Future<int> wipeAccount(String accountId) async {
    // Validate through scopedKey so a forged prefix cannot widen
    // the wipe to another account.
    final prefix = scopedKey(accountId, 'x').substring(
      0,
      _prefix.length + accountId.length + 1,
    );
    final all = await _backend.readAll();
    var removed = 0;
    for (final key in all.keys.where((k) => k.startsWith(prefix))) {
      await _backend.delete(key);
      removed++;
    }
    return removed;
  }

  /// Moves a legacy plaintext credential (e.g. a Hive token) into
  /// the vault. The vault value wins when both exist; either way a
  /// present legacy copy is deleted so plaintext does not linger.
  /// The legacy copy is deleted only after the vault write is
  /// verified by readback; on any failure this throws and the
  /// legacy value is kept.
  Future<String?> migrateLegacy({
    required String accountId,
    required String name,
    required Future<String?> Function() legacyRead,
    required Future<void> Function() legacyDelete,
  }) async {
    final key = scopedKey(accountId, name);
    final existing = await _backend.read(key);
    final legacy = await legacyRead();
    if (existing != null && existing.isNotEmpty) {
      if (legacy != null && legacy.isNotEmpty) await legacyDelete();
      return existing;
    }
    if (legacy == null || legacy.isEmpty) return null;
    await _backend.write(key, legacy);
    final readback = await _backend.read(key);
    if (readback != legacy) {
      throw StateError('credential vault readback mismatch for $name');
    }
    await legacyDelete();
    return legacy;
  }
}
