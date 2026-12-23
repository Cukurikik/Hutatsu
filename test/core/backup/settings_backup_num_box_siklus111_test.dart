import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/settings_backup.dart';

// Siklus111 jarum110 RB5 box1: prefs box terbuka Box<num>
// oleh jalur lain membuat _boxFor null (attempt
// Map/String/dynamic/bool/int/double/List/DateTime/Object
// semua mismatch) lalu build/merge senyap melewatkan box
// settings itu — prefs hilang dari backup walau terbaca
// lewat Box<num>, pola Box<Object> siklus110.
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

  test('siklus111: prefs Box<num> tidak senyap di build+merge', () async {
    final box = await Hive.openBox<num>('accessibility_prefs');
    await box.put('fontScale', 1.25);
    await box.put('contrastLevel', 2);

    final data = SettingsBackup().build();
    expect(data['accessibility_prefs'], {
      'fontScale': 1.25,
      'contrastLevel': 2,
    });

    await box.clear();
    await SettingsBackup().merge(data);
    expect(box.get('fontScale'), 1.25);
    expect(box.get('contrastLevel'), 2);
  });
}
