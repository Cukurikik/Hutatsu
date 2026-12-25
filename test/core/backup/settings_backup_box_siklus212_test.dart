import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/backup/settings_backup.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('settings212');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('Object? prefs box is built and merged persistently', () async {
    final box = await Hive.openBox<Object?>('app_prefs');
    await box.put('speed', 1.5);
    final data = SettingsBackup().build();
    expect(data['app_prefs'], {'speed': 1.5});
    await box.clear();
    await SettingsBackup().merge(data);
    expect(box.get('speed'), 1.5);
  });

  test('Object prefs box is built and merged, null value fails closed',
      () async {
    final box = await Hive.openBox<Object>('theme_prefs');
    await box.put('mode', 'dark');
    expect(SettingsBackup().build()['theme_prefs'], {'mode': 'dark'});
    await SettingsBackup().merge({
      'theme_prefs': {'mode': 'light', 'bad': null},
    });
    expect(box.get('mode'), 'light');
    expect(box.containsKey('bad'), isFalse);
  });

  test('foreign typed prefs box is skipped zero-write, closed skipped',
      () async {
    final foreign = await Hive.openBox<int>('app_prefs');
    await foreign.put('k', 7);
    expect(SettingsBackup().build().containsKey('app_prefs'), isFalse);
    await SettingsBackup().merge({
      'app_prefs': {'k': 9, 'x': 1},
      'nav_prefs': {'tab': 1},
    });
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
    expect(Hive.isBoxOpen('nav_prefs'), isFalse);
  });

  test('mistyped merge value into Map box fails closed per entry', () async {
    final box = await Hive.openBox<Map>('title_prefs');
    await SettingsBackup().merge({
      'title_prefs': {
        'good': {'q': '720'},
        'bad': 'bukan-map',
      },
    });
    expect(box.get('good'), {'q': '720'});
    expect(box.containsKey('bad'), isFalse);
  });
}
