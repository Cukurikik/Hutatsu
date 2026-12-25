import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/haptics.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('haptics136');
    Hive.init(dir.path);
    HapticsPrefs.enabled = true;
  });
  tearDown(() async {
    AppHaptics.resetForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed ui_prefs fails closed, zero writes, box intact',
      () async {
    final foreign = await Hive.openBox<String>(HapticsPrefs.boxName);
    await foreign.put('haptics', 'false');
    HapticsPrefs.enabled = false;
    await HapticsPrefs.init();
    expect(HapticsPrefs.enabled, isTrue);
    await HapticsPrefs.setEnabled(false);
    expect(foreign.get('haptics'), 'false');
    expect(foreign.length, 1);
  });

  test('Object ui_prefs is read and written', () async {
    final box = await Hive.openBox<Object>(HapticsPrefs.boxName);
    await box.put('haptics', false);
    await HapticsPrefs.init();
    expect(HapticsPrefs.enabled, isFalse);
    await HapticsPrefs.setEnabled(true);
    expect(box.get('haptics'), isTrue);
    expect(HapticsPrefs.enabled, isTrue);
  });

  test('closed ui_prefs reads default, set opens and persists', () async {
    await HapticsPrefs.init();
    expect(HapticsPrefs.enabled, isTrue);
    await HapticsPrefs.setEnabled(false);
    expect(HapticsPrefs.enabled, isFalse);
    HapticsPrefs.enabled = true;
    await HapticsPrefs.init();
    expect(HapticsPrefs.enabled, isFalse);
  });
}
