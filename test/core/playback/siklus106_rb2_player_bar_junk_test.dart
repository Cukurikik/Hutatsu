import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';

// Siklus106 RB2 lime: playerBarTop/Left/Right are read without
// a defaultValue (unset = shipped layout). Junk-typed values in
// a legitimately open 'playback_prefs' box (legacy/hand-edited/
// backup) must fail closed to null (default layout) instead of
// crashing synchronous player/settings reads with a cast error.
void main() {
  late Directory tempDir;
  late Box box;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('playerbar106_test');
    Hive.init(tempDir.path);
    box = await Hive.openBox(PlaybackPrefs.boxName);
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('junk non-list player bar values fall back to null', () async {
    await box.putAll({
      'playerBarTop': 'play',
      'playerBarLeft': 7,
      'playerBarRight': {'play': true},
    });
    final prefs = PlaybackPrefs();
    expect(prefs.playerBarTop, isNull);
    expect(prefs.playerBarLeft, isNull);
    expect(prefs.playerBarRight, isNull);
  });

  test('junk elements are dropped, string elements kept', () async {
    await box.put('playerBarTop', ['play', 7, true, 'seek']);
    await box.put('playerBarLeft', [null, 'back']);
    expect(PlaybackPrefs().playerBarTop, ['play', 'seek']);
    expect(PlaybackPrefs().playerBarLeft, ['back']);
  });

  test('unset stays null and valid layout round-trips', () async {
    final prefs = PlaybackPrefs();
    expect(prefs.playerBarTop, isNull);
    await prefs.setPlayerBar(['play'], ['back'], ['seek', 'menu']);
    expect(prefs.playerBarTop, ['play']);
    expect(prefs.playerBarLeft, ['back']);
    expect(prefs.playerBarRight, ['seek', 'menu']);
    await prefs.resetPlayerBar();
    expect(prefs.playerBarTop, isNull);
    expect(prefs.playerBarLeft, isNull);
    expect(prefs.playerBarRight, isNull);
  });

  test('junk overwritten by setter reads back valid', () async {
    await box.put('playerBarTop', 'junk');
    final prefs = PlaybackPrefs();
    expect(prefs.playerBarTop, isNull);
    await prefs.setPlayerBar(['play'], [], []);
    expect(prefs.playerBarTop, ['play']);
  });
}
