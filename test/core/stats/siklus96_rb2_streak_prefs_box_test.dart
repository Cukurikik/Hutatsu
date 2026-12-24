import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/stats/streak_prefs.dart';

// Siklus96 RB2 lime: a foreign-typed open 'ui_prefs' box must
// fail closed (streak default on, writes inert) instead of
// crashing with a HiveError from a plain Hive.box call.
void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('streak96_test');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: enabledFor defaults on, no crash',
      () async {
    await Hive.openBox<int>(StreakPrefs.boxName);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
  });

  test('foreign-typed open box: setEnabledFor inert, box untouched',
      () async {
    final foreign = await Hive.openBox<int>(StreakPrefs.boxName);
    await foreign.put('keep', 7);
    final before = StreakPrefs.revision.value;
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(StreakPrefs.revision.value, before);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
  });

  test('closed box: enabledFor defaults on, setEnabledFor opens+writes',
      () async {
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isFalse);
  });

  test('normal box: junk reads on, opt-out still works', () async {
    await StreakPrefs.init();
    await Hive.box(StreakPrefs.boxName)
        .put(StreakPrefs.keyFor('owner-a', kDefaultProfileId), 'yes');
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isFalse);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, true);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
  });
}
