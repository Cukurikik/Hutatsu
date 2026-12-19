import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/home_row.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/core/zmode/metadata_provider_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// The cubit-level promises of the home rows: the tracker library is fetched
// alongside the provider's sections, the DEFAULT arrangement hides every
// tracker row (so today's home survives the feature), an enabled row renders
// where the user put it, and a tracker that fails or goes away degrades to
// provider-only rows without breaking the load.

/// Z Mode home sections — `more.sourceId == 'zm'`, so the first section
/// repeats as a row on the phone exactly like the metadata catalogues.
/// The finished-load phase; a load that lands anywhere else fails here.
HomeLoaded _loaded(HomeCubit cubit) => cubit.state as HomeLoaded;

HomeSection _zmSection(String title) => HomeSection(
  title: title,
  items: [_item(title)],
  more: const BrowseMore(sourceId: SourceId('zm'), kind: 'zm_home'),
);

/// CloudStream-style sections — the phone drops a non-repeating first one.
HomeSection _csSection(String title) => HomeSection(
  title: title,
  items: [_item(title)],
  more: const BrowseMore(sourceId: SourceId('cs:Example'), kind: 'cs_mainpage'),
);

MediaItem _item(
  String t, {
  List<String> genres = const [],
  String? id,
}) => MediaItem(
  id: EntityId(id ?? t),
  title: t,
  cover: null,
  url: WebUrl(id == null ? 'zm://anime/mal:1' : 'zm://anime/$id'),
  type: ProviderType.anime,
  sourceId: SourceId('zm'),
  genres: genres,
);

class _StubRepo implements CatalogueRepository {
  _StubRepo(this._sections);

  final List<HomeSection> _sections;

  /// How many times the provider was actually asked for its home.
  int homeCount = 0;

  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    homeCount++;
    return _sections;
  }

  @override
  SourceId get sourceId => SourceId('test');

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeTracker implements Tracker {
  _FakeTracker({
    this.name = 'AniList',
    this.connected = true,
    List<TrackerListItem>? library,
    this.error,
  }) : library = library ?? const [];

  final String name;
  bool connected;
  String? viewer;
  final bool reading = true;
  List<TrackerListItem> library;
  Object? error;
  int fetchCount = 0;

  final _listeners = <VoidCallback>[];

  @override
  String get displayName => name;
  @override
  bool get isConnected => connected;
  @override
  bool get supportsReading => reading;
  @override
  String? get viewerName => viewer;
  @override
  Future<List<TrackerListItem>> fetchList() async {
    fetchCount++;
    if (error != null) throw error!;
    return library;
  }

  @override
  void addListener(VoidCallback listener) => _listeners.add(listener);
  @override
  void removeListener(VoidCallback listener) => _listeners.remove(listener);
  void notify() {
    for (final l in List.of(_listeners)) {
      l();
    }
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

TrackerListItem _entry(
  String title, {
  WatchStatus status = WatchStatus.watching,
  int? progress,
  int? totalEpisodes,
  int? nextAiringEpisode,
  DateTime? updatedAt,
  List<String> genres = const [],
}) => TrackerListItem(
  item: _item(title, genres: genres, id: title),
  status: status,
  progress: progress,
  totalEpisodes: totalEpisodes,
  nextAiringEpisode: nextAiringEpisode,
  updatedAt: updatedAt,
);

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('home_cubit_rows_test');
    Hive.init(dir.path);
    await ZModePrefs.init(); // on + anime by default → layout 'anilist::anime'
    await HomeRowsPrefs.init();
    // Production registers the profile store in the injector
    // before Home; the because-you row fail-closes without it
    // and before it has loaded for the current user.
    await Hive.openBox(ViewerProfileStore.boxName);
    final profiles = ViewerProfileStore();
    await profiles.loadForUser();
    sl.registerSingleton<ViewerProfileStore>(profiles);
  });

  tearDown(() async {
    if (sl.isRegistered<ViewerProfileStore>()) {
      await sl.unregister<ViewerProfileStore>();
    }
    HomeRowsPrefs.revision.value = 0;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  HomeCubit cubitWith(
    _FakeTracker t, {
    List<HomeSection> sections = const [],
  }) => HomeCubit(_StubRepo(sections), trackerHub: TrackerHub([t]));

  test('relayout re-merges a saved arrangement without refetching', () async {
    final t = _FakeTracker(library: [_entry('One Piece', progress: 100)]);
    final repo = _StubRepo([_zmSection('Trending'), _zmSection('Popular')]);
    final cubit = HomeCubit(repo, trackerHub: TrackerHub([t]));
    addTearDown(cubit.close);

    await cubit.load();
    expect(repo.homeCount, 1);
    expect(_loaded(cubit).rows?.map((r) => r.id), [
      'local:continue',
      'section:Trending',
      'section:Popular',
    ]);

    // What the editor does: save an arrangement, then let the revision bump
    // land. Hiding a section and surfacing a tracker row must both show up.
    await HomeRowsPrefs.save('anilist::anime', [
      'tracker:watching',
      'local:continue',
      '!section:Trending',
      'section:Popular',
    ]);
    cubit.relayout();

    expect(_loaded(cubit).rows?.map((r) => r.id), [
      'tracker:watching',
      'local:continue',
      'section:Popular',
    ]);
    // The point of relayout: no second provider round trip, and the cached
    // library serves the tracker row rather than a second list read.
    expect(repo.homeCount, 1);
    expect(t.fetchCount, 1);
  });

  test('relayout before the first load is a no-op, not a crash', () {
    final t = _FakeTracker();
    final repo = _StubRepo([_zmSection('Trending')]);
    final cubit = HomeCubit(repo, trackerHub: TrackerHub([t]));
    addTearDown(cubit.close);

    cubit.relayout();

    expect(cubit.state, isA<HomeInitial>());
    expect(repo.homeCount, 0);
  });

  test('DEFAULT: tracker data fetched but no tracker row renders', () async {
    final t = _FakeTracker(library: [_entry('One Piece', progress: 100)]);
    final cubit = cubitWith(
      t,
      sections: [_zmSection('Trending'), _zmSection('Popular')],
    );
    addTearDown(cubit.close);

    await cubit.load();

    expect(t.fetchCount, 1); // the library WAS read…
    expect(_loaded(cubit).rows?.map((r) => r.id), [
      'local:continue', // …but the default arrangement hides every tracker row
      'section:Trending',
      'section:Popular',
    ]);
    expect(_loaded(cubit).rows!.any((r) => isTrackerRowId(r.id)), isFalse);
  });

  test(
    'enabled rows render at the saved spot with the tracker bucketed',
    () async {
      final t = _FakeTracker(
        library: [
          _entry('One Piece', progress: 100, updatedAt: DateTime(2026, 9, 1)),
          _entry(
            'Bleach',
            progress: 3,
            nextAiringEpisode: 5,
            updatedAt: DateTime(2026, 8, 1),
          ),
          _entry('Naruto', status: WatchStatus.planning),
          _entry('Cowboy Bebop', status: WatchStatus.paused, progress: 5),
        ],
      );
      await HomeRowsPrefs.save('anilist::anime', [
        'tracker:continue',
        'tracker:new-episodes',
        'tracker:watching',
        'local:continue',
        'section:Trending',
        'section:Popular',
      ]);
      final cubit = cubitWith(
        t,
        sections: [_zmSection('Trending'), _zmSection('Popular')],
      );
      addTearDown(cubit.close);

      await cubit.load();

      expect(_loaded(cubit).rows?.map((r) => r.id), [
        'tracker:continue',
        'tracker:new-episodes',
        'tracker:watching',
        'local:continue',
        'section:Trending',
        'section:Popular',
      ]);
      final continueRow = _loaded(cubit).rows![0] as TrackerContinueHomeRow;
      expect(continueRow.trackerName, 'AniList');
      expect(continueRow.items.map((e) => e.item.title), [
        'One Piece',
        'Bleach',
      ]);
      // New episodes: only Bleach has released episodes beyond its progress.
      final fresh = _loaded(cubit).rows![1] as NewEpisodesHomeRow;
      expect(fresh.items.single.item.title, 'Bleach');
      final watching = _loaded(cubit).rows![2] as TrackerListHomeRow;
      expect(watching.items.length, 2);
    },
  );

  test('a tracker that throws degrades to provider-only rows', () async {
    final t = _FakeTracker(error: Exception('offline'));
    final cubit = cubitWith(t, sections: [_zmSection('Trending')]);
    addTearDown(cubit.close);

    await cubit.load();

    expect(_loaded(cubit).rows?.map((r) => r.id), [
      'local:continue',
      'section:Trending',
    ]);
    expect(_loaded(cubit).sections.length, 1); // the provider load itself lived
  });

  test('a reset load re-reads the library, not the cached parse', () async {
    // The cache holds PARSED items — titles included — so a reset (source,
    // provider, or title-language change) has to drop it or the rows keep the
    // old spelling.
    final t = _FakeTracker(library: [_entry('One Piece', progress: 1)]);
    await HomeRowsPrefs.save('anilist::anime', [
      'tracker:continue',
      'local:continue',
      'section:Trending',
    ]);
    final cubit = cubitWith(t, sections: [_zmSection('Trending')]);
    addTearDown(cubit.close);

    await cubit.load();
    expect(t.fetchCount, 1);

    await cubit.load(); // ordinary revisit still uses the cache
    expect(t.fetchCount, 1);

    await cubit.load(reset: true);
    expect(t.fetchCount, 2);
  });

  test(
    'adult catalogue refresh reloads Home but keeps the tracker cache',
    () async {
      final t = _FakeTracker(library: [_entry('One Piece', progress: 1)]);
      final repo = _StubRepo([_zmSection('Trending')]);
      final cubit = HomeCubit(repo, trackerHub: TrackerHub([t]));
      addTearDown(cubit.close);

      await cubit.load();
      await cubit.reloadAfterAdultMetadataChange();

      expect(repo.homeCount, 2);
      expect(t.fetchCount, 1);
      expect(_loaded(cubit).sections.single.title, 'Trending');
    },
  );

  test('profile change reloads Home and purges the tracker cache', () async {
    final t = _FakeTracker(library: [_entry('One Piece', progress: 1)]);
    final repo = _StubRepo([_zmSection('Trending')]);
    final cubit = HomeCubit(repo, trackerHub: TrackerHub([t]));
    addTearDown(cubit.close);

    await cubit.load();
    await cubit.reloadAfterProfileChange();

    expect(repo.homeCount, 2);
    // ProfileCachePurge: cache tracker profil lama tidak
    // boleh dikutip profil baru, jadi fetch ulang.
    expect(t.fetchCount, 2);
    expect(_loaded(cubit).sections.single.title, 'Trending');
  });

  test('adult catalogue change does not reload source-backed Home', () async {
    await ZModePrefs.setEnabled(false);
    final repo = _StubRepo([_csSection('Latest')]);
    final cubit = HomeCubit(repo);
    addTearDown(cubit.close);

    await cubit.load();
    await cubit.reloadAfterAdultMetadataChange();

    expect(repo.homeCount, 1);
    expect(_loaded(cubit).sections.single.title, 'Latest');
  });

  test('the library is cached: a second load does not re-fetch', () async {
    final t = _FakeTracker(library: [_entry('One Piece', progress: 1)]);
    final cubit = cubitWith(t, sections: [_zmSection('Trending')]);
    addTearDown(cubit.close);

    await cubit.load();
    final firstRows = _loaded(cubit).rows;
    await cubit.load();

    expect(t.fetchCount, 1);
    expect(_loaded(cubit).rows?.map((r) => r.id), firstRows?.map((r) => r.id));
  });

  test(
    'a source-backed home keeps the phone first-drop rule and never asks a tracker',
    () async {
      await ZModePrefs.setEnabled(false);
      final t = _FakeTracker(library: [_entry('One Piece', progress: 1)]);
      final cubit = cubitWith(
        t,
        sections: [
          _csSection('Featured'),
          _csSection('Latest'),
          _csSection('Popular'),
        ],
      );
      addTearDown(cubit.close);

      await cubit.load();

      expect(t.fetchCount, 0); // no Z Mode kind → no tracker read at all
      expect(_loaded(cubit).rows?.map((r) => r.id), [
        'local:continue',
        'section:Latest', // Featured fed the banner and was dropped, as today
        'section:Popular',
      ]);
    },
  );

  test('the FIRST connected tracker in hub order answers', () async {
    final anilist = _FakeTracker(
      name: 'AniList',
      library: [_entry('One Piece', progress: 1)],
    );
    final mal = _FakeTracker(
      name: 'MyAnimeList',
      library: [_entry('Naruto', progress: 1)],
    );
    await HomeRowsPrefs.save('anilist::anime', [
      'tracker:continue',
      'local:continue',
      'section:Trending',
    ]);
    final cubit = HomeCubit(
      _StubRepo([_zmSection('Trending')]),
      trackerHub: TrackerHub([anilist, mal]),
    );
    addTearDown(cubit.close);

    await cubit.load();

    expect(anilist.fetchCount, 1);
    expect(mal.fetchCount, 0);
    final row = _loaded(cubit).rows!.first as TrackerContinueHomeRow;
    expect(row.trackerName, 'AniList');
    expect(row.items.single.item.title, 'One Piece');
  });

  test('the layout provider decides which tracker answers', () async {
    final anilist = _FakeTracker(
      name: 'AniList',
      library: [_entry('One Piece', progress: 1)],
    );
    final mal = _FakeTracker(
      name: 'MyAnimeList',
      library: [_entry('Naruto', progress: 1)],
    );
    // MAL as the anime metadata provider makes the layout 'mal::anime', and a
    // layout's provider is the tracker behind its list rows — one choice, not
    // a separate account setting to keep in sync.
    final prefs = await MetadataProviderPrefs.open();
    await prefs.setAnime(AnimeProvider.mal);
    sl.registerSingleton<MetadataProviderPrefs>(prefs);
    addTearDown(() => sl.unregister<MetadataProviderPrefs>());

    await HomeRowsPrefs.save('mal::anime', [
      'tracker:continue',
      'local:continue',
      'section:Trending',
    ]);
    final cubit = HomeCubit(
      _StubRepo([_zmSection('Trending')]),
      trackerHub: TrackerHub([anilist, mal]),
    );
    addTearDown(cubit.close);

    await cubit.load();

    // AniList is first in hub order and never even read.
    expect(anilist.fetchCount, 0);
    expect(mal.fetchCount, 1);
    final row = _loaded(cubit).rows!.first as TrackerContinueHomeRow;
    expect(row.trackerName, 'MyAnimeList');
    expect(row.items.single.item.title, 'Naruto');
  });

  test('a provider you are not signed into yields no tracker rows', () async {
    // The layout is AniList's and AniList isn't connected. MAL's library is
    // not a substitute — the row would carry the wrong account's name.
    final anilist = _FakeTracker(name: 'AniList', connected: false);
    final mal = _FakeTracker(
      name: 'MyAnimeList',
      library: [_entry('Naruto', progress: 1)],
    );
    await HomeRowsPrefs.save('anilist::anime', [
      'tracker:continue',
      'local:continue',
      'section:Trending',
    ]);
    final cubit = HomeCubit(
      _StubRepo([_zmSection('Trending')]),
      trackerHub: TrackerHub([anilist, mal]),
    );
    addTearDown(cubit.close);

    await cubit.load();

    expect(mal.fetchCount, 0);
    expect(_loaded(cubit).rows!.any((r) => isTrackerRowId(r.id)), isFalse);
    expect(_loaded(cubit).rows?.map((r) => r.id), [
      'local:continue',
      'section:Trending',
    ]);
  });

  test('a tracker disconnecting re-merges without its rows', () async {
    final t = _FakeTracker(library: [_entry('One Piece', progress: 1)]);
    await HomeRowsPrefs.save('anilist::anime', [
      'tracker:continue',
      'local:continue',
      'section:Trending',
    ]);
    final cubit = cubitWith(t, sections: [_zmSection('Trending')]);
    addTearDown(cubit.close);

    await cubit.load();
    expect(_loaded(cubit).rows!.first, isA<TrackerContinueHomeRow>());

    t.connected = false;
    t.notify();
    await pumpEventQueue();

    expect(_loaded(cubit).rows?.map((r) => r.id), [
      'local:continue',
      'section:Trending',
    ]);
  });

  test('tracker cache is scoped to the account, not just the tracker',
      () async {
    final t = _FakeTracker(library: [_entry('One Piece', progress: 1)])
      ..viewer = 'alice';
    final cubit = cubitWith(t, sections: [_zmSection('Trending')]);
    addTearDown(cubit.close);
    await cubit.load();
    expect(t.fetchCount, 1);

    // Same tracker, different account signed in underneath: the old
    // account's library must never be served again.
    t.viewer = 'bob';
    t.library = [_entry('Naruto', progress: 2)];
    t.notify();
    // The account change itself reloads and re-reads the library;
    // a further load under the same account hits the new cache.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(t.fetchCount, 2);
    await cubit.load();
    expect(t.fetchCount, 2);
  });

  List<String> becauseYouReasons(HomeCubit cubit) => [
    for (final row in _loaded(cubit).rows ?? const <HomeRow>[])
      if (row is BecauseYouHomeRow)
        for (final pick in row.picks) pick.reason.seedTitle,
  ];

  HomeSection becauseYouSection(String prefix) => HomeSection(
    title: 'Trending',
    items: [
      for (var i = 0; i < 6; i++)
        _item('$prefix $i', genres: const ['Action'], id: '$prefix-$i'),
    ],
    more: const BrowseMore(sourceId: SourceId('zm'), kind: 'zm_home'),
  );

  test('HIGH-B viewer null to a new account never quotes the old cache '
      'on relayout or TV', () async {
    final t = _FakeTracker(
      library: [
        _entry(
          'AliceSeed',
          status: WatchStatus.completed,
          genres: const ['Action'],
        ),
      ],
    );
    final sections = [becauseYouSection('R1Cand')];
    final cubit = cubitWith(t, sections: sections);
    addTearDown(cubit.close);

    // Fetched while the viewer name was not known yet.
    await cubit.load();
    expect(t.fetchCount, 1);
    expect(becauseYouReasons(cubit), everyElement('AliceSeed'));
    expect(becauseYouReasons(cubit), isNotEmpty);

    // The viewer resolves to a different account with its own library.
    t.viewer = 'bob';
    t.library = [
      _entry(
        'BobSeed',
        status: WatchStatus.completed,
        genres: const ['Action'],
      ),
    ];
    t.notify();
    await Future<void>.delayed(const Duration(milliseconds: 100));

    // The stale cache was dropped and the new account read instead.
    expect(t.fetchCount, 2);
    cubit.relayout();
    expect(becauseYouReasons(cubit), isNot(contains('AliceSeed')));
    expect(becauseYouReasons(cubit), everyElement('BobSeed'));
    final tvPicks = cubit.becauseYouPicksForTv(sections, StreamKind.anime);
    expect(tvPicks, isNotEmpty);
    expect(
      tvPicks.every((p) => p.reason.seedTitle == 'BobSeed'),
      isTrue,
    );
  });

  test('HIGH-B switching tracker kind never seeds from the other '
      'tracker cache on relayout or TV', () async {
    final anilist = _FakeTracker(
      name: 'AniList',
      library: [
        _entry(
          'AliceSeed',
          status: WatchStatus.completed,
          genres: const ['Action'],
        ),
      ],
    )..viewer = 'alice';
    final mal = _FakeTracker(
      name: 'MyAnimeList',
      library: [
        _entry(
          'MalSeed',
          status: WatchStatus.completed,
          genres: const ['Action'],
        ),
      ],
    )..viewer = 'alice-mal';
    final sections = [becauseYouSection('SwitchCand')];
    final cubit = HomeCubit(
      _StubRepo(sections),
      trackerHub: TrackerHub([anilist, mal]),
    );
    addTearDown(cubit.close);
    await cubit.load();
    expect(becauseYouReasons(cubit), everyElement('AliceSeed'));

    // The layout now answers to MAL, whose library was never fetched:
    // relayout/TV must not fall back to the AniList cache.
    final prefs = await MetadataProviderPrefs.open();
    await prefs.setAnime(AnimeProvider.mal);
    sl.registerSingleton<MetadataProviderPrefs>(prefs);
    addTearDown(() => sl.unregister<MetadataProviderPrefs>());
    cubit.relayout();
    expect(becauseYouReasons(cubit), isNot(contains('AliceSeed')));
    final tvPicks = cubit.becauseYouPicksForTv(sections, StreamKind.anime);
    expect(
      tvPicks.any((p) => p.reason.seedTitle == 'AliceSeed'),
      isFalse,
    );
  });
}
