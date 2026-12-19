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

/// T3: these tests arrange the default profile's rails, so the cubit and
/// the seeds share one loaded, non-incognito identity.
const _rowsId = HomeRowsIdentity.loaded(kDefaultProfileId);
HomeRowsIdentity _rowsIdentity() => _rowsId;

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

MediaItem _item(String t) => MediaItem(
  id: EntityId(t),
  title: t,
  cover: null,
  url: WebUrl('zm://anime/mal:1'),
  type: ProviderType.anime,
  sourceId: SourceId('zm'),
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
}) => TrackerListItem(
  item: _item(title),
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
  });

  tearDown(() async {
    HomeRowsPrefs.revision.value = 0;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  HomeCubit cubitWith(
    _FakeTracker t, {
    List<HomeSection> sections = const [],
  }) => HomeCubit(_StubRepo(sections), trackerHub: TrackerHub([t]), homeRowsIdentity: _rowsIdentity);

  test('relayout re-merges a saved arrangement without refetching', () async {
    final t = _FakeTracker(library: [_entry('One Piece', progress: 100)]);
    final repo = _StubRepo([_zmSection('Trending'), _zmSection('Popular')]);
    final cubit = HomeCubit(repo, trackerHub: TrackerHub([t]), homeRowsIdentity: _rowsIdentity);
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
    ], identity: _rowsId);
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
    final cubit = HomeCubit(repo, trackerHub: TrackerHub([t]), homeRowsIdentity: _rowsIdentity);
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
      ], identity: _rowsId);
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
    ], identity: _rowsId);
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
      final cubit = HomeCubit(repo, trackerHub: TrackerHub([t]), homeRowsIdentity: _rowsIdentity);
      addTearDown(cubit.close);

      await cubit.load();
      await cubit.reloadAfterAdultMetadataChange();

      expect(repo.homeCount, 2);
      expect(t.fetchCount, 1);
      expect(_loaded(cubit).sections.single.title, 'Trending');
    },
  );

  test('profile change reloads Home but keeps the tracker cache', () async {
    final t = _FakeTracker(library: [_entry('One Piece', progress: 1)]);
    final repo = _StubRepo([_zmSection('Trending')]);
    final cubit = HomeCubit(repo, trackerHub: TrackerHub([t]), homeRowsIdentity: _rowsIdentity);
    addTearDown(cubit.close);

    await cubit.load();
    await cubit.reloadAfterProfileChange();

    expect(repo.homeCount, 2);
    expect(t.fetchCount, 1);
    expect(_loaded(cubit).sections.single.title, 'Trending');
  });

  test('adult catalogue change does not reload source-backed Home', () async {
    await ZModePrefs.setEnabled(false);
    final repo = _StubRepo([_csSection('Latest')]);
    final cubit = HomeCubit(repo, homeRowsIdentity: _rowsIdentity);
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
    ], identity: _rowsId);
    final cubit = HomeCubit(
      _StubRepo([_zmSection('Trending')]),
      trackerHub: TrackerHub([anilist, mal]),
      homeRowsIdentity: _rowsIdentity,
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
    ], identity: _rowsId);
    final cubit = HomeCubit(
      _StubRepo([_zmSection('Trending')]),
      trackerHub: TrackerHub([anilist, mal]),
      homeRowsIdentity: _rowsIdentity,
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
    ], identity: _rowsId);
    final cubit = HomeCubit(
      _StubRepo([_zmSection('Trending')]),
      trackerHub: TrackerHub([anilist, mal]),
      homeRowsIdentity: _rowsIdentity,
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
    ], identity: _rowsId);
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

  test('T3: Home reads the active profile arrangement, gate closed reads '
      'the shipped one', () async {
    const kid = HomeRowsIdentity.loaded(ProfileId('kid'));
    // Default profile hides Trending; kid keeps it and hides Popular.
    await HomeRowsPrefs.save('anilist::anime', [
      'local:continue',
      '!section:Trending',
      'section:Popular',
    ], identity: _rowsId);
    await HomeRowsPrefs.save('anilist::anime', [
      'local:continue',
      'section:Trending',
      '!section:Popular',
    ], identity: kid);

    final kidCubit = HomeCubit(
      _StubRepo([_zmSection('Trending'), _zmSection('Popular')]),
      homeRowsIdentity: () => kid,
    );
    addTearDown(kidCubit.close);
    await kidCubit.load();
    expect(_loaded(kidCubit).rows?.map((r) => r.id), [
      'local:continue',
      'section:Trending',
    ]);

    // Same stored arrangements, incognito on: neither profile's
    // personalisation surfaces.
    final incognitoCubit = HomeCubit(
      _StubRepo([_zmSection('Trending'), _zmSection('Popular')]),
      homeRowsIdentity: () => const HomeRowsIdentity(
        profileId: ProfileId('kid'),
        identityLoaded: true,
        incognito: true,
      ),
    );
    addTearDown(incognitoCubit.close);
    await incognitoCubit.load();
    expect(_loaded(incognitoCubit).rows?.map((r) => r.id), [
      'local:continue',
      'section:Trending',
      'section:Popular',
    ]);
  });
}
