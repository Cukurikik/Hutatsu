import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tv/tv_playback_prefs.dart';

// Siklus94 RB2 lime: a closed or foreign-typed open
// 'tv_playback_prefs' box must fail closed (all choices false,
// writes inert) instead of crashing with a HiveError.
void main() {
  late Directory tempDir;
  late TvPlaybackPrefs prefs;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('tv_prefs94_test');
    Hive.init(tempDir.path);
    prefs = TvPlaybackPrefs(
      currentProfileId: () => 'default',
      ownerId: () => 'owner1',
    );
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: reads false, no crash', () async {
    await Hive.openBox<String>(TvPlaybackPrefs.boxName);
    final c = prefs.choices;
    expect(c.matchFrameRate, isFalse);
    expect(c.preferHdr, isFalse);
    expect(c.audioPassthrough, isFalse);
    expect(c.watchNextOptIn, isFalse);
    expect(c.launcherChannelOptIn, isFalse);
  });

  test('foreign-typed open box: writes/clear inert, box untouched', () async {
    final foreign = await Hive.openBox<String>(TvPlaybackPrefs.boxName);
    await foreign.put('keep', 'me');
    await prefs.setMatchFrameRate(true);
    await prefs.setWatchNextOptIn(true);
    await prefs.clearCurrentProfile();
    expect(foreign.get('keep'), 'me');
    expect(foreign.length, 1);
  });

  test('foreign-typed open box: init does not crash or reopen', () async {
    final foreign = await Hive.openBox<String>(TvPlaybackPrefs.boxName);
    await foreign.put('keep', 'me');
    await TvPlaybackPrefs.init();
    expect(Hive.box<String>(TvPlaybackPrefs.boxName).get('keep'), 'me');
    expect(prefs.choices.matchFrameRate, isFalse);
  });

  test('closed box: reads false, writes inert without reopen', () async {
    expect(prefs.choices.matchFrameRate, isFalse);
    await prefs.setMatchFrameRate(true);
    await prefs.clearCurrentProfile();
    expect(Hive.isBoxOpen(TvPlaybackPrefs.boxName), isFalse);
  });

  test('normal box: set, read and clear still work', () async {
    await TvPlaybackPrefs.init();
    await prefs.setMatchFrameRate(true);
    await prefs.setPreferHdr(true);
    expect(prefs.choices.matchFrameRate, isTrue);
    expect(prefs.choices.preferHdr, isTrue);
    expect(prefs.choices.watchNextOptIn, isFalse);
    await prefs.clearCurrentProfile();
    expect(prefs.choices.matchFrameRate, isFalse);
  });
}
