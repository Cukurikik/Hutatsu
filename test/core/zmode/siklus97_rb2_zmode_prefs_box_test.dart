import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';

// Siklus97 RB2 lime: a foreign-typed open 'zmode_prefs' box (or
// junk values in a normal box) must fail closed (mode on, anime,
// writes inert) instead of crashing with HiveError/TypeError.
void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('zmode97_test');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: defaults on/anime, init no crash',
      () async {
    await Hive.openBox<int>(ZModePrefs.boxName);
    expect(ZModePrefs.enabled, isTrue);
    expect(ZModePrefs.streamKind, StreamKind.anime);
    await ZModePrefs.init();
    expect(ZModePrefs.enabled, isTrue);
  });

  test('foreign-typed open box: writes inert, box untouched', () async {
    final foreign = await Hive.openBox<int>(ZModePrefs.boxName);
    await foreign.put('keep', 7);
    final before = ZModePrefs.revision.value;
    await ZModePrefs.setEnabled(false);
    await ZModePrefs.setStreamKind(StreamKind.movie);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(ZModePrefs.revision.value, before);
    expect(ZModePrefs.enabled, isTrue);
    expect(ZModePrefs.streamKind, StreamKind.anime);
  });

  test('normal box: junk values fail closed to defaults', () async {
    await ZModePrefs.init();
    final box = Hive.box(ZModePrefs.boxName);
    await box.put('enabled', 'yes');
    await box.put('streamKind', 42);
    expect(ZModePrefs.enabled, isTrue);
    expect(ZModePrefs.streamKind, StreamKind.anime);
  });

  test('closed box defaults; normal values still work', () async {
    expect(ZModePrefs.enabled, isTrue);
    expect(ZModePrefs.streamKind, StreamKind.anime);
    await ZModePrefs.init();
    await ZModePrefs.setStreamKind(StreamKind.movie);
    expect(ZModePrefs.streamKind, StreamKind.movie);
    await ZModePrefs.setEnabled(false);
    expect(ZModePrefs.enabled, isFalse);
  });
}
