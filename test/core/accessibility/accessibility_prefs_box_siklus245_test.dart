import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/accessibility/accessibility_prefs.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/ui/animation_prefs.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('a11y245');
    Hive.init(tmp.path);
    await PlaybackPrefs.init();
    await AnimationPrefs.init();
  });

  tearDown(() async {
    AccessibilityPrefs.resetForTest();
    AnimationPrefs.sessionReduceMotion = null;
    PlaybackPrefs.sessionSubtitleScale = null;
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  const draft = AccessibilityDraft(
    fontScale: 1.25,
    highContrast: true,
    reduceMotion: false,
    subtitleScale: 1.2,
  );

  test('Box<Object?> sah: init+applyPersisted round-trip', () async {
    final box = await Hive.openBox<Object?>(AccessibilityPrefs.boxName);
    await AccessibilityPrefs.init();
    expect(AccessibilityPrefs.fontScale, 1.0);
    expect(AccessibilityPrefs.highContrast, isFalse);
    await AccessibilityPrefs.applyPersisted(draft, PlaybackPrefs());
    expect(AccessibilityPrefs.fontScale, 1.25);
    expect(AccessibilityPrefs.highContrast, isTrue);
    expect(box.get('fontScale'), 1.25);
    expect(box.get('highContrast'), isTrue);
  });

  test('box asing String: init default + apply zero-write utuh', () async {
    final box = await Hive.openBox<String>(AccessibilityPrefs.boxName);
    await box.put('lain', 'utuh');
    await AccessibilityPrefs.init();
    expect(AccessibilityPrefs.fontScale, 1.0);
    expect(AccessibilityPrefs.highContrast, isFalse);
    await AccessibilityPrefs.applyPersisted(draft, PlaybackPrefs());
    expect(box.get('lain'), 'utuh');
    expect(box.length, 1);
  });

  test('box asing bool: init+apply tanpa throw, utuh', () async {
    final box = await Hive.openBox<bool>(AccessibilityPrefs.boxName);
    await box.put('lain', true);
    await AccessibilityPrefs.init();
    expect(AccessibilityPrefs.fontScale, 1.0);
    await AccessibilityPrefs.applyPersisted(draft, PlaybackPrefs());
    expect(box.get('lain'), isTrue);
    expect(box.length, 1);
  });

  test('nilai hand-edited bukan num/bool: default tanpa throw', () async {
    final box = await Hive.openBox<dynamic>(AccessibilityPrefs.boxName);
    await box.put('fontScale', 'besar');
    await box.put('highContrast', 'ya');
    await AccessibilityPrefs.init();
    expect(AccessibilityPrefs.fontScale, 1.0);
    expect(AccessibilityPrefs.highContrast, isFalse);
  });
}
