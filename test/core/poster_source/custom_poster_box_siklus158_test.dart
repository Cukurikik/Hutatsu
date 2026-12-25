import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/poster_source/custom_poster_prefs.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('poster158');
    Hive.init(dir.path);
    CustomPosterPrefs.resetMemoryForTest();
  });
  tearDown(() async {
    await Hive.close();
    CustomPosterPrefs.resetMemoryForTest();
    await dir.delete(recursive: true);
  });
  test('foreign typed custom_poster fail-closed zero-write', () async {
    final foreign =
        await Hive.openBox<String>(CustomPosterPrefs.boxName);
    await foreign.put('k', 'v');
    expect(CustomPosterPrefs.pattern, '');
    expect(CustomPosterPrefs.enabled, isTrue);
    await CustomPosterPrefs.setPattern('https://img.example/{id}.jpg');
    await CustomPosterPrefs.setEnabled(false);
    await CustomPosterPrefs.setSurfaceEnabled(
        CustomPosterSurface.home, false);
    await CustomPosterPrefs.setHideLabelsOnCustom(false);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
    await CustomPosterPrefs.reset();
    expect(foreign.length, 1);
    expect(CustomPosterPrefs.pattern, '');
  });
  test('Object custom_poster round-trip', () async {
    await Hive.openBox<Object>(CustomPosterPrefs.boxName);
    await CustomPosterPrefs.setPattern('https://img.example/{id}.jpg');
    expect(CustomPosterPrefs.pattern, 'https://img.example/{id}.jpg');
    await CustomPosterPrefs.setEnabled(false);
    expect(CustomPosterPrefs.enabled, isFalse);
    await CustomPosterPrefs.clearPattern();
    expect(CustomPosterPrefs.pattern, '');
  });
  test('mistyped dynamic defaults; closed memory fallback', () async {
    final box =
        await Hive.openBox<dynamic>(CustomPosterPrefs.boxName);
    await box.put('pattern', 42);
    await box.put('enabled', 'junk');
    CustomPosterPrefs.revision.value++;
    expect(CustomPosterPrefs.pattern, '');
    expect(CustomPosterPrefs.enabled, isTrue);
    await box.close();
    await CustomPosterPrefs.setPattern('https://img.example/x.jpg');
    expect(CustomPosterPrefs.pattern, 'https://img.example/x.jpg');
  });
}
