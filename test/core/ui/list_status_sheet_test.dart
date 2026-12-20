// Task 12 fix round 1, Finding 1: ListStatusSheet is the one long-form
// `.label` consumer, so it's the one place labelFor() needed wiring.
//
// Final whole-branch review, Findings 1+4: `reading` now comes from the
// ITEM's type (not the global ContentModeCubit) — the one source of truth
// also drives the tracker `kind:` passed to hub.setStatus/removeFromList in
// _syncToTrackers. These tests cover both: the label follows `item.type`,
// and a manga/anime item forwards the matching MediaKind to the tracker hub.

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/supabase/auth_user.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/features/home/list_status_sheet.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Minimal in-memory [MyListStore] stand-in — no Hive box needed.
class _FakeMyListStore implements MyListStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  bool _inList = false;
  int addCalls = 0;

  @override
  bool contains(MediaItem m) => _inList;

  @override
  Future<void> add(MediaItem m) async {
    addCalls++;
    _inList = true;
  }

  @override
  Future<void> remove(MediaItem m) async => _inList = false;

  @override
  Future<void> pushStatus(MediaItem m) async {}

  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
}

/// Minimal in-memory [ListStatusStore] stand-in — no Hive box needed.
class _FakeListStatusStore implements ListStatusStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  WatchStatus? _status;

  @override
  WatchStatus? statusOf(MediaItem m) => _status;

  @override
  Future<void> setStatus(MediaItem m, WatchStatus status) async =>
      _status = status;

  @override
  Future<void> remove(MediaItem m) async => _status = null;

  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
}

class _TestAuthCubit extends Cubit<AuthState> implements AuthCubit {
  _TestAuthCubit({required bool signedIn})
    : super(
        signedIn
            ? const AuthState(
                status: AuthStatus.authenticated,
                user: AuthUser(
                  id: EntityId('test-user'),
                  name: 'Test user',
                  email: 'test@example.com',
                ),
              )
            : const AuthState(status: AuthStatus.unauthenticated),
      );

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records the [MediaKind] of every setStatus/removeFromList call. Mirrors
/// media_kind_test.dart's `_FakeTracker`.
class _FakeTracker extends ChangeNotifier implements Tracker {
  @override
  bool get supportsReading => true;

  MediaKind? lastSetStatusKind;
  MediaKind? lastRemoveKind;
  MalId? lastRemoveMalId;

  @override
  String get displayName => 'Fake';
  @override
  bool get isConnected => true;
  @override
  String? get viewerName => 'someone';
  @override
  ImageUrl? get viewerAvatar => null;
  @override
  bool get autoSync => true;
  @override
  set autoSync(bool value) {}

  @override
  Future<bool> connect() async => true;
  @override
  Future<void> disconnect() async {}

  @override
  Future<void> markWatching({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    MediaKind kind = MediaKind.anime,
  }) async {}

  @override
  Future<void> scrobble({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required int episode,
    int? season,
    int? seasonEpisode,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  }) async {}

  @override
  Future<void> setStatus({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    required WatchStatus status,
    MediaKind kind = MediaKind.anime,
  }) async {
    lastSetStatusKind = kind;
  }

  @override
  Future<void> removeFromList({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
  }) async {
    lastRemoveKind = kind;
    lastRemoveMalId = malId;
  }

  @override
  Future<List<TrackerListItem>> fetchList() async => const [];

  @override
  Future<TrackerEntry?> fetchEntry({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    MediaKind kind = MediaKind.anime,
    bool novel = false,
  }) async => null;

  @override
  Future<void> updateEntry({
    MalId? malId,
    String? title,
    TmdbId? tmdbId,
    bool tmdbIsTv = false,
    ImdbId? imdbId,
    EntityId? pinnedId,
    WatchStatus? status,
    double? score,
    int? progress,
    bool? isPrivate,
    MediaKind kind = MediaKind.anime,
  }) async {}

  @override
  Future<List<TrackerSearchResult>> searchEntries(
    String query, {
    MediaKind kind = MediaKind.anime,
  }) async => const [];

  @override
  Map<String, dynamic>? exportSession() => null;
  @override
  Future<void> importSession(Map<String, dynamic> session) async {}
}

const _animeItem = MediaItem(
  id: EntityId('a1'),
  title: 'Anime Item',
  url: WebUrl('http://test/a1'),
  type: ProviderType.anime,
  sourceId: SourceId('test'),
  malId: MalId(1),
);

const _mangaItem = MediaItem(
  id: EntityId('m1'),
  title: 'Manga Item',
  url: WebUrl('http://test/m1'),
  type: ProviderType.manga,
  sourceId: SourceId('test'),
  malId: MalId(2),
);

void main() {
  setUp(() async {
    await sl.reset();
    sl.registerSingleton<MyListStore>(_FakeMyListStore());
    sl.registerSingleton<ListStatusStore>(_FakeListStatusStore());
  });

  tearDown(() async {
    await sl.reset();
  });

  Future<void> pumpSheet(
    WidgetTester tester,
    MediaItem item, {
    bool signedIn = true,
  }) async {
    // The default 800x600 test viewport is too short for the real
    // showModalBottomSheet flow (unlike pumping ListStatusSheet directly
    // into a Scaffold body, which had the full height) — widen it so the
    // sheet's five rows don't overflow.
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final auth = _TestAuthCubit(signedIn: signedIn);
    addTearDown(auth.close);

    await tester.pumpWidget(
      BlocProvider<AuthCubit>.value(
        value: auth,
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showListStatusSheet(context, item: item),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'opening the sheet heals evidence, but not in incognito',
    (tester) async {
      sl.registerSingleton<TrackerHub>(TrackerHub([]));
      final store = sl<MyListStore>() as _FakeMyListStore;
      await store.add(_animeItem);
      store.addCalls = 0;
      const enriched = MediaItem(
        id: EntityId('a1'),
        title: 'Anime Item',
        url: WebUrl('http://test/a1'),
        type: ProviderType.anime,
        sourceId: SourceId('test'),
        malId: MalId(1),
        releaseYear: 2020,
        isAdult: true,
      );

      // Incognito: merely opening writes nothing.
      IncognitoMode.notifier.value = true;
      addTearDown(() => IncognitoMode.notifier.value = false);
      await pumpSheet(tester, enriched);
      expect(store.addCalls, 0);
      // An explicit pick is the user's own action and still adds.
      await tester.tap(find.text('Watching'));
      await tester.pumpAndSettle();
      expect(store.addCalls, greaterThan(0));

      // Out of incognito, opening heals before any pick.
      IncognitoMode.notifier.value = false;
      store.addCalls = 0;
      await pumpSheet(tester, enriched);
      expect(store.addCalls, 1);
    },
  );

  testWidgets(
    'signed-out users can update a tracker without adding to My List',
    (tester) async {
      final fake = _FakeTracker();
      sl.registerSingleton<TrackerHub>(TrackerHub([fake]));

      await pumpSheet(tester, _animeItem, signedIn: false);
      expect(find.byType(ListStatusSheet), findsOneWidget);
      await tester.tap(find.text('Watching'));
      await tester.pumpAndSettle();

      expect(fake.lastSetStatusKind, MediaKind.anime);
      expect(
        (sl<MyListStore>() as _FakeMyListStore).contains(_animeItem),
        isFalse,
      );
    },
  );

  testWidgets('signed-out users can still remove an existing local item', (
    tester,
  ) async {
    final store = sl<MyListStore>() as _FakeMyListStore;
    sl.registerSingleton<TrackerHub>(TrackerHub([]));
    await store.add(_animeItem);

    await pumpSheet(tester, _animeItem, signedIn: false);
    await tester.tap(find.text('Remove from list'));
    await tester.pumpAndSettle();

    expect(store.contains(_animeItem), isFalse);
  });

  testWidgets(
    'anime item keeps the unchanged long labels (Watching / Plan to Watch)',
    (tester) async {
      await pumpSheet(tester, _animeItem);

      expect(find.text('Watching'), findsOneWidget);
      expect(find.text('Plan to Watch'), findsOneWidget);
      expect(find.text('Reading'), findsNothing);
      expect(find.text('Plan to Read'), findsNothing);
    },
  );

  testWidgets('a manga item shows Reading / Plan to Read instead', (
    tester,
  ) async {
    await pumpSheet(tester, _mangaItem);

    expect(find.text('Reading'), findsOneWidget);
    expect(find.text('Plan to Read'), findsOneWidget);
    expect(find.text('Watching'), findsNothing);
    expect(find.text('Plan to Watch'), findsNothing);
  });

  testWidgets('Completed/Paused/Dropped are unchanged for a manga item', (
    tester,
  ) async {
    await pumpSheet(tester, _mangaItem);

    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Paused'), findsOneWidget);
    expect(find.text('Dropped'), findsOneWidget);
  });

  // ── Findings 1+4: tracker kind forwarding ─────────────────────────────

  testWidgets(
    'setting a status on a manga item forwards kind: manga to the tracker '
    'hub, not the default anime',
    (tester) async {
      final fake = _FakeTracker();
      sl.registerSingleton<TrackerHub>(TrackerHub([fake]));

      await pumpSheet(tester, _mangaItem);
      await tester.tap(find.text('Reading'));
      await tester.pumpAndSettle();

      expect(fake.lastSetStatusKind, MediaKind.manga);
    },
  );

  testWidgets('setting a status on an anime item forwards kind: anime', (
    tester,
  ) async {
    final fake = _FakeTracker();
    sl.registerSingleton<TrackerHub>(TrackerHub([fake]));

    await pumpSheet(tester, _animeItem);
    await tester.tap(find.text('Watching'));
    await tester.pumpAndSettle();

    expect(fake.lastSetStatusKind, MediaKind.anime);
  });

  testWidgets('removing a manga item from the list forwards kind: manga to '
      'removeFromList — the exact write this fix stops from landing on the '
      'wrong (anime) list', (tester) async {
    final fake = _FakeTracker();
    sl.registerSingleton<TrackerHub>(TrackerHub([fake]));

    // First add it, so "Remove from list" is offered.
    await pumpSheet(tester, _mangaItem);
    await tester.tap(find.text('Reading'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove from list'));
    await tester.pumpAndSettle();

    expect(fake.lastRemoveKind, MediaKind.manga);
  });

  testWidgets(
    'removing a zm title without malId still sends the parsed MAL id — '
    'Simkl cannot remove by title',
    (tester) async {
      final fake = _FakeTracker();
      sl.registerSingleton<TrackerHub>(TrackerHub([fake]));
      const zm = MediaItem(
        id: EntityId('mal:21'),
        title: 'One Piece',
        url: WebUrl('zm://anime/mal:21'),
        type: ProviderType.anime,
        sourceId: SourceId('zm'),
      );
      await sl<MyListStore>().add(zm);

      await pumpSheet(tester, zm);
      await tester.tap(find.text('Remove from list'));
      await tester.pumpAndSettle();

      expect(fake.lastRemoveMalId, 21);
      expect(fake.lastRemoveKind, MediaKind.anime);
    },
  );

  testWidgets(
    'does not overflow on a 720p landscape TV with every row present',
    (tester) async {
      sl.registerSingleton<AppMode>(const AppMode(isTv: true));
      await sl<MyListStore>().add(_animeItem);

      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);
      final auth = _TestAuthCubit(signedIn: true);
      addTearDown(auth.close);

      await tester.pumpWidget(
        BlocProvider<AuthCubit>.value(
          value: auth,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (context) => ElevatedButton(
                  onPressed: () =>
                      showListStatusSheet(context, item: _animeItem),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      expect(find.text('Add to your list'), findsOneWidget);
      expect(find.text('Remove from list'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
