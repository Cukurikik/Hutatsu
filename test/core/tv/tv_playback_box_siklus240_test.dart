// Pin240 RB6: TvPlaybackPrefs box tv_playback_prefs terbuka
// di bawah tipe nilai sah lain (bool/Object?) tidak boleh
// crash Hive.box polos; box asing fail-closed: choices
// semua false (opt-in WatchNext/launcher mati), write
// zero-write, clear no-op, box asing utuh.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tv/tv_playback_prefs.dart';

void main() {
  late Directory dir;

  TvPlaybackPrefs prefs() => TvPlaybackPrefs(
        currentProfileId: () => 'default',
        ownerId: () => 'owner-1',
      );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('tv_playback_240');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('Box<bool> sah: choices baca, setter+clear round-trip', () async {
    await Hive.openBox<bool>(TvPlaybackPrefs.boxName);
    final p = prefs();
    expect(p.choices.watchNextOptIn, isFalse);
    await p.setWatchNextOptIn(true);
    await p.setAudioPassthrough(true);
    expect(p.choices.watchNextOptIn, isTrue);
    expect(p.choices.audioPassthrough, isTrue);
    expect(p.choices.launcherChannelOptIn, isFalse);
    await p.clearCurrentProfile();
    expect(p.choices.watchNextOptIn, isFalse);
    expect(p.choices.audioPassthrough, isFalse);
  });

  test('Box<Object?> sah: setter round-trip', () async {
    await Hive.openBox<Object?>(TvPlaybackPrefs.boxName);
    final p = prefs();
    await p.setLauncherChannelOptIn(true);
    expect(p.choices.launcherChannelOptIn, isTrue);
    await p.setLauncherChannelOptIn(false);
    expect(p.choices.launcherChannelOptIn, isFalse);
  });

  test('box asing String fail-closed, utuh zero-write', () async {
    final box = await Hive.openBox<String>(TvPlaybackPrefs.boxName);
    await box.put('foreign', 'keep');
    final p = prefs();
    expect(p.choices.watchNextOptIn, isFalse);
    expect(p.choices.launcherChannelOptIn, isFalse);
    await p.setWatchNextOptIn(true);
    expect(p.choices.watchNextOptIn, isFalse,
        reason: 'opt-in tanpa persist tidak boleh menyala');
    await p.clearCurrentProfile();
    expect(box.get('foreign'), 'keep');
    expect(box.length, 1);
  });
}
