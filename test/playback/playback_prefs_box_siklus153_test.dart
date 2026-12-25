import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pb153');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed playback_prefs defaults zero-write init safe', () async {
    final foreign = await Hive.openBox<String>(PlaybackPrefs.boxName);
    await foreign.put('k', 'v');
    await PlaybackPrefs.init();
    final prefs = PlaybackPrefs();
    expect(prefs.defaultQuality, 'auto');
    expect(prefs.autoplayNext, isTrue);
    expect(prefs.defaultSpeed, 1.0);
    await prefs.setDefaultQuality('720p');
    await prefs.resetCustomBuffer();
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('closed playback_prefs defaults, writes are zero-write no throw', () async {
    final prefs = PlaybackPrefs();
    expect(prefs.defaultQuality, 'auto');
    expect(prefs.seekSeconds, 10);
    await prefs.setDefaultQuality('720p');
    expect(Hive.isBoxOpen(PlaybackPrefs.boxName), isFalse);
    expect(prefs.defaultQuality, 'auto');
  });
  test('Object playback_prefs read write delete round-trip', () async {
    final box = await Hive.openBox<Object>(PlaybackPrefs.boxName);
    await box.put('defaultQuality', '720p');
    await PlaybackPrefs.init();
    final prefs = PlaybackPrefs();
    expect(prefs.defaultQuality, '720p');
    await prefs.setDefaultQuality('480p');
    expect(box.get('defaultQuality'), '480p');
    await prefs.resetCustomBuffer();
    expect(prefs.customBufMaxSecs, 60);
  });
  test('mistyped dynamic values fall back to defaults, overwrite works', () async {
    final box = await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
    await box.put('defaultQuality', 42);
    await box.put('autoplayNext', 'yes');
    await box.put('defaultSpeed', 'fast');
    final prefs = PlaybackPrefs();
    expect(prefs.defaultQuality, 'auto');
    expect(prefs.autoplayNext, isTrue);
    expect(prefs.defaultSpeed, 1.0);
    await prefs.setDefaultQuality('1080p');
    expect(prefs.defaultQuality, '1080p');
  });
}
