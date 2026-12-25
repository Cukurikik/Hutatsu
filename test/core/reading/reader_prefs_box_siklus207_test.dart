import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('reader_prefs207');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('typed String box: String terbaca/ditulis, double ditolak (semantik siklus253)',
      () async {
    final foreign = await Hive.openBox<String>(ReaderPrefs.boxName);
    await foreign.put('theme', 'sepia');
    final p = ReaderPrefs();
    expect(p.theme, 'sepia');
    expect(p.fontSize, 16);
    expect(p.novelPronunciations, isEmpty);
    await p.setTheme('black');
    await p.setFontSize(20);
    expect(foreign.get('theme'), 'black');
    expect(foreign.containsKey('fontSize'), isFalse);
  });

  test('Object? and Object boxes stay readable and writable', () async {
    final nullable = await Hive.openBox<Object?>(ReaderPrefs.boxName);
    await nullable.put('theme', 'sepia');
    await nullable.put('fontSize', 20.0);
    final p = ReaderPrefs();
    expect(p.theme, 'sepia');
    expect(p.fontSize, 20);
    await p.setTheme('black');
    expect(nullable.get('theme'), 'black');
    await nullable.close();
    final object = await Hive.openBox<Object>(ReaderPrefs.boxName);
    expect(ReaderPrefs().theme, 'black');
    await ReaderPrefs().setDirection('rtl');
    expect(object.get('direction'), 'rtl');
  });

  test('mistyped values read as defaults then explicit write overwrites',
      () async {
    final box = await Hive.openBox<dynamic>(ReaderPrefs.boxName);
    await box.put('theme', 42);
    await box.put('fontSize', 'big');
    await box.put('showPageNumber', 'yes');
    await box.put('novelPronunciations', 'nope');
    await box.put('readingMode', 7);
    final p = ReaderPrefs();
    expect(p.theme, 'dark');
    expect(p.fontSize, 16);
    expect(p.showPageNumber, isTrue);
    expect(p.novelPronunciations, isEmpty);
    expect(p.readingMode, 'ltr');
    await p.setFontSize(18);
    expect(p.fontSize, 18);
    expect(box.get('fontSize'), 18.0);
  });

  test('closed box reads defaults and writes do not throw or reopen',
      () async {
    final p = ReaderPrefs();
    expect(p.theme, 'dark');
    expect(p.fontSize, 16);
    await p.setTheme('sepia');
    expect(Hive.isBoxOpen(ReaderPrefs.boxName), isFalse);
  });
}
