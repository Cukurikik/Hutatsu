/// Penyimpanan Hive record ekstensi per-situs.
///
/// Box `hutatsu_site_ext` sengaja TIDAK masuk allowlist
/// `SettingsBackup.boxNames`: pin hash artefak + enable
/// per-profil adalah keadaan device-local, backup restore tidak
/// boleh menghidupkan ekstensi di perangkat lain.
library;

import 'package:hive/hive.dart';

import '../hive/safe_box.dart';
import 'hutatsu_site_ext.dart';

class HiveHutatsuSiteExtStore implements HutatsuSiteExtStore {
  static const String boxName = 'hutatsu_site_ext';
  static const String _key = 'records_v1';

  Future<Box<dynamic>> _box() async {
    return Hive.isBoxOpen(boxName)
        ? Hive.box<dynamic>(boxName)
        : openBoxSafely<dynamic>(boxName);
  }

  @override
  Future<String?> read() async {
    final box = await _box();
    final value = box.get(_key);
    return value is String ? value : null;
  }

  @override
  Future<void> write(String document) async {
    final box = await _box();
    await box.put(_key, document);
  }
}
