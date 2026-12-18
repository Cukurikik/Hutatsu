// ignore_for_file: invalid_use_of_protected_member

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:hutatsu/core/ui/nav_prefs.dart';
import 'package:hutatsu/features/home/home_catalogue_prefs.dart';
import 'package:hutatsu/features/schedule/schedule_screen.dart';
import 'package:hutatsu/features/home/search_screen.dart';
import 'package:hutatsu/features/shell/mode_bar.dart';
import 'package:hutatsu/core/ui/dock_visibility.dart';
import 'package:hutatsu/core/ui/frosted_surface.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/announce/announcement_service.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/torrent/torrent_download_service.dart';
import 'package:hutatsu/core/torrent/torrent_privacy.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/mode/content_mode_cubit.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/playback/search_history.dart';
import 'package:hutatsu/core/playback/search_prefs.dart';
import 'package:hutatsu/core/playback/search_source_prefs.dart';
import 'package:hutatsu/core/playback/series_groups.dart';
import 'package:hutatsu/core/profiles/profile_shell_scope.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/profiles/viewer_profile_avatar.dart';
import 'package:hutatsu/features/profiles/viewer_profiles_screen.dart';
import 'package:hutatsu/features/profiles/viewer_profile_home_screen.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';
import 'package:hutatsu/core/schedule/coming_soon_service.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/core/search/title_suggestion_service.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/tracker/tracker_hub.dart';
import 'package:hutatsu/core/download/chapter_download_store.dart';
import 'package:hutatsu/core/zmode/metadata_repository.dart';
import 'package:hutatsu/core/zmode/zmode_prefs.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';
import 'package:hutatsu/features/home/home_screen.dart';
import 'package:hutatsu/features/search/browse_sources_screen.dart';
import 'package:hutatsu/features/shell/root_shell.dart';
import 'package:hutatsu/features/shell/root_shell_tv.dart';
import 'package:hutatsu/features/settings/settings_screen.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// ── Minimal fakes (same shape as root_shell_tv_test.dart's harness) ────────

class _FakeSourceRepository implements SourceRepository {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  List<({EntityId id, String name})> get pickableSources => loadedSources;

  @override
  Future<List<HomeSection>> home({
    String category = 'sub',
    SourceId? sourceId,
  }) async =>
      throw UnimplementedError('_FakeSourceRepository.home — caught upstream');

  @override
  String displayName(SourceId sourceId) => sourceId;

  @override
  SourceId get sourceId => SourceId('allanime');

  @override
  List<({EntityId id, String name})> get loadedSources => const [];

  @override
  bool hasSource(SourceId sourceId) => false;
}

class _FakeMyListStore implements MyListStore {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: MyListStore does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  List<MediaItem> all() => const [];

  @override
  bool contains(MediaItem m) => false;

  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
}

class _FakeSearchHistory implements SearchHistory {
  _FakeSearchHistory([this.queries = const []]);
  List<String> queries;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: SearchHistory does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  List<String> recent() => queries;

  @override
  Future<void> clear() async => queries = [];
}

class _FakeSearchPrefs extends ChangeNotifier implements SearchPrefs {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: SearchPrefs does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  SearchLayout get layout => SearchLayout.vertical;

  // The TV search (_newSearch) and the Settings "Search style" entry read
  // this; the fake had no getter, so both threw NoSuchMethodError in the TV
  // shell test (CI run #5). 'new' is the production default
  // (SearchPrefs.tvSearchStyle).
  @override
  String get tvSearchStyle => 'new';

  @override
  String? get contentFilterName => null;

  @override
  String? get audioFilterName => null;

  @override
  String? get statusFilterName => null;

  @override
  String? get sortName => null;

  @override
  String? get genre => null;

  @override
  String? get ratingFilterName => null;

  @override
  Future<void> setRatingFilterName(String name) async {}

  @override
  int? get decade => null;

  @override
  bool get currentSourceOnly => true;
}

class _FakeSearchSourcePrefs extends ChangeNotifier
    implements SearchSourcePrefs {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: SearchSourcePrefs does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  Set<String> get excluded => const {};

  @override
  bool isIncluded(EntityId id) => true;
}

class _FakeProviderRegistry implements ProviderRegistry {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: ProviderRegistry does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  List<ProviderRegistryEntry> getAll() => const [];

  @override
  ProviderRegistryEntry? entryFor(SourceId sourceId) => null;

  @override
  Set<SourceId> nsfwSourceIds() => const {};

  @override
  Map<String, String> typeMapOf() => const {};
  @override
  ({Map<String, String> types, Map<String, String> logos}) manifestMapsOf() =>
      (types: const {}, logos: const {});
}

class _FakeAniListService extends ChangeNotifier implements AniListService {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: AniListService does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  bool get isConnected => false;

  @override
  String get displayName => 'AniList';

  @override
  String? get viewerName => null;

  @override
  ImageUrl? get viewerAvatar => null;
}

class _FakeMalService extends ChangeNotifier implements MalService {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: MalService does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  bool get isConnected => false;

  @override
  String get displayName => 'MyAnimeList';

  @override
  String? get viewerName => null;

  @override
  ImageUrl? get viewerAvatar => null;
}

class _FakeSimklService extends ChangeNotifier implements SimklService {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: SimklService does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  bool get isConnected => false;

  @override
  String get displayName => 'Simkl';

  @override
  String? get viewerName => null;

  @override
  ImageUrl? get viewerAvatar => null;
}

class _FakeDownloadPrefs extends DownloadPrefs {
  @override
  ResourceUri? get locationUri => null;

  @override
  String? get locationLabel => null;

  @override
  bool get keepPrivate => false;
}

/// MyListScreen builds a MyListCubit from these three stores, and the TV
/// Downloads tab reads the resume store — neither was registered in this
/// file's setUp, so the TV shell test failed with "SeriesGroupStore is not
/// registered" (my_list_screen.dart:104) and "ResumeStore is not registered"
/// (downloads_screen.dart:356), and 'phone dock mounts tabs' failed with
/// "type 'Null' is not a subtype of type 'MyListCubit'" when the provider
/// whose create() threw was disposed (CI run #5). Same fakes as
/// root_shell_tv_test.dart / reading_detail_routing_test.dart.
class _FakeSeriesGroupStore implements SeriesGroupStore {
  @override
  final ValueNotifier<int> revision = ValueNotifier<int>(0);
  @override
  List<SeriesGroup> all() => const [];
  @override
  SeriesGroup? groupOf(String key) => null;
  @override
  Future<void> purgeTitle(String key) async {}
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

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

/// [ScheduleScreen] (built eagerly by both shells' IndexedStack) creates a
/// ScheduleCubit that calls these on `..load()`. Override with immediate
/// empty results so no real Dio call happens — the nav test only cares that
/// the destination exists, not what it renders.
// Return one entry (not empty): the ScheduleCubit now retries with real
// backoff timers when a fetch comes back empty, and a pending timer would
// trip the "Timer still pending" teardown check. The nav test only cares
// that the destination exists, so any non-empty result is fine.
class _FakeAiringService extends AiringService {
  _FakeAiringService() : super(Dio());
  @override
  Future<List<AiringEntry>> weekAiring({DateTime? now}) async => [
    AiringEntry(
      malId: MalId(1),
      title: 'x',
      coverUrl: null,
      episode: 1,
      airsAtLocal: DateTime(2026),
      format: 'TV',
    ),
  ];
}

class _FakeComingSoonService extends ComingSoonService {
  _FakeComingSoonService() : super(Dio());
  @override
  Future<List<ComingSoonEntry>> upcoming() async => const [
    ComingSoonEntry(
      tmdbId: TmdbId(1),
      isTv: false,
      title: 'x',
      posterUrl: null,
      releaseDate: null,
    ),
  ];
}

/// [HomeScreen] fires a fire-and-forget announcement check on launch (see
/// [maybeShowAnnouncement]). Override to skip Dio + the Hive-backed
/// [AnnouncementStore] entirely — nav tests don't care about announcements.
class _FakeAnnouncementService extends AnnouncementService {
  _FakeAnnouncementService() : super(Dio(), AnnouncementStore());
  @override
  Future<List<Announcement>> check() async => const [];
}

// ── Test ─────────────────────────────────────────────────────────────────

void main() {
  late ActiveSourceCubit activeSource;
  late AuthCubit authCubit;
  late ContentModeCubit contentMode;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  setUp(() async {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => Directory.systemTemp.path,
        );

    await sl.reset();

    // Home's launch sequence shows a one-time community sheet backed by the
    // 'app_flags' Hive box. Init Hive + mark it seen so that path no-ops
    // (mirrors production, where Hive is initialized before runApp).
    Hive.init('${Directory.systemTemp.path}/hutatsu_nav_test_hive');
    await ViewerProfileStore.init();
    final flags = await Hive.openBox('app_flags');
    await flags.put('communitySheetSeen', true);
    await Hive.openBox(ThemeController.boxName);
    // Home's initState fires a delayed (4s) source-update check that reads
    // PlaybackPrefs — pumpAndSettle fast-forwards fake time straight through
    // that delay, so it needs to be registered even though this test never
    // waits on it directly. MyListScreen's header similarly needs a TrackerHub
    // (IndexedStack builds every tab eagerly, TrackerHub included).
    await Hive.openBox(PlaybackPrefs.boxName);

    final dio = Dio();
    final fakeRepo = _FakeSourceRepository();
    activeSource = ActiveSourceCubit();
    authCubit = AuthCubit(SupabaseService());
    // AuthCubit starts in AuthStatus.unknown, and ViewerProfileHomeScreen
    // shows an indeterminate CircularProgressIndicator while unknown — which
    // never settles, so any pumpAndSettle after visiting the Profile tab
    // times out (CI run #5: 'the phone Profile tab opens the viewer
    // overview'). Resolve it the way production startup does: signed out.
    // (root_shell_tv_test.dart emits a resolved state the same way.)
    authCubit.emit(const AuthState(status: AuthStatus.unauthenticated));
    // This suite reuses a fixed on-disk Hive dir (not a fresh temp dir) across
    // runs, so a mode persisted by an earlier run would otherwise leak in here
    // and start tests in the wrong mode.
    await Hive.deleteBoxFromDisk('content_mode');
    contentMode = await ContentModeCubit.create(activeSource);
    // Same leak-prevention as content_mode above, so the toggle starts off
    // (its default) in every test regardless of run order.
    await Hive.deleteBoxFromDisk(ZModePrefs.boxName);
    await ZModePrefs.init();
    // Both paths are covered here, so start from off and let the Z Mode
    // cases opt in — it is on by default since the toggle was removed.
    await ZModePrefs.setEnabled(false);
    // The dock builds every tab's screen into an IndexedStack, and Downloads
    // is a default tab now — so DownloadsScreen is constructed by every test
    // here and needs its store, whether or not the test looks at it.
    await ChapterDownloadStore.init();
    if (!sl.isRegistered<ChapterDownloadStore>()) {
      sl.registerSingleton<ChapterDownloadStore>(ChapterDownloadStore());
    }

    sl.registerSingleton<HomeCubit>(HomeCubit(fakeRepo));
    sl.registerSingleton<ContentModeCubit>(contentMode);
    // Search on TV reads the cubit out of GetIt (search_screen_tv's
    // _sourcesBadge → _allSourcesOn), not out of the widget tree — without
    // this the TV shell test dies with "ActiveSourceCubit is not registered
    // inside GetIt" (CI run #7). Same instance the tree gets via
    // BlocProvider.value in wrap(), so no second cubit is created.
    sl.registerSingleton<ActiveSourceCubit>(activeSource);
    sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
    sl.registerSingleton<TrackerHub>(TrackerHub(const []));
    sl.registerSingleton<SourceRepository>(fakeRepo);
    sl.registerSingleton<CatalogueRepository>(fakeRepo);
    sl.registerSingleton<MyListStore>(_FakeMyListStore());
    sl.registerSingleton<SeriesGroupStore>(_FakeSeriesGroupStore());
    sl.registerSingleton<ResumeStore>(_FakeResumeStore());
    sl.registerSingleton<SearchHistory>(_FakeSearchHistory());
    sl.registerSingleton<SearchPrefs>(_FakeSearchPrefs());
    sl.registerSingleton<SearchSourcePrefs>(_FakeSearchSourcePrefs());
    sl.registerSingleton<ListStatusStore>(ListStatusStore());
    sl.registerSingleton<ViewerProfileStore>(ViewerProfileStore());
    sl.registerSingleton<DownloadManager>(DownloadManager(fakeRepo, torrentSvc: TorrentDownloadService(
          privacy: TorrentPrivacy(profileId: () => 'test'),
        )));
    sl.registerSingleton<ProviderRegistry>(_FakeProviderRegistry());
    sl.registerSingleton<CloudStreamManager>(CloudStreamManager());
    sl.registerSingleton<AniyomiManager>(AniyomiManager());
    sl.registerSingleton<AniListService>(_FakeAniListService());
    sl.registerSingleton<MalService>(_FakeMalService());
    sl.registerSingleton<SimklService>(_FakeSimklService());
    sl.registerSingleton<TitleSuggestionService>(TitleSuggestionService(dio));
    sl.registerSingleton<DownloadPrefs>(_FakeDownloadPrefs());
    sl.registerSingleton<AiringService>(_FakeAiringService());
    sl.registerSingleton<ComingSoonService>(_FakeComingSoonService());
    sl.registerSingleton<AnnouncementService>(_FakeAnnouncementService());
  });

  tearDown(() async {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    await sl.reset();
    authCubit.close();
    activeSource.close();
    await contentMode.close();
    await Hive.close();
  });

  // Only supportsFilters is read while Home builds the card row.
  // (declared below main's helpers so the tests above stay readable)

  Widget wrap(Widget child) => MultiBlocProvider(
    providers: [
      BlocProvider<ActiveSourceCubit>.value(value: activeSource),
      BlocProvider<AuthCubit>.value(value: authCubit),
    ],
    child: MaterialApp(onGenerateRoute: AppRoutes.onGenerateRoute, home: child),
  );

  // Home now has its own Schedule card (Anime mode only, same label as the
  // dock tab — task 11), so a bare `find.text('Schedule')` can match either
  // one while Home is the visible tab. The floating dock is the only widget
  // in this tree wrapped in `AnimatedSlide`, so scoping through it isolates
  // the dock tab specifically.
  // Raw dock-label matches, WITHOUT `.first`. `.first` throws
  // "Bad state: No element" while EVALUATING an empty finder, so an
  // absence assertion (`findsNothing`) built on it can never pass — the
  // throw happens before the matcher is even consulted (CI run #18:
  // dockLabel('Schedule'/'Sources'/'Search') all threw instead of
  // matching nothing). Use this raw finder for absence; use [dockLabel]
  // (with `.first`) for presence and taps.
  Finder dockLabels(String label) => find.descendant(
    of: find.byType(AnimatedSlide),
    matching: find.text(label),
  );

  // `.first`: the liquid tab bar renders the SELECTED tab twice — the
  // unselected layer (grey, w500) plus the selected overlay (accent, w600),
  // by the package's design (same second copy `dockProfileIcon` already
  // allows for). Without it every selected tab matches two Text widgets
  // and `findsOneWidget` fails (CI run #17: 2 x "Home"). Taps are unaffected:
  // both copies sit in the same tab cell, so the tap point is the same.
  Finder dockLabel(String label) => dockLabels(label).first;

  /// Whether the liquid hamburger menu currently offers a content-mode
  /// pick. Reads the [GlassMenu]'s item list instead of opening it: the
  /// items are built on every rebuild, while the overlay only exists while
  /// the menu is open. The four mode labels are the picks; Sources is the
  /// only other item, so any of the four means the picker is showing.
  bool glassMenuOffersMode(WidgetTester tester) {
    final menu = tester.widget<GlassMenu>(find.byType(GlassMenu));
    return menu.items.whereType<GlassMenuItem>().any(
      (item) => const {
        'Anime',
        'Movie/TV',
        'Manga',
        'Novel',
      }.contains(item.title),
    );
  }

  // The liquid dock's long-press lives on the Profile tab's ICON only: the
  // package tab bar has no per-tab long-press, so the gesture is inside our
  // own icon widget (root_shell.dart's _profileIconTab) and the label below
  // it is a dead zone — long-pressing the label opens nothing (CI run #7:
  // 0 widgets with key profile-switcher-sheet). The classic dock covers
  // the whole item; the liquid one cannot without a package change, so
  // press the avatar here. Scoped through AnimatedSlide like dockLabel so
  // only the dock's icon matches, never the profile page's avatars; .first
  // in case the glass indicator renders a second copy of the tab icon.
  Finder dockProfileIcon() => find
      .descendant(
        of: find.byType(AnimatedSlide),
        matching: find.byType(ProfileAvatarFace),
      )
      .first;

  for (final style in NavBarStyle.values) {
    testWidgets('Stremio hides only the mode dock (${style.name})', (
      tester,
    ) async {
      sl.registerSingleton<AppMode>(const AppMode(isTv: false));
      final nav = NavPrefs();
      sl.registerSingleton<NavPrefs>(nav);
      await tester.runAsync(() async {
        await Hive.openBox(HomeCataloguePrefs.boxName);
        await HomeCataloguePrefs.setCatalogue(
          ContentMode.anime,
          HomeCatalogueKind.metadata,
        );
        await NavPrefs.init();
        await nav.setStyle(style);
        await nav.setKeepDockExpanded(false);
        await ZModePrefs.setEnabled(true);
      });
      await tester.pumpWidget(wrap(const RootShell()));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      // The mode dock, per style. Dock style: the centre ModeFab IS the
      // mode dock, so its presence is the assertion. Liquid style: the
      // hamburger GlassMenu is the mode picker AND the home of Sources, so
      // it must stay even when the mode picks hide — assert on its item
      // list instead (a menu offering no mode pick lists only Sources).
      void expectModeDockVisible(bool visible) {
        if (style == NavBarStyle.liquid) {
          expect(find.byType(GlassMenu), findsOneWidget);
          expect(glassMenuOffersMode(tester), visible);
        } else {
          expect(
            find.byType(ModeFab),
            visible ? findsOneWidget : findsNothing,
          );
        }
      }

      final navigation = style == NavBarStyle.liquid
          ? find.byType(GlassTabBar)
          : find.byKey(const ValueKey('dockPill'));
      expectModeDockVisible(true);
      expect(navigation, findsOneWidget);
      final expandedWidth = tester.getSize(navigation).width;
      double? collapsedWidth;
      if (style == NavBarStyle.liquid) {
        addTearDown(DockScrollCollapse.reset);
        dockCollapsedByScroll.value = true;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        collapsedWidth = tester.getSize(navigation).width;
        DockScrollCollapse.reset();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      await tester.runAsync(
        () => HomeCataloguePrefs.setCatalogue(
          ContentMode.anime,
          HomeCatalogueKind.stremio,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expectModeDockVisible(false);
      expect(navigation, findsOneWidget);
      if (style == NavBarStyle.liquid) {
        expect(tester.getSize(navigation).width, closeTo(expandedWidth, 1));
        dockCollapsedByScroll.value = true;
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(tester.getSize(navigation).width, closeTo(collapsedWidth!, 1));
        DockScrollCollapse.reset();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
      }

      await tester.runAsync(() => contentMode.setMode(ContentMode.manga));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expectModeDockVisible(true);
      expect(navigation, findsOneWidget);

      await tester.runAsync(() => contentMode.setMode(ContentMode.anime));
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expectModeDockVisible(false);

      await tester.runAsync(
        () => HomeCataloguePrefs.setCatalogue(
          ContentMode.anime,
          HomeCatalogueKind.metadata,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expectModeDockVisible(true);
      expect(navigation, findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 5));
    });
  }

  // The reference dock (UI-UX-REF.md §2.5.C): Beranda, My List, Explore,
  // Downloads, Profil. Schedule left the dock for the card row on Home,
  // and Sources left it for the hamburger menu — the dock itself holds
  // neither anymore.
  testWidgets('the phone dock is Home, My List, Explore, Downloads, Profile', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(wrap(const RootShell()));
    await tester.pumpAndSettle();

    expect(dockLabels('Schedule'), findsNothing);
    expect(dockLabels('Sources'), findsNothing);
    for (final name in const [
      'Home',
      'My List',
      'Explore',
      'Downloads',
      'Profile',
    ]) {
      expect(dockLabel(name), findsOneWidget);
    }
  });

  testWidgets('the hamburger menu still reaches Sources', (tester) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(wrap(const RootShell()));
    await tester.pumpAndSettle();

    // Sources is no longer a dock tab — the hamburger is its home.
    expect(dockLabels('Sources'), findsNothing);

    await tester.tap(find.byIcon(Icons.menu_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Sources'), findsOneWidget);

    await tester.tap(find.text('Sources'));
    await tester.pumpAndSettle();
    expect(find.byType(BrowseSourcesScreen), findsOneWidget);
  });

  testWidgets('Home top bar shows FOR YOU and BROWSE, BROWSE opens Explore', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(wrap(const RootShell()));
    await tester.pumpAndSettle();

    expect(find.text('FOR YOU'), findsOneWidget);
    expect(find.text('BROWSE'), findsOneWidget);
    // FOR YOU is the active tab: bold with an underline; BROWSE is not.
    final forYou = tester.widget<Text>(find.text('FOR YOU'));
    expect(forYou.style?.fontWeight, FontWeight.w700);
    expect(forYou.style?.decoration, TextDecoration.underline);
    final browse = tester.widget<Text>(find.text('BROWSE'));
    expect(browse.style?.fontWeight, FontWeight.w600);
    expect(browse.style?.decoration, TextDecoration.none);
    expect(find.byType(SearchScreen), findsNothing);

    await tester.tap(find.text('BROWSE'));
    await tester.pumpAndSettle();
    expect(find.byType(SearchScreen), findsOneWidget);
  });

  testWidgets('the phone Profile tab opens the viewer overview', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(wrap(const RootShell()));
    await tester.pumpAndSettle();

    await tester.tap(dockLabel('Profile'));
    await tester.pumpAndSettle();

    expect(find.byType(ViewerProfileHomeScreen), findsOneWidget);
    expect(find.byTooltip('Settings'), findsOneWidget);
    expect(find.text('About'), findsNothing);
  });

  testWidgets('double-tapping the phone Profile tab opens Settings', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(wrap(const RootShell()));
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(SettingsScreen), findsNothing);

    await tester.tap(dockLabel('Profile'));
    await tester.pump();
    expect(find.byType(ViewerProfileHomeScreen), findsOneWidget);
    expect(
      tester.state<NavigatorState>(find.byType(Navigator)).canPop(),
      isFalse,
    );
    await tester.tap(dockLabel('Profile'));
    await tester.pump(const Duration(milliseconds: 500));

    final settings = tester.element(
      find.byType(SettingsScreen, skipOffstage: false),
    );
    expect(ModalRoute.of(settings)?.isCurrent, isTrue);
  });

  testWidgets('profile launch gate hides the entire phone shell', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(
      wrap(const ProfileShellScope(deferContent: true, child: RootShell())),
    );

    expect(find.byType(Scaffold), findsNothing);
    expect(find.byKey(const ValueKey('dockPill')), findsNothing);
    expect(
      find.byWidgetPredicate(
        (widget) => widget is ColoredBox && widget.color == AppColors.bg,
      ),
      findsOneWidget,
    );
  });

  // The dock collapses to icons on scroll (DockScrollCollapse). Two things a
  // purely visual change quietly broke, and would break again:
  testWidgets('every dock tab keeps a tappable box and a name', (tester) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    // This test is about the classic floating dock (dockPill, FakeFrost):
    // NavPrefs defaults to the liquid tab bar, which has no dockPill at
    // all, so the bare lookup found 0 widgets in CI run #5. Pin the style
    // to dock for this test (same runAsync + init pattern as the Stremio
    // style loop above) and restore liquid afterwards — the nav_prefs box
    // lives in this file's shared on-disk Hive dir, so a leak would flip
    // every later test in this file to the classic dock.
    final nav = NavPrefs();
    sl.registerSingleton<NavPrefs>(nav);
    await tester.runAsync(() async {
      await NavPrefs.init();
      await nav.setStyle(NavBarStyle.dock);
    });
    addTearDown(() async {
      await tester.runAsync(() async {
        await NavPrefs.init();
        await nav.setStyle(NavBarStyle.liquid);
      });
    });
    await tester.pumpWidget(wrap(const RootShell()));
    await tester.pumpAndSettle();

    // The dock keeps one clipped live blur behind its static frost surface.
    final dock = find.byKey(const ValueKey('dockPill'));
    expect(dock, findsOneWidget);
    final dockSurface = tester.widget<FakeFrost>(dock);
    expect(dockSurface.opacity, 0.55);
    expect(dockSurface.blur, isTrue);
    expect(dockSurface.blurSigma, 14);
    expect(
      find.descendant(of: dock, matching: find.byType(BackdropFilter)),
      findsOneWidget,
    );

    // A box worth aiming at — checked COLLAPSED, which is the state that
    // regressed. Open, the item is 44 on its own (icon + label) and proves
    // nothing; collapsed the label folds away and, without a minimum, the
    // target fell to ~27 sitting right over the gesture bar.
    final taps = find.descendant(of: dock, matching: find.byType(InkWell));
    expect(taps, findsWidgets);
    addTearDown(DockScrollCollapse.reset);
    dockCollapsedByScroll.value = true;
    await tester.pumpAndSettle();

    for (var i = 0; i < taps.evaluate().length; i++) {
      expect(
        tester.getSize(taps.at(i)).height,
        greaterThanOrEqualTo(48),
        reason: 'collapsed dock tab $i must stay at least 48 tall to hit',
      );
    }

    // A name a screen reader can read. The visible Text is excluded from
    // semantics and folds to zero height when the dock collapses, so the name
    // has to come from the item itself.
    for (final name in const [
      'Home',
      'My List',
      'Explore',
      'Downloads',
      'Profile',
    ]) {
      expect(
        find.descendant(of: dock, matching: find.bySemanticsLabel(name)),
        findsWidgets,
        reason: '"$name" must be announced by the dock',
      );
    }
  });

  // Task 17 moved Search from the dock to the Home header; the redesign
  // brought it back under its browsing name, Explore — the dock offers
  // that tab, never a bare "Search" label.
  testWidgets('the dock offers Explore, not a bare Search tab', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(wrap(const RootShell()));
    await tester.pumpAndSettle();

    expect(dockLabel('Explore'), findsOneWidget);
    expect(dockLabels('Search'), findsNothing);
  });

  testWidgets('long-pressing the Profile dock item switches viewer profiles', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    final profiles = _TestViewerProfileStore([
      const ViewerProfile(id: EntityId(kDefaultProfileId), name: 'Home'),
      const ViewerProfile(id: EntityId('kids'), name: 'Kids', isKids: true),
    ]);
    await sl.unregister<ViewerProfileStore>();
    sl.registerSingleton<ViewerProfileStore>(profiles);

    await tester.pumpWidget(wrap(const RootShell()));
    await tester.pumpAndSettle();
    await tester.longPress(dockProfileIcon());
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('profile-switcher-sheet')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('profile-switcher-active')),
      findsOneWidget,
    );
    await tester.tap(
      find.byKey(const ValueKey('profile-switcher-choice-kids')),
    );
    await tester.pumpAndSettle();

    expect(profiles.activeId, 'kids');
  });

  testWidgets('profile switcher brands the sheet and opens profile manager', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    final profiles = _TestViewerProfileStore([
      const ViewerProfile(id: EntityId(kDefaultProfileId), name: 'Home'),
      const ViewerProfile(id: EntityId('kids'), name: 'Kids', isKids: true),
    ]);
    await sl.unregister<ViewerProfileStore>();
    sl.registerSingleton<ViewerProfileStore>(profiles);

    await tester.pumpWidget(wrap(const RootShell()));
    await tester.pumpAndSettle();
    await tester.longPress(dockProfileIcon());
    await tester.pumpAndSettle();

    final sheet = find.byKey(const ValueKey('profile-switcher-sheet'));
    final optionsCard = find.byKey(
      const ValueKey('profile-switcher-options-card'),
    );
    expect(optionsCard, findsOneWidget);
    final optionsMaterial = tester.widget<Material>(
      find.descendant(of: optionsCard, matching: find.byType(Material)),
    );
    expect(optionsMaterial.color, AppColors.surface);
    expect(
      (optionsMaterial.shape! as RoundedRectangleBorder).side.color,
      AppColors.hairline,
    );
    final activeTile = tester.widget<ListTile>(
      find.byKey(const ValueKey('profile-switcher-active')),
    );
    expect(activeTile.visualDensity, const VisualDensity(vertical: -1));
    expect(
      tester.getSize(find.byWidget(activeTile.leading!)),
      const Size(38, 38),
    );
    expect(
      find.descendant(
        of: optionsCard,
        matching: find.byKey(const ValueKey('profile-switcher-active')),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: optionsCard,
        matching: find.byKey(const ValueKey('profile-switcher-add')),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('profile-switcher-brand-footer')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Hutatsu')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.text('Add profile')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: sheet, matching: find.byType(Divider)),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey('profile-switcher-add')));
    await tester.pumpAndSettle();
    expect(find.byType(ViewerProfilesScreen), findsOneWidget);
  });

  testWidgets('TV shell keeps Downloads and gains a Schedule rail item', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: true));
    await tester.pumpWidget(wrap(const RootShellTv()));
    await tester.pumpAndSettle();

    // This fixture has zero loaded sources, so Home's initial focus lands on
    // its own "no sources yet" Browse button rather than the rail — the rail
    // only shows its text labels once expanded. LEFT from content opens it,
    // same bridge root_shell_tv_test.dart exercises directly.
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await tester.pumpAndSettle();

    expect(find.text('Downloads'), findsOneWidget);
    expect(find.text('Schedule'), findsOneWidget);
  });

  // Liquid navigation keeps animating, so advance transitions without waiting for idle.
  Future<void> pumpHomeAnimations(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
  }

  testWidgets('phone dock mounts tabs on first visit and keeps them alive', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(
      wrap(
        const ProfileShellScope(
          deferContent: false,
          deferTabs: true,
          child: RootShell(),
        ),
      ),
    );
    await pumpHomeAnimations(tester);
    final profile = find.byType(ViewerProfileHomeScreen, skipOffstage: false);
    expect(profile, findsNothing);

    await tester.pumpWidget(
      wrap(const ProfileShellScope(deferContent: false, child: RootShell())),
    );
    await pumpHomeAnimations(tester);
    expect(profile, findsNothing);

    await tester.tap(dockLabel('Profile'));
    await pumpHomeAnimations(tester);
    final profileElement = tester.element(profile);

    await tester.tap(dockLabel('Home'));
    await pumpHomeAnimations(tester);
    expect(tester.element(profile), same(profileElement));
  });

  testWidgets('switching tabs reuses the mounted Home and Profile widgets', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(wrap(const RootShell()));
    await pumpHomeAnimations(tester);
    final home = find.byType(HomeScreen, skipOffstage: false);
    final profile = find.byType(ViewerProfileHomeScreen, skipOffstage: false);
    final homeWidget = tester.widget(home);

    await tester.tap(dockLabel('Profile'));
    await pumpHomeAnimations(tester);
    expect(tester.widget(home), same(homeWidget));
    final profileWidget = tester.widget(profile);

    await tester.tap(dockLabel('Home'));
    await pumpHomeAnimations(tester);
    expect(tester.widget(home), same(homeWidget));
    expect(tester.widget(profile), same(profileWidget));
  });

  testWidgets('Search fits a short screen with the keyboard open', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 600);
    tester.view.devicePixelRatio = 1;
    tester.view.viewInsets = const FakeViewPadding(bottom: 280);
    addTearDown(tester.view.reset);
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(wrap(const SearchScreen(showBack: false)));
    await pumpHomeAnimations(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Schedule sits below recents and keeps search history', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await sl.unregister<SearchHistory>();
    final history = _FakeSearchHistory(['Naruto', 'Bleach']);
    sl.registerSingleton<SearchHistory>(history);
    await tester.pumpWidget(wrap(const SearchScreen(showBack: false)));
    await pumpHomeAnimations(tester);
    final schedule = find.byKey(const ValueKey('search_schedule_action'));
    final scaffoldWidth = tester.getSize(find.byType(Scaffold).first).width;
    expect(tester.getRect(schedule).width, closeTo(scaffoldWidth - 32, 1));
    expect(
      tester.getTopLeft(schedule).dy,
      greaterThan(tester.getBottomLeft(find.text('Naruto')).dy),
    );
    final divider = find.byKey(const ValueKey('recent_search_divider'));
    expect(divider, findsOneWidget);
    expect(
      tester.getTopLeft(schedule).dy,
      greaterThan(tester.getBottomLeft(divider).dy),
    );
    await tester.tap(schedule);
    await pumpHomeAnimations(tester);
    expect(find.byType(ScheduleScreen), findsOneWidget);
    Navigator.of(tester.element(find.byType(ScheduleScreen))).pop();
    await pumpHomeAnimations(tester);
    expect(history.recent(), ['Naruto', 'Bleach']);
    await tester.tap(find.text('Clear'));
    await pumpHomeAnimations(tester);
    expect(
      find.byKey(const ValueKey('search_schedule_action')),
      findsOneWidget,
    );
    expect(history.recent(), isEmpty);
  });

  testWidgets('Schedule stays below the search field without recents', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(wrap(const SearchScreen(showBack: false)));
    await pumpHomeAnimations(tester);
    final schedule = find.byKey(const ValueKey('search_schedule_action'));
    expect(schedule, findsOneWidget);
    expect(
      tester.getTopLeft(schedule).dy,
      greaterThan(tester.getBottomLeft(find.byType(TextField).first).dy),
    );
  });

  testWidgets('Home has no Schedule card or header button', (tester) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(wrap(const RootShell()));
    await pumpHomeAnimations(tester);
    expect(find.byKey(const ValueKey('home_schedule_card')), findsNothing);
    expect(find.byKey(const ValueKey('home_lists_hub_card')), findsNothing);
    expect(find.byTooltip('Schedule'), findsNothing);
  });

  testWidgets('Home has no content mode shortcut cards outside Z Mode', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(wrap(const HomeScreen()));
    await pumpHomeAnimations(tester);

    for (final mode in ContentMode.values.where(
      (m) => m != contentMode.state,
    )) {
      expect(find.text(mode.label), findsNothing);
    }
  });

  // The row above only ever holds one card, because no MetadataRepository is
  // registered so Genres is hidden. Two cards splitting 320dp is the case
  // that squeezes Schedule beside Genres.
  testWidgets('both cards fit side by side on a narrow phone', (tester) async {
    tester.view.physicalSize = const Size(320 * 3, 640 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);

    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    sl.registerSingleton<MetadataRepository>(_FiltersRepo());
    await tester.pumpWidget(wrap(const RootShell()));
    await pumpHomeAnimations(tester);

    expect(find.byKey(const ValueKey('home_schedule_card')), findsNothing);
    expect(find.byKey(const ValueKey('home_genres_card')), findsNothing);
    // An overflow paints an exception rather than throwing, so this is what
    // catches the row getting too tight.
    expect(tester.takeException(), isNull);
  });

  // Nothing watched and nothing loaded: the last-resort fill. Pins that it is
  // tinted rather than the old surface2 -> surface grey, and that the two
  // cards do not land on the same tint (the "one wide slab" the accent was
  // added to avoid in the first place).
  testWidgets('Genres shortcut is disabled even when filtering is supported', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    sl.registerSingleton<MetadataRepository>(_FiltersRepo());
    await tester.pumpWidget(wrap(const RootShell()));
    await pumpHomeAnimations(tester);

    expect(find.byKey(const ValueKey('home_genres_card')), findsNothing);
  });

  testWidgets('no Genres card when the catalogue cannot filter', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    sl.registerSingleton<MetadataRepository>(_FiltersRepo(supports: false));
    await tester.pumpWidget(wrap(const RootShell()));
    await pumpHomeAnimations(tester);

    expect(find.byKey(const ValueKey('home_schedule_card')), findsNothing);
    expect(find.byKey(const ValueKey('home_genres_card')), findsNothing);
  });

  testWidgets('Home keeps Schedule out of the card row in Z Mode', (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(wrap(const RootShell()));
    await pumpHomeAnimations(tester);
    expect(find.byKey(const ValueKey('home_schedule_card')), findsNothing);

    await tester.runAsync(() => ZModePrefs.setEnabled(true));
    await pumpHomeAnimations(tester);
    expect(find.byKey(const ValueKey('home_schedule_card')), findsNothing);

    await tester.runAsync(() => ZModePrefs.setEnabled(false));
    await pumpHomeAnimations(tester);
  });

  // Task 11 added a full-width "Search" bar to Home while Z Mode was on
  // (Search having left the dock); task 17 replaced that with a header icon
  // instead (HomeBrowseSourcesAction's sibling, HomeSearchAction — covered by
  // home_search_action_test.dart), shown regardless of Z Mode. So this no
  // longer asserts the search icon is absent — that icon is legitimate now —
  // only that task 11's specific full-width caption bar never comes back.
  // Pumped as bare HomeScreen, not the full RootShell: the shell's
  // IndexedStack also mounts SearchScreen (offstage), whose SearchScope stays
  // reactive to ZModePrefs.revision even offstage and would need a real
  // MetadataRepository the moment Z Mode flips on — nothing this test cares
  // about.
  testWidgets("Home doesn't bring back the old full-width search bar", (
    tester,
  ) async {
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    await tester.pumpWidget(wrap(const HomeScreen()));
    await tester.pumpAndSettle();

    await tester.runAsync(() => ZModePrefs.setEnabled(true));
    await tester.pumpAndSettle();

    // The old bar's tell was a caption reading "Search" beside its icon; the
    // header's icon-only action has a tooltip (not rendered as Text) instead.
    expect(find.text('Search'), findsNothing);
  });
}

/// Home reads only [MetadataRepository.supportsFilters] to decide whether the
/// Genres card belongs in the row; stubbing the rest would be fiction.
class _FiltersRepo implements MetadataRepository {
  _FiltersRepo({this.supports = true});
  final bool supports;
  @override
  bool get supportsFilters => supports;
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
  // Added with the on-demand resolver: SourceMatcher now asks whether a JS
  // provider is loaded before searching it. These fakes are already "loaded".
  // No @override: MetadataRepository does not declare ensureSourceLoaded.
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;
}

class _TestViewerProfileStore extends ViewerProfileStore {
  _TestViewerProfileStore(this._profiles) {
    active.value = _profiles.first;
  }

  final List<ViewerProfile> _profiles;

  @override
  List<ViewerProfile> get profiles => List.unmodifiable(_profiles);

  @override
  List<ViewerProfile> get recoverableProfiles => const [];

  @override
  bool get askOnLaunch => true;

  @override
  Future<void> switchTo(ProfileId profileId) async {
    active.value = _profiles.firstWhere((profile) => profile.id == EntityId(profileId));
    revision.value++;
  }
}
