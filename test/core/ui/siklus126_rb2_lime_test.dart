import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/animation_prefs.dart';

// Siklus126 lime: AnimationPrefs used a plain Hive.box('ui_prefs')
// call in _open (init/setListAnimations/setStyle) — a foreign-typed
// shared box crashed HiveError, and init cast the toggle `as bool`
// and the style `as String?` so junk values crashed too. Fail
// closed: defaults, writes inert zero-write, foreign box untouched,
// never reopened, in-memory session values still apply.
void main() {
  late Directory dir;
  void resetMemory() {
    AnimationPrefs.sessionReduceMotion = null;
    AnimationPrefs.listAnimations = true;
    AnimationPrefs.style = ListAnimStyle.rise;
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('anim126');
    Hive.init(dir.path);
    resetMemory();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign-typed box: init defaults, writes inert zero-write',
      () async {
    final foreign = await Hive.openBox<int>(AnimationPrefs.boxName);
    await foreign.put('keep', 7);
    await AnimationPrefs.init();
    expect(AnimationPrefs.listAnimations, isTrue);
    expect(AnimationPrefs.style, ListAnimStyle.rise);
    await AnimationPrefs.setListAnimations(false);
    expect(AnimationPrefs.listAnimations, isFalse);
    await AnimationPrefs.setStyle(ListAnimStyle.zoom);
    expect(AnimationPrefs.style, ListAnimStyle.zoom);
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
  });

  test('junk toggle/style values default, valid state round-trips',
      () async {
    final box = await Hive.openBox(AnimationPrefs.boxName);
    await box.put('listAnimations', 42);
    await box.put('listAnimStyle', 42);
    await AnimationPrefs.init();
    expect(AnimationPrefs.listAnimations, isTrue);
    expect(AnimationPrefs.style, ListAnimStyle.rise);
    await AnimationPrefs.setListAnimations(false);
    await AnimationPrefs.setStyle(ListAnimStyle.fade);
    resetMemory();
    await AnimationPrefs.init();
    expect(AnimationPrefs.listAnimations, isFalse);
    expect(AnimationPrefs.style, ListAnimStyle.fade);
  });

  test('closed box init opens safely, settings survive re-init', () async {
    await AnimationPrefs.init();
    expect(AnimationPrefs.listAnimations, isTrue);
    expect(AnimationPrefs.style, ListAnimStyle.rise);
    await AnimationPrefs.setListAnimations(false);
    await AnimationPrefs.setStyle(ListAnimStyle.zoom);
    resetMemory();
    await AnimationPrefs.init();
    expect(AnimationPrefs.listAnimations, isFalse);
    expect(AnimationPrefs.style, ListAnimStyle.zoom);
  });
}
