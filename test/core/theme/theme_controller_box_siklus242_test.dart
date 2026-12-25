import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('theme242');
    Hive.init(tmp.path);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('Box<Object?> sah: round-trip tanpa throw', () async {
    final box = await Hive.openBox<Object?>(ThemeController.boxName);
    await ThemeController.setAmoled(true);
    expect(ThemeController.amoled, isTrue);
    await ThemeController.setAccent(const Color(0xFF4D8DFF));
    expect(ThemeController.accent, const Color(0xFF4D8DFF));
    await ThemeController.setTitleLogo(false);
    expect(ThemeController.titleLogo, isFalse);
    await ThemeController.setAdaptiveColour(true);
    expect(ThemeController.adaptiveColour, isTrue);
    await ThemeController.setPosterAccent(true);
    expect(ThemeController.posterAccent, isTrue);
    await ThemeController.setBackgroundColour(const Color(0xFF101014));
    expect(ThemeController.backgroundColour, const Color(0xFF101014));
    expect(box.get('amoled'), isTrue);
  });

  test('box asing String: fail-closed default, zero-write utuh', () async {
    final box = await Hive.openBox<String>(ThemeController.boxName);
    await box.put('accent', 'asing');
    await box.put('lain', 'utuh');
    expect(ThemeController.amoled, isFalse);
    expect(ThemeController.accent, AppColors.defaultAccent);
    expect(ThemeController.titleLogo, isTrue);
    expect(ThemeController.adaptiveColour, isFalse);
    expect(ThemeController.posterAccent, isFalse);
    expect(ThemeController.backgroundColour, isNull);
    await ThemeController.setAmoled(true);
    await ThemeController.setAccent(const Color(0xFF4D8DFF));
    await ThemeController.setTitleLogo(false);
    expect(box.get('accent'), 'asing');
    expect(box.get('lain'), 'utuh');
    expect(box.length, 2);
  });

  test('nilai tipe salah di box dynamic: default tanpa cast throw', () async {
    final box = await Hive.openBox<dynamic>(ThemeController.boxName);
    await box.put('amoled', 'yes');
    await box.put('accent', 'red');
    await box.put('titleLogo', 1);
    await box.put('backgroundColour', 'dark');
    expect(ThemeController.amoled, isFalse);
    expect(ThemeController.accent, AppColors.defaultAccent);
    expect(ThemeController.titleLogo, isTrue);
    expect(ThemeController.backgroundColour, isNull);
  });

  test('box tertutup: getter default + setter zero-write tanpa throw',
      () async {
    expect(Hive.isBoxOpen(ThemeController.boxName), isFalse);
    expect(ThemeController.amoled, isFalse);
    expect(ThemeController.accent, AppColors.defaultAccent);
    expect(ThemeController.titleLogo, isTrue);
    await ThemeController.setAmoled(true);
    await ThemeController.setAccent(const Color(0xFF4D8DFF));
    expect(Hive.isBoxOpen(ThemeController.boxName), isFalse);
  });
}
