import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/settings_backup.dart';

// Siklus110 jarum109 RB5 box1: prefs box terbuka Box<Object>
// oleh jalur lain membuat _boxFor null (attempt
// Map/String/dynamic/bool/int/double/List/DateTime semua
// mismatch) lalu build/merge senyap melewatkan box settings
// itu — prefs hilang dari backup walau terbaca lewat
// Box<Object>, pola Box<Object> siklus107-109.
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp();
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  test('siklus110: prefs Box<Object> tidak senyap di build+merge',
      () async {
    final box = await Hive.openBox<Object>('theme_prefs');
    await box.put('accent', 'torii');
    await box.put('materialYou', true);

    final data = SettingsBackup().build();
    expect(data['theme_prefs'], {'accent': 'torii', 'materialYou': true});

    await box.clear();
    await SettingsBackup().merge(data);
    expect(box.get('accent'), 'torii');
    expect(box.get('materialYou'), isTrue);
  });
}
