import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/nav_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('nav149'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign typed nav_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(NavPrefs.boxName);
    await foreign.put('k', 'v');
    final prefs = NavPrefs();
    var notified = 0;
    prefs.addListener(() => notified++);
    expect(prefs.tabs, NavPrefs.defaultTabs);
    expect(prefs.startTab, DockTab.home);
    expect(prefs.keepDockExpanded, isFalse);
    expect(prefs.style, NavBarStyle.liquid);
    expect(prefs.glassTint, NavPrefs.defaultGlassTint);
    expect(prefs.glassQuality, NavPrefs.defaultGlassQuality);
    expect(prefs.glassBlurEnabled, isTrue);
    expect(prefs.glassVisibility, 0);
    expect(prefs.isDefault, isTrue);
    await prefs.setTabs([DockTab.home, DockTab.search, DockTab.profile]);
    await prefs.setStartTab(DockTab.search);
    await prefs.setKeepDockExpanded(true);
    await prefs.setStyle(NavBarStyle.dock);
    await prefs.setGlassTint(0.5);
    await prefs.setGlassBlurEnabled(false);
    await prefs.setGlassVisibility(0.5);
    await prefs.reset();
    expect(notified, 0);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('closed nav_prefs fails closed', () async {
    final prefs = NavPrefs();
    var notified = 0;
    prefs.addListener(() => notified++);
    expect(prefs.tabs, NavPrefs.defaultTabs);
    expect(prefs.startTab, DockTab.home);
    await prefs.setStartTab(DockTab.search);
    await prefs.reset();
    expect(notified, 0);
  });
  test('mistyped dynamic nav_prefs defaults, overwrite works', () async {
    final box = await Hive.openBox<dynamic>(NavPrefs.boxName);
    await box.put('tabs', 'junk');
    await box.put('glassTint', 'x');
    final prefs = NavPrefs();
    expect(prefs.tabs, NavPrefs.defaultTabs);
    expect(prefs.glassTint, NavPrefs.defaultGlassTint);
    await prefs.setGlassTint(0.5);
    expect(prefs.glassTint, 0.5);
  });
  test('Object nav_prefs read write delete', () async {
    await Hive.openBox<Object>(NavPrefs.boxName);
    final prefs = NavPrefs();
    await prefs.setStartTab(DockTab.music);
    expect(prefs.startTab, DockTab.music);
    await prefs.setKeepDockExpanded(true);
    expect(prefs.keepDockExpanded, isTrue);
    await prefs.reset();
    expect(prefs.startTab, DockTab.home);
    expect(prefs.keepDockExpanded, isFalse);
  });
}
