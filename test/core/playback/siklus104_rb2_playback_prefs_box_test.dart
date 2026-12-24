import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';

// Siklus104 RB2 lime: a closed or foreign-typed open
// 'playback_prefs' box must fail closed to defaults with
// inert writes instead of crashing settings/player reads
// that run synchronously during build.
void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('playback104_test');
    Hive.init(tempDir.path);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: defaults, no crash', () async {
    await Hive.openBox<int>(PlaybackPrefs.boxName);
    final prefs = PlaybackPrefs();
    expect(prefs.defaultQuality, 'auto');
    expect(prefs.autoplayNext, isTrue);
    expect(prefs.seekSeconds, 10);
    expect(prefs.nsfwSources, isFalse);
    expect(prefs.adultMetadata, isFalse);
  });

  test('foreign-typed open box: writes inert, box untouched', () async {
    final foreign = await Hive.openBox<int>(PlaybackPrefs.boxName);
    await foreign.put('keep', 7);
    final prefs = PlaybackPrefs();
    await prefs.setDefaultQuality('720p');
    await prefs.setAutoplayNext(false);
    await prefs.resetCustomBuffer();
    await PlaybackPrefs.init();
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(prefs.defaultQuality, 'auto');
  });

  test('closed box: defaults, writes inert, no reopen', () async {
    final prefs = PlaybackPrefs();
    expect(prefs.defaultQuality, 'auto');
    expect(prefs.autoplayNext, isTrue);
    await prefs.setDefaultQuality('720p');
    expect(Hive.isBoxOpen(PlaybackPrefs.boxName), isFalse);
  });

  test('normal box: values round-trip', () async {
    await PlaybackPrefs.init();
    final prefs = PlaybackPrefs();
    await prefs.setDefaultQuality('720p');
    await prefs.setAutoplayNext(false);
    await prefs.setSeekSeconds(15);
    expect(prefs.defaultQuality, '720p');
    expect(prefs.autoplayNext, isFalse);
    expect(prefs.seekSeconds, 15);
  });
}
