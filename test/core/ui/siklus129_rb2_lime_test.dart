import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/nav_prefs.dart';

// Siklus129 lime: NavPrefs used a plain Hive.box call in _box — a
// foreign-typed open box crashed HiveError on the synchronous getter
// path used during shell build (tabs/startTab/style) and in setters.
// Fail closed: getters return defaults, writes stay inert zero-write,
// foreign box untouched, never reopened.
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('nav129');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign-typed box: defaults, writes inert zero-write', () async {
    final foreign = await Hive.openBox<int>(NavPrefs.boxName);
    await foreign.put('keep', 7);
    final prefs = NavPrefs();
    expect(prefs.tabs, NavPrefs.defaultTabs);
    expect(prefs.startTab, NavPrefs.defaultTabs.first);
    expect(prefs.style, NavBarStyle.liquid);
    expect(prefs.isDefault, isTrue);
    await prefs.setTabs([DockTab.home, DockTab.music, DockTab.profile]);
    await prefs.setStartTab(DockTab.music);
    await prefs.reset();
    expect(prefs.tabs, NavPrefs.defaultTabs);
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
  });

  test('junk values default, valid state round-trips', () async {
    final box = await Hive.openBox(NavPrefs.boxName);
    await box.put('tabs', 42);
    await box.put('style', 42);
    final prefs = NavPrefs();
    expect(prefs.tabs, NavPrefs.defaultTabs);
    expect(prefs.style, NavBarStyle.liquid);
    await prefs.setTabs(
        [DockTab.downloads, DockTab.history, DockTab.home, DockTab.profile]);
    expect(prefs.tabs,
        [DockTab.downloads, DockTab.history, DockTab.home, DockTab.profile]);
    await prefs.setStartTab(DockTab.history);
    expect(prefs.startTab, DockTab.history);
  });

  test('closed box defaults; init opens safely, setting persists', () async {
    final prefs = NavPrefs();
    expect(prefs.tabs, NavPrefs.defaultTabs);
    await NavPrefs.init();
    await prefs.setTabs([DockTab.home, DockTab.music, DockTab.profile]);
    expect(prefs.tabs, [DockTab.home, DockTab.music, DockTab.profile]);
  });
}
