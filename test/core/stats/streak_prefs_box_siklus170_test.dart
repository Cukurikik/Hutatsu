import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/stats/streak_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('streak170');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign int ui_prefs defaults zero-write no revision', () async {
    final foreign = await Hive.openBox<int>(StreakPrefs.boxName);
    await foreign.put('k', 7);
    final rev = StreakPrefs.revision.value;
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
    expect(StreakPrefs.revision.value, rev);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('foreign bool ui_prefs defaults zero-write', () async {
    final foreign = await Hive.openBox<bool>(StreakPrefs.boxName);
    await foreign.put(StreakPrefs.keyFor('owner-a', kDefaultProfileId), false);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(foreign.length, 1);
    expect(
      foreign.get(StreakPrefs.keyFor('owner-a', kDefaultProfileId)),
      isFalse,
    );
  });
  test('mistyped dynamic defaults, overwrite and re-read work', () async {
    final box = await Hive.openBox<dynamic>(StreakPrefs.boxName);
    await box.put(StreakPrefs.keyFor('owner-a', kDefaultProfileId), 'off');
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isFalse);
    expect(StreakPrefs.enabledFor('owner-b', kDefaultProfileId), isTrue);
  });
  test('Object ui_prefs read write round-trip gate intact', () async {
    await Hive.openBox<Object>(StreakPrefs.boxName);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isFalse);
    expect(
      StreakPrefs.visible(
        enabled: true,
        incognito: true,
        identityLoaded: true,
        identityMatches: true,
      ),
      isFalse,
    );
    expect(
      StreakPrefs.visible(
        enabled: true,
        incognito: false,
        identityLoaded: true,
        identityMatches: true,
      ),
      isTrue,
    );
  });
  test('Object? ui_prefs read write round-trip', () async {
    await Hive.openBox<Object?>(StreakPrefs.boxName);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isFalse);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, true);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
  });
}
