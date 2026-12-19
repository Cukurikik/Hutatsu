import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/settings/settings_section_groups.dart';
import 'package:hutatsu/l10n/ui_strings.dart';

void main() {
  late Directory dir;
  late Box<dynamic> box;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('section_groups');
    Hive.init(dir.path);
    box = await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<SettingsResetBlock?> reset(
    String section, {
    bool loaded = true,
    bool kids = false,
    bool incognito = false,
  }) => resetSettingsSection(
        section,
        identityLoaded: loaded,
        actorIsKids: kids,
        incognito: incognito,
        box: box,
      );

  test('every section in order has icon and one-line description', () {
    for (final section in SettingsSection.order) {
      final group = settingsSectionGroup(section);
      expect(group, isNotNull, reason: section);
      expect(group!.description.trim(), isNotEmpty);
      expect(group.description.contains('\n'), isFalse);
    }
    expect(settingsSectionGroups.length, SettingsSection.order.length);
  });

  test('playback reset deletes only whitelisted keys', () async {
    await box.put('defaultQuality', '480p');
    await box.put('autoplayNext', false);
    await box.put('unrelatedKey', 'keep-me');
    expect(await reset('playback'), isNull);
    expect(box.containsKey('defaultQuality'), isFalse);
    expect(box.containsKey('autoplayNext'), isFalse);
    expect(box.get('unrelatedKey'), 'keep-me');
    expect(PlaybackPrefs().defaultQuality, 'auto');
  });

  test('non-resettable and unknown sections delete nothing', () async {
    await box.put('defaultQuality', '480p');
    expect(await reset('account'), SettingsResetBlock.notResettable);
    expect(await reset('nope'), SettingsResetBlock.notResettable);
    expect(box.get('defaultQuality'), '480p');
  });

  test('kids, incognito and unloaded identity are fail-closed', () async {
    await box.put('defaultQuality', '480p');
    expect(await reset('playback', kids: true),
        SettingsResetBlock.kidsActor);
    expect(await reset('playback', incognito: true),
        SettingsResetBlock.incognito);
    expect(await reset('playback', loaded: false),
        SettingsResetBlock.identityNotLoaded);
    expect(box.get('defaultQuality'), '480p');
  });
}
