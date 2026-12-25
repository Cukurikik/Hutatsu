import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/settings/settings_section_groups.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('reset134');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<SettingsResetBlock?> reset() => resetSettingsSection(
        'playback',
        identityLoaded: true,
        incognito: false,
      );

  test('foreign typed box fails closed, zero deletes, box intact', () async {
    final foreign = await Hive.openBox<String>(PlaybackPrefs.boxName);
    await foreign.put('defaultQuality', '480p');
    await foreign.put('unrelatedKey', 'keep-me');
    expect(await reset(), SettingsResetBlock.notResettable);
    expect(foreign.get('defaultQuality'), '480p');
    expect(foreign.get('unrelatedKey'), 'keep-me');
  });

  test('closed box fails closed instead of throwing', () async {
    expect(await reset(), SettingsResetBlock.notResettable);
  });

  test('Object box is reset, whitelist only', () async {
    final box = await Hive.openBox<Object>(PlaybackPrefs.boxName);
    await box.put('defaultQuality', '480p');
    await box.put('autoplayNext', false);
    await box.put('unrelatedKey', 'keep-me');
    expect(await reset(), isNull);
    expect(box.containsKey('defaultQuality'), isFalse);
    expect(box.containsKey('autoplayNext'), isFalse);
    expect(box.get('unrelatedKey'), 'keep-me');
  });
}
