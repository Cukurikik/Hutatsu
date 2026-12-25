import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('tc189'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign typed theme_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(ThemeController.boxName);
    await foreign.put('amoled', 'x');
    expect(ThemeController.amoled, isFalse);
    expect(ThemeController.adaptiveColour, isFalse);
    expect(ThemeController.posterAccent, isFalse);
    expect(ThemeController.titleLogo, isTrue);
    expect(ThemeController.backgroundColour, isNull);
    expect(ThemeController.accent.toARGB32(), AppColors.defaultAccent.toARGB32());
    await ThemeController.setAmoled(true);
    await ThemeController.setAccent(const Color(0xFF123456));
    await ThemeController.setBackgroundColour(const Color(0xFF101010));
    expect(foreign.length, 1);
    expect(foreign.get('amoled'), 'x');
  });
  test('mistyped theme values default then overwritten', () async {
    final box = await Hive.openBox<dynamic>(ThemeController.boxName);
    await box.put('amoled', 'yes');
    await box.put('accent', 'red');
    await box.put('backgroundColour', 'x');
    await box.put('titleLogo', 1);
    expect(ThemeController.amoled, isFalse);
    expect(ThemeController.accent.toARGB32(), AppColors.defaultAccent.toARGB32());
    expect(ThemeController.backgroundColour, isNull);
    expect(ThemeController.titleLogo, isTrue);
    await ThemeController.setAmoled(true);
    expect(ThemeController.amoled, isTrue);
    await ThemeController.setAccent(const Color(0xFF123456));
    expect(ThemeController.accent.toARGB32(), 0xFF123456);
  });
  test('Object theme_prefs write read delete', () async {
    await Hive.openBox<Object>(ThemeController.boxName);
    await ThemeController.setAmoled(true);
    expect(ThemeController.amoled, isTrue);
    await ThemeController.setBackgroundColour(const Color(0xFF101010));
    expect(ThemeController.backgroundColour?.toARGB32(), 0xFF101010);
    await ThemeController.setBackgroundColour(null);
    expect(ThemeController.backgroundColour, isNull);
  });
  test('Object? theme_prefs write read', () async {
    await Hive.openBox<Object?>(ThemeController.boxName);
    await ThemeController.setAdaptiveColour(true);
    expect(ThemeController.adaptiveColour, isTrue);
    await ThemeController.setTitleLogo(false);
    expect(ThemeController.titleLogo, isFalse);
  });
  test('closed theme_prefs default then init opens as before', () async {
    expect(ThemeController.amoled, isFalse);
    expect(ThemeController.accent.toARGB32(), AppColors.defaultAccent.toARGB32());
    await ThemeController.init();
    await ThemeController.setAmoled(true);
    expect(ThemeController.amoled, isTrue);
  });
}
