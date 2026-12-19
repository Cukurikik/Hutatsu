import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/stats/streak_prefs.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('streak_prefs');
    Hive.init(dir.path);
    StreakPrefs.enabled = true;
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('visible gate follows the toggle exactly', () {
    expect(StreakPrefs.visible(true), isTrue);
    expect(StreakPrefs.visible(false), isFalse);
  });

  test('absent key defaults to on (older install unchanged)', () async {
    await StreakPrefs.init();
    expect(StreakPrefs.enabled, isTrue);
  });

  test('off persists across re-init, on restores', () async {
    await StreakPrefs.init();
    await StreakPrefs.setEnabled(false);
    expect(StreakPrefs.enabled, isFalse);
    StreakPrefs.enabled = true;
    await StreakPrefs.init();
    expect(StreakPrefs.enabled, isFalse);
    await StreakPrefs.setEnabled(true);
    StreakPrefs.enabled = false;
    await StreakPrefs.init();
    expect(StreakPrefs.enabled, isTrue);
  });

  test('corrupt stored value falls back to on, never hides silently',
      () async {
    final box = await Hive.openBox(StreakPrefs.boxName);
    await box.put('streakEnabled', 'yes');
    await StreakPrefs.init();
    expect(StreakPrefs.enabled, isTrue);
  });

  test('setEnabled bumps revision for listeners', () async {
    await StreakPrefs.init();
    final before = StreakPrefs.revision.value;
    await StreakPrefs.setEnabled(false);
    expect(StreakPrefs.revision.value, before + 1);
  });
}
