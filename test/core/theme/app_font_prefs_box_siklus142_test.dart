import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/theme/app_font_prefs.dart';
import 'package:hutatsu/core/theme/app_text.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('appfont142');
    Hive.init(dir.path);
    AppText.fontFamily = AppText.defaultFontFamily;
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed app_font_prefs fails closed, zero writes', () async {
    final foreign = await Hive.openBox<List>(AppFontPrefs.boxName);
    await foreign.put('family', ['Inter']);
    final rev = AppFontPrefs.revision.value;
    expect(AppFontPrefs.family, AppText.defaultFontFamily);
    expect(AppFontPrefs.label, isNotEmpty);
    await AppFontPrefs.setFamily('Inter');
    expect(AppFontPrefs.revision.value, rev);
    expect(AppText.fontFamily, AppText.defaultFontFamily);
    expect(foreign.length, 1);
    expect(foreign.get('family'), ['Inter']);
  });

  test('closed app_font_prefs reads default and never throws', () async {
    final rev = AppFontPrefs.revision.value;
    expect(AppFontPrefs.family, AppText.defaultFontFamily);
    await AppFontPrefs.setFamily('Inter');
    expect(AppFontPrefs.revision.value, rev);
  });

  test('mistyped family reads default', () async {
    final box = await Hive.openBox(AppFontPrefs.boxName);
    await box.put('family', 42);
    expect(AppFontPrefs.family, AppText.defaultFontFamily);
  });

  test('Object app_font_prefs is read and written', () async {
    final box = await Hive.openBox<Object>(AppFontPrefs.boxName);
    await box.put('family', 'Inter');
    expect(AppFontPrefs.family, 'Inter');
    final rev = AppFontPrefs.revision.value;
    await AppFontPrefs.setFamily('Nunito');
    expect(box.get('family'), 'Nunito');
    expect(AppFontPrefs.family, 'Nunito');
    expect(AppText.fontFamily, 'Nunito');
    expect(AppFontPrefs.revision.value, rev + 1);
  });

  test('dynamic app_font_prefs is read and written', () async {
    await Hive.openBox<dynamic>(AppFontPrefs.boxName);
    await AppFontPrefs.setFamily('Inter');
    expect(AppFontPrefs.family, 'Inter');
  });
}
