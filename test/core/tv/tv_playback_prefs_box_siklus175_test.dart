import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tv/tv_playback_prefs.dart';
void main() {
  late Directory dir;
  late TvPlaybackPrefs prefs;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tv175');
    Hive.init(dir.path);
    prefs = TvPlaybackPrefs(
      currentProfileId: () => 'default',
      ownerId: () => 'owner1',
    );
  });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign int box defaults zero-write clear safe', () async {
    final foreign = await Hive.openBox<int>(TvPlaybackPrefs.boxName);
    await foreign.put('k', 7);
    expect(prefs.choices.preferHdr, isFalse);
    await prefs.setPreferHdr(true);
    await prefs.clearCurrentProfile();
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
    expect(prefs.choices.preferHdr, isFalse);
  });
  test('mistyped dynamic defaults, overwrite works', () async {
    final box = await Hive.openBox<dynamic>(TvPlaybackPrefs.boxName);
    await box.put('owner1:default::preferHdr', 'junk');
    expect(prefs.choices.preferHdr, isFalse);
    await prefs.setPreferHdr(true);
    expect(prefs.choices.preferHdr, isTrue);
  });
  test('dynamic round-trip and clear deletes', () async {
    await Hive.openBox<dynamic>(TvPlaybackPrefs.boxName);
    await prefs.setWatchNextOptIn(true);
    expect(prefs.choices.watchNextOptIn, isTrue);
    await prefs.clearCurrentProfile();
    expect(prefs.choices.watchNextOptIn, isFalse);
  });
  test('Object box round-trip', () async {
    await Hive.openBox<Object>(TvPlaybackPrefs.boxName);
    await prefs.setMatchFrameRate(true);
    expect(prefs.choices.matchFrameRate, isTrue);
  });
  test('Object? box round-trip', () async {
    await Hive.openBox<Object?>(TvPlaybackPrefs.boxName);
    await prefs.setAudioPassthrough(true);
    expect(prefs.choices.audioPassthrough, isTrue);
  });
  test('unloaded identity defaults, writes dropped', () async {
    await Hive.openBox<dynamic>(TvPlaybackPrefs.boxName);
    final anon = TvPlaybackPrefs(
      currentProfileId: () => 'default',
      ownerId: () => '',
    );
    expect(anon.choices.preferHdr, isFalse);
    await anon.setPreferHdr(true);
    expect(prefs.choices.preferHdr, isFalse);
  });
}
