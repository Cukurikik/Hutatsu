import 'package:hive/hive.dart';

// Siklus152: box auth_cache yang terbuka tipe
// asing/tertutup fail-closed (sesi unsolicited tetap
// dipurge, pending provider tidak diharapkan), bukan
// throw HiveError mentah dari Hive.box polos yang
// mengabort keputusan purge/adopt. Hanya ejaan
// dynamic/Object?/Object yang sah dibaca-ditulis; tipe
// asing zero-write, box asing utuh.
class AuthCacheBox {
  const AuthCacheBox(this.boxName);

  final String boxName;

  Box<dynamic>? get _raw {
    if (!Hive.isBoxOpen(boxName)) return null;
    try {
      return Hive.box<dynamic>(boxName);
    } on HiveError {
      // Fall through to the Object spellings.
    }
    try {
      return Hive.box<Object?>(boxName);
    } on HiveError {
      // Fall through.
    }
    try {
      return Hive.box<Object>(boxName);
    } on HiveError {
      return null;
    }
  }

  dynamic get(dynamic key) => _raw?.get(key);

  Future<void> put(dynamic key, dynamic value) async {
    if (value == null) {
      await _raw?.delete(key);
    } else {
      await _raw?.put(key, value);
    }
  }

  Future<void> delete(dynamic key) async {
    await _raw?.delete(key);
  }
}
