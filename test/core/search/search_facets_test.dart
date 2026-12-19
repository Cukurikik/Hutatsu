// UX7 faceted search filter: year/season/format/status/score/genre/source
// multi-select over already-fetched results. Pure model + SearchState
// pipeline; the sheet only renders what these derive.

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_detail.dart' show MediaStatus;
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/search/search_facets.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';

MediaItem _item(
  String title, {
  String sourceId = 'src-a',
  int? year,
  String? season,
  String? format,
  MediaStatus? status,
  int? score,
  List<String> genres = const [],
  bool isAdult = false,
}) => MediaItem(
  id: EntityId('id-$title'),
  title: title,
  url: WebUrl('https://example.com/$title'),
  type: ProviderType.anime,
  sourceId: SourceId(sourceId),
  year: year,
  season: season,
  format: format,
  status: status,
  score: score,
  genres: genres,
  isAdult: isAdult,
);

final _a = _item(
  'Alpha',
  year: 2024,
  season: 'spring',
  format: 'tv',
  status: MediaStatus.ongoing,
  score: 82,
  genres: const ['Action', 'Drama'],
);
final _b = _item(
  'Beta',
  sourceId: 'src-b',
  year: 2023,
  season: 'fall',
  format: 'movie',
  status: MediaStatus.completed,
  score: 64,
  genres: const ['Action'],
);
final _c = _item('Gamma', sourceId: 'src-b'); // no facet data at all
final _adult = _item(
  'Delta',
  year: 2024,
  season: 'spring',
  format: 'tv',
  score: 91,
  genres: const ['Hentai'],
  isAdult: true,
);

void main() {
  group('SearchFacets.matches', () {
    test('empty selection passes everything', () {
      expect(const SearchFacets().matches(_c), isTrue);
      expect(const SearchFacets().isEmpty, isTrue);
    });

    test('OR inside a group, AND across groups', () {
      const f = SearchFacets(years: {2023, 2024}, genres: {'action'});
      expect(f.matches(_a), isTrue);
      expect(f.matches(_b), isTrue);
      expect(f.matches(_c), isFalse); // no year, no genre
      const g = SearchFacets(years: {2024}, genres: {'action'});
      expect(g.matches(_a), isTrue);
      expect(g.matches(_b), isFalse); // 2023
    });

    test('season/format/status/source each narrow on real fields', () {
      expect(const SearchFacets(seasons: {'spring'}).matches(_a), isTrue);
      expect(const SearchFacets(seasons: {'spring'}).matches(_b), isFalse);
      expect(const SearchFacets(formats: {'movie'}).matches(_b), isTrue);
      expect(
        const SearchFacets(statuses: {MediaStatus.completed}).matches(_b),
        isTrue,
      );
      expect(const SearchFacets(sourceIds: {'src-b'}).matches(_b), isTrue);
      expect(const SearchFacets(sourceIds: {'src-b'}).matches(_a), isFalse);
    });

    test('minimum score: below and unknown both fail', () {
      const f = SearchFacets(minScore: 70);
      expect(f.matches(_a), isTrue); // 82
      expect(f.matches(_b), isFalse); // 64
      expect(f.matches(_c), isFalse); // no score reported
    });

    test('genre match is case-insensitive, selection stored lowercase', () {
      final f = const SearchFacets().toggleGenre('Action');
      expect(f.genres, {'action'});
      expect(f.matches(_a), isTrue);
      expect(f.toggleGenre('ACTION').genres, isEmpty);
    });

    test('toggles round-trip and group count counts groups', () {
      var f = const SearchFacets()
          .toggleYear(2024)
          .toggleYear(2023)
          .toggleSeason('spring')
          .copyWith(minScore: 70);
      expect(f.activeGroupCount, 3);
      f = f.toggleYear(2024).toggleYear(2023);
      expect(f.years, isEmpty);
      expect(f.copyWith(clearMinScore: true).minScore, isNull);
    });
  });

  group('deriveAvailableFacets', () {
    final groups = [
      (sourceId: 'src-a', sourceName: 'A', items: [_a, _adult]),
      (sourceId: 'src-b', sourceName: 'B', items: [_b, _c]),
    ];

    test('counts come from the rows; years newest first', () {
      final av = deriveAvailableFacets(groups, adultAllowed: true);
      expect(av.years.map((o) => (o.value, o.count)), [(2024, 2), (2023, 1)]);
      expect(av.seasons.map((o) => o.value), ['spring', 'fall']);
      expect(av.formats.map((o) => o.value), containsAll(['tv', 'movie']));
      expect(av.hasScore, isTrue);
      expect(av.sources.length, 2);
      expect(
        av.genres.map((o) => o.value),
        containsAll(['Action', 'Drama', 'Hentai']),
      );
    });

    test('adult gate closed: adult rows count toward nothing, '
        'adult genre never offered', () {
      final av = deriveAvailableFacets(groups, adultAllowed: false);
      expect(av.years.map((o) => (o.value, o.count)), [(2024, 1), (2023, 1)]);
      expect(av.genres.map((o) => o.value), isNot(contains('Hentai')));
      // src-a keeps only Alpha in its count.
      final srcA = av.sources.firstWhere((o) => o.value.$1 == 'src-a');
      expect(srcA.count, 1);
    });

    test('one source is not a choice; no data offers nothing', () {
      final av = deriveAvailableFacets(
        [(sourceId: 'src-b', sourceName: 'B', items: [_c])],
        adultAllowed: false,
      );
      expect(av.sources, isEmpty);
      expect(av.isEmpty, isTrue);
    });
  });

  group('SearchState facet pipeline', () {
    SearchState stateWith(SearchFacets facets) => SearchState(
      facets: facets,
      groups: [
        SourceResultGroup(
          sourceId: const SourceId('src-a'),
          sourceName: 'A',
          items: [_a],
        ),
        SourceResultGroup(
          sourceId: const SourceId('src-b'),
          sourceName: 'B',
          items: [_b, _c],
        ),
      ],
    );

    test('facets narrow visibleResults, groups and totalCount together', () {
      final state = stateWith(const SearchFacets(years: {2024}));
      expect(state.visibleResults.map((i) => i.title), ['Alpha']);
      expect(state.sortedVisibleGroups.length, 1);
      expect(state.totalCount, 1);
      expect(state.hasActiveFilter, isTrue);
      expect(state.activeFilterCount, 1);
    });

    test('source facet keeps only the picked sources', () {
      final state = stateWith(const SearchFacets(sourceIds: {'src-b'}));
      expect(state.visibleResults.map((i) => i.title), ['Beta', 'Gamma']);
      expect(state.totalCount, 2);
    });

    test('availableFacets respects the gate the caller passes', () {
      final state = SearchState(
        groups: [
          SourceResultGroup(
            sourceId: const SourceId('src-a'),
            sourceName: 'A',
            items: [_a, _adult],
          ),
        ],
      );
      expect(
        state
            .availableFacets(adultAllowed: false)
            .genres
            .map((o) => o.value),
        isNot(contains('Hentai')),
      );
      expect(
        state.availableFacets(adultAllowed: true).genres.map((o) => o.value),
        contains('Hentai'),
      );
    });

    test('catalogue year beats the title parse in SearchMeta.year', () {
      final item = _item('Show (1999)', year: 2024);
      expect(SearchMeta.year(item), 2024);
      expect(SearchMeta.year(_item('Show (1999)')), 1999);
    });
  });

  group('MediaItem facet hints', () {
    test('copyWith carries year/season/format', () {
      final copy = _a.copyWith(title: 'Alpha 2');
      expect(copy.year, 2024);
      expect(copy.season, 'spring');
      expect(copy.format, 'tv');
    });

    test('hints are not serialized (stored shape untouched)', () {
      final json = _a.toJson();
      expect(json.containsKey('year'), isFalse);
      expect(json.containsKey('season'), isFalse);
      expect(json.containsKey('format'), isFalse);
    });
  });
}
