import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/search_history.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('srch181');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed box reads empty and writes zero', () async {
    final foreign = await Hive.openBox<String>(SearchHistory.boxName);
    await foreign.put('k', 'v');
    final s = SearchHistory();
    expect(s.recent(), isEmpty);
    await s.add('Naruto');
    await s.remove('Naruto');
    await s.clear();
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('Object box stored list read and overwritten', () async {
    final box = await Hive.openBox<Object>(SearchHistory.boxName);
    await box.put('queries', ['Boruto']);
    final s = SearchHistory();
    expect(s.recent(), ['Boruto']);
    await s.add('Naruto');
    expect(s.recent(), ['Naruto', 'Boruto']);
  });
  test('Object? box written and read back', () async {
    final box = await Hive.openBox<Object?>(SearchHistory.boxName);
    final s = SearchHistory();
    await s.add('Naruto');
    expect(box.get('queries'), ['Naruto']);
    expect(s.recent(), ['Naruto']);
    await s.clear();
    expect(s.recent(), isEmpty);
  });
  test('mistyped dynamic value reads empty then overwritten', () async {
    final box = await Hive.openBox<dynamic>(SearchHistory.boxName);
    await box.put('queries', 'oops');
    final s = SearchHistory();
    expect(s.recent(), isEmpty);
    await s.add('Naruto');
    expect(s.recent(), ['Naruto']);
  });
  test('closed box reads empty and writes are no-op', () async {
    final s = SearchHistory();
    expect(s.recent(), isEmpty);
    await s.add('Naruto');
    await s.clear();
    expect(s.recent(), isEmpty);
  });
}
