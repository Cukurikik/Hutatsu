import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/features/search/bloc/search_state.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem _item(SourceId sourceId, {String title = 'Demon Slayer'}) => MediaItem(
  id: EntityId('id-$sourceId'),
  title: title,
  url: WebUrl('https://example.com/$sourceId'),
  type: ProviderType.anime,
  sourceId: SourceId(sourceId),
);

SourceResultGroup _group(SourceId sourceId, {int arrival = 0}) =>
    SourceResultGroup(
      sourceId: SourceId(sourceId),
      sourceName: sourceId,
      items: [_item(sourceId)],
      arrivalIndex: arrival,
    );

void main() {
  group('ecosystemOf', () {
    test('maps the `ani:` prefix to Aniyomi', () {
      expect(ecosystemOf(SourceId('ani:1')), SearchEcosystem.aniyomi);
      expect(ecosystemOf(SourceId('ani:hianime')), SearchEcosystem.aniyomi);
    });

    test('maps the `cs:` prefix to CloudStream', () {
      expect(ecosystemOf(SourceId('cs:AnimePahe')), SearchEcosystem.cloudstream);
      expect(ecosystemOf(SourceId('cs:MovieBox@cncverse')), SearchEcosystem.cloudstream);
    });

    test('maps `mg:` source ids to Mangayomi', () {
      expect(ecosystemOf(SourceId('mg:repo:0:0:17')), SearchEcosystem.mangayomi);
    });

    test('maps anything else to Zangetsu', () {
      expect(ecosystemOf(SourceId('allanime')), SearchEcosystem.zangetsu);
      expect(ecosystemOf(SourceId('netmirror')), SearchEcosystem.zangetsu);
      // No colon → not an Aniyomi/CloudStream id, so it stays Zangetsu.
      expect(ecosystemOf(SourceId('anilist')), SearchEcosystem.zangetsu);
      expect(ecosystemOf(SourceId('csfd')), SearchEcosystem.zangetsu);
      expect(ecosystemOf(SourceId('')), SearchEcosystem.zangetsu);
    });

    test('never returns the All sentinel', () {
      for (final id in ['ani:1', 'cs:x', 'allanime', '']) {
        expect(ecosystemOf(SourceId(id)), isNot(SearchEcosystem.all));
      }
    });
  });

  group('ecosystemTabsFor (hide-empty-ecosystem logic)', () {
    test('always includes All, even with no sources', () {
      expect(ecosystemTabsFor(const []), [SearchEcosystem.all]);
    });

    test('only Zangetsu sources → All + Zangetsu (no CS/Ani tabs)', () {
      expect(ecosystemTabsFor(const [SourceId('allanime'), SourceId('netmirror')]), [
        SearchEcosystem.all,
        SearchEcosystem.zangetsu,
      ]);
    });

    test('no Aniyomi source → no Aniyomi tab', () {
      final tabs = ecosystemTabsFor(const [SourceId('allanime'), SourceId('cs:AnimePahe')]);
      expect(tabs, [
        SearchEcosystem.all,
        SearchEcosystem.zangetsu,
        SearchEcosystem.cloudstream,
      ]);
      expect(tabs, isNot(contains(SearchEcosystem.aniyomi)));
    });

    test('an Aniyomi source makes the Aniyomi tab appear', () {
      final tabs = ecosystemTabsFor(const [SourceId('allanime'), SourceId('ani:1')]);
      expect(tabs, contains(SearchEcosystem.aniyomi));
    });

    test('all ecosystems present → All + each ecosystem, in fixed order', () {
      expect(
        ecosystemTabsFor(const [
          SourceId('allanime'),
          SourceId('cs:AnimePahe'),
          SourceId('ani:1'),
          SourceId('mg:repo:1:1:23'),
        ]),
        [
        SearchEcosystem.all,
        SearchEcosystem.zangetsu,
        SearchEcosystem.cloudstream,
        SearchEcosystem.aniyomi,
          SearchEcosystem.mangayomi,
        ],
      );
    });

    test('order is fixed regardless of input order; no duplicates', () {
      expect(
        ecosystemTabsFor(const [SourceId('ani:2'), SourceId('ani:1'), SourceId('cs:b'), SourceId('cs:a'), SourceId('zjs')]),
        [
          SearchEcosystem.all,
          SearchEcosystem.zangetsu,
          SearchEcosystem.cloudstream,
          SearchEcosystem.aniyomi,
        ],
      );
    });

    test('only an Aniyomi source → All + Aniyomi (no Zangetsu/CS tabs)', () {
      expect(ecosystemTabsFor(const [SourceId('ani:1')]), [
        SearchEcosystem.all,
        SearchEcosystem.aniyomi,
      ]);
    });
  });

  group('SearchState group filtering by ecosystem', () {
    final groups = [
      _group(SourceId('allanime'), arrival: 0), // Zangetsu
      _group(SourceId('cs:AnimePahe'), arrival: 1), // CloudStream
      _group(SourceId('ani:1'), arrival: 2), // Aniyomi
    ];
    final base = SearchState().copyWith(
      status: SearchStatus.success,
      groups: groups,
    );

    test('defaults to the All ecosystem', () {
      expect(SearchState().ecosystem, SearchEcosystem.all);
    });

    test('All tab shows every group (unchanged behaviour)', () {
      expect(base.ecosystem, SearchEcosystem.all);
      expect(base.sortedVisibleGroups.map((g) => g.sourceId), [
        'allanime',
        'cs:AnimePahe',
        'ani:1',
      ]);
      expect(base.totalCount, 3);
      expect(base.visibleResults, hasLength(3));
    });

    test('Zangetsu tab shows only Zangetsu groups', () {
      final s = base.copyWith(ecosystem: SearchEcosystem.zangetsu);
      expect(s.sortedVisibleGroups.map((g) => g.sourceId), ['allanime']);
      expect(s.visibleGroups.map((g) => g.sourceId), ['allanime']);
      expect(s.visibleResults.map((i) => i.sourceId), ['allanime']);
      expect(s.totalCount, 1);
    });

    test('CloudStream tab shows only CloudStream groups', () {
      final s = base.copyWith(ecosystem: SearchEcosystem.cloudstream);
      expect(s.sortedVisibleGroups.map((g) => g.sourceId), ['cs:AnimePahe']);
      expect(s.visibleResults.map((i) => i.sourceId), ['cs:AnimePahe']);
      expect(s.totalCount, 1);
    });

    test('Aniyomi tab shows only Aniyomi groups', () {
      final s = base.copyWith(ecosystem: SearchEcosystem.aniyomi);
      expect(s.sortedVisibleGroups.map((g) => g.sourceId), ['ani:1']);
      expect(s.visibleResults.map((i) => i.sourceId), ['ani:1']);
      expect(s.totalCount, 1);
    });

    test(
      'ecosystem is part of props (states differing by tab are unequal)',
      () {
        expect(
          base,
          isNot(equals(base.copyWith(ecosystem: SearchEcosystem.aniyomi))),
        );
      },
    );

    test('copyWith without ecosystem preserves the active tab', () {
      final s = base.copyWith(ecosystem: SearchEcosystem.cloudstream);
      expect(s.copyWith(query: 'x').ecosystem, SearchEcosystem.cloudstream);
    });
  });
}
