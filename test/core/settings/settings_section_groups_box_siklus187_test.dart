import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/settings/settings_section_groups.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('sg187'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  Future<SettingsResetBlock?> reset({bool loaded = true, bool incognito = false}) =>
      resetSettingsSection('playback', identityLoaded: loaded, incognito: incognito);
  test('foreign typed playback_prefs fails closed zero-delete', () async {
    final foreign = await Hive.openBox<String>(PlaybackPrefs.boxName);
    await foreign.put('defaultQuality', '480p');
    expect(await reset(), SettingsResetBlock.notResettable);
    expect(foreign.get('defaultQuality'), '480p');
    expect(foreign.length, 1);
  });
  test('Object playback_prefs reset deletes whitelist only, gates intact', () async {
    final box = await Hive.openBox<Object>(PlaybackPrefs.boxName);
    await box.put('defaultQuality', '480p');
    await box.put('unrelatedKey', 'keep');
    expect(await reset(loaded: false), SettingsResetBlock.identityNotLoaded);
    expect(await reset(incognito: true), SettingsResetBlock.incognito);
    expect(box.get('defaultQuality'), '480p');
    expect(await reset(), isNull);
    expect(box.containsKey('defaultQuality'), isFalse);
    expect(box.get('unrelatedKey'), 'keep');
  });
  test('Object? playback_prefs reset deletes whitelist only', () async {
    final box = await Hive.openBox<Object?>(PlaybackPrefs.boxName);
    await box.put('autoplayNext', false);
    await box.put('unrelatedKey', 'keep');
    expect(await reset(), isNull);
    expect(box.containsKey('autoplayNext'), isFalse);
    expect(box.get('unrelatedKey'), 'keep');
  });
  test('dynamic playback_prefs reset deletes whitelist only', () async {
    final box = await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
    await box.put('defaultSpeed', 2.0);
    await box.put('unrelatedKey', 'keep');
    expect(await reset(), isNull);
    expect(box.containsKey('defaultSpeed'), isFalse);
    expect(box.get('unrelatedKey'), 'keep');
  });
  test('closed playback_prefs no-op notResettable', () async {
    expect(await reset(), SettingsResetBlock.notResettable);
    expect(Hive.isBoxOpen(PlaybackPrefs.boxName), isFalse);
  });
}
