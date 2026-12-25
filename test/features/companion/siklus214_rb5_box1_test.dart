import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/features/companion/remote_prefs.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rb5s214box1');
    Hive.init(dir.path);
    RemotePrefs.instance.resetForTest();
  });

  tearDown(() async {
    RemotePrefs.instance.resetForTest();
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('pin214 box Object? sah terbaca-tertulis persisten', () async {
    final box = await Hive.openBox<Object?>(RemotePrefs.boxName);
    await box.put('showLabels', false);
    await RemotePrefs.init();
    expect(RemotePrefs.instance.showLabels, isFalse);
    await RemotePrefs.instance.setShowLabels(true);
    expect(box.get('showLabels'), isTrue);
  });

  test('pin214 box Object sah terbaca-tertulis', () async {
    final box = await Hive.openBox<Object>(RemotePrefs.boxName);
    await box.put('showLabels', false);
    await RemotePrefs.init();
    expect(RemotePrefs.instance.showLabels, isFalse);
    await RemotePrefs.instance.setShowLabels(true);
    expect(box.get('showLabels'), isTrue);
  });

  test('pin214 box asing int default zero-write utuh', () async {
    final box = await Hive.openBox<int>(RemotePrefs.boxName);
    await box.put('sentinel', 7);
    await RemotePrefs.init();
    expect(RemotePrefs.instance.showLabels, isTrue);
    await RemotePrefs.instance.setShowLabels(false);
    expect(RemotePrefs.instance.showLabels, isFalse);
    expect(box.get('sentinel'), 7);
    expect(box.length, 1);
  });

  test('pin214 mistyped default lalu tertimpa', () async {
    final box = await Hive.openBox(RemotePrefs.boxName);
    await box.put('showLabels', 'yes');
    await RemotePrefs.init();
    expect(RemotePrefs.instance.showLabels, isTrue);
    await RemotePrefs.instance.setShowLabels(false);
    expect(box.get('showLabels'), isFalse);
  });
}
