// Siklus237 RB5 box1: SettingsBackup.merge entri mistyped fail-closed
// per-entri (cermin plum); satu entri rusak tidak mengabort restore
// entri sah lain / box lain.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/settings_backup.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sbackup237');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('mistyped entry into typed box: skipped, siblings restore', () async {
    final appPrefs = await Hive.openBox<String>('app_prefs');
    final themePrefs = await Hive.openBox('theme_prefs');
    await SettingsBackup().merge({
      'app_prefs': {'bad': 123, 'good': 'yes'},
      'theme_prefs': {'accent': 'teal'},
    });
    expect(appPrefs.get('bad'), isNull);
    expect(appPrefs.get('good'), 'yes');
    expect(themePrefs.get('accent'), 'teal');
  });

  test('mistyped entry into Box<Map>: skipped, siblings restore', () async {
    final titlePrefs = await Hive.openBox<Map>('title_prefs');
    await SettingsBackup().merge({
      'title_prefs': {
        'bad': 'not-a-map',
        'good': {'quality': '720p'},
      },
    });
    expect(titlePrefs.get('bad'), isNull);
    expect(titlePrefs.get('good'), {'quality': '720p'});
  });

  test('closed/foreign boxes stay inert, no reopen', () async {
    await SettingsBackup().merge({
      'app_prefs': {'k': 'v'},
      'not_a_settings_box': {'k': 'v'},
    });
    expect(Hive.isBoxOpen('app_prefs'), isFalse);
    expect(Hive.isBoxOpen('not_a_settings_box'), isFalse);
  });

  test('valid merge still overwrites mistyped stored value', () async {
    final appPrefs = await Hive.openBox<String>('app_prefs');
    await appPrefs.put('k', 'old');
    await SettingsBackup().merge({
      'app_prefs': {'k': 'new'},
    });
    expect(appPrefs.get('k'), 'new');
  });
}
