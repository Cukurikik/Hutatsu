import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/theme/app_font_prefs.dart';
import 'package:hutatsu/core/theme/app_text.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('font166');
    Hive.init(dir.path);
    AppText.fontFamily = AppText.defaultFontFamily;
  });
  tearDown(() async {
    AppText.fontFamily = AppText.defaultFontFamily;
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign int app_font_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<int>(AppFontPrefs.boxName);
    await foreign.put('k', 7);
    final rev = AppFontPrefs.revision.value;
    await AppFontPrefs.init();
    expect(AppFontPrefs.family, AppFontPrefs.systemFamily);
    expect(AppText.fontFamily, AppFontPrefs.systemFamily);
    await AppFontPrefs.setFamily('Inter');
    expect(AppFontPrefs.family, AppFontPrefs.systemFamily);
    expect(AppFontPrefs.revision.value, rev);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('foreign bool app_font_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<bool>(AppFontPrefs.boxName);
    await foreign.put('k', true);
    final rev = AppFontPrefs.revision.value;
    await AppFontPrefs.init();
    expect(AppFontPrefs.family, AppFontPrefs.systemFamily);
    await AppFontPrefs.setFamily('Inter');
    expect(AppFontPrefs.revision.value, rev);
    expect(foreign.length, 1);
    expect(foreign.get('k'), isTrue);
  });
  test('mistyped dynamic defaults, overwrite and re-read work', () async {
    final box = await Hive.openBox<dynamic>(AppFontPrefs.boxName);
    await box.put('family', 42);
    await AppFontPrefs.init();
    expect(AppFontPrefs.family, AppFontPrefs.systemFamily);
    await AppFontPrefs.setFamily('Inter');
    expect(AppFontPrefs.family, 'Inter');
    expect(AppText.fontFamily, 'Inter');
  });
  test('Object app_font_prefs read write round-trip', () async {
    await Hive.openBox<Object>(AppFontPrefs.boxName);
    await AppFontPrefs.setFamily('Inter');
    expect(AppFontPrefs.family, 'Inter');
    await AppFontPrefs.init();
    expect(AppText.fontFamily, 'Inter');
  });
  test('Object? app_font_prefs read write round-trip', () async {
    await Hive.openBox<Object?>(AppFontPrefs.boxName);
    await AppFontPrefs.setFamily('Nunito');
    expect(AppFontPrefs.family, 'Nunito');
    await AppFontPrefs.init();
    expect(AppText.fontFamily, 'Nunito');
  });
}
