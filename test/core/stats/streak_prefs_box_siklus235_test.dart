import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/stats/streak_prefs.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('streak_box235');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign String ui_prefs box fails closed, write inert', () async {
    final foreign = await Hive.openBox<String>(StreakPrefs.boxName);
    await foreign.put('sentinel', 'keep');
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(foreign.get('sentinel'), 'keep');
    expect(foreign.length, 1);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
  });

  test('foreign int ui_prefs box fails closed, write inert', () async {
    final foreign = await Hive.openBox<int>(StreakPrefs.boxName);
    await foreign.put('sentinel', 7);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(foreign.get('sentinel'), 7);
    expect(foreign.length, 1);
  });

  test('Object? ui_prefs box still round-trips the opt-out', () async {
    await Hive.openBox<Object?>(StreakPrefs.boxName);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isTrue);
    await StreakPrefs.setEnabledFor('owner-a', kDefaultProfileId, false);
    expect(StreakPrefs.enabledFor('owner-a', kDefaultProfileId), isFalse);
  });
}
