import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/poster_source/custom_poster_prefs.dart';

// Siklus100 RB2 lime: a foreign-typed open
// 'custom_poster_source' box must fail closed to the
// defaults/memory copy instead of crashing poster cards
// that read these prefs synchronously during build.
void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('poster100_test');
    Hive.init(tempDir.path);
    CustomPosterPrefs.resetMemoryForTest();
  });

  tearDown(() async {
    await Hive.close();
    CustomPosterPrefs.resetMemoryForTest();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: defaults, no crash', () async {
    await Hive.openBox<int>(CustomPosterPrefs.boxName);
    expect(CustomPosterPrefs.pattern, '');
    expect(CustomPosterPrefs.enabled, isTrue);
    expect(CustomPosterPrefs.hideLabelsOnCustom, isTrue);
    expect(
      CustomPosterPrefs.enabledSurfaces,
      CustomPosterSurface.values.toSet(),
    );
    expect(
      CustomPosterPrefs.patternForSurface(CustomPosterSurface.home),
      '',
    );
  });

  test('foreign-typed open box: writes inert, box untouched', () async {
    final foreign = await Hive.openBox<int>(CustomPosterPrefs.boxName);
    await foreign.put('keep', 7);
    await CustomPosterPrefs.setPattern('https://img.example/{id}.jpg');
    await CustomPosterPrefs.setEnabled(false);
    await CustomPosterPrefs.setSurfaceEnabled(
      CustomPosterSurface.home,
      false,
    );
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    // Memory fallback still serves the session.
    expect(CustomPosterPrefs.pattern, 'https://img.example/{id}.jpg');
    expect(CustomPosterPrefs.enabled, isFalse);
    expect(
      CustomPosterPrefs.isSurfaceEnabled(CustomPosterSurface.home),
      isFalse,
    );
  });

  test('closed box: defaults, memory write, no reopen', () async {
    expect(CustomPosterPrefs.pattern, '');
    await CustomPosterPrefs.setPattern('https://img.example/{id}.jpg');
    expect(Hive.isBoxOpen(CustomPosterPrefs.boxName), isFalse);
    expect(CustomPosterPrefs.pattern, 'https://img.example/{id}.jpg');
  });

  test('normal box: junk defaults, real value round-trips', () async {
    await CustomPosterPrefs.init();
    final box = Hive.box(CustomPosterPrefs.boxName);
    await box.put('pattern', 42);
    await box.put('enabled', 'yes');
    await box.put('enabledSurfaces', 'home');
    CustomPosterPrefs.resetMemoryForTest();
    expect(CustomPosterPrefs.pattern, '');
    expect(CustomPosterPrefs.enabled, isTrue);
    expect(
      CustomPosterPrefs.enabledSurfaces,
      CustomPosterSurface.values.toSet(),
    );
    await CustomPosterPrefs.setPattern('https://img.example/{id}.jpg');
    expect(CustomPosterPrefs.pattern, 'https://img.example/{id}.jpg');
    await CustomPosterPrefs.clearPattern();
    expect(CustomPosterPrefs.pattern, '');
  });
}
