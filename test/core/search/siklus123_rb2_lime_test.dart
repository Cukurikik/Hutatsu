import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/search/search_facets.dart';
import 'package:hutatsu/core/search/search_filter_preset.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/metadata_filters.dart';

// Siklus123 lime: SearchFilterPresetStore read/write used a plain
// Hive.box('search_filter_presets') call — a foreign-typed box
// crashed HiveError on names/load/save/delete. Fail closed: reads
// empty, writes false zero-write, foreign box untouched and never
// reopened.
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('preset123');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  final store = SearchFilterPresetStore(incognito: () => false);
  const p = ProfileId('p1');
  const facets = SearchFacets(genres: {'action'}, years: {2024});

  test('foreign-typed box: reads empty, writes inert zero-write', () async {
    final foreign = await Hive.openBox<int>(SearchFilterPresetStore.boxName);
    await foreign.put('keep', 7);
    expect(store.names(p), isEmpty);
    expect(store.load(p, 'Aksi'), isNull);
    expect(store.metaNames(p), isEmpty);
    expect(await store.save(p, 'Aksi', facets), isFalse);
    expect(await store.delete(p, 'Aksi'), isFalse);
    expect(
      await store.metaSave(p, 'Meta', const MetaFilters(genres: ['Action'])),
      isFalse,
    );
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
  });

  test('closed box: empty/false, init opens and round-trips', () async {
    expect(store.names(p), isEmpty);
    expect(await store.save(p, 'Aksi', facets), isFalse);
    await SearchFilterPresetStore.init();
    expect(await store.save(p, 'Aksi', facets), isTrue);
    expect(store.names(p), ['Aksi']);
    expect(store.load(p, 'aksi')?.genres, {'action'});
    expect(store.load(p, 'aksi')?.years, {2024});
    expect(await store.delete(p, 'AKSI'), isTrue);
    expect(store.names(p), isEmpty);
  });

  test('junk payload reads empty', () async {
    final box = await Hive.openBox(SearchFilterPresetStore.boxName);
    expect(await store.save(p, 'Aksi', facets), isTrue);
    for (final key in box.keys.toList()) {
      await box.put(key, 'junk');
    }
    expect(store.names(p), isEmpty);
    expect(store.load(p, 'Aksi'), isNull);
  });

  test('valid overwrite and meta round-trip exact', () async {
    await Hive.openBox(SearchFilterPresetStore.boxName);
    expect(await store.save(p, 'Aksi', facets), isTrue);
    expect(
      await store.save(p, 'AKSI', const SearchFacets(genres: {'drama'})),
      isTrue,
    );
    expect(store.names(p), ['Aksi']);
    expect(store.load(p, 'aksi')?.genres, {'drama'});
    expect(
      await store.metaSave(p, 'Meta', const MetaFilters(genres: ['Action'])),
      isTrue,
    );
    expect(store.metaNames(p), ['Meta']);
    expect(store.metaLoad(p, 'meta')?.genres, ['Action']);
    expect(await store.metaDelete(p, 'META'), isTrue);
    expect(store.metaNames(p), isEmpty);
  });
}
