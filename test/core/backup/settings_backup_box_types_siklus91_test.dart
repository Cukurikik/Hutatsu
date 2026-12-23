import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/settings_backup.dart';

// Siklus91 jarum90 RB5 box1: prefs box terbuka tipe selain
// Map/String/dynamic (bool/int/double/List/DateTime oleh jalur
// lain) membuat _boxFor null lalu build senyap melewatkan box
// itu — prefs hilang dari backup walau terbaca lewat tipe yang
// benar-benar terbuka, sama akar keluarga Box sources_backup.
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

  test('siklus91: prefs Box<bool/int/double/List/DateTime> '
      'tidak senyap di build+merge', () async {
    final boolBox = await Hive.openBox<bool>('privacy_prefs');
    await boolBox.put('incognitoDefault', true);
    final intBox = await Hive.openBox<int>('accessibility_prefs');
    await intBox.put('fontScaleStep', 3);
    final doubleBox = await Hive.openBox<double>('playback_prefs');
    await doubleBox.put('defaultSpeed', 1.5);
    final listBox = await Hive.openBox<List>('nav_prefs');
    await listBox.put('tabs', ['home', 'echo']);
    final dateBox = await Hive.openBox<DateTime>('locale_prefs');
    final when = DateTime.utc(2026, 12, 23);
    await dateBox.put('changedAt', when);

    final data = SettingsBackup().build();
    expect(data['privacy_prefs'], {'incognitoDefault': true});
    expect(data['accessibility_prefs'], {'fontScaleStep': 3});
    expect(data['playback_prefs'], {'defaultSpeed': 1.5});
    expect(data['nav_prefs'], {
      'tabs': ['home', 'echo'],
    });
    expect(data['locale_prefs'], {'changedAt': when});

    await boolBox.clear();
    await intBox.clear();
    await doubleBox.clear();
    await listBox.clear();
    await dateBox.clear();
    await SettingsBackup().merge(data);
    expect(boolBox.get('incognitoDefault'), isTrue);
    expect(intBox.get('fontScaleStep'), 3);
    expect(doubleBox.get('defaultSpeed'), 1.5);
    expect(listBox.get('tabs'), ['home', 'echo']);
    expect(dateBox.get('changedAt'), when);
  });
}
