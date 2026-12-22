// AY13 (gelombang AY ketiga belas, RB2 lime): sisa AY31/discovery —
// SearchPrefs per profil, NOT-saja/konflik/fromMap fail-closed,
// race preset ganti profil/incognito. Ditulis bisa-merah dulu.

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/search/search_facets.dart';
import 'package:hutatsu/core/search/search_filter_preset.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/metadata_filters.dart';

MediaItem _item(List<String> genres) => MediaItem(
  id: const EntityId('x1'),
  title: 'X',
  url: WebUrl('https://example.com/x'),
  type: ProviderType.anime,
  sourceId: const SourceId('src'),
  genres: genres,
);

void main() {
  group('AY13 SearchFacets konflik NOT', () {
    test('toggleGenre melepas excluded, toggleExcluded melepas genre', () {
      var f = const SearchFacets().toggleExcludedGenre('Horror');
      f = f.toggleGenre(' horror ');
      expect(f.genres, {'horror'});
      expect(f.excludedGenres, isEmpty);
      f = f.toggleExcludedGenre('HORROR');
      expect(f.genres, isEmpty);
      expect(f.excludedGenres, {'horror'});
      // NOT-saja: item tanpa genre terlarang lolos, yang membawa tidak.
      expect(f.matches(_item(['Action'])), isTrue);
      expect(f.matches(_item(['Horror'])), isFalse);
      expect(f.isEmpty, isFalse);
    });

    test('fromMap konflik: NOT menang, genre konflik dibuang', () {
      final f = SearchFacets.fromMap({
        'genres': ['Action', 'Horror'],
        'excludedGenres': [' horror '],
        'genreMode': 'or',
      });
      expect(f.genres, {'action'});
      expect(f.excludedGenres, {'horror'});
      expect(f.matches(_item(['Action'])), isTrue);
    });

    test('fromMap fail-closed: mode tak dikenal menyempit ke and', () {
      final f = SearchFacets.fromMap({
        'genres': ['Action', 'Comedy'],
        'genreMode': 'xor',
      });
      expect(f.genreMode, GenreOperator.and);
      expect(f.matches(_item(['Action'])), isFalse);
      expect(f.matches(_item(['Action', 'Comedy'])), isTrue);
    });

    test('fromMap buang tahun/musim tak sah, skor di luar rentang', () {
      final f = SearchFacets.fromMap({
        'years': [2024, -5, 99999, 2024.9, '2023'],
        'seasons': ['winter', 'monsoon', ' Winter '],
        'minScore': 150,
      });
      expect(f.years, {2024});
      expect(f.seasons, {'winter'});
      expect(f.minScore, isNull);
    });
  });

  group('AY13 MetaFilters.fromJson fail-closed', () {
    test('konflik g/x: NOT menang, dedupe case/spasi', () {
      final f = MetaFilters.fromJson(
        '{"g":["Action"," action ","Horror"],"x":[" horror","Drama","DRAMA"]}',
      )!;
      expect(f.genres, ['Action']);
      expect(f.excludedGenres, ['horror', 'Drama']);
      expect(f.matchesGenres(['Action']), isTrue);
      expect(f.matchesGenres(['Action', 'Horror']), isFalse);
    });

    test('entri rusak dibuang per-entri, bukan null total', () {
      final f = MetaFilters.fromJson(
        '{"g":["Action",42,null],"x":"Horror","y":"2024","ms":150,"a":"yes"}',
      )!;
      expect(f.genres, ['Action']);
      expect(f.excludedGenres, isEmpty);
      expect(f.year, isNull);
      expect(f.minScore, isNull);
      expect(f.adult, isFalse);
    });

    test('tahun/skor sah dipertahankan, gm tak dikenal = all', () {
      final f = MetaFilters.fromJson('{"y":2024,"ms":70,"gm":"xor"}')!;
      expect(f.year, 2024);
      expect(f.minScore, 70);
      expect(f.genreMode, MetaGenreMode.all);
      final bad = MetaFilters.fromJson('{"y":99999,"ms":-3}')!;
      expect(bad.year, isNull);
      expect(bad.minScore, isNull);
    });

    test('cycleGenre case-insensitive tidak menduplikat', () {
      var f = const MetaFilters(genres: ['Action']);
      f = f.cycleGenre('action');
      expect(f.genres, isEmpty);
      expect(f.excludedGenres, ['action']);
      f = f.cycleGenre('ACTION');
      expect(f.genres, isEmpty);
      expect(f.excludedGenres, isEmpty);
    });

    test('NOT-saja narrows + matches', () {
      const f = MetaFilters(excludedGenres: ['Horror']);
      expect(f.isEmpty, isFalse);
      expect(f.narrowsCatalogue, isTrue);
      expect(f.matchesGenres(['Action']), isTrue);
      expect(f.matchesGenres(['horror']), isFalse);
    });
  });

  group('AY13 preset store cap/nama', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ay13_preset');
      Hive.init(dir.path);
      await SearchFilterPresetStore.init();
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('save/delete tidak membuang preset di atas cap warisan', () async {
      final store = SearchFilterPresetStore(incognito: () => false);
      const pid = ProfileId('prof-a');
      // Warisan/corrupt: 30 preset langsung di box (> cap 24).
      await Hive.box(SearchFilterPresetStore.boxName).put('p:prof-a::presets', {
        for (var i = 0; i < 30; i++)
          'preset-$i': const SearchFacets(genres: {'action'}).toMap(),
      });
      expect(await store.save(pid, 'baru', const SearchFacets()), isFalse,
          reason: 'cap penuh: save baru ditolak, bukan membuang lama');
      final raw = Hive.box(SearchFilterPresetStore.boxName)
          .get('p:prof-a::presets') as Map;
      expect(raw.length, 30);
      // Overwrite yang ada tetap boleh dan tidak membuang sisanya.
      expect(
        await store.save(
            pid, 'preset-29', const SearchFacets(genres: {'comedy'})),
        isTrue,
      );
      final raw2 = Hive.box(SearchFilterPresetStore.boxName)
          .get('p:prof-a::presets') as Map;
      expect(raw2.length, 30);
      expect(store.load(pid, 'preset-29')!.genres, {'comedy'});
      expect(await store.delete(pid, 'preset-29'), isTrue);
      final raw3 = Hive.box(SearchFilterPresetStore.boxName)
          .get('p:prof-a::presets') as Map;
      expect(raw3.length, 29);
    });

    test('nama trim + dedupe case-insensitive', () async {
      final store = SearchFilterPresetStore(incognito: () => false);
      const pid = ProfileId('prof-a');
      expect(
        await store.save(
            pid, '  Aksi  ', const SearchFacets(genres: {'action'})),
        isTrue,
      );
      expect(store.names(pid), ['Aksi']);
      expect(store.load(pid, 'aksi')!.genres, {'action'});
      expect(
        await store.save(
            pid, 'AKSI', const SearchFacets(genres: {'comedy'})),
        isTrue,
      );
      expect(store.names(pid).length, 1);
      expect(store.load(pid, 'Aksi')!.genres, {'comedy'});
      expect(await store.delete(pid, ' aKsI '), isTrue);
      expect(store.names(pid), isEmpty);
    });

    test('meta preset nama trim/case sama', () async {
      final store = SearchFilterPresetStore(incognito: () => false);
      const pid = ProfileId('prof-a');
      expect(
        await store.metaSave(
            pid, ' TV Aksi ', const MetaFilters(genres: ['Action'])),
        isTrue,
      );
      expect(store.metaNames(pid), ['TV Aksi']);
      expect(store.metaLoad(pid, 'tv aksi')!.genres, ['Action']);
      expect(await store.metaDelete(pid, 'TV AKSI'), isTrue);
      expect(store.metaNames(pid), isEmpty);
    });
  });
}
