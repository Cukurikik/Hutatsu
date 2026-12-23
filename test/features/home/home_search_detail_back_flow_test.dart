import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart' show sl;
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/search_history.dart';
import 'package:hutatsu/core/playback/search_prefs.dart';
import 'package:hutatsu/core/playback/search_source_prefs.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/search/title_suggestion_service.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/zmode/metadata_provider_prefs.dart';
import 'package:hutatsu/core/zmode/metadata_repository.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/ui/nav_prefs.dart';
import 'package:hutatsu/features/home/home_screen.dart';
import 'package:hutatsu/features/home/search_screen.dart';
import 'package:hutatsu/core/ui/poster_card.dart';
import 'package:hutatsu/features/shell/dock_icons.dart';

import '../../support/picker_deps.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeSourceRepo implements SourceRepository {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  List<({EntityId id, String name})> get pickableSources => loadedSources;

  @override
  List<({EntityId id, String name})> get loadedSources => const [];

  @override
  SourceId get sourceId => SourceId('fake-source');

  @override
  String displayName(SourceId id) => id;

  @override
  bool hasSource(SourceId id) => false;

  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  void syncSearchCache() {}

  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async => const [];

  @override
  Future<({List<MediaItem> items, SourceOutcome outcome})> searchStatus(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
    String? filtersJson,
    bool cache = false,
    int page = 1,
  }) async => (items: const <MediaItem>[], outcome: SourceOutcome.ok);
}

/// Library scope (`ZModePrefs.setEnabled(true)` in setUp) builds the bloc
/// against the metadata catalogue — see `_repoForScope` in search_screen.dart
/// — so the harness must register one, same as search_scope_screen_test.dart.
/// Without it the bloc's `create` throws before the first frame.
class _FakeMetadataRepo implements MetadataRepository {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  SourceId get sourceId => SourceId('zm');

  // The filter button asks before opening the sheet: a provider that cannot
  // filter gets a toast instead of controls that would not work.
  @override
  bool get supportsFilters => true;

  @override
  List<({EntityId id, String name})> get loadedSources => const [];

  @override
  String displayName(SourceId id) => id;

  @override
  bool hasSource(SourceId id) => false;

  @override
  void syncSearchCache() {}

  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async => const [];

  @override
  Future<({List<MediaItem> items, SourceOutcome outcome})> searchStatus(
    String query, {
    String category = 'sub',
    SourceId? sourceId,
    String? filtersJson,
    bool cache = false,
    int page = 1,
    PreferredProvider? prefer,
  }) async => (
    items: [
      MediaItem(
        id: EntityId('anilist:20'),
        title: 'Naruto',
        url: WebUrl('https://anilist.co/anime/20'),
        type: ProviderType.anime,
        sourceId: SourceId('zm'),
      ),
      MediaItem(
        id: EntityId('anilist:10075'),
        title: 'NARUTO×UT',
        url: WebUrl('https://anilist.co/anime/10075'),
        type: ProviderType.anime,
        sourceId: SourceId('zm'),
      ),
    ],
    outcome: SourceOutcome.ok,
  );
}

class _NoSearchNavPrefs extends NavPrefs {
  @override
  List<DockTab> get tabs => [DockTab.home, DockTab.myList, DockTab.profile];
}

class _FakeMyListStore implements MyListStore {
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  List<MediaItem> all() => const [];

  @override
  bool contains(MediaItem m) => false;

  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
}

class _FakeHealth implements SourceHealthStore {
  @override
  bool isSkippable(EntityId id) => false;

  @override
  SourceHealth statusOf(EntityId id) => SourceHealth.ok;

  @override
  Future<void> record(
    EntityId id,
    SourceOutcome outcome, {
    int? responseMs,
  }) async {}

  @override
  Future<void> clear(EntityId id) async {}

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FakeHistory extends SearchHistory {
  @override
  List<String> recent() => const [];

  @override
  Future<void> add(String query) async {}

  @override
  Future<void> remove(String query) async {}

  @override
  Future<void> clear() async {}
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('search_redesign');
    Hive.init(dir.path);
    await SearchHistory.init();
    await SearchPrefs.init();
    await SearchSourcePrefs.init();
    await ZModePrefs.init();
    await ZModePrefs.setEnabled(true);
    await registerPickerDeps();

    final repo = _FakeSourceRepo();
    sl.registerSingleton<SearchHistory>(_FakeHistory());
    sl.registerSingleton<SearchPrefs>(SearchPrefs());
    sl.registerSingleton<SearchSourcePrefs>(SearchSourcePrefs());
    sl.registerSingleton<SourceHealthStore>(_FakeHealth());
    sl.registerSingleton<SourceRepository>(repo);
    sl.registerSingleton<CatalogueRepository>(repo);
    sl.registerSingleton<MetadataRepository>(_FakeMetadataRepo());
    sl.registerSingleton<MyListStore>(_FakeMyListStore());
    sl.registerSingleton<TitleSuggestionService>(TitleSuggestionService(Dio()));
    sl.registerSingleton<NavPrefs>(_NoSearchNavPrefs());
  });

  tearDown(() async {
    await disposePickerDeps();
    await sl.reset();
    await Hive.close();
    await dir.delete(recursive: true);
  });

  // P0 RB4 isi ulang 3: the whole first-user path Home -> Search ->
  // Detail -> back, exercised end to end in one Navigator. Detail itself
  // is intercepted at the route boundary (its screen is other group
  // territory); what this proves is Search pushes the detail route for
  // the tapped result and back returns to the live Search underneath.
  testWidgets('Home search action pushes SearchScreen', (tester) async {
    final pushed = <Route<dynamic>>[];
    await tester.pumpWidget(
      MaterialApp(
        onGenerateRoute: AppRoutes.onGenerateRoute,
        navigatorObservers: [
          _RecordingObserver(pushed),
        ],
        home: const Scaffold(body: HomeSearchAction()),
      ),
    );
    final before = pushed.length;
    await tester.tap(
      find.byWidgetPredicate(
        (w) => w is DockIcon && w.glyph == DockGlyph.search,
      ),
    );
    expect(pushed.length, before + 1);
    expect(pushed.last.settings.name, AppRoutes.search);
  });

  testWidgets('Search result tap opens Detail route, back returns to Search',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        onGenerateRoute: (settings) {
          if (settings.name == AppRoutes.detail) {
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('DETAIL-PLACEHOLDER'),
                  ),
                ),
              ),
            );
          }
          return AppRoutes.onGenerateRoute(settings);
        },
        home: BlocProvider<ActiveSourceCubit>.value(
          value: sl<ActiveSourceCubit>(),
          child: const SearchScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Naruto');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Naruto'), findsWidgets);

    await tester.ensureVisible(find.byType(PosterCard).first);
    await tester.pumpAndSettle();
    // Tap the title text itself: the whole card is the target.
    await tester.tap(
      find.descendant(
        of: find.byType(PosterCard).first,
        matching: find.text('Naruto'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('DETAIL-PLACEHOLDER'), findsOneWidget);

    await tester.tap(find.text('DETAIL-PLACEHOLDER'));
    await tester.pumpAndSettle();
    expect(find.text('DETAIL-PLACEHOLDER'), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Naruto'), findsWidgets);
  });
}

class _RecordingObserver extends NavigatorObserver {
  _RecordingObserver(this.pushed);
  final List<Route<dynamic>> pushed;
  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushed.add(route);
  }
}
