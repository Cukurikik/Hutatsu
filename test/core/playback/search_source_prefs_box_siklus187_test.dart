import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/search_source_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('ss187'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign typed search_prefs fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(SearchSourcePrefs.boxName);
    await foreign.put('excludedSources', 'x');
    final prefs = SearchSourcePrefs();
    expect(prefs.excluded, isEmpty);
    expect(prefs.catalogues, isEmpty);
    expect(prefs.isIncluded(EntityId('a')), isTrue);
    await prefs.setIncluded(EntityId('a'), false);
    await prefs.setManyIncluded([EntityId('b')], false);
    await prefs.setCatalogues({'c'});
    expect(foreign.length, 1);
    expect(foreign.get('excludedSources'), 'x');
  });
  test('mistyped excluded default then overwritten', () async {
    final box = await Hive.openBox<dynamic>(SearchSourcePrefs.boxName);
    await box.put('excludedSources', 'yes');
    await box.put('tvSearchCatalogues', 7);
    final prefs = SearchSourcePrefs();
    expect(prefs.excluded, isEmpty);
    expect(prefs.catalogues, isEmpty);
    await prefs.setIncluded(EntityId('a'), false);
    expect(prefs.excluded, {'a'});
    await prefs.setIncluded(EntityId('a'), true);
    expect(prefs.excluded, isEmpty);
    await prefs.setCatalogues({'c'});
    expect(prefs.catalogues, {'c'});
  });
  test('Object search_prefs write read', () async {
    await Hive.openBox<Object>(SearchSourcePrefs.boxName);
    final prefs = SearchSourcePrefs();
    await prefs.setIncluded(EntityId('a'), false);
    expect(prefs.excluded, {'a'});
    await prefs.setCatalogues({'c'});
    expect(prefs.catalogues, {'c'});
  });
  test('Object? search_prefs write read', () async {
    await Hive.openBox<Object?>(SearchSourcePrefs.boxName);
    final prefs = SearchSourcePrefs();
    await prefs.setManyIncluded([EntityId('a'), EntityId('b')], false);
    expect(prefs.excluded, {'a', 'b'});
    await prefs.setManyIncluded([EntityId('a')], true);
    expect(prefs.excluded, {'b'});
  });
  test('closed search_prefs no-op then init reopens as before', () async {
    final prefs = SearchSourcePrefs();
    expect(prefs.excluded, isEmpty);
    await prefs.setIncluded(EntityId('a'), false);
    expect(prefs.excluded, isEmpty);
    await SearchSourcePrefs.init();
    await prefs.setIncluded(EntityId('a'), false);
    expect(prefs.excluded, {'a'});
  });
}
