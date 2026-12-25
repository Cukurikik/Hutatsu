import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/animation_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('anim165');
    Hive.init(dir.path);
    AnimationPrefs.sessionReduceMotion = null;
    AnimationPrefs.listAnimations = true;
    AnimationPrefs.style = ListAnimStyle.rise;
  });
  tearDown(() async {
    AnimationPrefs.sessionReduceMotion = null;
    AnimationPrefs.listAnimations = true;
    AnimationPrefs.style = ListAnimStyle.rise;
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign String ui_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(AnimationPrefs.boxName);
    await foreign.put('k', 'v');
    AnimationPrefs.listAnimations = false;
    AnimationPrefs.style = ListAnimStyle.zoom;
    await AnimationPrefs.init();
    expect(AnimationPrefs.listAnimations, isTrue);
    expect(AnimationPrefs.style, ListAnimStyle.rise);
    // Siklus126 menang: pilihan in-memory tetap berlaku walau box
    // asing zero-write; yang dijaga di sini box asingnya utuh.
    await AnimationPrefs.setListAnimations(false);
    await AnimationPrefs.setStyle(ListAnimStyle.fade);
    expect(AnimationPrefs.listAnimations, isFalse);
    expect(AnimationPrefs.style, ListAnimStyle.fade);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('foreign int ui_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<int>(AnimationPrefs.boxName);
    await foreign.put('k', 7);
    AnimationPrefs.listAnimations = false;
    await AnimationPrefs.init();
    expect(AnimationPrefs.listAnimations, isTrue);
    await AnimationPrefs.setListAnimations(false);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('mistyped dynamic defaults, overwrite and re-read work', () async {
    final box = await Hive.openBox<dynamic>(AnimationPrefs.boxName);
    await box.put('listAnimations', 'yes');
    await box.put('listAnimStyle', 123);
    AnimationPrefs.listAnimations = false;
    AnimationPrefs.style = ListAnimStyle.zoom;
    await AnimationPrefs.init();
    expect(AnimationPrefs.listAnimations, isTrue);
    expect(AnimationPrefs.style, ListAnimStyle.rise);
    await AnimationPrefs.setListAnimations(false);
    await AnimationPrefs.setStyle(ListAnimStyle.fade);
    AnimationPrefs.listAnimations = true;
    AnimationPrefs.style = ListAnimStyle.rise;
    await AnimationPrefs.init();
    expect(AnimationPrefs.listAnimations, isFalse);
    expect(AnimationPrefs.style, ListAnimStyle.fade);
  });
  test('Object ui_prefs read write round-trip', () async {
    await Hive.openBox<Object>(AnimationPrefs.boxName);
    await AnimationPrefs.setListAnimations(false);
    await AnimationPrefs.setStyle(ListAnimStyle.zoom);
    AnimationPrefs.listAnimations = true;
    AnimationPrefs.style = ListAnimStyle.rise;
    await AnimationPrefs.init();
    expect(AnimationPrefs.listAnimations, isFalse);
    expect(AnimationPrefs.style, ListAnimStyle.zoom);
  });
  test('Object? ui_prefs read write round-trip', () async {
    await Hive.openBox<Object?>(AnimationPrefs.boxName);
    await AnimationPrefs.setStyle(ListAnimStyle.fade);
    AnimationPrefs.style = ListAnimStyle.rise;
    await AnimationPrefs.init();
    expect(AnimationPrefs.style, ListAnimStyle.fade);
  });
}
