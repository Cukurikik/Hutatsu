// jarum157: TvPlaybackPrefs atas box tv_playback_prefs yang
// terbuka tipe asing/tertutup tidak boleh throw HiveError
// mentah. Pilihan TV membaca safe default, tulis/hapus ke
// box asing/tertutup zero-write dan box asing utuh.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tv/tv_playback_prefs.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum157');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  TvPlaybackPrefs prefs() => TvPlaybackPrefs(
        currentProfileId: () => 'default',
        ownerId: () => 'owner-a',
      );

  void expectSafeDefaults() {
    final c = prefs().choices;
    expect(c.matchFrameRate, isFalse);
    expect(c.preferHdr, isFalse);
    expect(c.audioPassthrough, isFalse);
    expect(c.watchNextOptIn, isFalse);
    expect(c.launcherChannelOptIn, isFalse);
  }

  test('jarum157 Box<String> asing: safe default, zero-write utuh',
      () async {
    final box = await Hive.openBox<String>(TvPlaybackPrefs.boxName);
    await box.put('sentinel', 'keep');
    expectSafeDefaults();
    await prefs().setWatchNextOptIn(true);
    await prefs().clearCurrentProfile();
    expect(box.get('sentinel'), 'keep');
    expect(box.length, 1);
  });

  test('jarum157 Box<Map> asing: safe default, zero-write utuh', () async {
    final box = await Hive.openBox<Map>(TvPlaybackPrefs.boxName);
    await box.put('sentinel', {'keep': true});
    expectSafeDefaults();
    await prefs().setMatchFrameRate(true);
    await prefs().clearCurrentProfile();
    expect(box.get('sentinel'), {'keep': true});
    expect(box.length, 1);
  });

  test('jarum157 box tertutup: safe default, tulis/hapus no-op', () async {
    expectSafeDefaults();
    await prefs().setPreferHdr(true);
    await prefs().clearCurrentProfile();
    expectSafeDefaults();
  });

  test('jarum157 Box<dynamic> sah: terbaca-tertulis-terhapus', () async {
    await Hive.openBox<dynamic>(TvPlaybackPrefs.boxName);
    await prefs().setWatchNextOptIn(true);
    expect(prefs().choices.watchNextOptIn, isTrue);
    await prefs().clearCurrentProfile();
    expect(prefs().choices.watchNextOptIn, isFalse);
  });

  test('jarum157 Box<Object?> sah: terbaca-tertulis-terhapus', () async {
    await Hive.openBox<Object?>(TvPlaybackPrefs.boxName);
    await prefs().setAudioPassthrough(true);
    expect(prefs().choices.audioPassthrough, isTrue);
    await prefs().clearCurrentProfile();
    expect(prefs().choices.audioPassthrough, isFalse);
  });

  test('jarum157 Box<Object> sah: terbaca-tertulis-terhapus', () async {
    await Hive.openBox<Object>(TvPlaybackPrefs.boxName);
    await prefs().setPreferHdr(true);
    expect(prefs().choices.preferHdr, isTrue);
    await prefs().clearCurrentProfile();
    expect(prefs().choices.preferHdr, isFalse);
  });
}
