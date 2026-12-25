import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/companion/remote_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('remote172');
    Hive.init(dir.path);
    RemotePrefs.instance.resetForTest();
  });
  tearDown(() async {
    RemotePrefs.instance.resetForTest();
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign int remote box defaults zero-write', () async {
    final foreign = await Hive.openBox<int>(RemotePrefs.boxName);
    await foreign.put('k', 7);
    await RemotePrefs.init();
    expect(RemotePrefs.instance.showLabels, isTrue);
    await RemotePrefs.instance.setShowLabels(false);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('foreign bool remote box defaults zero-write', () async {
    final foreign = await Hive.openBox<bool>(RemotePrefs.boxName);
    await foreign.put('showLabels', false);
    await RemotePrefs.init();
    expect(RemotePrefs.instance.showLabels, isTrue);
    await RemotePrefs.instance.setShowLabels(false);
    expect(foreign.length, 1);
    expect(foreign.get('showLabels'), isFalse);
  });
  test('mistyped dynamic defaults, overwrite works', () async {
    final box = await Hive.openBox<dynamic>(RemotePrefs.boxName);
    await box.put('showLabels', 'yes');
    await RemotePrefs.init();
    expect(RemotePrefs.instance.showLabels, isTrue);
    await RemotePrefs.instance.setShowLabels(false);
    expect(box.get('showLabels'), isFalse);
  });
  test('Object remote box read write round-trip', () async {
    final box = await Hive.openBox<Object>(RemotePrefs.boxName);
    await box.put('showLabels', false);
    await RemotePrefs.init();
    expect(RemotePrefs.instance.showLabels, isFalse);
    await RemotePrefs.instance.setShowLabels(true);
    expect(box.get('showLabels'), isTrue);
  });
  test('Object? remote box read write round-trip', () async {
    final box = await Hive.openBox<Object?>(RemotePrefs.boxName);
    await box.put('showLabels', false);
    await RemotePrefs.init();
    expect(RemotePrefs.instance.showLabels, isFalse);
    await RemotePrefs.instance.setShowLabels(true);
    expect(box.get('showLabels'), isTrue);
  });
}
