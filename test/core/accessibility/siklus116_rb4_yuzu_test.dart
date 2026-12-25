// RB4 yuzu siklus116: non-finite accessibility scales must
// fail closed to the default, never clamp to an extreme.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/accessibility/accessibility_prefs.dart';

void main() {
  group('siklus116 non-finite scales', () {
    test('draft normalized: non-finite becomes default 1.0', () {
      for (final bad in [
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        final n = AccessibilityDraft(
          fontScale: bad,
          highContrast: false,
          reduceMotion: false,
          subtitleScale: bad,
        ).normalized();
        expect(n.fontScale, 1.0, reason: 'fontScale $bad');
        expect(n.subtitleScale, 1.0, reason: 'subtitleScale $bad');
      }
    });

    test('draft normalized: finite values keep exact clamps', () {
      final hi = const AccessibilityDraft(
        fontScale: 9,
        highContrast: true,
        reduceMotion: true,
        subtitleScale: 9,
      ).normalized();
      expect(hi.fontScale, AccessibilityDraft.maxFontScale);
      expect(hi.subtitleScale, AccessibilityDraft.maxSubtitleScale);
      final lo = const AccessibilityDraft(
        fontScale: 0.1,
        highContrast: false,
        reduceMotion: false,
        subtitleScale: 0.1,
      ).normalized();
      expect(lo.fontScale, AccessibilityDraft.minFontScale);
      expect(lo.subtitleScale, AccessibilityDraft.minSubtitleScale);
      final mid = const AccessibilityDraft(
        fontScale: 1.25,
        highContrast: false,
        reduceMotion: false,
        subtitleScale: 1.3,
      ).normalized();
      expect(mid.fontScale, 1.25);
      expect(mid.subtitleScale, 1.3);
    });

    test('applySession: non-finite draft stays at default', () {
      AccessibilityPrefs.resetForTest();
      AccessibilityPrefs.applySession(
        const AccessibilityDraft(
          fontScale: double.nan,
          highContrast: false,
          reduceMotion: false,
          subtitleScale: double.infinity,
        ),
      );
      expect(AccessibilityPrefs.fontScale, 1.0);
      AccessibilityPrefs.resetForTest();
    });
  });

  group('siklus116 stored scale init', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('a11y116_test');
      Hive.init(dir.path);
      AccessibilityPrefs.resetForTest();
    });

    tearDown(() async {
      await Hive.close();
      AccessibilityPrefs.resetForTest();
      if (dir.existsSync()) await dir.delete(recursive: true);
    });

    test('stored non-finite fontScale inits to default 1.0', () async {
      final box = await Hive.openBox(AccessibilityPrefs.boxName);
      await box.put('fontScale', double.nan);
      await AccessibilityPrefs.init();
      expect(AccessibilityPrefs.fontScale, 1.0);
      await box.put('fontScale', double.infinity);
      await AccessibilityPrefs.init();
      expect(AccessibilityPrefs.fontScale, 1.0);
      await box.put('fontScale', double.negativeInfinity);
      await AccessibilityPrefs.init();
      expect(AccessibilityPrefs.fontScale, 1.0);
    });

    test('stored finite fontScale is read exactly, mistyped defaults',
        () async {
      final box = await Hive.openBox(AccessibilityPrefs.boxName);
      await box.put('fontScale', 1.25);
      await AccessibilityPrefs.init();
      expect(AccessibilityPrefs.fontScale, 1.25);
      await box.put('fontScale', 'big');
      await AccessibilityPrefs.init();
      expect(AccessibilityPrefs.fontScale, 1.0);
    });
  });
}
