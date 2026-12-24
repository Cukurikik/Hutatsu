import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/search_history.dart';

// Siklus92 RB2 lime: a foreign-typed open 'search_history' box must
// fail closed instead of crashing recent/add/remove/clear with a
// HiveError on the first search-history access.
void main() {
  late Directory tempDir;
  late SearchHistory history;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('history92_test');
    Hive.init(tempDir.path);
    history = SearchHistory();
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: recent/suggestions empty, no crash',
      () async {
    await Hive.openBox<String>(SearchHistory.boxName);
    expect(history.recent(), isEmpty);
    expect(history.suggestionsFor('na'), isEmpty);
  });

  test('foreign-typed open box: add/remove/clear inert, box untouched',
      () async {
    final foreign = await Hive.openBox<String>(SearchHistory.boxName);
    await foreign.put('keep', 'me');
    await history.add('naruto');
    await history.remove('naruto');
    await history.clear();
    expect(foreign.get('keep'), 'me');
    expect(foreign.length, 1);
  });

  test('foreign-typed open box: init does not crash or reopen', () async {
    final foreign = await Hive.openBox<String>(SearchHistory.boxName);
    await foreign.put('keep', 'me');
    await SearchHistory.init();
    expect(Hive.box<String>(SearchHistory.boxName).get('keep'), 'me');
    expect(history.recent(), isEmpty);
  });

  test('closed box: recent empty, writes inert without reopen', () async {
    expect(history.recent(), isEmpty);
    await history.add('naruto');
    await history.remove('naruto');
    await history.clear();
    expect(Hive.isBoxOpen(SearchHistory.boxName), isFalse);
  });

  test('normal box: add and recent still work', () async {
    await SearchHistory.init();
    await history.add('naruto');
    await history.add('bleach');
    expect(history.recent(), ['bleach', 'naruto']);
  });
}
