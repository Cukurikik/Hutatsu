import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';

// Siklus115 RB2 lime: a closed or foreign-typed open
// theme_prefs box must not crash ThemeController. Getters
// fail closed to defaults, setters are inert with zero
// writes to a foreign box, junk values decode to defaults,
// and valid values round-trip exactly.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('theme115');
    Hive.init(tmp.path);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  void expectDefaults() {
    expect(ThemeController.amoled, isFalse);
    expect(ThemeController.adaptiveColour, isFalse);
    expect(ThemeController.posterAccent, isFalse);
    expect(ThemeController.titleLogo, isTrue);
    expect(ThemeController.backgroundColour, isNull);
    expect(ThemeController.accent, AppColors.defaultAccent);
  }

  Future<void> exerciseSetters() async {
    await ThemeController.setAmoled(true);
    await ThemeController.setAdaptiveColour(true);
    await ThemeController.setPosterAccent(true);
    await ThemeController.setTitleLogo(false);
    await ThemeController.setAccent(const Color(0xFF4D8DFF));
    await ThemeController.setBackgroundColour(const Color(0xFF101014));
    await ThemeController.setMaterialYou(true);
  }

  test('closed box: defaults, setters inert', () async {
    expectDefaults();
    await exerciseSetters();
    expectDefaults();
    expect(Hive.isBoxOpen(ThemeController.boxName), isFalse);
  });

  test('foreign-typed box: defaults, inert setters, box untouched',
      () async {
    final foreign = await Hive.openBox<int>(ThemeController.boxName);
    await foreign.put('keep', 7);
    expectDefaults();
    await exerciseSetters();
    expectDefaults();
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
  });

  test('junk values in valid box decode to defaults', () async {
    final box = await Hive.openBox(ThemeController.boxName);
    await box.put('amoled', 'yes');
    await box.put('adaptiveColour', 1);
    await box.put('posterAccent', 'on');
    await box.put('titleLogo', 0);
    await box.put('accent', 'blue');
    await box.put('backgroundColour', true);
    expectDefaults();
  });

  test('valid box round-trips exactly', () async {
    await Hive.openBox(ThemeController.boxName);
    await ThemeController.setAmoled(true);
    await ThemeController.setAdaptiveColour(true);
    await ThemeController.setTitleLogo(false);
    await ThemeController.setAccent(const Color(0xFF4D8DFF));
    await ThemeController.setBackgroundColour(const Color(0xFF101014));
    expect(ThemeController.amoled, isTrue);
    expect(ThemeController.adaptiveColour, isTrue);
    expect(ThemeController.titleLogo, isFalse);
    expect(ThemeController.accent, const Color(0xFF4D8DFF));
    expect(ThemeController.backgroundColour, const Color(0xFF101014));
    await ThemeController.setBackgroundColour(null);
    expect(ThemeController.backgroundColour, isNull);
  });
}
