import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/locale/locale_controller.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('locale138');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed locale_prefs fails closed to system, zero writes',
      () async {
    final foreign = await Hive.openBox<List>(LocaleController.boxName);
    await foreign.put('locale', ['ja']);
    final rev = LocaleController.revision.value;
    expect(LocaleController.tag, LocaleController.systemTag);
    expect(LocaleController.locale, isNull);
    await LocaleController.setTag('ja');
    expect(foreign.get('locale'), ['ja']);
    expect(foreign.length, 1);
    expect(LocaleController.revision.value, rev);
  });

  test('mistyped locale value reads system and setTag recovers', () async {
    final box = await Hive.openBox(LocaleController.boxName);
    await box.put('locale', 42);
    expect(LocaleController.tag, LocaleController.systemTag);
    await LocaleController.setTag('id');
    expect(LocaleController.tag, 'id');
    expect(box.get('locale'), 'id');
  });

  test('Object locale_prefs is read and written', () async {
    final box = await Hive.openBox<Object>(LocaleController.boxName);
    await box.put('locale', 'ja');
    expect(LocaleController.tag, 'ja');
    await LocaleController.setTag('en');
    expect(box.get('locale'), 'en');
    expect(LocaleController.tag, 'en');
  });

  test('closed locale_prefs reads system, setTag opens safely', () async {
    expect(LocaleController.tag, LocaleController.systemTag);
    await LocaleController.setTag('ja');
    expect(LocaleController.tag, 'ja');
  });
}
