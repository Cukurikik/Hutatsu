import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/locale/locale_controller.dart';

// Siklus95 RB2 lime: a closed or foreign-typed open
// 'locale_prefs' box, and a junk non-String stored value, must
// fail closed (systemTag, writes inert) instead of crashing
// with a HiveError/TypeError.
void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('locale95_test');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: tag is system, no crash', () async {
    await Hive.openBox<int>(LocaleController.boxName);
    expect(LocaleController.tag, LocaleController.systemTag);
    expect(LocaleController.followsSystem, isTrue);
    expect(LocaleController.locale, isNull);
  });

  test('foreign-typed open box: setTag inert, box untouched', () async {
    final foreign = await Hive.openBox<int>(LocaleController.boxName);
    await foreign.put('keep', 7);
    final before = LocaleController.revision.value;
    await LocaleController.setTag('ja');
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(LocaleController.revision.value, before);
  });

  test('junk non-String value: tag is system, no crash', () async {
    await LocaleController.init();
    await Hive.box(LocaleController.boxName).put('locale', 42);
    expect(LocaleController.tag, LocaleController.systemTag);
    await Hive.box(LocaleController.boxName).put('locale', true);
    expect(LocaleController.tag, LocaleController.systemTag);
  });

  test('closed box: tag system, setTag inert without reopen', () async {
    expect(LocaleController.tag, LocaleController.systemTag);
    // Siklus138/169 menang atas siklus95: setTag tertutup membuka
    // lagi dan persist, bukan inert.
    await LocaleController.setTag('ja');
    expect(Hive.isBoxOpen(LocaleController.boxName), isTrue);
    expect(LocaleController.tag, 'ja');
  });

  test('normal box: set, read and reset still work', () async {
    await LocaleController.init();
    await LocaleController.setTag('ja');
    expect(LocaleController.tag, 'ja');
    expect(LocaleController.followsSystem, isFalse);
    await LocaleController.setTag(null);
    expect(LocaleController.tag, LocaleController.systemTag);
  });
}
