import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/search_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('search148'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign typed search_view_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(SearchPrefs.boxName);
    await foreign.put('k', 'v');
    final prefs = SearchPrefs();
    var notified = 0;
    prefs.addListener(() => notified++);
    expect(prefs.tvSearchStyle, 'new');
    expect(prefs.layout, SearchLayout.vertical);
    expect(prefs.currentSourceOnly, isTrue);
    expect(prefs.contentFilterName, isNull);
    expect(prefs.genre, isNull);
    expect(prefs.ratingFilterName, isNull);
    expect(prefs.decade, isNull);
    await prefs.setTvSearchStyle('classic');
    await prefs.setLayout(SearchLayout.horizontal);
    await prefs.setCurrentSourceOnly(false);
    await prefs.setContentFilterName('anime');
    await prefs.setGenre('Action');
    await prefs.setRatingFilterName('pg');
    await prefs.setDecade(2020);
    await prefs.setDecade(null);
    expect(notified, 0);
    expect(foreign.length, 1); expect(foreign.get('k'), 'v');
  });
  test('closed search_view_prefs fails closed', () async {
    final prefs = SearchPrefs();
    var notified = 0;
    prefs.addListener(() => notified++);
    expect(prefs.layout, SearchLayout.vertical);
    expect(prefs.currentSourceOnly, isTrue);
    expect(prefs.contentFilterName, isNull);
    await prefs.setLayout(SearchLayout.horizontal);
    await prefs.setContentFilterName('anime');
    await prefs.setDecade(null);
    expect(notified, 0);
  });
  test('mistyped dynamic search_view_prefs defaults, overwrite works', () async {
    final box = await Hive.openBox<dynamic>(SearchPrefs.boxName);
    await box.put('currentSourceOnly', 'yes');
    await box.put('contentFilter', 123);
    await box.put('decade', 'x');
    final prefs = SearchPrefs();
    expect(prefs.currentSourceOnly, isTrue);
    expect(prefs.contentFilterName, isNull);
    expect(prefs.decade, isNull);
    await prefs.setCurrentSourceOnly(false);
    expect(prefs.currentSourceOnly, isFalse);
  });
  test('Object search_view_prefs read write delete', () async {
    await Hive.openBox<Object>(SearchPrefs.boxName);
    final prefs = SearchPrefs();
    await prefs.setLayout(SearchLayout.horizontal);
    expect(prefs.layout, SearchLayout.horizontal);
    await prefs.setContentFilterName('anime');
    expect(prefs.contentFilterName, 'anime');
    await prefs.setDecade(2020);
    expect(prefs.decade, 2020);
    await prefs.setDecade(null);
    expect(prefs.decade, isNull);
  });
}
