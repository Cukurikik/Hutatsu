import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:hive/hive.dart';

/// Narrow string key/value boundary for per-profile local records
/// (translation history, EPUB progress). Production adapters wrap the
/// existing Hive boxes; tests use an in-memory map. Values are opaque
/// strings so callers own their (junk-tolerant) serialization.
abstract interface class ProfileKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Optional capability: enumerate stored keys. Stores whose rows
/// are keyed by a hashed owner+profile plus a per-row suffix
/// (EPUB progress per book) need it to purge a deleted profile:
/// the exact keys cannot be recomputed without the suffixes.
abstract interface class ProfileKeyLister {
  Future<List<String>> keys();
}

/// Storage key for one profile's records under [namespace]. Owner and
/// profile ids are hashed, never stored raw in the key, so a profile
/// named `default` on account A can never read account B's records
/// and raw ids do not leak into box dumps or logs.
String profileScopedKey({
  required String namespace,
  required String ownerKey,
  required String profileId,
  String suffix = '',
}) {
  final digest = sha256.convert(utf8.encode('$ownerKey|$profileId'));
  return suffix.isEmpty
      ? '$namespace:v1:$digest'
      : '$namespace:v1:$digest:$suffix';
}

/// Production adapter over an already-open Hive box (the reader
/// prefs box by default at the call site). The box must be opened
/// during bootstrap before use, same contract as ReaderPrefs.
class HiveProfileKeyValueStore
    implements ProfileKeyValueStore, ProfileKeyLister {
  HiveProfileKeyValueStore(this._box);

  final Box<dynamic> _box;

  @override
  Future<String?> read(String key) async {
    final value = _box.get(key);
    return value is String ? value : null;
  }

  @override
  Future<void> write(String key, String value) => _box.put(key, value);

  @override
  Future<void> delete(String key) => _box.delete(key);

  @override
  Future<List<String>> keys() async =>
      [for (final key in _box.keys) if (key is String) key];
}

/// Whether a record may be persisted for this identity at all.
/// Incognito never writes; an unloaded/empty identity never writes.
bool canPersistForProfile({
  required String ownerKey,
  required String profileId,
  required bool incognito,
}) =>
    !incognito && ownerKey.trim().isNotEmpty && profileId.trim().isNotEmpty;
