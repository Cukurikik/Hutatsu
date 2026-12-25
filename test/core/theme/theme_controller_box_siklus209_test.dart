import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('theme209');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('foreign typed box reads defaults and writes are zero-write',
      () async {
    final foreign = await Hive.openBox<String>(ThemeController.boxName);
    await foreign.put('asing', 'tetap');
    expect(ThemeController.amoled, isFalse);
    expect(ThemeController.accent, AppColors.defaultAccent);
    expect(ThemeController.backgroundColour, isNull);
    expect(ThemeController.adaptiveColour, isFalse);
    expect(ThemeController.posterAccent, isFalse);
    expect(ThemeController.titleLogo, isTrue);
    await ThemeController.setAmoled(true);
    await ThemeController.setAccent(const Color(0xFF4D8DFF));
    await ThemeController.setBackgroundColour(const Color(0xFF101014));
    await ThemeController.setTitleLogo(false);
    expect(foreign.get('asing'), 'tetap');
    expect(foreign.length, 1);
    expect(ThemeController.amoled, isFalse);
  });

  test('Object? and Object boxes stay readable and writable', () async {
    final nullable = await Hive.openBox<Object?>(ThemeController.boxName);
    await nullable.put('amoled', true);
    await nullable.put('accent', 0xFF4D8DFF);
    expect(ThemeController.amoled, isTrue);
    expect(ThemeController.accent, const Color(0xFF4D8DFF));
    await ThemeController.setAdaptiveColour(true);
    expect(nullable.get('adaptiveColour'), isTrue);
    await nullable.close();
    final object = await Hive.openBox<Object>(ThemeController.boxName);
    expect(ThemeController.amoled, isTrue);
    await ThemeController.setTitleLogo(false);
    expect(object.get('titleLogo'), isFalse);
    expect(ThemeController.titleLogo, isFalse);
  });

  test('mistyped values read as defaults then write overwrites', () async {
    final box = await Hive.openBox<dynamic>(ThemeController.boxName);
    await box.put('amoled', 'yes');
    await box.put('accent', 'red');
    await box.put('titleLogo', 1);
    await box.put('backgroundColour', 'dark');
    expect(ThemeController.amoled, isFalse);
    expect(ThemeController.accent, AppColors.defaultAccent);
    expect(ThemeController.titleLogo, isTrue);
    expect(ThemeController.backgroundColour, isNull);
    await ThemeController.setAmoled(true);
    expect(box.get('amoled'), isTrue);
    expect(ThemeController.amoled, isTrue);
  });

  test('closed box reads defaults and writes do not throw', () async {
    expect(ThemeController.amoled, isFalse);
    expect(ThemeController.accent, AppColors.defaultAccent);
    expect(ThemeController.titleLogo, isTrue);
    await ThemeController.setAmoled(true);
    await ThemeController.setAccent(const Color(0xFF4D8DFF));
    expect(ThemeController.amoled, isFalse);
  });

  test('profile override gate stays intact with a lawful box', () async {
    await Hive.openBox<dynamic>(ThemeController.boxName);
    await ThemeController.applyProfileTheme(
      accentColor: 0xFF9B6DFF,
      materialYou: false,
      amoled: true,
    );
    expect(ThemeController.amoled, isTrue);
    expect(ThemeController.accent, const Color(0xFF9B6DFF));
    await ThemeController.applyProfileTheme(
      accentColor: null,
      materialYou: null,
      amoled: null,
    );
    expect(ThemeController.amoled, isFalse);
    expect(ThemeController.accent, AppColors.defaultAccent);
  });
}
