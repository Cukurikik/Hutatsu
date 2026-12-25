// Siklus253: ReaderPrefs box reader_prefs asing/tertutup/junk
// harus fail-closed ke default persis, bukan throw HiveError/
// TypeError yang melumpuhkan reader manga/novel.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('reader253');
    Hive.init(tmp.path);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('box dynamic sah: round-trip semua tipe + migrasi persis', () async {
    await Hive.openBox(ReaderPrefs.boxName);
    final p = ReaderPrefs();
    expect(p.theme, 'dark');
    expect(p.fontSize, 16.0);
    expect(p.keepScreenOn, isTrue);
    expect(p.readingMode, 'ltr');
    expect(p.mangaBackground, 'black');
    await p.setTheme('sepia');
    await p.setFontSize(20);
    await p.setKeepScreenOn(false);
    await p.setPreloadCount(99);
    await p.setNovelVoice(EntityId('voice1'));
    await p.setNovelPronunciations({'a': 'ei'});
    await p.setDirection('vertical');
    await p.setBackground('black');
    expect(p.theme, 'sepia');
    expect(p.fontSize, 20.0);
    expect(p.keepScreenOn, isFalse);
    expect(p.preloadCount, 8);
    expect(p.novelVoice, 'voice1');
    expect(p.novelPronunciations, {'a': 'ei'});
    expect(p.readingMode, 'webtoon');
    expect(p.mangaBackground, 'black');
  });

  test('Box<Object?> sah: round-trip', () async {
    await Hive.openBox<Object?>(ReaderPrefs.boxName);
    final p = ReaderPrefs();
    await p.setTheme('black');
    await p.setFontSize(18);
    expect(p.theme, 'black');
    expect(p.fontSize, 18.0);
  });

  test('Box<String>: String terbaca, tulis double ditolak utuh', () async {
    final box = await Hive.openBox<String>(ReaderPrefs.boxName);
    await box.put('theme', 'sepia');
    final p = ReaderPrefs();
    expect(p.theme, 'sepia');
    expect(p.fontSize, 16.0);
    await p.setFontSize(22);
    expect(box.containsKey('fontSize'), isFalse);
    expect(p.theme, 'sepia');
    await p.setTheme('dark');
    expect(p.theme, 'dark');
  });

  test('Box<bool>: bool terbaca, tulis String ditolak utuh', () async {
    final box = await Hive.openBox<bool>(ReaderPrefs.boxName);
    await box.put('keepScreenOn', false);
    final p = ReaderPrefs();
    expect(p.keepScreenOn, isFalse);
    expect(p.theme, 'dark');
    await p.setTheme('sepia');
    expect(box.containsKey('theme'), isFalse);
    expect(p.keepScreenOn, isFalse);
  });

  test('Box<double>: double terbaca, tulis String ditolak utuh', () async {
    final box = await Hive.openBox<double>(ReaderPrefs.boxName);
    await box.put('fontSize', 21.5);
    final p = ReaderPrefs();
    expect(p.fontSize, 21.5);
    await p.setTheme('sepia');
    expect(box.containsKey('theme'), isFalse);
    expect(p.fontSize, 21.5);
  });

  test('box asing List: default, zero-write utuh, init aman', () async {
    final box = await Hive.openBox<List>(ReaderPrefs.boxName);
    await box.put('theme', ['sepia']);
    final p = ReaderPrefs();
    expect(p.theme, 'dark');
    expect(p.fontSize, 16.0);
    expect(p.keepScreenOn, isTrue);
    await p.setTheme('black');
    await p.setFontSize(20);
    await p.resetTapZones();
    await ReaderPrefs.init();
    expect(box.get('theme'), ['sepia']);
    expect(box.length, 1);
  });

  test('junk salah-tipe: default persis, pronunciations tersaring',
      () async {
    final box = await Hive.openBox(ReaderPrefs.boxName);
    await box.putAll({
      'theme': 42,
      'fontSize': 'besar',
      'keepScreenOn': 'yes',
      'preloadCount': true,
      'direction': 7,
      'readingMode': 7,
      'background': 7,
      'mangaBackground': 7,
      'customFilterColor': 1.5,
      'novelPronunciations': {'a': 1, 'b': 'bee', 3: 'x'},
      'brightness': double.infinity,
      'lineHeight': double.nan,
      'tapZones_ltr': 9,
    });
    final p = ReaderPrefs();
    expect(p.theme, 'dark');
    expect(p.fontSize, 16.0);
    expect(p.keepScreenOn, isTrue);
    expect(p.preloadCount, 6);
    expect(p.direction, 'ltr');
    expect(p.readingMode, 'ltr');
    expect(p.mangaBackground, 'black');
    expect(p.customFilterColor, 0xFFFFBA55);
    expect(p.novelPronunciations, {'b': 'bee'});
    expect(p.brightness, -1.0);
    expect(p.lineHeight, 1.6);
    expect(p.tapZonesForMode('ltr'), isNotNull);
  });

  test('box tertutup: default, setter tanpa reopen', () async {
    final box = await Hive.openBox(ReaderPrefs.boxName);
    await box.put('theme', 'sepia');
    await box.close();
    final p = ReaderPrefs();
    expect(p.theme, 'dark');
    expect(p.fontSize, 16.0);
    await p.setTheme('black');
    await p.resetTapZones();
    expect(Hive.isBoxOpen(ReaderPrefs.boxName), isFalse);
  });
}
