import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/search_source_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus88 RB2 lime: junk entries / closed box in search_source_prefs
// must fail closed instead of crashing search callers or polluting the
// excluded/catalogue sets with stringified junk.
void main() {
  late Directory tempDir;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('ssp88_test');
    Hive.init(tempDir.path);
    await SearchSourcePrefs.init();
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('junk list entries are dropped, sane ids survive', () async {
    final prefs = SearchSourcePrefs();
    final box = Hive.box(SearchSourcePrefs.boxName);
    await box.put('excludedSources', <Object?>[
      'src-a',
      null,
      123,
      true,
      '',
      '   ',
      <String, String>{'x': 'y'},
      'src-b',
      'src-a',
    ]);
    await box.put('tvSearchCatalogues', <Object?>[
      'anilist',
      null,
      42,
      '',
      'kitsu',
    ]);
    expect(prefs.excluded, {'src-a', 'src-b'});
    expect(prefs.isIncluded(EntityId('src-a')), isFalse);
    expect(prefs.isIncluded(EntityId('null')), isTrue);
    expect(prefs.catalogues, {'anilist', 'kitsu'});
  });

  test('non-list junk reads as empty', () async {
    final prefs = SearchSourcePrefs();
    final box = Hive.box(SearchSourcePrefs.boxName);
    await box.put('excludedSources', 'src-a');
    await box.put('tvSearchCatalogues', 7);
    expect(prefs.excluded, isEmpty);
    expect(prefs.catalogues, isEmpty);
  });

  test('closed box reads fail closed, writes inert, values survive',
      () async {
    final prefs = SearchSourcePrefs();
    await prefs.setIncluded(EntityId('src-a'), false);
    await prefs.setCatalogues({'anilist'});
    var notified = 0;
    prefs.addListener(() => notified++);
    await Hive.box(SearchSourcePrefs.boxName).close();
    expect(prefs.excluded, isEmpty);
    expect(prefs.catalogues, isEmpty);
    expect(prefs.isIncluded(EntityId('src-a')), isTrue);
    await prefs.setIncluded(EntityId('src-b'), false);
    await prefs.setManyIncluded([EntityId('src-c')], false);
    await prefs.setCatalogues({'kitsu'});
    expect(notified, 0);
    await SearchSourcePrefs.init();
    expect(prefs.excluded, {'src-a'});
    expect(prefs.catalogues, {'anilist'});
  });

  test('setCatalogues drops blank names', () async {
    final prefs = SearchSourcePrefs();
    await prefs.setCatalogues({'anilist', '', '   '});
    expect(prefs.catalogues, {'anilist'});
  });

  test('sane round trip unchanged', () async {
    final prefs = SearchSourcePrefs();
    await prefs.setIncluded(EntityId('src-a'), false);
    await prefs.setManyIncluded(
        [EntityId('src-b'), EntityId('src-c')], false);
    await prefs.setIncluded(EntityId('src-b'), true);
    await prefs.setCatalogues({'anilist', 'kitsu'});
    expect(prefs.excluded, {'src-a', 'src-c'});
    expect(prefs.catalogues, {'anilist', 'kitsu'});
  });
}
