import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/features/search/cubit/browse_source_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Repo implements CatalogueRepository {
  _Repo(
    this.sections, {
    this.throws = false,
    this.searchResults = const [],
    this.searchThrows = false,
  });
  final List<HomeSection> sections;
  final bool throws;
  final List<MediaItem> searchResults;
  final bool searchThrows;
  String? askedFor;
  String? lastFiltersJson;
  int? lastPage;
  Map<int, List<MediaItem>>? pages;
  String? filteredQuery;
  int homeCalls = 0;
  String? searchAskedFor;
  String? lastQuery;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    homeCalls++;
    askedFor = sourceId;
    if (throws) throw StateError('boom');
    return sections;
  }

  @override
  Future<List<MediaItem>> search(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    lastQuery = query;
    searchAskedFor = sourceId;
    if (searchThrows) throw StateError('boom');
    return searchResults;
  }

  @override
  Future<({List<MediaItem> items, SourceOutcome outcome})> searchStatus(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
    String? filtersJson,
    bool cache = false,
    int page = 1,
  }) async {
    filteredQuery = query;
    lastFiltersJson = filtersJson;
    searchAskedFor = sourceId;
    lastPage = page;
    if (searchThrows) throw StateError('boom');
    // Per-page answers when a test supplies them, so paging can be exercised.
    if (pages != null) {
      return (items: pages![page] ?? const [], outcome: SourceOutcome.ok);
    }
    return (items: searchResults, outcome: SourceOutcome.ok);
  }
}

HomeSection _section(String title) =>
    HomeSection(title: title, items: [_item(EntityId('1'), 'A show')]);

MediaItem _item(
  EntityId id,
  String title, {
  String? url,
  String sourceId = 'ani:1',
}) => MediaItem(
  id: EntityId(id),
  title: title,
  url: WebUrl(url ?? 'https://x/$id'),
  type: ProviderType.anime,
  sourceId: SourceId(sourceId),
);

/// Phase extractors: a transition landing in the wrong phase fails here.
BrowseSourceCatalogue _catalogue(BrowseSourceCubit cubit) =>
    cubit.state as BrowseSourceCatalogue;
BrowseSourceResults _results(BrowseSourceCubit cubit) =>
    cubit.state as BrowseSourceResults;

void main() {
  test('loads the named source, not the active one', () async {
    final repo = _Repo([_section('Latest')]);
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));

    await cubit.load();

    expect(repo.askedFor, 'ani:1');
    expect(_catalogue(cubit).sections.single.title, 'Latest');
    expect(cubit.state, isNot(isA<BrowseSourceLoading>()));
    expect(cubit.state, isNot(isA<BrowseSourceFailed>()));
    await cubit.close();
  });

  test('an empty catalogue is empty, not an error', () async {
    final cubit = BrowseSourceCubit(repo: _Repo(const []), sourceId: SourceId('ani:1'));
    await cubit.load();
    expect(_catalogue(cubit).sections, isEmpty);
    expect(cubit.state, isNot(isA<BrowseSourceFailed>()));
    await cubit.close();
  });

  test('a throwing source surfaces as failed, without crashing', () async {
    final cubit = BrowseSourceCubit(
      repo: _Repo(const [], throws: true),
      sourceId: SourceId('ani:1'),
    );
    await cubit.load();
    expect(cubit.state, isA<BrowseSourceFailed>());
    expect(cubit.state, isNot(isA<BrowseSourceLoading>()));
    await cubit.close();
  });

  test('a search returns results and they replace the sections', () async {
    final repo = _Repo(
      [_section('Latest')],
      searchResults: [_item(EntityId('2'), 'Found it')],
    );
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();

    await cubit.search('found');

    expect(repo.lastQuery, 'found');
    expect(repo.searchAskedFor, 'ani:1');
    expect(_results(cubit).results, hasLength(1));
    expect(_results(cubit).results.single.title, 'Found it');
    expect(cubit.state, isNot(isA<BrowseSourceSearching>()));
    expect(cubit.state, isNot(isA<BrowseSourceSearchFailed>()));
    expect(cubit.state, isA<BrowseSourceResults>());
    await cubit.close();
  });

  test('a search returning nothing is empty, not failed', () async {
    final repo = _Repo([_section('Latest')]);
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();

    await cubit.search('nothing here');

    expect(_results(cubit).results, isEmpty);
    expect(cubit.state, isNot(isA<BrowseSourceSearchFailed>()));
    expect(cubit.state, isA<BrowseSourceResults>());
    await cubit.close();
  });

  test('a throwing search surfaces as failed', () async {
    final repo = _Repo([_section('Latest')], searchThrows: true);
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();

    await cubit.search('boom');

    expect(cubit.state, isA<BrowseSourceSearchFailed>());
    expect(cubit.state, isNot(isA<BrowseSourceResults>()));
    expect(cubit.state, isNot(isA<BrowseSourceSearching>()));
    expect(cubit.state, isA<BrowseSourceSearchFailed>());
    await cubit.close();
  });

  test(
    'clearing the query restores the sections without re-fetching home',
    () async {
      final repo = _Repo(
        [_section('Latest')],
        searchResults: [_item(EntityId('2'), 'Found it')],
      );
      final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
      await cubit.load();
      expect(repo.homeCalls, 1);

      await cubit.search('found');
      expect(cubit.state, isA<BrowseSourceResults>());

      cubit.clearSearch();

      expect(cubit.state, isA<BrowseSourceCatalogue>());
      expect(_catalogue(cubit).sections.single.title, 'Latest');
      expect(repo.homeCalls, 1);
      await cubit.close();
    },
  );

  test('searching a blank query clears back to the catalogue', () async {
    final repo = _Repo(
      [_section('Latest')],
      searchResults: [_item(EntityId('2'), 'Found it')],
    );
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();
    await cubit.search('found');

    await cubit.search('   ');

    expect(cubit.state, isA<BrowseSourceCatalogue>());
    expect(_catalogue(cubit).sections.single.title, 'Latest');
    expect(repo.homeCalls, 1);
    await cubit.close();
  });

  test('filters browse with no query, the way extensions expect', () async {
    final repo = _Repo([_section('Latest')], searchResults: [_item(EntityId('2'), 'B')]);
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();

    await cubit.applyFilters('{"genre":"action"}');

    // home() takes no filters, so a filtered browse has to be a search with an
    // empty query — otherwise the selection is stored and silently ignored.
    expect(repo.filteredQuery, '');
    expect(repo.lastFiltersJson, '{"genre":"action"}');
    expect(repo.searchAskedFor, 'ani:1');
    expect(_results(cubit).results.single.title, 'B');
    expect(_results(cubit).filtersJson, '{"genre":"action"}');
    // The catalogue stays behind the results so clearing returns to it.
    expect(_results(cubit).sections.single.title, 'Latest');
    await cubit.close();
  });

  test('clearing filters goes back to the catalogue', () async {
    final repo = _Repo([_section('Latest')], searchResults: [_item(EntityId('2'), 'B')]);
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();
    await cubit.applyFilters('{"genre":"action"}');

    await cubit.applyFilters('');

    expect(_catalogue(cubit).filtersJson, isEmpty);
    expect(cubit.state, isNot(isA<BrowseSourceResults>()));
    expect(_catalogue(cubit).sections.single.title, 'Latest');
    expect(repo.homeCalls, 1, reason: 'must not re-fetch the catalogue');
    await cubit.close();
  });

  test('a filtered browse that throws is a failure, not empty', () async {
    final repo = _Repo([_section('Latest')], searchThrows: true);
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();

    await cubit.applyFilters('{"genre":"action"}');

    expect(cubit.state, isA<BrowseSourceSearchFailed>());
    expect(cubit.state, isNot(isA<BrowseSourceResults>()));
    await cubit.close();
  });

  test('scrolling asks for the next page and appends it', () async {
    final repo = _Repo(
      [_section('Latest')],
      searchResults: [_item(EntityId('1'), 'One')],
    )..pages = {
        1: [_item(EntityId('1'), 'One')],
        2: [_item(EntityId('2'), 'Two')],
      };
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();
    await cubit.applyFilters('{"g":1}');

    await cubit.loadMore();

    expect(repo.lastPage, 2);
    expect(_results(cubit).results.map((i) => i.title), ['One', 'Two']);
  });

  test('an empty page ends it', () async {
    final repo = _Repo([_section('Latest')])
      ..pages = {
        1: [_item(EntityId('1'), 'One')],
        2: const [],
      };
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();
    await cubit.applyFilters('{"g":1}');

    await cubit.loadMore();
    expect(_results(cubit).atEnd, isTrue);

    // And it stops asking.
    await cubit.loadMore();
    expect(repo.lastPage, 2);
  });

  test('a page that repeats itself ends it too', () async {
    // Plenty of sources answer an out-of-range page with the first one again,
    // which would scroll forever and duplicate every card.
    final repo = _Repo([_section('Latest')])
      ..pages = {
        1: [_item(EntityId('1'), 'One')],
        2: [_item(EntityId('1'), 'One')],
      };
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();
    await cubit.applyFilters('{"g":1}');

    await cubit.loadMore();

    expect(_results(cubit).atEnd, isTrue);
    expect(_results(cubit).results.length, 1, reason: 'no duplicate card');
  });

  test('the catalogue rows do not page', () async {
    // Nothing is searched or filtered, so there is no page 2 to ask for.
    final repo = _Repo([_section('Latest')]);
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();

    await cubit.loadMore();

    expect(repo.lastPage, isNull);
  });

  // R63 deliberate change: identity is source+id, not url. A repeat
  // whose url token changed used to slip in as a duplicate card.
  test('same id with a changed url ends paging', () async {
    final repo = _Repo([_section('Latest')])
      ..pages = {
        1: [_item(EntityId('1'), 'One')],
        2: [_item(EntityId('1'), 'One', url: 'https://x/1?token=new')],
      };
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();
    await cubit.applyFilters('{"g":1}');
    await cubit.loadMore();
    expect(_results(cubit).atEnd, isTrue);
    expect(_results(cubit).results.length, 1);
    await cubit.close();
  });

  // R63 deliberate change: same url, different id is a different
  // edition — it used to be swallowed and fake the end of paging.
  test('same url with a different id is appended', () async {
    final repo = _Repo([_section('Latest')])
      ..pages = {
        1: [_item(EntityId('1'), 'One')],
        2: [_item(EntityId('2'), 'Two', url: 'https://x/1')],
      };
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();
    await cubit.applyFilters('{"g":1}');
    await cubit.loadMore();
    expect(_results(cubit).atEnd, isFalse);
    expect(_results(cubit).results.map((i) => i.title), ['One', 'Two']);
    await cubit.close();
  });

  test('mixed page appends only the genuinely new item once', () async {
    final repo = _Repo([_section('Latest')])
      ..pages = {
        1: [_item(EntityId('1'), 'One')],
        2: [
          _item(EntityId('1'), 'One', url: 'https://x/1?token=new'),
          _item(EntityId('2'), 'Two'),
          _item(EntityId('2'), 'Two again', url: 'https://x/2?token=new'),
        ],
        3: [_item(EntityId('2'), 'Two', url: 'https://x/2?token=other')],
      };
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();
    await cubit.applyFilters('{"g":1}');
    await cubit.loadMore();
    expect(_results(cubit).atEnd, isFalse);
    expect(_results(cubit).results.map((i) => i.title), ['One', 'Two']);
    await cubit.loadMore();
    expect(_results(cubit).atEnd, isTrue);
    expect(_results(cubit).results.length, 2);
    await cubit.close();
  });

  test('empty id falls back to url identity', () async {
    final repo = _Repo([_section('Latest')])
      ..pages = {
        1: [_item(EntityId(''), 'One', url: 'https://x/a')],
        2: [_item(EntityId(''), 'One again', url: 'https://x/a')],
        3: [_item(EntityId(''), 'Two', url: 'https://x/b')],
      };
    final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
    await cubit.load();
    await cubit.applyFilters('{"g":1}');
    await cubit.loadMore();
    expect(_results(cubit).atEnd, isTrue);
    expect(_results(cubit).results.length, 1);
    await cubit.close();

    final repo2 = _Repo([_section('Latest')])
      ..pages = {
        1: [_item(EntityId(''), 'One', url: 'https://x/a')],
        2: [_item(EntityId(''), 'Two', url: 'https://x/b')],
      };
    final cubit2 = BrowseSourceCubit(repo: repo2, sourceId: SourceId('ani:1'));
    await cubit2.load();
    await cubit2.applyFilters('{"g":1}');
    await cubit2.loadMore();
    expect(_results(cubit2).atEnd, isFalse);
    expect(_results(cubit2).results.length, 2);
    await cubit2.close();
  });
}
