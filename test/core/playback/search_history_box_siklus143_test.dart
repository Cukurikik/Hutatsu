import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/search_history.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('searchhist143');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed search_history fails closed empty, zero writes',
      () async {
    final foreign = await Hive.openBox<String>(SearchHistory.boxName);
    await foreign.put('queries', 'naruto');
    final s = SearchHistory();
    expect(s.recent(), isEmpty);
    expect(s.suggestionsFor('nar'), isEmpty);
    await s.add('bleach');
    await s.remove('naruto');
    await s.clear();
    expect(foreign.length, 1);
    expect(foreign.get('queries'), 'naruto');
  });

  test('closed search_history reads empty and writes never throw', () async {
    final s = SearchHistory();
    expect(s.recent(), isEmpty);
    await s.add('bleach');
    await s.remove('bleach');
    await s.clear();
    expect(s.recent(), isEmpty);
  });

  test('Object search_history is read written and cleared', () async {
    final box = await Hive.openBox<Object>(SearchHistory.boxName);
    final s = SearchHistory();
    await s.add('naruto');
    expect(s.recent(), ['naruto']);
    expect(box.get('queries'), ['naruto']);
    await s.remove('naruto');
    expect(s.recent(), isEmpty);
    await s.add('bleach');
    await s.clear();
    expect(s.recent(), isEmpty);
  });

  test('dynamic search_history is read and written', () async {
    await Hive.openBox<dynamic>(SearchHistory.boxName);
    final s = SearchHistory();
    await s.add('bleach');
    expect(s.recent(), ['bleach']);
    expect(s.suggestionsFor('ble'), ['bleach']);
  });
}
