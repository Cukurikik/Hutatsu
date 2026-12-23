import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/mode/content_mode_cubit.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/series_groups.dart';
import 'package:hutatsu/core/stremio/stremio_library_badge.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/tv/tv_focusable.dart';
import 'package:hutatsu/core/tv/tv_shell_tab_scope.dart';
import 'package:hutatsu/core/ui/tracker_badge.dart';
import 'package:hutatsu/features/home/cubit/my_list_cubit.dart';
import 'package:hutatsu/features/home/cubit/tracker_list_cubit.dart';
import 'package:hutatsu/features/home/my_list_screen_tv.dart';
import 'package:hutatsu/features/home/my_list_tv_panel.dart';
import 'package:hutatsu/core/ui/tv_glass_pill.dart';
import 'package:hutatsu/core/ui/tv_poster_tile.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// ── Minimal fakes ─────────────────────────────────────────────────────────────

/// Stub [MyListStore]: returns a fixed list of [MediaItem]s with no Hive or
/// Appwrite dependency. Only [all] and [revision] are called by [MyListCubit].
class _FakeMyListStore implements MyListStore {
  _FakeMyListStore(this._items) : revision = ValueNotifier<int>(0);

  final List<MediaItem> _items;

  @override
  final ValueNotifier<int> revision;

  @override
  List<MediaItem> all() => List<MediaItem>.from(_items);

  @override
  bool contains(MediaItem m) => _items.any((i) => i.id == m.id);

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Stub [ListStatusStore]: returns null status for every item (no Hive needed).
/// Only [statusOf] and [revision] are called by [MyListCubit].
class _FakeListStatusStore implements ListStatusStore {
  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  @override
  WatchStatus? statusOf(MediaItem m) => null;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// No groups: every entry passes through [MyListCubit] unchanged — this
/// screen's tests don't exercise series grouping.
class _FakeSeriesGroupStore implements SeriesGroupStore {
  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  @override
  List<SeriesGroup> all() => const [];

  @override
  SeriesGroup? groupOf(String key) => null;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeContentModeCubit extends Cubit<ContentMode>
    implements ContentModeCubit {
  _FakeContentModeCubit(super.initial);
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Connected (or not) tracker stub for the TV source chips + fetch path.
class _FakeTracker extends ChangeNotifier implements Tracker {
  _FakeTracker({
    required this.name,
    this.connected = false,
    this.list = const [],
  });

  final String name;
  final bool connected;
  final List<TrackerListItem> list;

  @override
  final bool supportsReading = true;

  @override
  String get displayName => name;

  @override
  bool get isConnected => connected;

  @override
  String? get viewerName => connected ? 'viewer' : null;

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
  Future<List<TrackerListItem>> fetchList() async => list;

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

/// Lets tests emit an arbitrary [TrackerListState] without going through fetch.
class _SeededTrackerListCubit extends TrackerListCubit {
  void seed(TrackerListState state) => emit(state);
}

// ── Helpers ───────────────────────────────────────────────────────────────────

MyListCubit _makeCubit(List<MediaItem> items) => MyListCubit(
  _FakeMyListStore(items),
  _FakeListStatusStore(),
  _FakeSeriesGroupStore(),
);

/// [title] on a poster in the grid, not in the backdrop's info block.
Finder _inGrid(String title) =>
    find.descendant(of: find.byType(GridView), matching: find.text(title));

/// The focus wrapper of the first poster in the grid.
TvFocusable _firstPoster(WidgetTester tester) => tester.widget<TvFocusable>(
  find
      .descendant(
        of: find.byType(TvPosterTile),
        matching: find.byType(TvFocusable),
      )
      .first,
);

Widget _pumpTree({
  required MyListCubit myList,
  required TrackerListCubit trackerList,
  List<NavigatorObserver> navigatorObservers = const [],
}) {
  return MultiBlocProvider(
    providers: [
      BlocProvider<MyListCubit>.value(value: myList),
      BlocProvider<TrackerListCubit>.value(value: trackerList),
    ],
    child: MaterialApp(onGenerateRoute: AppRoutes.onGenerateRoute,
      navigatorObservers: navigatorObservers,
      home: const MyListScreenTv(),
    ),
  );
}

class _RecordingNavigatorObserver extends NavigatorObserver {
  final List<Route<dynamic>> pushed = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route);
  }
}

Future<void> _registerHub(List<Tracker> trackers) async {
  if (sl.isRegistered<TrackerHub>()) await sl.unregister<TrackerHub>();
  if (sl.isRegistered<ContentModeCubit>()) {
    await sl.unregister<ContentModeCubit>();
  }
  sl.registerSingleton<TrackerHub>(TrackerHub(trackers));
  sl.registerSingleton<ContentModeCubit>(
    _FakeContentModeCubit(ContentMode.anime),
  );
}

// ── Tests ─────────────────────────────────────────────────────────────────────

void main() {
  const item1 = MediaItem(
    id: EntityId('1'),
    title: 'Attack on Titan',
    url: WebUrl('/aot'),
    type: ProviderType.anime,
    sourceId: SourceId('test'),
  );
  const item2 = MediaItem(
    id: EntityId('2'),
    title: 'Demon Slayer',
    url: WebUrl('/ds'),
    type: ProviderType.anime,
    sourceId: SourceId('test'),
  );
  const trackerItem = MediaItem(
    id: EntityId('al-99'),
    title: 'Jujutsu Kaisen',
    url: WebUrl(''),
    type: ProviderType.anime,
    sourceId: SourceId(''),
    anilistId: AnilistId(99),
  );

  setUp(() async {
    await sl.reset();
  });

  tearDown(() async {
    await sl.reset();
  });

  testWidgets('only saved Stremio titles show the source icon', (tester) async {
    await _registerHub([]);
    final cubit = _makeCubit([
      item1,
      const MediaItem(
        id: EntityId('movie:tt123'),
        title: 'Stremio movie',
        url: WebUrl('stremio://ref'),
        type: ProviderType.movie,
        sourceId: SourceId('stremio'),
      ),
    ]);
    final tracker = TrackerListCubit();
    addTearDown(cubit.close);
    addTearDown(tracker.close);

    await tester.pumpWidget(_pumpTree(myList: cubit, trackerList: tracker));
    await tester.pumpAndSettle();

    expect(find.byType(StremioLibraryBadge), findsOneWidget);
    expect(_inGrid(item1.title), findsOneWidget);
    expect(_inGrid('Stremio movie'), findsOneWidget);
  });

  testWidgets(
    'MyListScreenTv renders poster cards and first card has autofocus',
    (tester) async {
      // No connected trackers → chip row hidden → first poster autofocuses.
      await _registerHub([_FakeTracker(name: 'AniList', connected: false)]);

      final cubit = _makeCubit([item1, item2]);
      final tlCubit = TrackerListCubit();
      addTearDown(cubit.close);
      addTearDown(tlCubit.close);

      await tester.pumpWidget(_pumpTree(myList: cubit, trackerList: tlCubit));
      await tester.pumpAndSettle();

      expect(_inGrid('Attack on Titan'), findsOneWidget);
      expect(_inGrid('Demon Slayer'), findsOneWidget);
      // The backdrop's info block shows one title (the first poster), and
      // no remote hints are drawn.
      Finder inInfo(String text) => find.descendant(
        of: find.byType(MyListTvStageInfo),
        matching: find.text(text),
      );
      expect(
        inInfo('Attack on Titan').evaluate().length +
            inInfo('Demon Slayer').evaluate().length,
        1,
      );
      expect(find.text('Open show'), findsNothing);
      // No tracker chips when nothing is connected.
      expect(find.text('AniList'), findsNothing);
      expect(find.text('All'), findsOneWidget);

      final focusables = tester
          .widgetList<TvFocusable>(find.byType(TvFocusable))
          .toList();
      expect(focusables.length, greaterThanOrEqualTo(2));
      // The first poster takes focus; the chips do not.
      expect(focusables.first.autofocus, isFalse);
      expect(_firstPoster(tester).autofocus, isTrue);
      expect(focusables.any((f) => f.onLongPress != null), isTrue);
    },
  );

  testWidgets('MyListScreenTv shows empty state when cubit emits no entries', (
    tester,
  ) async {
    await _registerHub(const []);

    final cubit = _makeCubit([]);
    final tlCubit = TrackerListCubit();
    addTearDown(cubit.close);
    addTearDown(tlCubit.close);

    await tester.pumpWidget(_pumpTree(myList: cubit, trackerList: tlCubit));
    await tester.pumpAndSettle();

    expect(find.text('Titles you add appear here'), findsOneWidget);
    expect(find.byType(TvFocusable), findsNothing);
  });

  testWidgets(
    'connected tracker shows a source chip; selecting it shows tracker titles',
    (tester) async {
      final anilist = _FakeTracker(
        name: 'AniList',
        connected: true,
        list: [
          const TrackerListItem(
            item: trackerItem,
            status: WatchStatus.watching,
          ),
        ],
      );
      await _registerHub([anilist]);

      final cubit = _makeCubit([item1]);
      final tlCubit = TrackerListCubit();
      addTearDown(cubit.close);
      addTearDown(tlCubit.close);

      await tester.pumpWidget(_pumpTree(myList: cubit, trackerList: tlCubit));
      await tester.pumpAndSettle();

      // Chips for My List + AniList; local title still showing.
      expect(find.text('My List'), findsWidgets);
      expect(find.text('AniList'), findsOneWidget);
      expect(_inGrid('Attack on Titan'), findsOneWidget);
      expect(find.text('Jujutsu Kaisen'), findsNothing);

      // The first poster takes focus, not the My List chip.
      final focusables = tester
          .widgetList<TvFocusable>(find.byType(TvFocusable))
          .toList();
      // The first poster takes focus; the chips do not.
      expect(focusables.first.autofocus, isFalse);
      expect(_firstPoster(tester).autofocus, isTrue);

      await tester.tap(find.text('AniList'));
      await tester.pumpAndSettle();

      expect(_inGrid('Jujutsu Kaisen'), findsOneWidget);
      expect(find.text('Attack on Titan'), findsNothing);
    },
  );

  testWidgets('private tracker entries show a lock badge', (tester) async {
    final anilist = _FakeTracker(name: 'AniList', connected: true);
    await _registerHub([anilist]);
    final cubit = _makeCubit([]);
    final tlCubit = _SeededTrackerListCubit()
      ..seed(
        TrackerListReady(
          tracker: anilist,
          entries: [
            const MyListEntry(
              trackerItem,
              WatchStatus.planning,
              isPrivate: true,
            ),
          ],
        ),
      );
    addTearDown(cubit.close);
    addTearDown(tlCubit.close);
    await tester.pumpWidget(_pumpTree(myList: cubit, trackerList: tlCubit));
    await tester.pumpAndSettle();
    expect(find.byType(PrivateTrackerBadge), findsOneWidget);
  });

  testWidgets('Shuffle on a tracker list opens its title details', (
    tester,
  ) async {
    final anilist = _FakeTracker(name: 'AniList', connected: true);
    await _registerHub([anilist]);

    final cubit = _makeCubit([item1]);
    final tlCubit = _SeededTrackerListCubit()
      ..seed(
        TrackerListReady(
          tracker: anilist,
          entries: [const MyListEntry(trackerItem, WatchStatus.planning)],
        ),
      );
    final observer = _RecordingNavigatorObserver();
    addTearDown(cubit.close);
    addTearDown(tlCubit.close);

    await tester.pumpWidget(
      _pumpTree(
        myList: cubit,
        trackerList: tlCubit,
        navigatorObservers: [observer],
      ),
    );
    await tester.pumpAndSettle();

    expect(_inGrid('Jujutsu Kaisen'), findsOneWidget);
    final before = observer.pushed.length;
    await tester.tap(find.text('Shuffle'));

    expect(observer.pushed.length, before + 1);
    expect(observer.pushed.last, isA<PageRouteBuilder<void>>());
  });

  testWidgets('tracker loading state shows a progress indicator', (
    tester,
  ) async {
    final anilist = _FakeTracker(name: 'AniList', connected: true);
    await _registerHub([anilist]);

    final cubit = _makeCubit([item1]);
    final tlCubit = _SeededTrackerListCubit()
      ..seed(
        TrackerListLoading(tracker: anilist),
      );
    addTearDown(cubit.close);
    addTearDown(tlCubit.close);

    await tester.pumpWidget(_pumpTree(myList: cubit, trackerList: tlCubit));
    // One frame only — pumpAndSettle never completes on an indeterminate
    // CircularProgressIndicator.
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('tracker empty and error states show dedicated copy', (
    tester,
  ) async {
    final anilist = _FakeTracker(name: 'AniList', connected: true);
    await _registerHub([anilist]);

    final cubit = _makeCubit([item1]);
    final tlCubit = _SeededTrackerListCubit()
      ..seed(
        TrackerListReady(
          tracker: anilist,
          entries: const [],
        ),
      );
    addTearDown(cubit.close);
    addTearDown(tlCubit.close);

    await tester.pumpWidget(_pumpTree(myList: cubit, trackerList: tlCubit));
    await tester.pumpAndSettle();
    expect(find.text('No titles in this list'), findsOneWidget);

    tlCubit.seed(
      TrackerListError(tracker: anilist),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Couldn’t load — try again from Settings'),
      findsOneWidget,
    );
  });

  testWidgets('MAL chip uses short label', (tester) async {
    await _registerHub([_FakeTracker(name: 'MyAnimeList', connected: true)]);

    final cubit = _makeCubit([item1]);
    final tlCubit = TrackerListCubit();
    addTearDown(cubit.close);
    addTearDown(tlCubit.close);

    await tester.pumpWidget(_pumpTree(myList: cubit, trackerList: tlCubit));
    await tester.pumpAndSettle();

    expect(find.text('MAL'), findsOneWidget);
    expect(find.text('MyAnimeList'), findsNothing);
  });

  testWidgets('AniList chips filter by status and sort highest score first', (
    tester,
  ) async {
    const low = MediaItem(
      id: EntityId('low'),
      title: 'Low Score',
      url: WebUrl('/low'),
      type: ProviderType.anime,
      sourceId: SourceId('test'),
    );
    const high = MediaItem(
      id: EntityId('high'),
      title: 'High Score',
      url: WebUrl('/high'),
      type: ProviderType.anime,
      sourceId: SourceId('test'),
    );
    final anilist = _FakeTracker(
      name: 'AniList',
      connected: true,
      list: [
        const TrackerListItem(
          item: low,
          status: WatchStatus.watching,
          score: 4,
        ),
        const TrackerListItem(
          item: high,
          status: WatchStatus.completed,
          score: 9,
        ),
      ],
    );
    await _registerHub([anilist]);

    final cubit = _makeCubit([]);
    final tlCubit = TrackerListCubit();
    addTearDown(cubit.close);
    addTearDown(tlCubit.close);

    await tester.pumpWidget(_pumpTree(myList: cubit, trackerList: tlCubit));
    await tester.pumpAndSettle();
    await tester.tap(find.text('AniList'));
    await tester.pumpAndSettle();

    expect(find.widgetWithText(TvGlassPill, 'Watching'), findsOneWidget);
    expect(find.widgetWithText(TvGlassPill, 'Completed'), findsOneWidget);
    expect(find.text('Score · High → Low'), findsOneWidget);

    // Score desc: completed (9) before watching (4).
    final titles = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data)
        .whereType<String>()
        .toList();
    expect(titles.indexOf('High Score'), lessThan(titles.indexOf('Low Score')));

    await tester.tap(find.widgetWithText(TvGlassPill, 'Completed'));
    await tester.pumpAndSettle();
    expect(_inGrid('High Score'), findsOneWidget);
    expect(find.text('Low Score'), findsNothing);
  });
  // RB4 siklus57 (jarum review56 #2): opening My List
  // queues a post-frame focus steal to the first
  // poster. If the shell switches away again after
  // that frame was built but before the post-frame
  // queue drains (dock double-move), the steal must
  // not land on the hidden page: focus stays where
  // the shell put it. Normal opening still lands on
  // the first poster.
  testWidgets('tab flip after build does not steal focus to hidden poster',
      (tester) async {
    await _registerHub([]);
    final cubit = _makeCubit([item1, item2]);
    final tlCubit = TrackerListCubit();
    addTearDown(cubit.close);
    addTearDown(tlCubit.close);
    final dock = FocusNode(debugLabel: 'dock');
    addTearDown(dock.dispose);
    var tab = TvShellTab.home;
    late StateSetter setTab;
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<MyListCubit>.value(value: cubit),
          BlocProvider<TrackerListCubit>.value(value: tlCubit),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setTab = setState;
                return Column(
                  children: [
                    Focus(focusNode: dock, child: const Text('dock')),
                    Expanded(
                      child: TvShellTabScope(
                        activeIndex: tab,
                        child: const MyListScreenTv(),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    dock.requestFocus();
    await tester.pump();
    expect(dock.hasFocus, isTrue);
    // Shell flips to My List, then away again after the
    // frame is built, before post-frame callbacks drain.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      setTab(() => tab = TvShellTab.home);
    });
    setTab(() => tab = TvShellTab.myList);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(dock.hasFocus, isTrue,
        reason: 'hidden My List poster must not steal focus');
    // Normal opening still lands on the first poster.
    setTab(() => tab = TvShellTab.myList);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(dock.hasFocus, isFalse,
        reason: 'opening My List lands focus on the page');
    final primary = FocusManager.instance.primaryFocus;
    expect(primary, isNotNull);
    var inGrid = false;
    primary!.context?.visitAncestorElements((e) {
      if (e.widget is GridView) inGrid = true;
      return !inGrid;
    });
    expect(inGrid, isTrue, reason: 'focus is on a poster in the grid');
  });
  // RB4 siklus58 (jarum review57 #4): the deferred
  // one-frame steal must not fight a route pushed or a
  // manual focus move inside the deferred frame, must
  // still land after flip away-and-back, and must be a
  // no-op on an empty list.
  Future<
      ({
        FocusNode dock,
        FocusNode rail,
        void Function(int) setTab,
        MyListCubit cubit
      })> pumpShell(
    WidgetTester tester, {
    required List<MediaItem> items,
    GlobalKey<NavigatorState>? navigatorKey,
  }) async {
    await _registerHub([]);
    final cubit = _makeCubit(items);
    final tlCubit = TrackerListCubit();
    addTearDown(cubit.close);
    addTearDown(tlCubit.close);
    final dock = FocusNode(debugLabel: 'dock');
    addTearDown(dock.dispose);
    final rail = FocusNode(debugLabel: 'rail');
    addTearDown(rail.dispose);
    var tab = TvShellTab.home;
    late StateSetter setTabState;
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<MyListCubit>.value(value: cubit),
          BlocProvider<TrackerListCubit>.value(value: tlCubit),
        ],
        child: MaterialApp(
          navigatorKey: navigatorKey,
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setTabState = setState;
                return Column(
                  children: [
                    Focus(focusNode: dock, child: const Text('dock')),
                    Focus(focusNode: rail, child: const Text('rail')),
                    Expanded(
                      child: TvShellTabScope(
                        activeIndex: tab,
                        child: const MyListScreenTv(),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    dock.requestFocus();
    await tester.pump();
    expect(dock.hasFocus, isTrue);
    return (
      dock: dock,
      rail: rail,
      setTab: (int t) => setTabState(() => tab = t),
      cubit: cubit,
    );
  }

  testWidgets('route pushed in deferred frame keeps its focus',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = await pumpShell(
      tester,
      items: [item1, item2],
      navigatorKey: navigatorKey,
    );
    final detail = FocusNode(debugLabel: 'detail');
    addTearDown(detail.dispose);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail'),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(detail.hasFocus, isTrue,
        reason: 'poster under the top route must not steal focus');
  });

  testWidgets('manual focus move in deferred frame is not fought',
      (tester) async {
    final shell = await pumpShell(tester, items: [item1, item2]);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    shell.rail.requestFocus();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(shell.rail.hasFocus, isTrue,
        reason: 'manual move inside deferred frame wins');
  });

  testWidgets('flip away and back in deferred frame still lands poster',
      (tester) async {
    final shell = await pumpShell(tester, items: [item1, item2]);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      shell.setTab(TvShellTab.home);
    });
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(shell.dock.hasFocus, isFalse,
        reason: 'back on My List, opening lands on the page');
    final primary = FocusManager.instance.primaryFocus;
    var inGrid = false;
    primary?.context?.visitAncestorElements((e) {
      if (e.widget is GridView) inGrid = true;
      return !inGrid;
    });
    expect(inGrid, isTrue, reason: 'focus is on a poster in the grid');
  });

  testWidgets('empty list deferred steal is a no-op', (tester) async {
    final shell = await pumpShell(tester, items: const []);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(shell.dock.hasFocus, isTrue,
        reason: 'no poster, focus stays where the shell put it');
    expect(tester.takeException(), isNull);
  });
  // RB4 siklus59 (jarum review58 #4): deferred steal
  // vs focus moved INSIDE the page, a dialog (non-page
  // route) in the deferred frame, focus out-and-back,
  // total unfocus, and page disposal in the frame.
  testWidgets('focus moved inside page in deferred frame is not fought',
      (tester) async {
    final shell = await pumpShell(tester, items: [item1, item2]);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    // D-pad down into the page, then across, all inside
    // the deferred frame (no pump between keys, so the
    // steal has not fired yet).
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    final moved = FocusManager.instance.primaryFocus;
    expect(moved, isNotNull);
    var insidePage = false;
    moved!.context?.visitAncestorElements((e) {
      if (e.widget is MyListScreenTv) insidePage = true;
      return !insidePage;
    });
    expect(insidePage, isTrue,
        reason: 'D-pad focus is inside the page');
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(identical(FocusManager.instance.primaryFocus, moved), isTrue,
        reason: 'user choice inside the page wins over the steal');
  });

  testWidgets('dialog in deferred frame keeps its focus', (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = await pumpShell(
      tester,
      items: [item1, item2],
      navigatorKey: navigatorKey,
    );
    final dialogFocus = FocusNode(debugLabel: 'dialog');
    addTearDown(dialogFocus.dispose);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    showDialog<void>(
      context: navigatorKey.currentContext!,
      builder: (_) => AlertDialog(
        content: Focus(
          focusNode: dialogFocus,
          autofocus: true,
          child: const Text('confirm'),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(dialogFocus.hasFocus, isTrue,
        reason: 'poster under a dialog must not steal focus');
  });

  testWidgets('focus out and back in deferred frame does not re-steal',
      (tester) async {
    final shell = await pumpShell(tester, items: [item1, item2]);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    shell.rail.requestFocus();
    await tester.pump();
    shell.dock.requestFocus();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    // The manual move out already cancelled the steal;
    // coming back does not resurrect it -- the user
    // took control, focus stays where they put it.
    expect(shell.dock.hasFocus, isTrue,
        reason: 'manual move cancelled steal, return does not re-steal');
  });

  testWidgets('total unfocus in deferred frame still lands poster',
      (tester) async {
    final shell = await pumpShell(tester, items: [item1, item2]);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    shell.dock.unfocus();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    final primary = FocusManager.instance.primaryFocus;
    var inGrid = false;
    primary?.context?.visitAncestorElements((e) {
      if (e.widget is GridView) inGrid = true;
      return !inGrid;
    });
    expect(inGrid, isTrue,
        reason: 'nobody holds focus: opening steal lands on poster');
  });

  // RB4 siklus60 (jarum review59 #2): empty list filling
  // inside the deferred frame, first poster replaced by a
  // reorder in the frame, a bottom sheet (not a dialog)
  // in the frame, total unfocus then a real node, and a
  // scope node then a real node.
  testWidgets('empty list filling in deferred frame lands poster',
      (tester) async {
    final items = <MediaItem>[];
    final shell = await pumpShell(tester, items: items);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    items.addAll([item1, item2]);
    shell.cubit.reload();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    final primary = FocusManager.instance.primaryFocus;
    var inGrid = false;
    primary?.context?.visitAncestorElements((e) {
      if (e.widget is GridView) inGrid = true;
      return !inGrid;
    });
    expect(inGrid, isTrue,
        reason: 'content arriving in the deferred frame gets focus');
    expect(tester.takeException(), isNull);
  });

  testWidgets('first poster reordered in deferred frame still lands grid',
      (tester) async {
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(tester, items: items);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    items
      ..clear()
      ..addAll([item2, item1]);
    shell.cubit.reload();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    final primary = FocusManager.instance.primaryFocus;
    var inGrid = false;
    primary?.context?.visitAncestorElements((e) {
      if (e.widget is GridView) inGrid = true;
      return !inGrid;
    });
    expect(inGrid, isTrue,
        reason: 'reorder in the frame: steal lands on a poster');
    expect(tester.takeException(), isNull);
  });

  testWidgets('bottom sheet in deferred frame keeps its focus',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = await pumpShell(
      tester,
      items: [item1, item2],
      navigatorKey: navigatorKey,
    );
    final sheetFocus = FocusNode(debugLabel: 'sheet');
    addTearDown(sheetFocus.dispose);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    showModalBottomSheet<void>(
      context: navigatorKey.currentContext!,
      builder: (_) => Focus(
        focusNode: sheetFocus,
        autofocus: true,
        child: const Text('sheet'),
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(sheetFocus.hasFocus, isTrue,
        reason: 'poster under a bottom sheet must not steal focus');
  });

  testWidgets('unfocus then real node in deferred frame is not fought',
      (tester) async {
    final shell = await pumpShell(tester, items: [item1, item2]);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    shell.dock.unfocus();
    shell.rail.requestFocus();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(shell.rail.hasFocus, isTrue,
        reason: 'real node chosen after unfocus wins over steal');
  });

  testWidgets('scope node then real node in deferred frame is not fought',
      (tester) async {
    final shell = await pumpShell(tester, items: [item1, item2]);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    shell.dock.unfocus();
    await tester.pump();
    shell.rail.requestFocus();
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(shell.rail.hasFocus, isTrue,
        reason: 'real node after scope focus wins over steal');
  });

  // RB4 siklus61 (jarum review60 #2): attemptSteal(5)
  // frame bound, poster key churn during retry,
  // overlapping steal chains, route push-pop inside
  // the window, stacked sheet+dialog, IME text field,
  // chosen-node-then-unfocus, and rebuild after landing.
  bool focusInGrid() {
    final primary = FocusManager.instance.primaryFocus;
    var inGrid = false;
    primary?.context?.visitAncestorElements((e) {
      if (e.widget is GridView) inGrid = true;
      return !inGrid;
    });
    return inGrid;
  }

  // Frame bound pinned exactly (probe delay 0-9):
  // content filling after 4 extra frames still lands,
  // after 5 it does not -- attemptSteal(5) is spent.
  // Slower async fill keeps focus on the shell choice
  // by design (siklus60 bound, now exact).
  for (final (delay, lands) in [(4, true), (5, false)]) {
    testWidgets('fill after $delay extra frames lands=$lands',
        (tester) async {
      final items = <MediaItem>[];
      final shell = await pumpShell(tester, items: items);
      shell.setTab(TvShellTab.myList);
      await tester.pump();
      for (var i = 0; i < delay; i++) {
        await tester.pump();
      }
      items.addAll([item1, item2]);
      shell.cubit.reload();
      for (var i = 0; i < 10; i++) {
        await tester.pump();
      }
      expect(focusInGrid(), lands,
          reason: 'steal window bound at delay $delay');
      if (!lands) {
        expect(shell.dock.hasFocus, isTrue,
            reason: 'past the bound focus stays on the shell choice');
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('fill empty fill with new key in window lands poster',
      (tester) async {
    final items = <MediaItem>[];
    final shell = await pumpShell(tester, items: items);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    items.add(item1);
    shell.cubit.reload();
    await tester.pump();
    items.clear();
    shell.cubit.reload();
    await tester.pump();
    items.add(item2);
    shell.cubit.reload();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'poster key churn during retry still lands in grid');
    expect(tester.takeException(), isNull);
  });

  testWidgets('overlapping steal chains do not fight later user move',
      (tester) async {
    final items = <MediaItem>[];
    final shell = await pumpShell(tester, items: items);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    shell.setTab(TvShellTab.home);
    await tester.pump();
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    items.addAll([item1, item2]);
    shell.cubit.reload();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'one of the overlapping chains lands the poster');
    shell.rail.requestFocus();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(shell.rail.hasFocus, isTrue,
        reason: 'leftover chain must not fight the user move');
    expect(tester.takeException(), isNull);
  });

  testWidgets('route push then pop inside window still lands poster',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = await pumpShell(
      tester,
      items: [item1, item2],
      navigatorKey: navigatorKey,
    );
    final detail = FocusNode(debugLabel: 'detail61');
    addTearDown(detail.dispose);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail61'),
          ),
        ),
      ),
    );
    await tester.pump();
    navigatorKey.currentState!.pop();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'route gone inside window: opening steal lands');
    expect(tester.takeException(), isNull);
  });

  testWidgets('sheet plus dialog stacked in window keeps top focus',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = await pumpShell(
      tester,
      items: [item1, item2],
      navigatorKey: navigatorKey,
    );
    final sheetFocus = FocusNode(debugLabel: 'sheet61');
    final dialogFocus = FocusNode(debugLabel: 'dialog61');
    addTearDown(sheetFocus.dispose);
    addTearDown(dialogFocus.dispose);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    showModalBottomSheet<void>(
      context: navigatorKey.currentContext!,
      builder: (_) => Focus(
        focusNode: sheetFocus,
        autofocus: true,
        child: const Text('sheet61'),
      ),
    );
    await tester.pump();
    showDialog<void>(
      context: navigatorKey.currentContext!,
      builder: (_) => AlertDialog(
        content: Focus(
          focusNode: dialogFocus,
          autofocus: true,
          child: const Text('dialog61'),
        ),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(dialogFocus.hasFocus, isTrue,
        reason: 'poster under stacked sheet+dialog must not steal');
    expect(tester.takeException(), isNull);
  });

  testWidgets('IME text field in window keeps focus and input',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = await pumpShell(
      tester,
      items: [item1, item2],
      navigatorKey: navigatorKey,
    );
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    showDialog<void>(
      context: navigatorKey.currentContext!,
      builder: (_) => AlertDialog(
        content: TextField(controller: controller, autofocus: true),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(find.byType(TextField), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'hutatsu');
    await tester.pump();
    expect(controller.text, 'hutatsu',
        reason: 'IME input in the window is not fought by the steal');
    expect(focusInGrid(), isFalse,
        reason: 'poster must not steal from the IME field');
    expect(tester.takeException(), isNull);
  });

  testWidgets('chosen node then unfocus in window lands poster',
      (tester) async {
    final shell = await pumpShell(tester, items: [item1, item2]);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    shell.rail.requestFocus();
    shell.rail.unfocus();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    // Declared siklus59 rule: a scope node is nobody
    // choosing, so the opening steal still lands even
    // after a chosen node was released inside the window.
    expect(focusInGrid(), isTrue,
        reason: 'scope focus after unfocus: steal lands by design');
    expect(tester.takeException(), isNull);
  });

  testWidgets('rebuild empty then fill after landing is safe',
      (tester) async {
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(tester, items: items);
    shell.setTab(TvShellTab.myList);
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue, reason: 'opening lands poster first');
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(tester.takeException(), isNull,
        reason: 'unfocus by rebuild after landing must not throw');
    expect(FocusManager.instance.primaryFocus, isNotNull,
        reason: 'focus is never stranded on a disposed node');
  });

  // RB4 siklus62 (jarum review61 #2): user choice inside
  // a pushed route then pop, tab flip direct inside the
  // retry window, sheet/IME opened in the window and
  // closed after the bound, poster key change with no
  // empty phase, dispose mid-retry, nested Navigator,
  // and rebuild unfocus after the steal verified.
  testWidgets('user choice in pushed route then pop lands poster',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = await pumpShell(
      tester,
      items: [item1, item2],
      navigatorKey: navigatorKey,
    );
    final first = FocusNode(debugLabel: 'detail62a');
    final second = FocusNode(debugLabel: 'detail62b');
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Column(
            children: [
              Focus(
                focusNode: first,
                autofocus: true,
                child: const Text('detail62a'),
              ),
              Focus(
                focusNode: second,
                child: const Text('detail62b'),
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pump();
    second.requestFocus();
    await tester.pump();
    expect(second.hasFocus, isTrue,
        reason: 'user really chose inside the pushed route');
    navigatorKey.currentState!.pop();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'choice died with its route: opening lands');
    expect(tester.takeException(), isNull);
  });

  testWidgets('pop then immediate user move is not fought',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = await pumpShell(
      tester,
      items: [item1, item2],
      navigatorKey: navigatorKey,
    );
    final detail = FocusNode(debugLabel: 'detail62c');
    addTearDown(detail.dispose);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail62c'),
          ),
        ),
      ),
    );
    await tester.pump();
    navigatorKey.currentState!.pop();
    shell.rail.requestFocus();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(shell.rail.hasFocus, isTrue,
        reason: 'retry after pop must not fight the user move');
    expect(tester.takeException(), isNull);
  });

  testWidgets('tab away and back direct in retry window lands',
      (tester) async {
    final items = <MediaItem>[];
    final shell = await pumpShell(tester, items: items);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    shell.setTab(TvShellTab.home);
    await tester.pump();
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    items.addAll([item1, item2]);
    shell.cubit.reload();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'direct tab flip inside retry still lands');
    expect(tester.takeException(), isNull);
  });

  testWidgets('sheet in window closed after bound keeps dock',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = await pumpShell(
      tester,
      items: [item1, item2],
      navigatorKey: navigatorKey,
    );
    final sheetFocus = FocusNode(debugLabel: 'sheet62');
    addTearDown(sheetFocus.dispose);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    showModalBottomSheet<void>(
      context: navigatorKey.currentContext!,
      builder: (_) => Focus(
        focusNode: sheetFocus,
        autofocus: true,
        child: const Text('sheet62'),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(sheetFocus.hasFocus, isTrue,
        reason: 'sheet focus untouched while bound burns');
    navigatorKey.currentState!.pop();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isFalse,
        reason: 'bound spent under sheet: no late steal');
    expect(shell.dock.hasFocus, isTrue,
        reason: 'focus restores to the shell choice');
    expect(tester.takeException(), isNull);
  });

  testWidgets('IME dialog in window closed after bound no steal',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = await pumpShell(
      tester,
      items: [item1, item2],
      navigatorKey: navigatorKey,
    );
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    showDialog<void>(
      context: navigatorKey.currentContext!,
      builder: (_) => AlertDialog(
        content: TextField(controller: controller, autofocus: true),
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    await tester.enterText(find.byType(TextField), 'hutatsu');
    await tester.pump();
    expect(controller.text, 'hutatsu');
    navigatorKey.currentState!.pop();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isFalse,
        reason: 'bound spent under IME dialog: no late steal');
    expect(shell.dock.hasFocus, isTrue,
        reason: 'focus restores to the shell choice');
    expect(tester.takeException(), isNull);
  });

  testWidgets('first poster key change no empty phase lands',
      (tester) async {
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(tester, items: items);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    items.removeAt(0);
    shell.cubit.reload();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'key change without empty phase still lands');
    expect(tester.takeException(), isNull);
  });

  testWidgets('page disposed mid retry on empty list is safe',
      (tester) async {
    final shell = await pumpShell(tester, items: const []);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(tester.takeException(), isNull,
        reason: 'retry chain after dispose must not throw');
  });

  testWidgets('nested navigator push in window keeps inner focus',
      (tester) async {
    await _registerHub([]);
    final cubit = _makeCubit([item1, item2]);
    final tlCubit = TrackerListCubit();
    addTearDown(cubit.close);
    addTearDown(tlCubit.close);
    final dock = FocusNode(debugLabel: 'dock62');
    final inner = FocusNode(debugLabel: 'inner62');
    addTearDown(dock.dispose);
    addTearDown(inner.dispose);
    final innerKey = GlobalKey<NavigatorState>();
    var tab = TvShellTab.home;
    late StateSetter setTabState;
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<MyListCubit>.value(value: cubit),
          BlocProvider<TrackerListCubit>.value(value: tlCubit),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: StatefulBuilder(
              builder: (context, setState) {
                setTabState = setState;
                return Column(
                  children: [
                    Focus(focusNode: dock, child: const Text('dock62')),
                    Expanded(
                      child: Navigator(
                        key: innerKey,
                        onGenerateRoute: (_) => MaterialPageRoute<void>(
                          builder: (_) => TvShellTabScope(
                            activeIndex: tab,
                            child: const MyListScreenTv(),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    dock.requestFocus();
    await tester.pump();
    setTabState(() => tab = TvShellTab.myList);
    await tester.pump();
    innerKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: inner,
            autofocus: true,
            child: const Text('inner62'),
          ),
        ),
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(inner.hasFocus, isTrue,
        reason: 'poster under nested route must not steal');
    expect(tester.takeException(), isNull);
  });

  testWidgets('rebuild unfocus after verified landing outcome',
      (tester) async {
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(tester, items: items);
    shell.setTab(TvShellTab.myList);
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue, reason: 'opening lands first');
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'refill after landing refocuses a poster');
    expect(tester.takeException(), isNull);
  });

  testWidgets('user move while empty is not fought on refill',
      (tester) async {
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(tester, items: items);
    shell.setTab(TvShellTab.myList);
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue, reason: 'opening lands first');
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    shell.rail.requestFocus();
    await tester.pump();
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(shell.rail.hasFocus, isTrue,
        reason: 'choice made while empty wins over refill');
    expect(tester.takeException(), isNull);
  });

  testWidgets('page disposed in deferred frame is a no-op', (tester) async {
    final shell = await pumpShell(tester, items: [item1, item2]);
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump();
    expect(tester.takeException(), isNull,
        reason: 'deferred steal after dispose must not throw');
  });
  // RB4 siklus63 (jarum review62 #2): refill races --
  // settle boundary, empty-state choice, rapid churn,
  // dispose mid-empty, tab/route while empty, refill
  // with a different first poster, dock choice before
  // emptying. User choice must win at every frame.
  Future<void> landPoster(
    WidgetTester tester,
    ({FocusNode dock, FocusNode rail, void Function(int) setTab, MyListCubit cubit}) shell,
  ) async {
    shell.setTab(TvShellTab.myList);
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue, reason: 'opening lands first');
  }

  for (final delay in [0, 1, 2, 3]) {
    testWidgets('refill user move at settle frame $delay wins',
        (tester) async {
      final items = <MediaItem>[item1, item2];
      final shell = await pumpShell(tester, items: items);
      await landPoster(tester, shell);
      items.clear();
      shell.cubit.reload();
      await tester.pump();
      for (var i = 0; i < delay; i++) {
        await tester.pump();
      }
      shell.rail.requestFocus();
      await tester.pump();
      items.addAll([item2, item1]);
      shell.cubit.reload();
      for (var i = 0; i < 8; i++) {
        await tester.pump();
      }
      expect(shell.rail.hasFocus, isTrue,
          reason: 'move $delay frames after emptying is a choice');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('refill empty-state choice is not fought', (tester) async {
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(tester, items: items);
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    await tester.pump();
    // User D-pad lands on the empty-state action inside
    // the settle window: churn classification must not
    // let refill fight a node inside the page.
    Focus.of(tester.element(find.text('Find something'))).requestFocus();
    await tester.pump();
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isFalse,
        reason: 'empty-state focus is a page choice, no refill steal');
    expect(tester.takeException(), isNull);
  });

  testWidgets('rapid empty fill empty fill lands poster', (tester) async {
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(tester, items: items);
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    await tester.pump();
    items.addAll([item1, item2]);
    shell.cubit.reload();
    await tester.pump();
    items.clear();
    shell.cubit.reload();
    await tester.pump();
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'churn refill still restores the poster place');
    expect(tester.takeException(), isNull);
  });

  testWidgets('dispose mid empty settle is safe', (tester) async {
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(tester, items: items);
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(tester.takeException(), isNull,
        reason: 'dispose during refill settle must not throw');
  });

  testWidgets('tab away while empty refill there return lands',
      (tester) async {
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(tester, items: items);
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    shell.setTab(TvShellTab.home);
    await tester.pump();
    shell.dock.requestFocus();
    await tester.pump();
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(shell.dock.hasFocus, isTrue,
        reason: 'refill on a hidden tab must not steal');
    shell.setTab(TvShellTab.myList);
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'returning to the tab lands the poster');
    expect(tester.takeException(), isNull);
  });

  testWidgets('route push while empty refill under it pop lands',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(
      tester,
      items: items,
      navigatorKey: navigatorKey,
    );
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    final detail = FocusNode(debugLabel: 'detail63');
    addTearDown(detail.dispose);
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail63'),
          ),
        ),
      ),
    );
    await tester.pump();
    items.addAll([item2, item1]);
    shell.cubit.reload();
    await tester.pump();
    await tester.pump();
    expect(detail.hasFocus, isTrue,
        reason: 'refill under a route must not steal');
    navigatorKey.currentState!.pop();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'pop after refill restores the poster place');
    expect(tester.takeException(), isNull);
  });

  testWidgets('refill with different first poster lands grid',
      (tester) async {
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(tester, items: items);
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    items.add(item2);
    shell.cubit.reload();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'refill lands even when first poster changed');
    expect(_inGrid('Demon Slayer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dock choice before emptying wins over refill',
      (tester) async {
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(tester, items: items);
    await landPoster(tester, shell);
    shell.dock.requestFocus();
    await tester.pump();
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(shell.dock.hasFocus, isTrue,
        reason: 'no poster focus at emptying: no refill refocus');
    expect(tester.takeException(), isNull);
  });

  testWidgets('tracker body empty then refill lands poster',
      (tester) async {
    final anilist = _FakeTracker(name: 'AniList', connected: true);
    await _registerHub([anilist]);
    final cubit = _makeCubit([item1]);
    final tlCubit = _SeededTrackerListCubit()
      ..seed(
        TrackerListReady(
          tracker: anilist,
          entries: [const MyListEntry(trackerItem, WatchStatus.planning)],
        ),
      );
    addTearDown(cubit.close);
    addTearDown(tlCubit.close);
    await tester.pumpWidget(_pumpTree(myList: cubit, trackerList: tlCubit));
    await tester.pumpAndSettle();
    expect(_inGrid('Jujutsu Kaisen'), findsOneWidget);
    tlCubit.seed(TrackerListReady(tracker: anilist, entries: const []));
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(find.text('No titles in this list'), findsOneWidget);
    tlCubit.seed(
      TrackerListReady(
        tracker: anilist,
        entries: [const MyListEntry(trackerItem, WatchStatus.planning)],
      ),
    );
    for (var i = 0; i < 8; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'tracker refill restores poster focus');
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus64 (jarum review63 #2): refill retry bound
  // vs a route/tab covering the page for far longer than
  // 5 frames (real seconds in a detail page), a user move
  // right after that late pop, tracker refill vs a user
  // move while empty, and a stub first poster (the grid's
  // TvPosterTile onTap is required non-null, so a truly
  // disabled first poster is unreachable in this grid;
  // the nearest reachable shape is a tracker stub with
  // no url/source, pinned landing like any poster).
  testWidgets('route pop long after refill still lands poster',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(
      tester,
      items: items,
      navigatorKey: navigatorKey,
    );
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    final detail = FocusNode(debugLabel: 'detail64');
    addTearDown(detail.dispose);
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail64'),
          ),
        ),
      ),
    );
    await tester.pump();
    items.addAll([item2, item1]);
    shell.cubit.reload();
    // Far beyond the 5-frame retry bound: seconds in the
    // detail page while the refill waits underneath.
    for (var i = 0; i < 40; i++) {
      await tester.pump();
    }
    expect(detail.hasFocus, isTrue,
        reason: 'refill under a route must not steal');
    navigatorKey.currentState!.pop();
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'late pop after refill restores poster place');
    expect(tester.takeException(), isNull);
  });

  testWidgets('user move right after late pop wins over refill',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(
      tester,
      items: items,
      navigatorKey: navigatorKey,
    );
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    final detail = FocusNode(debugLabel: 'detail64move');
    addTearDown(detail.dispose);
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail64move'),
          ),
        ),
      ),
    );
    await tester.pump();
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 40; i++) {
      await tester.pump();
    }
    navigatorKey.currentState!.pop();
    await tester.pump();
    shell.rail.requestFocus();
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(shell.rail.hasFocus, isTrue,
        reason: 'move right after late pop is a user choice');
    expect(tester.takeException(), isNull);
  });

  testWidgets('tab away long refill there return lands poster',
      (tester) async {
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(tester, items: items);
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    shell.setTab(TvShellTab.home);
    await tester.pump();
    shell.dock.requestFocus();
    await tester.pump();
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 40; i++) {
      await tester.pump();
    }
    expect(shell.dock.hasFocus, isTrue,
        reason: 'refill on a hidden tab must not steal');
    shell.setTab(TvShellTab.myList);
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'returning long after refill lands poster');
    expect(tester.takeException(), isNull);
  });

  testWidgets('tracker refill does not fight user move while empty',
      (tester) async {
    final anilist = _FakeTracker(name: 'AniList', connected: true);
    await _registerHub([anilist]);
    final cubit = _makeCubit([item1]);
    final tlCubit = _SeededTrackerListCubit()
      ..seed(
        TrackerListReady(
          tracker: anilist,
          entries: [const MyListEntry(trackerItem, WatchStatus.planning)],
        ),
      );
    addTearDown(cubit.close);
    addTearDown(tlCubit.close);
    final rail = FocusNode(debugLabel: 'rail64');
    addTearDown(rail.dispose);
    await tester.pumpWidget(
      MultiBlocProvider(
        providers: [
          BlocProvider<MyListCubit>.value(value: cubit),
          BlocProvider<TrackerListCubit>.value(value: tlCubit),
        ],
        child: MaterialApp(
          onGenerateRoute: AppRoutes.onGenerateRoute,
          home: Scaffold(
            body: Column(
              children: [
                Focus(focusNode: rail, child: const Text('rail64')),
                const Expanded(child: MyListScreenTv()),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(focusInGrid(), isTrue, reason: 'tracker poster lands first');
    tlCubit.seed(TrackerListReady(tracker: anilist, entries: const []));
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    rail.requestFocus();
    await tester.pump();
    expect(rail.hasFocus, isTrue);
    tlCubit.seed(
      TrackerListReady(
        tracker: anilist,
        entries: [const MyListEntry(trackerItem, WatchStatus.planning)],
      ),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(rail.hasFocus, isTrue,
        reason: 'tracker refill autofocus must not fight user move');
    expect(tester.takeException(), isNull);
  });

  testWidgets('refill stub first poster lands grid', (tester) async {
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(tester, items: items);
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    items.add(trackerItem);
    shell.cubit.reload();
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'stub first poster is focusable and lands');
    expect(tester.takeException(), isNull);
  });


  // RB4 siklus65 audit: opening steal is NOT the
  // siklus64 refill -- it owes no place back, and the
  // siklus62 sheet/IME pins make bound expiry under a
  // covering route deliberate (no late steal). Pin the
  // same for a full detail route held >>5 frames, and
  // that a user move right after that pop wins.
  testWidgets('opening route long pop keeps dock bound spent',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = await pumpShell(
      tester,
      items: [item1, item2],
      navigatorKey: navigatorKey,
    );
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    final detail = FocusNode(debugLabel: 'detail65open');
    addTearDown(detail.dispose);
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail65open'),
          ),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump();
    }
    expect(detail.hasFocus, isTrue,
        reason: 'opening steal under a route must not steal');
    navigatorKey.currentState!.pop();
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isFalse,
        reason: 'opening bound spent under route: no late steal');
    expect(shell.dock.hasFocus, isTrue,
        reason: 'focus restores to the shell choice');
    expect(tester.takeException(), isNull);
  });

  testWidgets('opening late pop user move wins over steal',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final shell = await pumpShell(
      tester,
      items: [item1, item2],
      navigatorKey: navigatorKey,
    );
    shell.setTab(TvShellTab.myList);
    await tester.pump();
    final detail = FocusNode(debugLabel: 'detail65move');
    addTearDown(detail.dispose);
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail65move'),
          ),
        ),
      ),
    );
    for (var i = 0; i < 40; i++) {
      await tester.pump();
    }
    navigatorKey.currentState!.pop();
    await tester.pump();
    shell.rail.requestFocus();
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(shell.rail.hasFocus, isTrue,
        reason: 'move right after late opening pop wins');
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus65 (jarum review64 #2): user move in the
  // unmount->record window (pop, move before any frame
  // drains), persistent scope primary after refill,
  // and data changing again under a long-covering route.
  testWidgets('refill pop then move before frame wins',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(
      tester,
      items: items,
      navigatorKey: navigatorKey,
    );
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    final detail = FocusNode(debugLabel: 'detail65gap');
    addTearDown(detail.dispose);
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail65gap'),
          ),
        ),
      ),
    );
    await tester.pump();
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 40; i++) {
      await tester.pump();
    }
    navigatorKey.currentState!.pop();
    shell.rail.requestFocus();
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(shell.rail.hasFocus, isTrue,
        reason: 'move before first post-pop frame is user choice');
    expect(tester.takeException(), isNull);
  });

  testWidgets('refill scope primary persistent still lands',
      (tester) async {
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(tester, items: items);
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pump();
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 12; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'scope primary is nobody choosing: refill lands');
    expect(tester.takeException(), isNull);
  });

  testWidgets('refill data changes under long route pop lands',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(
      tester,
      items: items,
      navigatorKey: navigatorKey,
    );
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    final detail = FocusNode(debugLabel: 'detail65data');
    addTearDown(detail.dispose);
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail65data'),
          ),
        ),
      ),
    );
    await tester.pump();
    items.add(item1);
    shell.cubit.reload();
    for (var i = 0; i < 40; i++) {
      await tester.pump();
    }
    items
      ..clear()
      ..add(item2);
    shell.cubit.reload();
    for (var i = 0; i < 40; i++) {
      await tester.pump();
    }
    expect(detail.hasFocus, isTrue,
        reason: 'data churn under route must not steal');
    navigatorKey.currentState!.pop();
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'pop after data changed lands current poster');
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus66: piggyback refill chain has no time bound
  // in code; probe the extremes the siklus65 report left
  // open -- a pop hundreds of frames after the refill, and
  // a second empty->refill cycle entirely under the route.
  testWidgets('refill pop after 300 frames still lands poster',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(
      tester,
      items: items,
      navigatorKey: navigatorKey,
    );
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    final detail = FocusNode(debugLabel: 'detail66long');
    addTearDown(detail.dispose);
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail66long'),
          ),
        ),
      ),
    );
    await tester.pump();
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 300; i++) {
      await tester.pump();
    }
    expect(detail.hasFocus, isTrue,
        reason: 'no steal during 300 frames under route');
    navigatorKey.currentState!.pop();
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'pop 300 frames after refill lands poster');
    expect(tester.takeException(), isNull);
  });

  testWidgets('refill twice under route pop lands, no steal',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(
      tester,
      items: items,
      navigatorKey: navigatorKey,
    );
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    final detail = FocusNode(debugLabel: 'detail66twice');
    addTearDown(detail.dispose);
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail66twice'),
          ),
        ),
      ),
    );
    await tester.pump();
    items.add(item1);
    shell.cubit.reload();
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
    expect(detail.hasFocus, isTrue,
        reason: 'second refill cycle must not steal under route');
    navigatorKey.currentState!.pop();
    shell.rail.requestFocus();
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(shell.rail.hasFocus, isTrue,
        reason: 'user move before drain frame wins after '
            'double refill cycle');
    expect(tester.takeException(), isNull);
  });

  testWidgets('refill twice under route pop no move lands grid',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(
      tester,
      items: items,
      navigatorKey: navigatorKey,
    );
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    final detail = FocusNode(debugLabel: 'detail66twice2');
    addTearDown(detail.dispose);
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail66twice2'),
          ),
        ),
      ),
    );
    await tester.pump();
    items.add(item1);
    shell.cubit.reload();
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 20; i++) {
      await tester.pump();
    }
    expect(detail.hasFocus, isTrue,
        reason: 'second refill cycle must not steal under route');
    navigatorKey.currentState!.pop();
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(focusInGrid(), isTrue,
        reason: 'pop after double refill cycle lands poster '
            'when user does not move');
    expect(tester.takeException(), isNull);
  });

  // RB4 siklus67: piggyback chain extremes left open --
  // dispose the page while a covered refill chain is
  // pending, and pop back to a still-empty list, let
  // the user choose the rail, then refill.
  testWidgets('refill dispose mid piggyback no exception',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(
      tester,
      items: items,
      navigatorKey: navigatorKey,
    );
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    final detail = FocusNode(debugLabel: 'detail67dispose');
    addTearDown(detail.dispose);
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail67dispose'),
          ),
        ),
      ),
    );
    await tester.pump();
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    expect(detail.hasFocus, isTrue,
        reason: 'covered refill must not steal');
    await tester.pumpWidget(
      const MaterialApp(home: SizedBox()),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(tester.takeException(), isNull,
        reason: 'pending piggyback chain dies with page');
  });

  testWidgets('pop while empty user move then refill no steal',
      (tester) async {
    final navigatorKey = GlobalKey<NavigatorState>();
    final items = <MediaItem>[item1, item2];
    final shell = await pumpShell(
      tester,
      items: items,
      navigatorKey: navigatorKey,
    );
    await landPoster(tester, shell);
    items.clear();
    shell.cubit.reload();
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    final detail = FocusNode(debugLabel: 'detail67empty');
    addTearDown(detail.dispose);
    navigatorKey.currentState!.push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          body: Focus(
            focusNode: detail,
            autofocus: true,
            child: const Text('detail67empty'),
          ),
        ),
      ),
    );
    await tester.pump();
    navigatorKey.currentState!.pop();
    for (var i = 0; i < 5; i++) {
      await tester.pump();
    }
    shell.rail.requestFocus();
    await tester.pump();
    expect(shell.rail.hasFocus, isTrue);
    items.addAll([item2, item1]);
    shell.cubit.reload();
    for (var i = 0; i < 10; i++) {
      await tester.pump();
    }
    expect(shell.rail.hasFocus, isTrue,
        reason: 'refill after pop-while-empty must not '
            'fight the rail choice made while empty');
    expect(tester.takeException(), isNull);
  });
}
