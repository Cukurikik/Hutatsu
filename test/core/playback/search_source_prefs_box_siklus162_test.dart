import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/search_source_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('searchsrc162');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign String search_prefs defaults zero-write', () async {
    final foreign = await Hive.openBox<String>(SearchSourcePrefs.boxName);
    await foreign.put('k', 'v');
    final prefs = SearchSourcePrefs();
    expect(prefs.excluded, isEmpty);
    expect(prefs.catalogues, isEmpty);
    expect(prefs.isIncluded(const EntityId('a')), isTrue);
    await prefs.setIncluded(const EntityId('a'), false);
    await prefs.setManyIncluded(const [EntityId('b')], false);
    await prefs.setCatalogues({'anilist'});
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('foreign int search_prefs defaults zero-write', () async {
    final foreign = await Hive.openBox<int>(SearchSourcePrefs.boxName);
    await foreign.put('k', 7);
    final prefs = SearchSourcePrefs();
    expect(prefs.excluded, isEmpty);
    await prefs.setIncluded(const EntityId('a'), false);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
  });
  test('closed search_prefs defaults zero-write', () async {
    final prefs = SearchSourcePrefs();
    expect(prefs.excluded, isEmpty);
    expect(prefs.catalogues, isEmpty);
    await prefs.setIncluded(const EntityId('a'), false);
    expect(Hive.isBoxOpen(SearchSourcePrefs.boxName), isFalse);
  });
  test('Object search_prefs whitelist round-trip', () async {
    await Hive.openBox<Object>(SearchSourcePrefs.boxName);
    final prefs = SearchSourcePrefs();
    await prefs.setIncluded(const EntityId('a'), false);
    expect(prefs.excluded, {'a'});
    await prefs.setCatalogues({'anilist'});
    expect(prefs.catalogues, {'anilist'});
    await prefs.setIncluded(const EntityId('a'), true);
    expect(prefs.excluded, isEmpty);
  });
  test('mistyped dynamic defaults; dynamic round-trip', () async {
    final box = await Hive.openBox<dynamic>(SearchSourcePrefs.boxName);
    await box.put('excludedSources', 42);
    await box.put('tvSearchCatalogues', 'junk');
    final prefs = SearchSourcePrefs();
    expect(prefs.excluded, isEmpty);
    expect(prefs.catalogues, isEmpty);
    await prefs.setManyIncluded(const [EntityId('x')], false);
    expect(prefs.excluded, {'x'});
  });
}
