import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import 'offline_e2e.dart';

/// Adapter Hive untuk [OfflineKvStore]: cache katalog/Detail/cari
/// bertahan antar-restart. Kunci Hive adalah `<scopeKey>::<entryKey>`
/// dengan scopeKey ter-hash, jadi pemilik/profil mentah tidak pernah
/// menjadi kunci penyimpanan dan scope lain tidak terbaca.
final class HiveOfflineKvStore implements OfflineKvStore {
  static const String boxName = 'offline_catalog_cache';

  Future<_OfflineBox?> _box() async {
    if (!Hive.isBoxOpen(boxName)) {
      await openBoxSafely<dynamic>(boxName);
    }
    return _OfflineBox.open();
  }

  String _prefix(String scopeKey) => '$scopeKey::';

  @override
  Future<Map<String, String>> readAll(String scopeKey) async {
    final box = await _box();
    if (box == null) return {};
    final prefix = _prefix(scopeKey);
    return {
      for (final key in box.keys.whereType<String>())
        if (key.startsWith(prefix) && box.get(key) is String)
          key.substring(prefix.length): box.get(key) as String,
    };
  }

  @override
  Future<void> write(String scopeKey, String entryKey, String value) async {
    final box = await _box();
    await box?.put('${_prefix(scopeKey)}$entryKey', value);
  }

  @override
  Future<void> delete(String scopeKey, String entryKey) async {
    final box = await _box();
    await box?.delete('${_prefix(scopeKey)}$entryKey');
  }

  @override
  Future<void> clearScope(String scopeKey) async {
    final box = await _box();
    if (box == null) return;
    final prefix = _prefix(scopeKey);
    final keys = box.keys
        .whereType<String>()
        .where((key) => key.startsWith(prefix))
        .toList();
    await box.deleteAll(keys);
  }
}

/// Whitelist adapter: hanya box dynamic/Object?/Object yang
/// disentuh. Box tipe asing (mis. `Box<int>` nama sama)
/// fail-closed: baca kosong, tulis/hapus zero-write dan box
/// asing utuh, bukan throw dari `Hive.box<String>`.
final class _OfflineBox {
  _OfflineBox(this._get, this._put, this._delete, this._deleteAll, this._keys);
  final Object? Function(String key) _get;
  final Future<void> Function(String key, String value) _put;
  final Future<void> Function(String key) _delete;
  final Future<void> Function(List<String> keys) _deleteAll;
  final Iterable<dynamic> Function() _keys;

  static _OfflineBox? open() {
    if (!Hive.isBoxOpen(HiveOfflineKvStore.boxName)) return null;
    for (final make in <_OfflineBox Function()>[
      () {
        final b = Hive.box<dynamic>(HiveOfflineKvStore.boxName);
        return _OfflineBox(b.get, b.put, b.delete, b.deleteAll, () => b.keys);
      },
      () {
        final b = Hive.box<Object?>(HiveOfflineKvStore.boxName);
        return _OfflineBox(b.get, b.put, b.delete, b.deleteAll, () => b.keys);
      },
      () {
        final b = Hive.box<Object>(HiveOfflineKvStore.boxName);
        return _OfflineBox(
          b.get,
          (k, v) => b.put(k, v),
          b.delete,
          (ks) => b.deleteAll(ks),
          () => b.keys,
        );
      },
    ]) {
      try {
        return make();
      } catch (_) {
        continue;
      }
    }
    return null;
  }

  Iterable<dynamic> get keys => _keys();
  Object? get(String key) => _get(key);
  Future<void> put(String key, String value) => _put(key, value);
  Future<void> delete(String key) => _delete(key);
  Future<void> deleteAll(List<String> keys) => _deleteAll(keys);
}
