import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('pb183'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign typed playback_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(PlaybackPrefs.boxName);
    await foreign.put('autoplayNext', 'v');
    await PlaybackPrefs.init();
    final prefs = PlaybackPrefs();
    expect(prefs.autoplayNext, isTrue);
    expect(prefs.defaultQuality, 'auto');
    await prefs.setAutoplayNext(false);
    expect(foreign.length, 1); expect(foreign.get('autoplayNext'), 'v');
  });
  test('closed and mistyped playback_prefs default then overwrite', () async {
    final prefs = PlaybackPrefs();
    expect(prefs.autoplayNext, isTrue);
    await prefs.setAutoplayNext(false);
    final box = await Hive.openBox<dynamic>(PlaybackPrefs.boxName);
    await box.put('autoplayNext', 'yes');
    await box.put('defaultQuality', 42);
    await box.put('seekSeconds', 'x');
    expect(prefs.autoplayNext, isTrue);
    expect(prefs.defaultQuality, 'auto');
    expect(prefs.seekSeconds, 10);
    await prefs.setAutoplayNext(false);
    expect(prefs.autoplayNext, isFalse);
  });
  test('Object playback_prefs write read', () async {
    await Hive.openBox<Object>(PlaybackPrefs.boxName);
    final prefs = PlaybackPrefs();
    await prefs.setAutoplayNext(false);
    expect(prefs.autoplayNext, isFalse);
    await PlaybackPrefs.init();
    expect(prefs.autoplayNext, isFalse);
  });
  test('Object? playback_prefs write read', () async {
    await Hive.openBox<Object?>(PlaybackPrefs.boxName);
    final prefs = PlaybackPrefs();
    await prefs.setDefaultQuality('720p');
    expect(prefs.defaultQuality, '720p');
  });
}
