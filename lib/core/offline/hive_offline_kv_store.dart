import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import 'offline_e2e.dart';

/// Adapter Hive untuk [OfflineKvStore]: cache katalog/Detail/cari
/// bertahan antar-restart. Kunci Hive adalah `<scopeKey>::<entryKey>`
/// dengan scopeKey ter-hash, jadi pemilik/profil mentah tidak pernah
/// menjadi kunci penyimpanan dan scope lain tidak terbaca.
final class HiveOfflineKvStore implements OfflineKvStore {
  static const String boxName = 'offline_catalog_cache';

  Future<Box<String>> _box() async {
    if (Hive.isBoxOpen(boxName)) return Hive.box<String>(boxName);
    return openBoxSafely<String>(boxName);
  }

  String _prefix(String scopeKey) => '$scopeKey::';

  @override
  Future<Map<String, String>> readAll(String scopeKey) async {
    final box = await _box();
    final prefix = _prefix(scopeKey);
    return {
      for (final key in box.keys.whereType<String>())
        if (key.startsWith(prefix))
          key.substring(prefix.length): box.get(key) ?? '',
    };
  }

  @override
  Future<void> write(String scopeKey, String entryKey, String value) async {
    final box = await _box();
    await box.put('${_prefix(scopeKey)}$entryKey', value);
  }

  @override
  Future<void> delete(String scopeKey, String entryKey) async {
    final box = await _box();
    await box.delete('${_prefix(scopeKey)}$entryKey');
  }

  @override
  Future<void> clearScope(String scopeKey) async {
    final box = await _box();
    final prefix = _prefix(scopeKey);
    final keys = box.keys
        .whereType<String>()
        .where((key) => key.startsWith(prefix))
        .toList();
    await box.deleteAll(keys);
  }
}
