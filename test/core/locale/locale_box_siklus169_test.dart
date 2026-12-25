import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/locale/locale_controller.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('locale169');
    Hive.init(dir.path);
    LocaleController.revision.value = 0;
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign int locale_prefs defaults zero-write', () async {
    final foreign = await Hive.openBox<int>(LocaleController.boxName);
    await foreign.put('k', 7);
    expect(LocaleController.tag, LocaleController.systemTag);
    expect(LocaleController.locale, isNull);
    await LocaleController.setTag('ja');
    expect(LocaleController.tag, LocaleController.systemTag);
    expect(LocaleController.revision.value, 0);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('foreign bool locale_prefs defaults zero-write', () async {
    final foreign = await Hive.openBox<bool>(LocaleController.boxName);
    await foreign.put('locale', true);
    expect(LocaleController.tag, LocaleController.systemTag);
    await LocaleController.setTag('ja');
    expect(LocaleController.revision.value, 0);
    expect(foreign.length, 1);
  });
  test('mistyped dynamic defaults, overwrite and re-read work', () async {
    final box = await Hive.openBox<dynamic>(LocaleController.boxName);
    await box.put('locale', 42);
    expect(LocaleController.tag, LocaleController.systemTag);
    await LocaleController.setTag('ja');
    expect(LocaleController.tag, 'ja');
    expect(LocaleController.revision.value, 1);
    await LocaleController.setTag(null);
    expect(LocaleController.tag, LocaleController.systemTag);
  });
  test('Object locale_prefs read write round-trip', () async {
    await Hive.openBox<Object>(LocaleController.boxName);
    await LocaleController.setTag('id');
    expect(LocaleController.tag, 'id');
    expect(LocaleController.revision.value, 1);
  });
  test('Object? locale_prefs read write round-trip', () async {
    await Hive.openBox<Object?>(LocaleController.boxName);
    await LocaleController.setTag('ja');
    expect(LocaleController.tag, 'ja');
    await LocaleController.setTag('en');
    expect(LocaleController.tag, 'en');
  });
}
