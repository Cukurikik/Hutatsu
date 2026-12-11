import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/zmode/match_store.dart';
import 'package:hutatsu/core/zmode/source_matcher.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_source_prefs.dart';
import 'package:hutatsu/features/detail/cubit/wrong_title_cubit.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';
import 'package:hutatsu/features/home/cubit/tracker_list_cubit.dart';
import 'package:hutatsu/features/search/cubit/browse_source_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Ronde 23: the four migrated states are sealed phase hierarchies. These
// tests pin the phase SEQUENCE each cubit walks — the same transitions
// the old flag states encoded — including the retained-data cases that
// made the flag soup necessary: a home refresh keeps the previous load,
// a failed tracker refresh keeps its entries, a wrong-title search keeps
// the previous results under the spinner.

MediaItem _item(String title) => MediaItem(
  id: EntityId(title),
  title: title,
  url: WebUrl('https://x/$title'),
  type: ProviderType.anime,
  sourceId: SourceId('ani:1'),
);

HomeSection _section(String title) =>
    HomeSection(title: title, items: [_item(title)]);

class _CatalogueRepo implements CatalogueRepository {
  Completer<List<HomeSection>>? homeGate;
  Completer<List<MediaItem>>? searchGate;
  bool homeThrows = false;
  bool searchThrows = false;
  bool pageThrows = false;

  @override
  SourceId get sourceId => SourceId('ani:1');

  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    if (homeThrows) throw StateError('boom');
    final gate = homeGate;
    if (gate != null) return gate.future;
    return [_section('Latest')];
  }

  @override
  Future<List<MediaItem>> search(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    if (searchThrows) throw StateError('boom');
    final gate = searchGate;
    if (gate != null) return gate.future;
    return [_item('Found')];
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
    if (pageThrows) throw StateError('boom');
    return (items: [_item('Page $page')], outcome: SourceOutcome.ok);
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Tracker implements Tracker {
  Completer<List<TrackerListItem>>? gate;
  bool throws = false;

  @override
  String get displayName => 'AniList';
  @override
  bool get isConnected => true;
  @override
  bool get supportsReading => true;
  @override
  Future<List<TrackerListItem>> fetchList() async {
    if (throws) throw StateError('boom');
    final g = gate;
    if (g != null) return g.future;
    return [
      TrackerListItem(item: _item('One'), status: WatchStatus.watching),
    ];
  }

  @override
  void addListener(VoidCallback listener) {}
  @override
  void removeListener(VoidCallback listener) {}
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _SourceRepo implements SourceRepository {
  Completer<List<MediaItem>>? gate;

  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;
  @override
  List<({EntityId id, String name})> get pickableSources => const [
    (id: EntityId('allanime'), name: 'AllAnime'),
  ];
  @override
  String baseUrlFor(SourceId id) => 'https://example.test';
  @override
  bool hasSource(SourceId sourceId) => true;
  @override
  Future<List<MediaItem>> search(
    String q, {
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    final g = gate;
    if (g != null) return g.future;
    return [_item('Hit $q')];
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  late Directory dir;
  late MatchStore store;
  late ZSourcePrefs prefs;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('sealed_state_r23');
    Hive.init(dir.path);
    await ZModePrefs.init();
    await HomeRowsPrefs.init();
    store = await MatchStore.open();
    prefs = await ZSourcePrefs.open();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  group('HomeState phases', () {
    test('initial -> loading -> loaded, refresh keeps previous', () async {
      final repo = _CatalogueRepo()..homeGate = Completer();
      final cubit = HomeCubit(repo);
      addTearDown(cubit.close);
      expect(cubit.state, isA<HomeInitial>());

      final first = cubit.load();
      final loading = cubit.state as HomeLoading;
      expect(loading.previous, isNull);
      repo.homeGate!.complete([_section('Trending')]);
      await first;
      final loaded = cubit.state as HomeLoaded;
      expect(loaded.sections.single.title, 'Trending');

      // A non-reset refresh keeps the previous load on screen.
      repo.homeGate = Completer();
      final second = cubit.load();
      final refreshing = cubit.state as HomeLoading;
      expect(refreshing.previous?.sections.single.title, 'Trending');
      repo.homeGate!.complete([_section('Popular')]);
      await second;
      expect((cubit.state as HomeLoaded).sections.single.title, 'Popular');

      // A reset load drops it: skeletons for the new source.
      repo.homeGate = Completer();
      final third = cubit.load(reset: true);
      expect((cubit.state as HomeLoading).previous, isNull);
      repo.homeGate!.complete(const []);
      await third;
      expect((cubit.state as HomeLoaded).sections, isEmpty);
    });

    test('a failed load is a loaded-empty phase, not initial', () async {
      final repo = _CatalogueRepo()..homeThrows = true;
      final cubit = HomeCubit(repo);
      addTearDown(cubit.close);
      await cubit.load();
      final loaded = cubit.state as HomeLoaded;
      expect(loaded.sections, isEmpty);
      expect(loaded.offline, isFalse);
    });
  });

  group('BrowseSourceState phases', () {
    test('loading -> catalogue -> searching -> results -> catalogue',
        () async {
      final repo = _CatalogueRepo();
      final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
      addTearDown(cubit.close);
      expect(cubit.state, isA<BrowseSourceLoading>());

      await cubit.load();
      expect(
        (cubit.state as BrowseSourceCatalogue).sections.single.title,
        'Latest',
      );

      repo.searchGate = Completer();
      final searching = cubit.search('found');
      final inFlight = cubit.state as BrowseSourceSearching;
      expect(inFlight.query, 'found');
      expect(inFlight.sections.single.title, 'Latest');
      repo.searchGate!.complete([_item('Found')]);
      await searching;
      final results = cubit.state as BrowseSourceResults;
      expect(results.results.single.title, 'Found');
      expect(results.sections.single.title, 'Latest');

      cubit.clearSearch();
      expect(
        (cubit.state as BrowseSourceCatalogue).sections.single.title,
        'Latest',
      );
    });

    test('catalogue and search failures are distinct phases', () async {
      final repo = _CatalogueRepo()..homeThrows = true;
      final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
      addTearDown(cubit.close);
      await cubit.load();
      expect(cubit.state, isA<BrowseSourceFailed>());

      repo.homeThrows = false;
      repo.searchThrows = true;
      await cubit.load();
      await cubit.search('boom');
      final failed = cubit.state as BrowseSourceSearchFailed;
      expect(failed.query, 'boom');
      expect(failed.sections.single.title, 'Latest');
    });

    test('a failed page keeps the results phase', () async {
      final repo = _CatalogueRepo();
      final cubit = BrowseSourceCubit(repo: repo, sourceId: SourceId('ani:1'));
      addTearDown(cubit.close);
      await cubit.load();
      await cubit.search('found');
      repo.pageThrows = true;
      await cubit.loadMore();
      final results = cubit.state as BrowseSourceResults;
      expect(results.results.single.title, 'Found');
      expect(results.loadingMore, isFalse);
      expect(results.atEnd, isFalse);
    });
  });

  group('TrackerListState phases', () {
    test('my list -> loading -> ready, failed refresh keeps entries',
        () async {
      final tracker = _Tracker()..gate = Completer();
      final cubit = TrackerListCubit();
      addTearDown(cubit.close);
      expect(cubit.state, isA<TrackerListMyList>());
      expect(cubit.state.tracker, isNull);

      cubit.selectTracker(tracker);
      expect(cubit.state, isA<TrackerListLoading>());
      expect(cubit.state.tracker, same(tracker));
      tracker.gate!.complete([
        TrackerListItem(item: _item('One'), status: WatchStatus.watching),
      ]);
      await Future<void>.delayed(Duration.zero);
      final ready = cubit.state as TrackerListReady;
      expect(ready.entries.single.item.title, 'One');

      tracker.gate = null;
      tracker.throws = true;
      await cubit.refresh();
      final error = cubit.state as TrackerListError;
      expect(error.entries.single.item.title, 'One');

      cubit.selectMyList();
      expect(cubit.state, isA<TrackerListMyList>());
    });
  });

  group('WrongTitleState phases', () {
    WrongTitleCubit build(_SourceRepo src) => WrongTitleCubit(
      sources: src,
      matcher: SourceMatcher(
        sources: src,
        store: store,
        prefs: prefs,
        candidates: (_) => [(id: EntityId('allanime'), name: 'AllAnime')],
      ),
      canonical: const ZCanonical(ZKind.anime, EntityId('mal:5114')),
      sourceId: SourceId('allanime'),
    );

    test('initial -> searching -> results, searching keeps prior hits',
        () async {
      final src = _SourceRepo();
      final cubit = build(src);
      addTearDown(cubit.close);
      expect(cubit.state, isA<WrongTitleInitial>());

      await cubit.search('first');
      final done = cubit.state as WrongTitleResults;
      expect(done.query, 'first');
      expect(done.results.single.title, 'Hit first');

      src.gate = Completer();
      final second = cubit.search('second');
      final searching = cubit.state as WrongTitleSearching;
      expect(searching.query, 'second');
      expect(searching.results.single.title, 'Hit first');
      src.gate!.complete([_item('Hit second')]);
      await second;
      expect(
        (cubit.state as WrongTitleResults).results.single.title,
        'Hit second',
      );
    });
  });
}
