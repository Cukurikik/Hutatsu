import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/settings/settings_section_groups.dart';

void main() {
  late Directory dir;
  late Box<dynamic> box;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('section_reset153');
    Hive.init(dir.path);
    box = await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('siklus153 settings reset gate has no Kids leg', () async {
    await box.put('defaultQuality', '480p');
    await box.put('unrelatedKey', 'keep-me');
    expect(
      await resetSettingsSection(
        'playback',
        identityLoaded: false,
        incognito: false,
        box: box,
      ),
      SettingsResetBlock.identityNotLoaded,
    );
    expect(
      await resetSettingsSection(
        'playback',
        identityLoaded: true,
        incognito: true,
        box: box,
      ),
      SettingsResetBlock.incognito,
    );
    expect(box.get('defaultQuality'), '480p');
    expect(
      await resetSettingsSection(
        'playback',
        identityLoaded: true,
        incognito: false,
        box: box,
      ),
      isNull,
    );
    expect(box.containsKey('defaultQuality'), isFalse);
    expect(box.get('unrelatedKey'), 'keep-me');
    final src = File('lib/core/settings/settings_section_groups.dart')
        .readAsStringSync();
    expect(src.contains('actorIsKids'), isFalse);
    expect(src.contains('kidsActor'), isFalse);
    expect(src.contains('isKids'), isFalse);
    final caller = File('lib/features/settings/settings_entries.dart')
        .readAsStringSync();
    final call = caller.substring(caller.indexOf('resetSettingsSection('));
    expect(call.substring(0, call.indexOf(');')).contains('actorIsKids'),
        isFalse);
    expect(call.substring(0, call.indexOf(');')).contains('isKids'), isFalse);
  });
}
