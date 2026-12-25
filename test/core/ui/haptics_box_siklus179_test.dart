import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/haptics.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('haptics179');
    Hive.init(dir.path);
    HapticsPrefs.enabled = true;
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed ui_prefs init default on, setEnabled zero-write',
      () async {
    final foreign = await Hive.openBox<String>('ui_prefs');
    await foreign.put('k', 'v');
    await HapticsPrefs.init();
    expect(HapticsPrefs.enabled, isTrue);
    await HapticsPrefs.setEnabled(false);
    expect(HapticsPrefs.enabled, isFalse);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
    expect(foreign.containsKey('haptics'), isFalse);
  });
  test('Object ui_prefs stored false read and overwritten', () async {
    final box = await Hive.openBox<Object>('ui_prefs');
    await box.put('haptics', false);
    await HapticsPrefs.init();
    expect(HapticsPrefs.enabled, isFalse);
    await HapticsPrefs.setEnabled(true);
    expect(box.get('haptics'), isTrue);
  });
  test('Object? ui_prefs value written and read back', () async {
    final box = await Hive.openBox<Object?>('ui_prefs');
    await HapticsPrefs.setEnabled(false);
    expect(box.get('haptics'), isFalse);
    HapticsPrefs.enabled = true;
    await HapticsPrefs.init();
    expect(HapticsPrefs.enabled, isFalse);
  });
  test('mistyped dynamic value keeps default then overwritten', () async {
    final box = await Hive.openBox<dynamic>('ui_prefs');
    await box.put('haptics', 'off');
    await HapticsPrefs.init();
    expect(HapticsPrefs.enabled, isTrue);
    await HapticsPrefs.setEnabled(false);
    expect(box.get('haptics'), isFalse);
  });
}
