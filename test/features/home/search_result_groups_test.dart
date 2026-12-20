import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/search_result_groups.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';

MediaItem _item(String title, ProviderType type, String source) => MediaItem(
  id: EntityId('id-$title'),
  title: title,
  url: WebUrl('https://example.com/$title'),
  type: type,
  sourceId: SourceId(source),
);

SourceResultGroup _group(
  String source,
  List<MediaItem> items, {
  int arrival = 0,
}) => SourceResultGroup(
  sourceId: SourceId(source),
  sourceName: source,
  items: items,
  arrivalIndex: arrival,
);

/// Campuran empat jenis UR7, sengaja tidak berurutan kanonis di sumber.
List<SourceResultGroup> _mixed() => [
  _group('lnr:novel', [
    _item('Novel A', ProviderType.novel, 'lnr:novel'),
  ], arrival: 2),
  _group('campur', [
    _item('Film A', ProviderType.movie, 'campur'),
    _item('Anime A', ProviderType.anime, 'campur'),
    _item('Anime B', ProviderType.anime, 'campur'),
  ], arrival: 0),
  _group('mihon:manga', [
    _item('Manga A', ProviderType.manga, 'mihon:manga'),
    _item('Manga B', ProviderType.manga, 'mihon:manga'),
  ], arrival: 1),
];

void main() {
  group('searchResultKindCounts', () {
    test('counts per kind in canonical anime/film/manga/novel order', () {
      final counts = searchResultKindCounts(_mixed());
      expect(counts.keys.toList(), [
        ProviderType.anime,
        ProviderType.movie,
        ProviderType.manga,
        ProviderType.novel,
      ]);
      expect(counts, {
        ProviderType.anime: 2,
        ProviderType.movie: 1,
        ProviderType.manga: 2,
        ProviderType.novel: 1,
      });
    });

    test('empty results count nothing and hide the tabs', () {
      expect(searchResultKindCounts(const []), isEmpty);
      expect(searchKindTabsVisible(const {}), isFalse);
    });

    test('a single kind hides the tabs (nothing to group)', () {
      final counts = searchResultKindCounts([
        _group('mihon:manga', [
          _item('Manga A', ProviderType.manga, 'mihon:manga'),
        ]),
      ]);
      expect(counts, {ProviderType.manga: 1});
      expect(searchKindTabsVisible(counts), isFalse);
    });
  });

  group('effectiveSearchResultKind', () {
    final counts = searchResultKindCounts(_mixed());

    test('keeps a selected kind that is still present', () {
      expect(
        effectiveSearchResultKind(ProviderType.manga, counts),
        ProviderType.manga,
      );
    });

    test('a stale kind falls back to All, never an empty screen', () {
      final animeOnly = {ProviderType.anime: 3, ProviderType.movie: 1};
      expect(
        effectiveSearchResultKind(ProviderType.novel, animeOnly),
        isNull,
      );
    });

    test('single-kind results ignore any hidden selection', () {
      expect(
        effectiveSearchResultKind(ProviderType.manga, {
          ProviderType.manga: 5,
        }),
        isNull,
      );
      expect(effectiveSearchResultKind(null, counts), isNull);
    });
  });

  group('filterSearchGroupsByKind', () {
    test('All returns the groups untouched', () {
      final groups = _mixed();
      expect(identical(filterSearchGroupsByKind(groups, null), groups), true);
    });

    test('keeps only the kind, group order and metadata preserved', () {
      final filtered = filterSearchGroupsByKind(
        _mixed(),
        ProviderType.anime,
      );
      expect(filtered.length, 1);
      expect(filtered.single.sourceId, 'campur');
      expect(filtered.single.arrivalIndex, 0);
      expect(filtered.single.items.map((i) => i.title), [
        'Anime A',
        'Anime B',
      ]);
    });

    test('a kind spread over groups keeps every contributing group', () {
      final groups = [
        _group('a', [_item('Manga A', ProviderType.manga, 'a')], arrival: 1),
        _group('b', [
          _item('Anime A', ProviderType.anime, 'b'),
          _item('Manga B', ProviderType.manga, 'b'),
        ], arrival: 0),
      ];
      final filtered = filterSearchGroupsByKind(groups, ProviderType.manga);
      expect(filtered.map((g) => g.sourceId), ['a', 'b']);
      expect(filtered.map((g) => g.arrivalIndex), [1, 0]);
    });
  });

  test('filterSearchItemsByKind filters the flat single-source grid', () {
    final items = [
      _item('Film A', ProviderType.movie, 's'),
      _item('Anime A', ProviderType.anime, 's'),
    ];
    expect(
      filterSearchItemsByKind(items, ProviderType.movie).map((i) => i.title),
      ['Film A'],
    );
    expect(identical(filterSearchItemsByKind(items, null), items), true);
  });

  group('searchChromeCompact (keyboard tidak menutup hasil)', () {
    test('compacts only while focused over results', () {
      expect(
        searchChromeCompact(fieldFocused: true, showingResults: true),
        true,
      );
      expect(
        searchChromeCompact(fieldFocused: true, showingResults: false),
        false,
      );
      expect(
        searchChromeCompact(fieldFocused: false, showingResults: true),
        false,
      );
      expect(
        searchChromeCompact(fieldFocused: false, showingResults: false),
        false,
      );
    });
  });

  group('SearchResultKindTabs', () {
    Widget harness({
      required Map<ProviderType, int> counts,
      ProviderType? selected,
      required ValueChanged<ProviderType?> onSelected,
    }) => MaterialApp(
      home: Scaffold(
        body: SearchResultKindTabs(
          counts: counts,
          selected: selected,
          onSelected: onSelected,
          labelFor: (kind) => switch (kind) {
            null => 'All',
            ProviderType.anime => 'Anime',
            ProviderType.movie => 'Movie',
            ProviderType.manga => 'Manga',
            ProviderType.novel => 'Novel',
          },
        ),
      ),
    );

    testWidgets('shows All + present kinds with counts, tap selects',
        (tester) async {
      ProviderType? picked = ProviderType.anime;
      var taps = 0;
      await tester.pumpWidget(
        harness(
          counts: searchResultKindCounts(_mixed()),
          onSelected: (kind) {
            picked = kind;
            taps++;
          },
        ),
      );
      expect(find.text('All · 6'), findsOneWidget);
      expect(find.text('Anime · 2'), findsOneWidget);
      expect(find.text('Movie · 1'), findsOneWidget);
      expect(find.text('Manga · 2'), findsOneWidget);
      expect(find.text('Novel · 1'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('search-kind-tab-manga')));
      expect(picked, ProviderType.manga);
      await tester.tap(find.byKey(const ValueKey('search-kind-tab-all')));
      expect(picked, isNull);
      expect(taps, 2);
    });

    testWidgets('absent kinds get no tab', (tester) async {
      await tester.pumpWidget(
        harness(
          counts: const {ProviderType.anime: 2, ProviderType.movie: 1},
          onSelected: (_) {},
        ),
      );
      expect(find.byKey(const ValueKey('search-kind-tab-anime')),
          findsOneWidget);
      expect(find.byKey(const ValueKey('search-kind-tab-manga')),
          findsNothing);
      expect(find.byKey(const ValueKey('search-kind-tab-novel')),
          findsNothing);
    });

    testWidgets('single kind renders nothing', (tester) async {
      await tester.pumpWidget(
        harness(
          counts: const {ProviderType.manga: 4},
          onSelected: (_) {},
        ),
      );
      expect(find.byKey(const ValueKey('search-kind-tab-all')), findsNothing);
      expect(find.byType(ListView), findsNothing);
    });
  });
}
