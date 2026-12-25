import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/poster_source/custom_poster_prefs.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('poster137');
    Hive.init(dir.path);
    CustomPosterPrefs.resetMemoryForTest();
  });
  tearDown(() async {
    CustomPosterPrefs.resetMemoryForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed custom_poster_source fails closed to memory, zero writes',
      () async {
    final foreign = await Hive.openBox<String>(CustomPosterPrefs.boxName);
    await foreign.put('pattern', 'https://foreign.example/{id}.jpg');
    await foreign.put('enabled', 'false');
    expect(CustomPosterPrefs.pattern, '');
    expect(CustomPosterPrefs.enabled, isTrue);
    expect(CustomPosterPrefs.hideLabelsOnCustom, isTrue);
    expect(CustomPosterPrefs.enabledSurfaces,
        CustomPosterSurface.values.toSet());
    await CustomPosterPrefs.setPattern('https://mine.example/{id}.jpg');
    await CustomPosterPrefs.setEnabled(false);
    await CustomPosterPrefs.setHideLabelsOnCustom(false);
    await CustomPosterPrefs.setSurfaceEnabled(
        CustomPosterSurface.search, false);
    expect(CustomPosterPrefs.pattern, 'https://mine.example/{id}.jpg');
    expect(CustomPosterPrefs.enabled, isFalse);
    expect(CustomPosterPrefs.isSurfaceEnabled(CustomPosterSurface.search),
        isFalse);
    await CustomPosterPrefs.reset();
    expect(CustomPosterPrefs.pattern, '');
    expect(foreign.get('pattern'), 'https://foreign.example/{id}.jpg');
    expect(foreign.get('enabled'), 'false');
    expect(foreign.length, 2);
  });

  test('Object custom_poster_source is read, written and deleted', () async {
    final box = await Hive.openBox<Object>(CustomPosterPrefs.boxName);
    await box.put('pattern', 'https://a.example/{id}.jpg');
    await box.put('enabled', false);
    CustomPosterPrefs.resetMemoryForTest();
    expect(CustomPosterPrefs.pattern, 'https://a.example/{id}.jpg');
    expect(CustomPosterPrefs.enabled, isFalse);
    await CustomPosterPrefs.setEnabled(true);
    expect(box.get('enabled'), isTrue);
    await CustomPosterPrefs.clearPattern();
    expect(box.get('pattern'), isNull);
    await CustomPosterPrefs.setPattern('https://b.example/{id}.jpg');
    expect(box.get('pattern'), 'https://b.example/{id}.jpg');
    await CustomPosterPrefs.reset();
    expect(box.length, 0);
    expect(CustomPosterPrefs.pattern, '');
  });

  test('closed custom_poster_source uses memory, init opens and persists',
      () async {
    expect(CustomPosterPrefs.pattern, '');
    await CustomPosterPrefs.setPattern('https://c.example/{id}.jpg');
    expect(CustomPosterPrefs.pattern, 'https://c.example/{id}.jpg');
    await CustomPosterPrefs.init();
    await CustomPosterPrefs.setEnabled(false);
    expect(CustomPosterPrefs.enabled, isFalse);
  });
}
