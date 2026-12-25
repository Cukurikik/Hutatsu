import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/search_prefs.dart';
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('search166');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  void expectDefaults(SearchPrefs p) {
    expect(p.layout, SearchLayout.vertical);
    expect(p.currentSourceOnly, isTrue);
    expect(p.tvSearchStyle, 'new');
    expect(p.contentFilterName, isNull);
    expect(p.audioFilterName, isNull);
    expect(p.statusFilterName, isNull);
    expect(p.sortName, isNull);
    expect(p.genre, isNull);
    expect(p.ratingFilterName, isNull);
    expect(p.decade, isNull);
  }
  Future<void> exerciseSetters(SearchPrefs p) async {
    await p.setLayout(SearchLayout.horizontal);
    await p.setCurrentSourceOnly(false);
    await p.setTvSearchStyle('classic');
    await p.setContentFilterName('movie');
    await p.setAudioFilterName('sub');
    await p.setStatusFilterName('airing');
    await p.setSortName('rating');
    await p.setGenre('Action');
    await p.setRatingFilterName('pg');
    await p.setDecade(2020);
  }
  test('foreign String search box fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(SearchPrefs.boxName);
    await foreign.put('k', 'v');
    final p = SearchPrefs();
    var notified = 0;
    p.addListener(() => notified++);
    expectDefaults(p);
    await exerciseSetters(p);
    expectDefaults(p);
    expect(notified, 0);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('foreign int search box fails closed zero-write', () async {
    final foreign = await Hive.openBox<int>(SearchPrefs.boxName);
    await foreign.put('k', 7);
    final p = SearchPrefs();
    var notified = 0;
    p.addListener(() => notified++);
    expectDefaults(p);
    await exerciseSetters(p);
    expectDefaults(p);
    expect(notified, 0);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('mistyped dynamic defaults, overwrite and re-read work', () async {
    final box = await Hive.openBox<dynamic>(SearchPrefs.boxName);
    await box.put('layout', 42);
    await box.put('currentSourceOnly', 'yes');
    await box.put('tvSearchStyle', 42);
    await box.put('youtubeTvKeyboard', 'no');
    await box.put('contentFilter', 42);
    await box.put('genre', 42);
    await box.put('ratingFilter', 42);
    await box.put('decade', 'x');
    final p = SearchPrefs();
    expectDefaults(p);
    await exerciseSetters(p);
    expect(p.layout, SearchLayout.horizontal);
    expect(p.currentSourceOnly, isFalse);
    expect(p.tvSearchStyle, 'classic');
    expect(p.contentFilterName, 'movie');
    expect(p.genre, 'Action');
    expect(p.ratingFilterName, 'pg');
    expect(p.decade, 2020);
  });
  test('Object search box read write round-trip', () async {
    await Hive.openBox<Object>(SearchPrefs.boxName);
    final p = SearchPrefs();
    expectDefaults(p);
    await exerciseSetters(p);
    expect(p.layout, SearchLayout.horizontal);
    expect(p.currentSourceOnly, isFalse);
    expect(p.decade, 2020);
    await p.setDecade(null);
    expect(p.decade, isNull);
  });
  test('Object? search box read write round-trip', () async {
    await Hive.openBox<Object?>(SearchPrefs.boxName);
    final p = SearchPrefs();
    expectDefaults(p);
    await exerciseSetters(p);
    expect(p.tvSearchStyle, 'classic');
    expect(p.sortName, 'rating');
    expect(p.genre, 'Action');
  });
}
