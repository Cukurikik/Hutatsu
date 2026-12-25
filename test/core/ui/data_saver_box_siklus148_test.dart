import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/ui/data_saver_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('saver148'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign typed data_saver_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(DataSaverPrefs.boxName);
    await foreign.put('k', 'v');
    final before = DataSaverPrefs.revision.value;
    expect(DataSaverPrefs.enabled, isFalse);
    await DataSaverPrefs.setEnabled(true);
    expect(DataSaverPrefs.enabled, isFalse);
    expect(DataSaverPrefs.revision.value, before);
    expect(foreign.length, 1); expect(foreign.get('k'), 'v');
  });
  test('closed data_saver_prefs fails closed', () async {
    final before = DataSaverPrefs.revision.value;
    expect(DataSaverPrefs.enabled, isFalse);
    await DataSaverPrefs.setEnabled(true);
    expect(DataSaverPrefs.revision.value, before);
  });
  test('Object data_saver_prefs read write', () async {
    await Hive.openBox<Object>(DataSaverPrefs.boxName);
    final before = DataSaverPrefs.revision.value;
    await DataSaverPrefs.setEnabled(true);
    expect(DataSaverPrefs.enabled, isTrue);
    expect(DataSaverPrefs.revision.value, before + 1);
    await DataSaverPrefs.setEnabled(false);
    expect(DataSaverPrefs.enabled, isFalse);
  });
}
