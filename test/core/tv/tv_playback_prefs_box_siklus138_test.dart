import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tv/tv_playback_prefs.dart';

void main() {
  late Directory dir;
  var owner = 'owner-a';
  TvPlaybackPrefs prefs() => TvPlaybackPrefs(
        currentProfileId: () => 'default',
        ownerId: () => owner,
      );
  bool allFalse(TvPlaybackPrefs p) =>
      !p.choices.matchFrameRate &&
      !p.choices.preferHdr &&
      !p.choices.audioPassthrough &&
      !p.choices.watchNextOptIn &&
      !p.choices.launcherChannelOptIn;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tvprefs138');
    Hive.init(dir.path);
    owner = 'owner-a';
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed tv_playback_prefs fails closed, zero writes', () async {
    final foreign = await Hive.openBox<String>(TvPlaybackPrefs.boxName);
    await foreign.put('seed', 'x');
    expect(allFalse(prefs()), isTrue);
    await prefs().setWatchNextOptIn(true);
    await prefs().setMatchFrameRate(true);
    await prefs().clearCurrentProfile();
    expect(foreign.get('seed'), 'x');
    expect(foreign.length, 1);
    expect(allFalse(prefs()), isTrue);
  });

  test('Object tv_playback_prefs is read, written and cleared', () async {
    await Hive.openBox<Object>(TvPlaybackPrefs.boxName);
    await prefs().setWatchNextOptIn(true);
    expect(prefs().choices.watchNextOptIn, isTrue);
    expect(prefs().choices.matchFrameRate, isFalse);
    await prefs().clearCurrentProfile();
    expect(allFalse(prefs()), isTrue);
  });

  test('closed tv_playback_prefs reads safe defaults, writes dropped',
      () async {
    expect(allFalse(prefs()), isTrue);
    await prefs().setWatchNextOptIn(true);
    await prefs().clearCurrentProfile();
    expect(allFalse(prefs()), isTrue);
  });

  test('unloaded identity still reads defaults and drops writes', () async {
    final box = await Hive.openBox(TvPlaybackPrefs.boxName);
    owner = '';
    expect(allFalse(prefs()), isTrue);
    await prefs().setWatchNextOptIn(true);
    expect(box.length, 0);
  });
}
