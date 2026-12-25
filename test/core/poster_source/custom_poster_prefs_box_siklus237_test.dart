// Pin siklus237: CustomPosterPrefs reads synchronously while poster
// cards render, so a custom_poster_source box opened under a foreign
// value type must fail closed to the memory/default copy instead of
// throwing HiveError.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/poster_source/custom_poster_prefs.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('custom_poster237');
    Hive.init(dir.path);
    CustomPosterPrefs.resetMemoryForTest();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign Box<String> falls back, setters memory-only, untouched',
      () async {
    final foreign = await Hive.openBox<String>(CustomPosterPrefs.boxName);
    await foreign.put('keep', 'me');
    expect(CustomPosterPrefs.pattern, '');
    expect(CustomPosterPrefs.enabled, isTrue);
    expect(
      CustomPosterPrefs.enabledSurfaces,
      CustomPosterSurface.values.toSet(),
    );
    expect(CustomPosterPrefs.hideLabelsOnCustom, isTrue);
    expect(
      CustomPosterPrefs.patternForSurface(CustomPosterSurface.home),
      '',
    );
    await CustomPosterPrefs.setPattern(' https://img.example/{id}.jpg ');
    expect(CustomPosterPrefs.pattern, 'https://img.example/{id}.jpg');
    await CustomPosterPrefs.setEnabled(false);
    expect(CustomPosterPrefs.enabled, isFalse);
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 'me');
  });

  test('foreign Box<int> falls back, surface setter memory-only', () async {
    final foreign = await Hive.openBox<int>(CustomPosterPrefs.boxName);
    await foreign.put('keep', 7);
    expect(CustomPosterPrefs.pattern, '');
    await CustomPosterPrefs.setSurfaceEnabled(
      CustomPosterSurface.search,
      false,
    );
    expect(
      CustomPosterPrefs.isSurfaceEnabled(CustomPosterSurface.search),
      isFalse,
    );
    expect(
      CustomPosterPrefs.isSurfaceEnabled(CustomPosterSurface.home),
      isTrue,
    );
    await CustomPosterPrefs.reset();
    expect(
      CustomPosterPrefs.enabledSurfaces,
      CustomPosterSurface.values.toSet(),
    );
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
  });

  test('Object? box round-trips and junk values fall back', () async {
    final box = await Hive.openBox<Object?>(CustomPosterPrefs.boxName);
    await CustomPosterPrefs.setPattern('https://img.example/{id}.jpg');
    await CustomPosterPrefs.setEnabled(false);
    await CustomPosterPrefs.setSurfaceEnabled(
      CustomPosterSurface.search,
      false,
    );
    await CustomPosterPrefs.setHideLabelsOnCustom(false);
    expect(CustomPosterPrefs.pattern, 'https://img.example/{id}.jpg');
    expect(CustomPosterPrefs.enabled, isFalse);
    expect(
      CustomPosterPrefs.isSurfaceEnabled(CustomPosterSurface.search),
      isFalse,
    );
    expect(CustomPosterPrefs.hideLabelsOnCustom, isFalse);
    await box.put('pattern', 42);
    await box.put('enabled', 'yes');
    await box.put('enabledSurfaces', 'nope');
    await box.put('hideLabelsOnCustom', 7);
    CustomPosterPrefs.resetMemoryForTest();
    expect(CustomPosterPrefs.pattern, '');
    expect(CustomPosterPrefs.enabled, isTrue);
    expect(
      CustomPosterPrefs.enabledSurfaces,
      CustomPosterSurface.values.toSet(),
    );
    expect(CustomPosterPrefs.hideLabelsOnCustom, isTrue);
  });
}
