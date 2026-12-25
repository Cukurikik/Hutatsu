import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/accessibility/accessibility_prefs.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('access177');
    Hive.init(dir.path);
    AccessibilityPrefs.resetForTest();
  });
  tearDown(() async {
    AccessibilityPrefs.resetForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed accessibility_prefs init/apply zero-write',
      () async {
    final foreign =
        await Hive.openBox<String>(AccessibilityPrefs.boxName);
    await foreign.put('k', 'v');
    await AccessibilityPrefs.init();
    expect(AccessibilityPrefs.fontScale, 1.0);
    expect(AccessibilityPrefs.highContrast, isFalse);
    await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
    await AccessibilityPrefs.applyPersisted(
      const AccessibilityDraft(
        fontScale: 1.1,
        highContrast: true,
        reduceMotion: false,
        subtitleScale: 1.0,
      ),
      PlaybackPrefs(),
    );
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });

  test('non-finite and mistyped font scale fall back to default',
      () async {
    final box =
        await Hive.openBox<dynamic>(AccessibilityPrefs.boxName);
    await box.put('fontScale', double.nan);
    await box.put('highContrast', 'yes');
    await AccessibilityPrefs.init();
    expect(AccessibilityPrefs.fontScale, 1.0);
    expect(AccessibilityPrefs.highContrast, isFalse);
    await box.put('fontScale', double.infinity);
    await AccessibilityPrefs.init();
    expect(AccessibilityPrefs.fontScale, 1.0);
  });

  test('Object accessibility_prefs read and persisted write',
      () async {
    final box =
        await Hive.openBox<Object>(AccessibilityPrefs.boxName);
    await box.put('fontScale', 1.2);
    await box.put('highContrast', true);
    await AccessibilityPrefs.init();
    expect(AccessibilityPrefs.fontScale, 1.2);
    expect(AccessibilityPrefs.highContrast, isTrue);
    await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
    await AccessibilityPrefs.applyPersisted(
      const AccessibilityDraft(
        fontScale: 1.1,
        highContrast: false,
        reduceMotion: false,
        subtitleScale: 1.0,
      ),
      PlaybackPrefs(),
    );
    expect(box.get('fontScale'), 1.1);
    expect(box.get('highContrast'), isFalse);
    expect(AccessibilityPrefs.fontScale, 1.1);
  });
}
