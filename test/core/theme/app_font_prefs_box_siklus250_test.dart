import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/theme/app_font_prefs.dart';
import 'package:hutatsu/core/theme/app_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('appfont250');
    Hive.init(tmp.path);
    AppText.fontFamily = AppText.defaultFontFamily;
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('Box<String> sah: setFamily+family round-trip', () async {
    await Hive.openBox<String>(AppFontPrefs.boxName);
    await AppFontPrefs.setFamily('Inter');
    expect(AppFontPrefs.family, 'Inter');
    expect(AppText.fontFamily, 'Inter');
  });

  test('Box<Object?> sah: setFamily+family round-trip', () async {
    await Hive.openBox<Object?>(AppFontPrefs.boxName);
    await AppFontPrefs.setFamily('Nunito');
    expect(AppFontPrefs.family, 'Nunito');
  });

  test('box asing bool: default + zero-write utuh', () async {
    final box = await Hive.openBox<bool>(AppFontPrefs.boxName);
    await box.put('lain', true);
    final rev = AppFontPrefs.revision.value;
    expect(AppFontPrefs.family, AppText.defaultFontFamily);
    await AppFontPrefs.setFamily('Inter');
    expect(box.get('lain'), isTrue);
    expect(box.length, 1);
    expect(AppFontPrefs.revision.value, rev);
  });

  test('box asing int: default tanpa throw, utuh', () async {
    final box = await Hive.openBox<int>(AppFontPrefs.boxName);
    await box.put('lain', 7);
    expect(AppFontPrefs.family, AppText.defaultFontFamily);
    await AppFontPrefs.setFamily('Inter');
    expect(box.get('lain'), 7);
    expect(box.length, 1);
  });

  test('nilai junk non-String: default tanpa throw', () async {
    final box = await Hive.openBox(AppFontPrefs.boxName);
    await box.put('family', 42);
    expect(AppFontPrefs.family, AppText.defaultFontFamily);
  });

  test('box tertutup: default tanpa throw', () async {
    expect(AppFontPrefs.family, AppText.defaultFontFamily);
    await AppFontPrefs.setFamily('Inter');
    expect(AppFontPrefs.family, AppText.defaultFontFamily);
  });
}
