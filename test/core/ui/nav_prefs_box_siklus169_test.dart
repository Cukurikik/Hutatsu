import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/nav_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('nav169');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign int nav_prefs defaults zero-write no notify', () async {
    final foreign = await Hive.openBox<int>(NavPrefs.boxName);
    await foreign.put('k', 7);
    final prefs = NavPrefs();
    var notified = 0;
    prefs.addListener(() => notified++);
    expect(prefs.tabs, NavPrefs.defaultTabs);
    expect(prefs.startTab, NavPrefs.defaultTabs.first);
    expect(prefs.keepDockExpanded, isFalse);
    expect(prefs.style, NavBarStyle.liquid);
    await prefs.setKeepDockExpanded(true);
    await prefs.setStyle(NavBarStyle.dock);
    await prefs.reset();
    expect(notified, 0);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('foreign bool nav_prefs defaults zero-write', () async {
    final foreign = await Hive.openBox<bool>(NavPrefs.boxName);
    await foreign.put('keepDockExpanded', true);
    final prefs = NavPrefs();
    expect(prefs.keepDockExpanded, isFalse);
    await prefs.setKeepDockExpanded(true);
    expect(foreign.length, 1);
    expect(foreign.get('keepDockExpanded'), isTrue);
  });
  test('mistyped dynamic defaults, overwrite and re-read work', () async {
    final box = await Hive.openBox<dynamic>(NavPrefs.boxName);
    await box.put('tabs', 42);
    await box.put('keepDockExpanded', 'yes');
    await box.put('glassTint', 'high');
    final prefs = NavPrefs();
    expect(prefs.tabs, NavPrefs.defaultTabs);
    expect(prefs.keepDockExpanded, isFalse);
    expect(prefs.glassTint, NavPrefs.defaultGlassTint);
    await prefs.setKeepDockExpanded(true);
    expect(prefs.keepDockExpanded, isTrue);
    await prefs.reset();
    expect(prefs.keepDockExpanded, isFalse);
    expect(box.get('keepDockExpanded'), isNull);
  });
  test('Object nav_prefs read write round-trip', () async {
    await Hive.openBox<Object>(NavPrefs.boxName);
    final prefs = NavPrefs();
    await prefs.setStyle(NavBarStyle.dock);
    expect(prefs.style, NavBarStyle.dock);
    await prefs.setGlassTint(0.5);
    expect(prefs.glassTint, 0.5);
  });
  test('Object? nav_prefs read write round-trip', () async {
    await Hive.openBox<Object?>(NavPrefs.boxName);
    final prefs = NavPrefs();
    await prefs.setKeepDockExpanded(true);
    expect(prefs.keepDockExpanded, isTrue);
    await prefs.setKeepDockExpanded(false);
    expect(prefs.keepDockExpanded, isFalse);
  });
}
