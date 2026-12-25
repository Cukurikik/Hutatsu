import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('rp189'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('typed String reader_prefs: String terbaca, tulis non-String ditolak (semantik siklus253)', () async {
    final foreign = await Hive.openBox<String>(ReaderPrefs.boxName);
    await foreign.put('theme', 'x');
    final prefs = ReaderPrefs();
    expect(prefs.fontSize, 16.0);
    expect(prefs.theme, 'x');
    expect(prefs.showPageNumber, isTrue);
    expect(prefs.readingMode, 'ltr');
    expect(prefs.novelPronunciations, isEmpty);
    await prefs.setFontSize(20);
    await prefs.setTheme('sepia');
    expect(foreign.length, 1);
    expect(foreign.get('theme'), 'sepia');
    expect(foreign.containsKey('fontSize'), isFalse);
  });
  test('mistyped reader values default then overwritten', () async {
    final box = await Hive.openBox<dynamic>(ReaderPrefs.boxName);
    await box.put('fontSize', 'big');
    await box.put('theme', 7);
    await box.put('showPageNumber', 'yes');
    await box.put('readingMode', 3);
    await box.put('novelPronunciations', 'x');
    await box.put('mangaBackground', 9);
    final prefs = ReaderPrefs();
    expect(prefs.fontSize, 16.0);
    expect(prefs.theme, 'dark');
    expect(prefs.showPageNumber, isTrue);
    expect(prefs.readingMode, 'ltr');
    expect(prefs.novelPronunciations, isEmpty);
    expect(prefs.mangaBackground, 'black');
    await prefs.setFontSize(20);
    expect(prefs.fontSize, 20.0);
    await prefs.setTheme('sepia');
    expect(prefs.theme, 'sepia');
  });
  test('Object reader_prefs write read', () async {
    await Hive.openBox<Object>(ReaderPrefs.boxName);
    final prefs = ReaderPrefs();
    await prefs.setFontSize(18);
    expect(prefs.fontSize, 18.0);
    await prefs.setTheme('black');
    expect(prefs.theme, 'black');
  });
  test('Object? reader_prefs write read delete', () async {
    await Hive.openBox<Object?>(ReaderPrefs.boxName);
    final prefs = ReaderPrefs();
    await prefs.setShowPageNumber(false);
    expect(prefs.showPageNumber, isFalse);
    await prefs.resetTapZones();
    expect(prefs.showPageNumber, isFalse);
  });
  test('closed reader_prefs default then init opens as before', () async {
    final prefs = ReaderPrefs();
    expect(prefs.fontSize, 16.0);
    expect(prefs.theme, 'dark');
    await ReaderPrefs.init();
    await prefs.setFontSize(19);
    expect(prefs.fontSize, 19.0);
  });
}
