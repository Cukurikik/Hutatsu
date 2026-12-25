import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/data_saver_prefs.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('datasaver159');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign String data_saver fail-closed zero-write', () async {
    final foreign = await Hive.openBox<String>(DataSaverPrefs.boxName);
    await foreign.put('k', 'v');
    final before = DataSaverPrefs.revision.value;
    expect(DataSaverPrefs.enabled, isFalse);
    await DataSaverPrefs.setEnabled(true);
    expect(DataSaverPrefs.enabled, isFalse);
    expect(DataSaverPrefs.revision.value, before);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('foreign int data_saver fail-closed zero-write', () async {
    final foreign = await Hive.openBox<int>(DataSaverPrefs.boxName);
    await foreign.put('k', 7);
    expect(DataSaverPrefs.enabled, isFalse);
    await DataSaverPrefs.setEnabled(true);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('Object data_saver round-trip', () async {
    await Hive.openBox<Object>(DataSaverPrefs.boxName);
    await DataSaverPrefs.setEnabled(true);
    expect(DataSaverPrefs.enabled, isTrue);
    await DataSaverPrefs.setEnabled(false);
    expect(DataSaverPrefs.enabled, isFalse);
  });
  test('mistyped dynamic defaults; closed no-op', () async {
    final box = await Hive.openBox<dynamic>(DataSaverPrefs.boxName);
    await box.put('enabled', 'junk');
    expect(DataSaverPrefs.enabled, isFalse);
    await DataSaverPrefs.setEnabled(true);
    expect(DataSaverPrefs.enabled, isTrue);
    await box.close();
    expect(DataSaverPrefs.enabled, isFalse);
    await DataSaverPrefs.setEnabled(true);
    expect(DataSaverPrefs.enabled, isFalse);
  });
}
