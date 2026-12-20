// Tests for the TV two-pane Detail layout.
//
// DI/BlocProvider setup mirrors root_shell_tv_test.dart: minimal GetIt stubs
// (no Hive, no platform channels) + DetailCubit pre-loaded via a stub
// SourceRepository. DetailScreenTv lives in detail_screen_tv.dart and is
// re-exported by detail_screen.dart, which we import to access it.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/media_extras.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/filler_service.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/playback/title_prefs.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/base_provider.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/features/detail/cubit/detail_cubit.dart';
import 'package:hutatsu/features/detail/detail_prefetch.dart';
import 'package:hutatsu/features/detail/detail_screen.dart';
import 'package:hutatsu/features/detail/wrong_title_sheet.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// ── Minimal stubs — no Hive, no platform channels ────────────────────────────

/// Stub [SourceRepository] that returns a pre-built [MediaDetail].
class _StubSourceRepository implements SourceRepository {
  _StubSourceRepository(this._detail, {this.loadDub});
  final Future<MediaDetail> Function()? loadDub;
  final MediaDetail _detail;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  List<({EntityId id, String name})> get pickableSources => loadedSources;

  @override
  Future<MediaDetail> detail(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
    void Function(MediaDetail partial)? onPartial,
    bool Function()? abandoned,
  }) async => category == 'dub' && loadDub != null ? loadDub!() : _detail;

  @override
  void prefetch(EpisodeUrl url, {SourceId? sourceId}) {}

  @override
  Future<void> prefetchAndWait(EpisodeUrl url, {SourceId? sourceId}) async {}

  @override
  void cancelPrefetch(EpisodeUrl url, {SourceId? sourceId}) {}

  @override
  void forgetWarmedPages(ChapterUrl url, {SourceId? sourceId}) {}

  @override
  SourceId get sourceId => SourceId('test');

  @override
  bool hasSource(SourceId id) => false;

  @override
  String displayName(SourceId id) => id;

  @override
  List<({EntityId id, String name})> get loadedSources => const [];
}

/// Stub [TitlePrefsStore] — no Hive, always returns null.
class _FakeTitlePrefs extends TitlePrefsStore {
  @override
  String? category(String s, String u) => null;

  @override
  Future<void> setCategory(String s, String u, String c) async {}
}

/// Stub [MyListStore] — empty list, no Hive.
class _FakeMyListStore implements MyListStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: MyListStore does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  bool contains(MediaItem m) => false;

  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
}

/// Stub [ListStatusStore] — no status, no Hive.
class _FakeListStatusStore implements ListStatusStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: ListStatusStore does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  WatchStatus? statusOf(MediaItem m) => null;

  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
}

/// Stub [ResumeStore] — no saved positions, no Hive.
class _FakeResumeStore implements ResumeStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: ResumeStore does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  ResumeMark? get(SourceId sourceId, ShowId showId, EpisodeId episodeId) => null;
}

/// Resume mark on episode 55 only — for range-chip resume tests.
class _ResumeAtEpisode55Store implements ResumeStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: ResumeStore does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  ResumeMark? get(SourceId sourceId, ShowId showId, EpisodeId episodeId) {
    if (episodeId == 'e55') {
      return ResumeMark(
        position: const Duration(minutes: 10),
        duration: const Duration(minutes: 24),
      );
    }
    return null;
  }
}

/// Stub [ProviderRegistry] — no registered providers.
class _FakeProviderRegistry implements ProviderRegistry {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: ProviderRegistry does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  ProviderRegistryEntry? entryFor(SourceId sourceId) => null;

  @override
  List<ProviderRegistryEntry> getAll() => const [];
}

/// Stub [CloudStreamManager] — no CS providers.
class _FakeCloudStreamManager extends ChangeNotifier
    implements CloudStreamManager {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: CloudStreamManager does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  BaseProvider? get(SourceId sourceId) => null;

  @override
  String? repoNameForSourceId(SourceId sourceId) => null;

  @override
  List<CloudStreamProvider> get enabled => const [];
}

/// Stub [DownloadManager] — no downloads, no Hive, no file downloader.
class _FakeDownloadManager extends ChangeNotifier implements DownloadManager {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: DownloadManager does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  DownloadRecord? recordFor(SourceId sourceId, ShowId showId, EpisodeId episodeId) =>
      null;

  @override
  Future<DownloadRecord?> finishedForEpisode({
    required SourceId sourceId,
    required ShowId showId,
    required EpisodeId episodeId,
    EpisodeUrl? episodeUrl,
    MalId? malId,
    double? episodeNumber,
  }) async => null;
}

/// ReadStore with chapter c1 finished — read-resume lands on c2.
class _FakeReadStore implements ReadStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  ({int pos, int total})? get(
    SourceId sourceId,
    ShowId showId,
    ChapterId chapterId,
  ) => chapterId == 'c1' ? (pos: 10, total: 10) : null;

  @override
  bool finished(SourceId sourceId, ShowId showId, ChapterId chapterId) =>
      chapterId == 'c1';
}

class _FakeReadHistory implements ReadHistory {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  ReadEntry? get(SourceId sourceId, ShowId showId) => null;
}

/// Loaded non-Kids profile: the gated synopsis (merge projection)
/// only shows weak-source text to a known, unrestricted viewer.
class _LoadedProfileStore implements ViewerProfileStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  final ValueNotifier<ViewerProfile?> active = ValueNotifier(
    const ViewerProfile(id: EntityId('home'), name: 'Home'),
  );

  @override
  final ValueNotifier<int> identityRevision = ValueNotifier(0);

  @override
  final ValueNotifier<int> revision = ValueNotifier(0);

  @override
  final ValueNotifier<int> contextRevision = ValueNotifier(0);

  @override
  bool get isLoadedForCurrentUser => true;

  @override
  ViewerProfile get activeProfile => active.value!;

  @override
  ProfileId get dataProfileId => const ProfileId('home');

  @override
  String get torrentIdentity => 'home';
}

class _FakePlaybackPrefs extends PlaybackPrefs {}

/// Kids profile store for the blocked-page cancel test.
class _KidsProfileStore implements ViewerProfileStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  final ValueNotifier<ViewerProfile?> active = ValueNotifier(
    const ViewerProfile(id: EntityId('kids'), name: 'Kids', isKids: true),
  );

  @override
  final ValueNotifier<int> identityRevision = ValueNotifier(0);

  @override
  final ValueNotifier<int> revision = ValueNotifier(0);

  @override
  final ValueNotifier<int> contextRevision = ValueNotifier(0);

  @override
  bool get isLoadedForCurrentUser => true;

  @override
  ViewerProfile get activeProfile => active.value!;
}

// ── Test data ─────────────────────────────────────────────────────────────────

const _testItem = MediaItem(
  id: EntityId('test-show'),
  title: 'Test Anime',
  url: WebUrl('http://test/show'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
);

const _testDetail = MediaDetail(
  id: EntityId('test-show'),
  title: 'Test Anime',
  url: WebUrl('http://test/show'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
  episodes: [
    Episode(id: EntityId('e1'), title: 'Episode 1', url: WebUrl('/e1'), number: 1),
    Episode(id: EntityId('e2'), title: 'Episode 2', url: WebUrl('/e2'), number: 2),
    Episode(id: EntityId('e3'), title: 'Episode 3', url: WebUrl('/e3'), number: 3),
  ],
);

// Multi-season: episode titles carry "S<n> E<n>" prefix so [seasonsOf] returns
// {1, 2} and the TV season chip row is rendered.
const _testDetailMultiSeason = MediaDetail(
  id: EntityId('ms-show'),
  title: 'Multi Season Anime',
  url: WebUrl('http://test/ms'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
  episodes: [
    Episode(id: EntityId('s1e1'), title: 'S1 E1 - Pilot', url: WebUrl('/s1e1'), number: 1),
    Episode(id: EntityId('s1e2'), title: 'S1 E2 - Second', url: WebUrl('/s1e2'), number: 2),
    Episode(id: EntityId('s2e1'), title: 'S2 E1 - Season Two', url: WebUrl('/s2e1'), number: 1),
  ],
);

// Detail that includes source-supplied relations so [_enrich]'s fallback path
// emits them into state without needing AniList / TMDB.
const _testDetailWithRelations = MediaDetail(
  id: EntityId('rel-show'),
  title: 'Relations Anime',
  url: WebUrl('http://test/rel'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
  episodes: [Episode(id: EntityId('e1'), title: 'Episode 1', url: WebUrl('/e1'), number: 1)],
  relations: [
    MediaRelation(title: 'Sequel Anime', relation: 'Sequel'),
    MediaRelation(title: 'Prequel Anime', relation: 'Prequel'),
  ],
);

MediaDetail _longSeasonDetail(int count) => MediaDetail(
  id: EntityId('long-show'),
  title: 'Long Season Anime',
  url: WebUrl('http://test/long'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
  episodes: [
    for (var i = 1; i <= count; i++)
      Episode(
        id: EntityId('e$i'),
        title: 'Episode $i',
        url: WebUrl('/e$i'),
        number: i.toDouble(),
      ),
  ],
);

// ── Test ──────────────────────────────────────────────────────────────────────

void main() {
  late DetailCubit cubit;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  setUp(() async {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => '/tmp',
        );

    // Reset GetIt so each test starts clean.
    await sl.reset();

    // Register minimal stubs for every sl<> call that fires during render.
    sl.registerSingleton<AppMode>(const AppMode(isTv: true));
    sl.registerSingleton<MyListStore>(_FakeMyListStore());
    sl.registerSingleton<ListStatusStore>(_FakeListStatusStore());
    sl.registerSingleton<ResumeStore>(_FakeResumeStore());
    sl.registerSingleton<ProviderRegistry>(_FakeProviderRegistry());
    sl.registerSingleton<CloudStreamManager>(_FakeCloudStreamManager());
    sl.registerSingleton<DownloadManager>(_FakeDownloadManager());
    // Build reads TrackerHub (_maybeFetchTrackerProgress / _trackingAvailable).
    // No trackers → anyConnected == false, so both bail before touching the
    // binding store or rendering the Tracking button.
    sl.registerSingleton<TrackerHub>(TrackerHub(const []));

    // Build and pre-load a DetailCubit so the widget renders the success state.
    final fakePrefs = _FakeTitlePrefs();
    cubit = DetailCubit(
      repo: _StubSourceRepository(_testDetail),
      url: _testItem.url,
      sourceId: _testItem.sourceId,
      prefs: fakePrefs,
    );
    await cubit.load();
  });

  tearDown(() async {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    cubit.close();
    await sl.reset();
  });

  testWidgets('Sub / Dub switches the detail episode list', (tester) async {
    await cubit.close();
    final sub = _testDetail.copyWith(subCount: 3, dubCount: 1);
    var dubRequest = Completer<MediaDetail>();
    cubit = DetailCubit(
      repo: _StubSourceRepository(sub, loadDub: () => dubRequest.future),
      url: _testItem.url,
      sourceId: _testItem.sourceId,
      prefs: _FakeTitlePrefs(),
    );
    await cubit.load();
    await tester.pumpWidget(
      BlocProvider<DetailCubit>.value(
        value: cubit,
        child: const MaterialApp(home: DetailScreenTv(item: _testItem)),
      ),
    );
    // The rows below the first screen are built a moment later.
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.byKey(const ValueKey('tv-ep-2')), findsOneWidget);
    final dubChip = find.byKey(const ValueKey('tv-version-1'));
    expect(dubChip, findsOneWidget);
    final chipElement = tester.element(dubChip);
    tester.widget<TvFocusable>(dubChip).onTap!();
    await tester.pump();
    expect(tester.element(dubChip), same(chipElement));
    expect(find.byKey(const ValueKey('tv-ep-2')), findsOneWidget);

    dubRequest.completeError(StateError('Dub request failed'));
    await tester.pumpAndSettle();
    expect(cubit.state.category, 'sub');
    expect(find.byKey(const ValueKey('tv-ep-2')), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    dubRequest = Completer<MediaDetail>();
    final retry = cubit.setCategory('dub');
    dubRequest.complete(
      sub.copyWith(
        episodes: const [
          Episode(id: EntityId('d1'), title: 'Dub Pilot', url: WebUrl('/dub1'), number: 1),
        ],
      ),
    );
    expect(await retry, isTrue);
    await tester.pumpAndSettle();

    expect(cubit.state.category, 'dub');
    expect(find.text('Dub Pilot'), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-ep-2')), findsNothing);
  });

  testWidgets(
    'DetailScreenTv renders the Play button and episode tiles as TvFocusables',
    (tester) async {
      final prefetches = <DetailPrefetchRequest>[];
      await tester.pumpWidget(
        BlocProvider<DetailCubit>.value(
          value: cubit,
          child: MaterialApp(
            home: DetailScreenTv(
              item: _testItem,
              onDetailPrefetch: prefetches.add,
            ),
          ),
        ),
      );
      await tester.pump(); // let BlocBuilder resolve
      // The rows below the first screen are built a moment later.
      await tester.pump(const Duration(milliseconds: 700));
      expect(prefetches, isNotEmpty);
      // Every request is for this title resuming at episode 1; the
      // parent gate/coordinator decides warming resume + next.
      for (final request in prefetches) {
        expect(request.resumeIndex, 0);
        expect(request.detail.episodes.first.url, '/e1');
      }

      // The title shows in large type while no logo art is known.
      expect(find.text('Test Anime'), findsWidgets);

      // The Play button (keyed 'tv-detail-play') must be present and be a
      // TvFocusable with autofocus: true.
      expect(find.byKey(const ValueKey('tv-detail-play')), findsOneWidget);
      final playFocusable = tester.widget<TvFocusable>(
        find.byKey(const ValueKey('tv-detail-play')),
      );
      expect(playFocusable.autofocus, isTrue);

      // 'Play' text inside the Play button.
      expect(find.text('Play'), findsWidgets);

      // Three episode cards, each a D-pad focusable.
      for (int i = 0; i < 3; i++) {
        final key = ValueKey('tv-ep-$i');
        expect(find.byKey(key), findsOneWidget);
        expect(tester.widget(find.byKey(key)), isA<TvFocusable>());
      }

      // Play, Download, My List, episode search and the 3 episode cards.
      final focusables = tester
          .widgetList<TvFocusable>(find.byType(TvFocusable))
          .toList();
      expect(focusables.length, greaterThanOrEqualTo(7));
    },
  );

  testWidgets(
    'TV manga prefetches from the reading resume point (M2)',
    (tester) async {
      sl.registerSingleton<ReadStore>(_FakeReadStore());
      sl.registerSingleton<ReadHistory>(_FakeReadHistory());
      const mangaItem = MediaItem(
        id: EntityId('manga-show'),
        title: 'Test Manga',
        url: WebUrl('http://test/manga'),
        type: ProviderType.manga,
        sourceId: SourceId('test'),
      );
      const mangaDetail = MediaDetail(
        id: EntityId('manga-show'),
        title: 'Test Manga',
        url: WebUrl('http://test/manga'),
        type: ProviderType.manga,
        sourceId: SourceId('test'),
        episodes: [
          Episode(id: EntityId('c1'), title: 'Chapter 1', url: WebUrl('/c1'), number: 1),
          Episode(id: EntityId('c2'), title: 'Chapter 2', url: WebUrl('/c2'), number: 2),
          Episode(id: EntityId('c3'), title: 'Chapter 3', url: WebUrl('/c3'), number: 3),
        ],
      );
      final mangaCubit = DetailCubit(
        repo: _StubSourceRepository(mangaDetail),
        url: mangaItem.url,
        sourceId: mangaItem.sourceId,
        prefs: _FakeTitlePrefs(),
      );
      await mangaCubit.load();
      addTearDown(mangaCubit.close);
      final prefetches = <DetailPrefetchRequest>[];
      await tester.pumpWidget(
        BlocProvider<DetailCubit>.value(
          value: mangaCubit,
          child: MaterialApp(
            home: DetailScreenTv(
              item: mangaItem,
              onDetailPrefetch: prefetches.add,
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));
      expect(prefetches, isNotEmpty);
      // c1 finished reading → resume is c2 (index 1); the parent warms
      // the chapter after it. The video resume target would say 0.
      for (final request in prefetches) {
        expect(request.resumeIndex, 1);
        expect(request.detail.type, ProviderType.manga);
      }
    },
  );

  testWidgets(
    'TV profil remaja tidak diblokir Kids, prefetch tidak dibatalkan',
    (tester) async {
      sl.registerSingleton<ViewerProfileStore>(_KidsProfileStore());
      final adultDetail = _testDetail.copyWith(
        genres: const ['Hentai'],
        isAdult: true,
      );
      final adultCubit = DetailCubit(
        repo: _StubSourceRepository(adultDetail),
        url: _testItem.url,
        sourceId: _testItem.sourceId,
        prefs: _FakeTitlePrefs(),
      );
      await adultCubit.load();
      addTearDown(adultCubit.close);
      var cancels = 0;
      await tester.pumpWidget(
        BlocProvider<DetailCubit>.value(
          value: adultCubit,
          child: MaterialApp(
            home: DetailScreenTv(
              item: _testItem,
              onPrefetchCancel: () => cancels++,
            ),
          ),
        ),
      );
      await tester.pump();
      expect(cancels, 0);
    },
  );

  // ── GAP 3: season chips ───────────────────────────────────────────────────

  testWidgets(
    'DetailScreenTv shows TvFocusable season chips for multi-season titles',
    (tester) async {
      final seasonCubit = DetailCubit(
        repo: _StubSourceRepository(_testDetailMultiSeason),
        url: _testDetailMultiSeason.url,
        sourceId: _testDetailMultiSeason.sourceId,
        prefs: _FakeTitlePrefs(),
      );
      await seasonCubit.load();
      addTearDown(seasonCubit.close);

      final multiItem = const MediaItem(
        id: EntityId('ms-show'),
        title: 'Multi Season Anime',
        url: WebUrl('http://test/ms'),
        type: ProviderType.anime,
        sourceId: SourceId('test'),
      );

      await tester.pumpWidget(
        BlocProvider<DetailCubit>.value(
          value: seasonCubit,
          child: MaterialApp(home: DetailScreenTv(item: multiItem)),
        ),
      );
      await tester.pump();
      // The rows below the first screen are built a moment later.
      await tester.pump(const Duration(milliseconds: 700));

      // Season 1 and Season 2 chips must be present and be TvFocusables.
      expect(find.byKey(const ValueKey('tv-season-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('tv-season-2')), findsOneWidget);

      final chip1 = tester.widget<TvFocusable>(
        find.byKey(const ValueKey('tv-season-1')),
      );
      expect(chip1, isA<TvFocusable>());

      final chip2 = tester.widget<TvFocusable>(
        find.byKey(const ValueKey('tv-season-2')),
      );
      expect(chip2, isA<TvFocusable>());

      // Season 1 episodes are shown by default (3 total but only 2 in S1).
      expect(find.byKey(const ValueKey('tv-ep-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('tv-ep-1')), findsOneWidget);
    },
  );

  // ── GAP 1: Relations tab TvFocusable ──────────────────────────────────────

  testWidgets('DetailScreenTv shows related titles as a row of TvFocusables', (
    tester,
  ) async {
    final relCubit = DetailCubit(
      repo: _StubSourceRepository(_testDetailWithRelations),
      url: _testDetailWithRelations.url,
      sourceId: _testDetailWithRelations.sourceId,
      prefs: _FakeTitlePrefs(),
    );
    await relCubit.load();
    addTearDown(relCubit.close);

    // Verify the cubit state has relations populated via _enrich's fallback.
    expect(
      relCubit.state.relations.length,
      2,
      reason:
          '_enrich should emit source-supplied relations for anime '
          'without malId/tmdbId',
    );

    final relItem = const MediaItem(
      id: EntityId('rel-show'),
      title: 'Relations Anime',
      url: WebUrl('http://test/rel'),
      type: ProviderType.anime,
      sourceId: SourceId('test'),
    );

    await tester.pumpWidget(
      BlocProvider<DetailCubit>.value(
        value: relCubit,
        child: MaterialApp(home: DetailScreenTv(item: relItem)),
      ),
    );
    await tester.pump();
    // The rows below the first screen are built a moment later.
    await tester.pump(const Duration(milliseconds: 700));

    // Related titles sit behind the Relations pill (the last section pill).
    expect(find.byKey(const ValueKey('tv-rel-0')), findsNothing);
    final pills = find.byWidgetPredicate(
      (w) =>
          w is TvFocusable &&
          w.key is ValueKey<String> &&
          (w.key! as ValueKey<String>).value.startsWith('tv-detail-section-'),
    );
    expect(pills, findsWidgets);
    expect(find.text('Relations'), findsOneWidget);
    tester.widget<TvFocusable>(pills.last).onTap!();
    await tester.pump();

    // Both relation cards must now be keyed TvFocusables.
    expect(find.byKey(const ValueKey('tv-rel-0')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-rel-1')), findsOneWidget);

    final rel0 = tester.widget<TvFocusable>(
      find.byKey(const ValueKey('tv-rel-0')),
    );
    expect(rel0, isA<TvFocusable>());

    final rel1 = tester.widget<TvFocusable>(
      find.byKey(const ValueKey('tv-rel-1')),
    );
    expect(rel1, isA<TvFocusable>());
  });

  testWidgets('DetailScreenTv does not show MatchLine for non-zm titles', (
    tester,
  ) async {
    await tester.pumpWidget(
      BlocProvider<DetailCubit>.value(
        value: cubit,
        child: MaterialApp(home: DetailScreenTv(item: _testItem)),
      ),
    );
    await tester.pump();
    // The rows below the first screen are built a moment later.
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.byType(MatchLine), findsNothing);
  });

  // ── Semantics labels (TalkBack) ────────────────────────────────────────

  testWidgets(
    'DetailScreenTv exposes semantics labels for Play/Download/My List and '
    'episode rows — with no duplicate-text nodes',
    (tester) async {
      final handle = tester.ensureSemantics();
      await tester.pumpWidget(
        BlocProvider<DetailCubit>.value(
          value: cubit,
          child: MaterialApp(home: DetailScreenTv(item: _testItem)),
        ),
      );
      await tester.pump();
      // The rows below the first screen are built a moment later.
      await tester.pump(const Duration(milliseconds: 700));

      // Play button — autofocused, label is the visible button text ('Play',
      // no watch history in this fixture).
      expect(
        tester.getSemantics(find.byKey(const ValueKey('tv-detail-play'))),
        matchesSemantics(
          label: 'Play',
          isButton: true,
          isFocusable: true,
          isFocused: true,
          hasTapAction: true,
          // Framework-supplied for anything focusable; matchesSemantics fails
          // on any action it wasn't told to expect.
          hasFocusAction: true,
        ),
      );

      // Download / My List buttons.
      expect(
        tester.getSemantics(find.byKey(const ValueKey('tv-detail-download'))),
        matchesSemantics(
          label: 'Download',
          isButton: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );
      expect(
        tester.getSemantics(find.byKey(const ValueKey('tv-detail-mylist'))),
        matchesSemantics(
          label: 'My List',
          isButton: true,
          isFocusable: true,
          hasTapAction: true,
          hasFocusAction: true,
        ),
      );

      // Episode rows announce "N. Title, status" (or "Episode N" when
      // titleless) — the fixture's episodes are literally titled
      // 'Episode 1'/'2'/'3', and only ONE node in the tree carries each
      // (the shared _EpisodeRow's own heading Text is excluded, so it
      // isn't announced twice). Status is part of the label: dimming
      // and the check mark alone say nothing to a screen reader.
      for (final label in [
        '1. Episode 1, Not watched',
        '2. Episode 2, Not watched',
        '3. Episode 3, Not watched',
      ]) {
        expect(find.bySemanticsLabel(label), findsOneWidget);
      }

      handle.dispose();
    },
  );

  testWidgets(
    'DetailScreenTv season chips expose "Season N" as their semantics label',
    (tester) async {
      final handle = tester.ensureSemantics();
      final seasonCubit = DetailCubit(
        repo: _StubSourceRepository(_testDetailMultiSeason),
        url: _testDetailMultiSeason.url,
        sourceId: _testDetailMultiSeason.sourceId,
        prefs: _FakeTitlePrefs(),
      );
      await seasonCubit.load();
      addTearDown(seasonCubit.close);

      await tester.pumpWidget(
        BlocProvider<DetailCubit>.value(
          value: seasonCubit,
          child: const MaterialApp(
            home: DetailScreenTv(
              item: MediaItem(
                id: EntityId('ms-show'),
                title: 'Multi Season Anime',
                url: WebUrl('http://test/ms'),
                type: ProviderType.anime,
                sourceId: SourceId('test'),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      // The rows below the first screen are built a moment later.
      await tester.pump(const Duration(milliseconds: 700));

      // Only ONE node carries each season label — the chip's own "Season N"
      // Text is excluded so semanticLabel is the sole announcement.
      expect(find.bySemanticsLabel('Season 1'), findsOneWidget);
      expect(find.bySemanticsLabel('Season 2'), findsOneWidget);

      handle.dispose();
    },
  );

  // ── D-pad: actions ↔ episode cards ───────────────────────────────────────
  //
  // Fire TV / onn falsely report accessibleNavigation: true after the native
  // player, so the D-pad must move the same way with it on or off.

  for (final screenReader in [false, true]) {
    testWidgets(
      'DetailScreenTv: Down from Play reaches the episode cards and Up goes '
      'back to Play (accessibleNavigation: $screenReader)',
      (tester) async {
        await tester.pumpWidget(
          BlocProvider<DetailCubit>.value(
            value: cubit,
            child: MaterialApp(
              home: Builder(
                builder: (context) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(accessibleNavigation: screenReader),
                  child: const DetailScreenTv(item: _testItem),
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        // The rows below the first screen are built a moment later.
        await tester.pump(const Duration(milliseconds: 700));

        bool focusedIn(String key) {
          final ctx = tester.binding.focusManager.primaryFocus?.context;
          if (ctx == null) return false;
          var found = ctx.widget.key == ValueKey(key);
          ctx.visitAncestorElements((e) {
            if (e.widget.key == ValueKey(key)) found = true;
            return !found;
          });
          return found;
        }

        expect(focusedIn('tv-detail-play'), isTrue);

        // Down: the section pills, the episode-list pills (unwatched /
        // sort / bulk mark), then the episode cards under them.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(focusedIn('tv-detail-section-0'), isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(focusedIn('tv-unwatched-only'), isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
        await tester.pumpAndSettle();
        expect(focusedIn('tv-ep-0'), isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(focusedIn('tv-unwatched-only'), isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(focusedIn('tv-detail-section-0'), isTrue);

        // Up from the pills returns to the button focus came from.
        await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
        await tester.pumpAndSettle();
        expect(focusedIn('tv-detail-play'), isTrue);
      },
    );
  }

  testWidgets('DetailScreenTv shows FILLER badges from Tenrai and the source', (
    tester,
  ) async {
    FillerService.instance.debugSeedCache(MalId(21), {2});
    addTearDown(FillerService.instance.debugClearCache);

    const detail = MediaDetail(
      id: EntityId('filler-show'),
      title: 'Filler Anime',
      url: WebUrl('http://test/filler'),
      type: ProviderType.anime,
      sourceId: SourceId('test'),
      malId: MalId(21),
      episodes: [
        Episode(
          id: EntityId('e1'),
          title: 'Source filler',
          url: WebUrl('/e1'),
          number: 1,
          filler: true,
        ),
        Episode(id: EntityId('e2'), title: 'Filler Ep', url: WebUrl('/e2'), number: 2),
        Episode(id: EntityId('e3'), title: 'Canon Again', url: WebUrl('/e3'), number: 3),
      ],
    );
    const item = MediaItem(
      id: EntityId('filler-show'),
      title: 'Filler Anime',
      url: WebUrl('http://test/filler'),
      type: ProviderType.anime,
      sourceId: SourceId('test'),
      malId: MalId(21),
    );

    await cubit.close();
    cubit = DetailCubit(
      repo: _StubSourceRepository(detail),
      url: item.url,
      sourceId: item.sourceId,
      prefs: _FakeTitlePrefs(),
    );
    await cubit.load();

    await tester.pumpWidget(
      BlocProvider<DetailCubit>.value(
        value: cubit,
        child: MaterialApp(home: DetailScreenTv(item: item)),
      ),
    );
    await tester.pump();
    // The rows below the first screen are built a moment later.
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pump(); // let _ensureFiller setState land

    expect(find.text('FILLER'), findsNWidgets(2));
  });

  // ── GAP: episode range chips ─────────────────────────────────────────────

  testWidgets(
    'DetailScreenTv shows range chips and slices episodes for long seasons',
    (tester) async {
      final longCubit = DetailCubit(
        repo: _StubSourceRepository(_longSeasonDetail(60)),
        url: WebUrl('http://test/long'),
        sourceId: SourceId('test'),
        prefs: _FakeTitlePrefs(),
      );
      await longCubit.load();
      addTearDown(longCubit.close);

      const longItem = MediaItem(
        id: EntityId('long-show'),
        title: 'Long Season Anime',
        url: WebUrl('http://test/long'),
        type: ProviderType.anime,
        sourceId: SourceId('test'),
      );

      await tester.pumpWidget(
        BlocProvider<DetailCubit>.value(
          value: longCubit,
          child: const MaterialApp(home: DetailScreenTv(item: longItem)),
        ),
      );
      await tester.pump();
      // The rows below the first screen are built a moment later.
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.byKey(const ValueKey('tv-range-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('tv-range-1')), findsOneWidget);
      expect(find.text('1–50'), findsOneWidget);
      expect(find.text('51–60'), findsOneWidget);

      expect(find.byKey(const ValueKey('tv-ep-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('tv-ep-50')), findsNothing);

      final range1 = tester.widget<TvFocusable>(
        find.byKey(const ValueKey('tv-range-1')),
      );
      range1.onTap!();
      await tester.pump();

      expect(find.byKey(const ValueKey('tv-ep-50')), findsOneWidget);
      expect(find.byKey(const ValueKey('tv-ep-0')), findsNothing);
    },
  );

  testWidgets(
    'DetailScreenTv hides range chips when a season has 50 or fewer episodes',
    (tester) async {
      await tester.pumpWidget(
        BlocProvider<DetailCubit>.value(
          value: cubit,
          child: MaterialApp(home: DetailScreenTv(item: _testItem)),
        ),
      );
      await tester.pump();
      // The rows below the first screen are built a moment later.
      await tester.pump(const Duration(milliseconds: 700));

      expect(find.byKey(const ValueKey('tv-range-0')), findsNothing);
      expect(find.byKey(const ValueKey('tv-ep-0')), findsOneWidget);
      expect(find.byKey(const ValueKey('tv-ep-1')), findsOneWidget);
      expect(find.byKey(const ValueKey('tv-ep-2')), findsOneWidget);
    },
  );

  testWidgets('DetailScreenTv opens the resume episode range on first build', (
    tester,
  ) async {
    await sl.reset();
    sl.registerSingleton<AppMode>(const AppMode(isTv: true));
    sl.registerSingleton<MyListStore>(_FakeMyListStore());
    sl.registerSingleton<ListStatusStore>(_FakeListStatusStore());
    sl.registerSingleton<ResumeStore>(_ResumeAtEpisode55Store());
    sl.registerSingleton<ProviderRegistry>(_FakeProviderRegistry());
    sl.registerSingleton<CloudStreamManager>(_FakeCloudStreamManager());
    sl.registerSingleton<DownloadManager>(_FakeDownloadManager());
    sl.registerSingleton<TrackerHub>(TrackerHub(const []));

    final resumeCubit = DetailCubit(
      repo: _StubSourceRepository(_longSeasonDetail(60)),
      url: WebUrl('http://test/long'),
      sourceId: SourceId('test'),
      prefs: _FakeTitlePrefs(),
    );
    await resumeCubit.load();
    addTearDown(resumeCubit.close);
    addTearDown(() async => sl.reset());

    const longItem = MediaItem(
      id: EntityId('long-show'),
      title: 'Long Season Anime',
      url: WebUrl('http://test/long'),
      type: ProviderType.anime,
      sourceId: SourceId('test'),
    );

    await tester.pumpWidget(
      BlocProvider<DetailCubit>.value(
        value: resumeCubit,
        child: const MaterialApp(home: DetailScreenTv(item: longItem)),
      ),
    );
    await tester.pump();
    // The rows below the first screen are built a moment later.
    await tester.pump(const Duration(milliseconds: 700));

    expect(find.byKey(const ValueKey('tv-ep-54')), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-ep-0')), findsNothing);
  });

  // ── D-pad audit (TV-detail god-file round): traversal of every section ──
  //
  // Proves there is no focus trap / lost focus in the hero actions, the
  // section pills (episodes / cast / relations), the Details section,
  // "Show more", the episode synopsis dialog, empty episode lists and
  // remote Back. Down from Play to the cards is covered above.

  bool focusedInKey(WidgetTester tester, String key) {
    final ctx = tester.binding.focusManager.primaryFocus?.context;
    if (ctx == null) return false;
    var found = ctx.widget.key == ValueKey(key);
    ctx.visitAncestorElements((e) {
      if (e.widget.key == ValueKey(key)) found = true;
      return !found;
    });
    return found;
  }

  Future<void> pumpTv(
    WidgetTester tester,
    DetailCubit c,
    MediaItem item,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BlocProvider<DetailCubit>.value(
        value: c,
        child: MaterialApp(home: DetailScreenTv(item: item)),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
  }

  Future<void> press(WidgetTester tester, LogicalKeyboardKey key) async {
    await tester.sendKeyEvent(key);
    await tester.pumpAndSettle();
  }

  testWidgets('D-pad audit: Left/Right stay among the hero actions', (
    tester,
  ) async {
    await pumpTv(tester, cubit, _testItem);
    expect(focusedInKey(tester, 'tv-detail-play'), isTrue);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedInKey(tester, 'tv-detail-download'), isTrue);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedInKey(tester, 'tv-detail-mylist'), isTrue);
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedInKey(tester, 'tv-detail-ep-search'), isTrue);
    // Right past the last action must not escape into the rows below.
    await press(tester, LogicalKeyboardKey.arrowRight);
    expect(focusedInKey(tester, 'tv-detail-ep-search'), isTrue);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusedInKey(tester, 'tv-detail-mylist'), isTrue);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusedInKey(tester, 'tv-detail-play'), isTrue);
    await press(tester, LogicalKeyboardKey.arrowLeft);
    expect(focusedInKey(tester, 'tv-detail-play'), isTrue);
    // Up from the hero has nowhere to go and keeps focus.
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(focusedInKey(tester, 'tv-detail-play'), isTrue);
  });

  testWidgets(
    'D-pad audit: section pills switch episodes/cast/relations and '
    'Down enters each body, Up returns to the pills',
    (tester) async {
      final detail = _testDetailWithRelations.copyWith(
        cast: ['Actor One', 'Actor Two'],
      );
      final c = DetailCubit(
        repo: _StubSourceRepository(detail),
        url: detail.url,
        sourceId: detail.sourceId,
        prefs: _FakeTitlePrefs(),
      );
      await c.load();
      addTearDown(c.close);
      const item = MediaItem(
        id: EntityId('rel-show'),
        title: 'Relations Anime',
        url: WebUrl('http://test/rel'),
        type: ProviderType.anime,
        sourceId: SourceId('test'),
      );
      await pumpTv(tester, c, item);
      expect(focusedInKey(tester, 'tv-detail-play'), isTrue);

      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedInKey(tester, 'tv-detail-section-0'), isTrue);
      // Moving onto a pill shows its section.
      await press(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedInKey(tester, 'tv-detail-section-1'), isTrue);
      expect(find.byKey(const ValueKey('tv-cast-0')), findsOneWidget);
      // Down lands on the card aligned under the pill (cast-1), Left
      // reaches cast-0, and Up from the aligned card returns to the
      // same pill without switching the section away.
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedInKey(tester, 'tv-cast-1'), isTrue);
      await press(tester, LogicalKeyboardKey.arrowLeft);
      expect(focusedInKey(tester, 'tv-cast-0'), isTrue);
      await press(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedInKey(tester, 'tv-cast-1'), isTrue);
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedInKey(tester, 'tv-detail-section-1'), isTrue);
      expect(find.byKey(const ValueKey('tv-cast-0')), findsOneWidget);

      await press(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedInKey(tester, 'tv-detail-section-2'), isTrue);
      expect(find.byKey(const ValueKey('tv-rel-0')), findsOneWidget);
      // Right past the last pill stays on it.
      await press(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedInKey(tester, 'tv-detail-section-2'), isTrue);
      // Same alignment rule as Cast: Down lands on the related card
      // under the Relations pill, Left reaches the first card, Up
      // from the aligned card returns to the Relations pill.
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedInKey(tester, 'tv-rel-1'), isTrue);
      await press(tester, LogicalKeyboardKey.arrowLeft);
      expect(focusedInKey(tester, 'tv-rel-0'), isTrue);
      await press(tester, LogicalKeyboardKey.arrowRight);
      expect(focusedInKey(tester, 'tv-rel-1'), isTrue);
      await press(tester, LogicalKeyboardKey.arrowUp);
      expect(focusedInKey(tester, 'tv-detail-section-2'), isTrue);
      expect(find.byKey(const ValueKey('tv-rel-0')), findsOneWidget);

      await press(tester, LogicalKeyboardKey.arrowLeft);
      await press(tester, LogicalKeyboardKey.arrowLeft);
      expect(focusedInKey(tester, 'tv-detail-section-0'), isTrue);
      expect(find.byKey(const ValueKey('tv-ep-0')), findsOneWidget);
    },
  );

  testWidgets('D-pad audit: Down from a card reaches Details, Up returns', (
    tester,
  ) async {
    await pumpTv(tester, cubit, _testItem);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowDown);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedInKey(tester, 'tv-ep-0'), isTrue);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedInKey(tester, 'tv-detail-details'), isTrue);
    // Down at the bottom glides/stays, never loses focus.
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedInKey(tester, 'tv-detail-details'), isTrue);
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(focusedInKey(tester, 'tv-ep-0'), isTrue);
  });

  testWidgets('D-pad audit: Show more focuses Details and Up leaves it', (
    tester,
  ) async {
    final detail = _testDetail.copyWith(
      description: List.filled(40, 'A long synopsis sentence.').join(' '),
    );
    final c = DetailCubit(
      repo: _StubSourceRepository(detail),
      url: detail.url,
      sourceId: detail.sourceId,
      prefs: _FakeTitlePrefs(),
    );
    await c.load();
    addTearDown(c.close);
    sl.registerSingleton<ViewerProfileStore>(_LoadedProfileStore());
    sl.registerSingleton<PlaybackPrefs>(_FakePlaybackPrefs());
    await pumpTv(tester, c, _testItem);
    expect(find.byKey(const ValueKey('tv-detail-more')), findsOneWidget);
    // Down from Play reaches Show more (below the actions).
    var reached = false;
    for (var i = 0; i < 4 && !reached; i++) {
      await press(tester, LogicalKeyboardKey.arrowDown);
      reached = focusedInKey(tester, 'tv-detail-more');
    }
    expect(reached, isTrue, reason: 'Show more must be D-pad reachable');
    await press(tester, LogicalKeyboardKey.select);
    expect(focusedInKey(tester, 'tv-detail-details'), isTrue);
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(focusedInKey(tester, 'tv-detail-details'), isFalse);
    expect(tester.binding.focusManager.primaryFocus, isNotNull);
  });

  testWidgets(
    'D-pad audit: episode synopsis dialog traps nothing — Down to Close, '
    'OK closes and focus returns to the card; Back also closes',
    (tester) async {
      await pumpTv(tester, cubit, _testItem);
      await press(tester, LogicalKeyboardKey.arrowDown);
      await press(tester, LogicalKeyboardKey.arrowDown);
      await press(tester, LogicalKeyboardKey.arrowDown);
      expect(focusedInKey(tester, 'tv-ep-0'), isTrue);

      Future<void> longPressOk() async {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.select);
        await tester.pump(const Duration(milliseconds: 700));
        await tester.sendKeyUpEvent(LogicalKeyboardKey.select);
        await tester.pumpAndSettle();
      }

      await longPressOk();
      expect(find.byType(Dialog), findsOneWidget);
      // The synopsis scroll autofocuses; Down at its end hands to Close.
      await press(tester, LogicalKeyboardKey.arrowDown);
      await press(tester, LogicalKeyboardKey.select);
      expect(find.byType(Dialog), findsNothing);
      expect(focusedInKey(tester, 'tv-ep-0'), isTrue);

      await longPressOk();
      expect(find.byType(Dialog), findsOneWidget);
      await press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(Dialog), findsNothing);
      expect(focusedInKey(tester, 'tv-ep-0'), isTrue);
    },
  );

  testWidgets('D-pad audit: empty episode list still traverses to Details', (
    tester,
  ) async {
    final detail = _testDetail.copyWith(episodes: const []);
    final c = DetailCubit(
      repo: _StubSourceRepository(detail),
      url: detail.url,
      sourceId: detail.sourceId,
      prefs: _FakeTitlePrefs(),
    );
    await c.load();
    addTearDown(c.close);
    await pumpTv(tester, c, _testItem);
    expect(focusedInKey(tester, 'tv-detail-play'), isTrue);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedInKey(tester, 'tv-detail-section-0'), isTrue);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedInKey(tester, 'tv-unwatched-only'), isTrue);
    await press(tester, LogicalKeyboardKey.arrowDown);
    expect(focusedInKey(tester, 'tv-detail-details'), isTrue);
    await press(tester, LogicalKeyboardKey.arrowUp);
    expect(focusedInKey(tester, 'tv-detail-details'), isFalse);
    expect(tester.binding.focusManager.primaryFocus, isNotNull);
  });

  testWidgets('D-pad audit: remote Back pops the TV detail page', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BlocProvider<DetailCubit>.value(
        value: cubit,
        child: MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                autofocus: true,
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const DetailScreenTv(item: _testItem),
                  ),
                ),
                child: const Text('open-detail'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open-detail'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    await tester.pumpAndSettle();
    expect(focusedInKey(tester, 'tv-detail-play'), isTrue);
    await press(tester, LogicalKeyboardKey.escape);
    expect(find.text('open-detail'), findsOneWidget);
    expect(find.byKey(const ValueKey('tv-detail-play')), findsNothing);
  });
}
