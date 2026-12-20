// Ronde 9: the central route table.
//
// Every route in [AppRoutes] must resolve through [AppRoutes.onGenerateRoute]
// to the screen it replaced, with its arguments parsed in the one place.
// The page is built (not pumped): constructing the widget proves the table
// hands the screen the right arguments, without pulling in the screen's
// own data dependencies (GetIt, Hive, network), which the screen's own
// widget tests already cover.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/person.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/playback/series_groups.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/share/local_video_link.dart';
import 'package:hutatsu/features/player/local_video_route.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/features/auth/auth_screens.dart';
import 'package:hutatsu/features/auth/auth_screens_tv.dart';
import 'package:hutatsu/features/auth/pair_tv_screen.dart';
import 'package:hutatsu/features/auth/send_trackers_to_tv_screen.dart';
import 'package:hutatsu/features/auth/tv_pair_screen.dart';
import 'package:hutatsu/features/backup/backup_screen.dart';
import 'package:hutatsu/features/companion/companion_settings_screen.dart';
import 'package:hutatsu/features/detail/detail_screen.dart';
import 'package:hutatsu/features/downloads/downloads_screen.dart';
import 'package:hutatsu/features/history/history_screen.dart';
import 'package:hutatsu/features/home/arrange_tabs_screen.dart';
import 'package:hutatsu/features/home/genres_screen_tv.dart';
import 'package:hutatsu/features/home/my_list_screen.dart';
import 'package:hutatsu/features/home/search_screen.dart';
import 'package:hutatsu/features/home/see_all_screen.dart';
import 'package:hutatsu/features/home/see_all_screen_tv.dart';
import 'package:hutatsu/features/home/series_screen.dart';
import 'package:hutatsu/features/notify/subscriptions_screen.dart';
import 'package:hutatsu/features/onboarding/onboarding_screen.dart';
import 'package:hutatsu/features/people/person_page.dart';
import 'package:hutatsu/features/player/drm_player_screen.dart';
import 'package:hutatsu/features/player/player_screen.dart';
import 'package:hutatsu/features/player/tv_exo_player_screen.dart';
import 'package:hutatsu/features/profiles/viewer_profile_editor_screen.dart';
import 'package:hutatsu/features/profiles/viewer_profiles_screen.dart';
import 'package:hutatsu/features/schedule/schedule_screen.dart';
import 'package:hutatsu/features/search/browse_source_screen.dart';
import 'package:hutatsu/features/search/browse_source_screen_tv.dart';
import 'package:hutatsu/features/search/browse_sources_screen.dart';
import 'package:hutatsu/features/search/browse_sources_screen_tv.dart';
import 'package:hutatsu/features/downloads/download_location_screen.dart';
import 'package:hutatsu/features/settings/settings_screen.dart';
import 'package:hutatsu/features/settings/streaming_services_screen.dart';
import 'package:hutatsu/features/settings/streaming_services_screen_tv.dart';
import 'package:hutatsu/features/sources/aniyomi_sources_screen.dart';
import 'package:hutatsu/features/sources/cloudstream_sources_screen.dart';
import 'package:hutatsu/features/sources/hutatsu_sources_screen.dart';
import 'package:hutatsu/features/sources/lnreader_sources_screen.dart';
import 'package:hutatsu/features/sources/mangayomi_sources_screen.dart';
import 'package:hutatsu/features/sources/mihon_sources_screen.dart';
import 'package:hutatsu/features/sources/providers_hub_screen.dart';
import 'package:hutatsu/features/sources/source_prefs_screen.dart';
import 'package:hutatsu/features/sources/source_settings_screen.dart';
import 'package:hutatsu/features/sources/stremio_sources_screen.dart';
import 'package:hutatsu/features/trailer/trailer_screen.dart';
import 'package:hutatsu/features/watch_together/model/room_state.dart';
import 'package:hutatsu/features/watch_together/ui/host_choosing_screen.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _marker = SizedBox(key: ValueKey('route-test-marker'));

/// Minimal [SourceRepository] stub: the party-player factory reads the
/// repository from GetIt at route-build time, but this test only proves the
/// table hands the factory the room — never that the repository resolves.
class _StubSourceRepository implements SourceRepository {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

MediaItem _item(EntityId id) => MediaItem(
      id: EntityId(id),
      title: 'Title $id',
      url: WebUrl('https://example.test/$id'),
      type: ProviderType.anime,
      sourceId: SourceId('test'),
    );

RoomState _room() => const RoomState(
      code: 'ABC123',
      hostId: HostId('host-1'),
      hostName: 'Host',
      hostAvatar: ImageUrl(''),
      sourceId: SourceId('test'),
      sourceLabel: 'Test',
      showUrl: ShowUrl('https://example.test/show'),
      showTitle: 'Show',
      cover: ImageUrl(''),
      episodeId: EpisodeId('ep-1'),
      episodeNumber: 1,
      episodeUrl: EpisodeUrl('https://example.test/ep1'),
      category: 'sub',
      malId: null,
      tmdbId: null,
      positionMs: 0,
      playing: false,
      rate: 1,
      updatedAt: 0,
      status: 'lobby',
    );

void main() {
  late BuildContext ctx;

  // Two factories read services from GetIt while building their page
  // (LocalVideoLink: ResumeStore; the party-player factory: the repository,
  // ResumeStore and WatchHistory). Register light stand-ins once; the real
  // services are covered by their own tests.
  setUpAll(() {
    // Boot wiring normally registers this in core/di (audit R19).
    LocalVideoLink.routeBuilder = localVideoRoute;
    final sl = GetIt.instance;
    if (!sl.isRegistered<ResumeStore>()) {
      sl.registerSingleton<ResumeStore>(ResumeStore());
    }
    if (!sl.isRegistered<WatchHistory>()) {
      sl.registerSingleton<WatchHistory>(
        WatchHistory(SupabaseService(), () => null),
      );
    }
    if (!sl.isRegistered<SourceRepository>()) {
      sl.registerSingleton<SourceRepository>(_StubSourceRepository());
    }
  });

  tearDownAll(() async {
    await GetIt.instance.reset();
  });

  // Captures a BuildContext by pumping a trivial app once per test file run.
  Future<void> captureContext(WidgetTester tester) async {
    late BuildContext captured;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) {
              captured = context;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    ctx = captured;
  }

  // PageRoute.buildPage wraps the screen in Semantics; PageRouteBuilder
  // adds a DisplayFeatureSubScreen in between, MaterialPageRoute does not,
  // and EpisodePlayerRoute wraps its content in a KeyedSubtree. Unwrap all
  // route-level wrappers to reach the screen the table built.
  Widget buildPage(Route<dynamic> route) {
    Widget page = (route as PageRoute<dynamic>).buildPage(
      ctx,
      const AlwaysStoppedAnimation<double>(1),
      const AlwaysStoppedAnimation<double>(1),
    );
    while (true) {
      if (page is Semantics) {
        page = page.child!;
      } else if (page is DisplayFeatureSubScreen) {
        page = page.child;
      } else if (page is KeyedSubtree) {
        page = page.child;
      } else {
        return page;
      }
    }
  }

  void expectResolves(String name, Object? args, Type screen) {
    final route = AppRoutes.onGenerateRoute(
      RouteSettings(name: name, arguments: args),
    );
    expect(route, isNotNull, reason: '$name should resolve');
    if (name == AppRoutes.cover) {
      // /cover is a blank overlay, not a screen: it deliberately stays
      // unnamed (ronde 13) so the observer skips it instead of logging a
      // screen_view for an invisible route.
      expect(route!.settings.name, isNull, reason: name);
    } else {
      // Ronde 13: the table stamps the static name onto the route, so the
      // analytics observer logs a screen_view for exactly this destination.
      expect(route!.settings.name, name, reason: name);
    }
    // The caller arguments ride along untouched in settings.
    expect(route.settings.arguments, same(args), reason: name);
    expect(buildPage(route).runtimeType, screen, reason: name);
  }

  // The /detail route is a Cue route: its buildPage reads the route's
  // animation controller, which only exists once the route is installed in
  // a Navigator. Building the page standalone would need the full Detail
  // screen harness, so here we prove the table returns the Cue factory
  // route (the fade transition) rather than a plain page route.
  void expectResolvesCue(String name, Object? args) {
    final route = AppRoutes.onGenerateRoute(
      RouteSettings(name: name, arguments: args),
    );
    expect(route, isNotNull, reason: '$name should resolve');
    expect(route!.settings.name, name, reason: name);
    expect(route.settings.arguments, same(args), reason: name);
    expect(route, isA<PageRouteBuilder<void>>(), reason: name);
    expect(route, isNot(isA<MaterialPageRoute<void>>()), reason: name);
  }

  group('every route resolves to its screen', () {
    testWidgets('all 64 routes resolve', (tester) async {
      await captureContext(tester);
      // 62 routes build their page directly; /detail and /party-player are
      // asserted separately below (Cue route, PopScope wrapper).
      final cases = <(String, Object?, Type)>[
        (
          AppRoutes.detailPlain,
          DetailRouteArgs(item: _item(EntityId('1'))),
          DetailScreen,
        ),
        (
          AppRoutes.player,
          PlayerRouteArgs(builder: (_) => _marker),
          SizedBox,
        ),
        (
          AppRoutes.localVideo,
          LocalVideoRouteArgs(uri: Uri.parse('file:///x.mp4')),
          // LocalVideoLink.route builds the player for the one file.
          PlayerScreen,
        ),
        (AppRoutes.search, const SearchRouteArgs(), SearchScreen),
        (
          AppRoutes.seeAll,
          SeeAllRouteArgs(title: 'T', items: const [], onTap: (_) {}),
          SeeAllScreen,
        ),
        (
          AppRoutes.seeAllTv,
          SeeAllTvRouteArgs(title: 'T', items: const [], onTap: (_) {}),
          SeeAllScreenTv,
        ),
        (AppRoutes.settings, const SettingsRouteArgs(), SettingsScreen),
        (AppRoutes.settingsPlain, null, SettingsScreen),
        (
          AppRoutes.settingsLeaf,
          SettingsLeafRouteArgs(builder: (_) => _marker),
          SizedBox,
        ),
        (
          AppRoutes.profilePicker,
          ProfilePickerRouteArgs(reduceMotion: false, builder: (_) => _marker),
          SizedBox,
        ),
        (AppRoutes.pairTv, const PairTvRouteArgs(), PairTvScreen),
        (
          AppRoutes.sendTrackers,
          const SendTrackersRouteArgs(),
          SendTrackersToTvScreen,
        ),
        (AppRoutes.companion, const CompanionRouteArgs(), CompanionSettingsScreen),
        (
          AppRoutes.person,
          PersonRouteArgs(
            person: const PersonRef(
              id: EntityNumericId(1),
              source: PersonSource.tmdb,
              name: 'Some One',
            ),
          ),
          PersonPage,
        ),
        (AppRoutes.login, null, LoginScreen),
        (AppRoutes.loginTv, null, LoginScreenTv),
        (AppRoutes.signup, null, SignupScreen),
        (AppRoutes.signupTv, null, SignupScreenTv),
        (AppRoutes.tvPair, null, TvPairScreen),
        (AppRoutes.backup, null, BackupScreen),
        (AppRoutes.schedule, null, ScheduleScreen),
        (AppRoutes.browseSources, null, BrowseSourcesScreen),
        (AppRoutes.browseSourcesTv, null, BrowseSourcesScreenTv),
        (
          AppRoutes.browseSource,
          const BrowseSourceRouteArgs(sourceId: 's', title: 'T'),
          BrowseSourceScreen,
        ),
        (
          AppRoutes.browseSourceTv,
          const BrowseSourceRouteArgs(sourceId: 's', title: 'T'),
          BrowseSourceScreenTv,
        ),
        (AppRoutes.genresTv, const GenresTvRouteArgs(), GenresScreenTv),
        (AppRoutes.myList, const MyListRouteArgs(), MyListScreen),
        (AppRoutes.history, const HistoryRouteArgs(), HistoryScreen),
        (
          AppRoutes.series,
          SeriesRouteArgs(
            group: const SeriesGroup(id: EntityId('g'), title: 'G', position: 0),
            members: const [],
          ),
          SeriesScreen,
        ),
        (
          AppRoutes.arrangeTabs,
          const ArrangeTabsRouteArgs(
            categories: [],
            profileId: 'p',
            reading: false,
          ),
          ArrangeTabsScreen,
        ),
        (AppRoutes.streamingServices, null, StreamingServicesScreen),
        (AppRoutes.streamingServicesTv, null, StreamingServicesScreenTv),
        (AppRoutes.subscriptions, null, SubscriptionsScreen),
        (AppRoutes.downloads, null, DownloadsScreen),
        (AppRoutes.downloadLocation, null, DownloadLocationScreen),
        (
          AppRoutes.downloadedChapters,
          PageBuilderRouteArgs(builder: (_) => _marker),
          SizedBox,
        ),
        (
          AppRoutes.downloadedShow,
          PageBuilderRouteArgs(builder: (_) => _marker),
          SizedBox,
        ),
        (
          AppRoutes.reader,
          PageBuilderRouteArgs(builder: (_) => _marker),
          SizedBox,
        ),
        (
          AppRoutes.titleSearch,
          PageBuilderRouteArgs(builder: (_) => _marker),
          SizedBox,
        ),
        (
          AppRoutes.mangayomiSourcePrefs,
          PageBuilderRouteArgs(builder: (_) => _marker),
          SizedBox,
        ),
        (
          AppRoutes.drmPlayer,
          DrmPlayerRouteArgs(
            sources: const [VideoSource(url: WebUrl('https://example.test/v.mp4'))],
            initial: const VideoSource(url: WebUrl('https://example.test/v.mp4')),
          ),
          DrmPlayerScreen,
        ),
        (
          AppRoutes.tvPlayer,
          TvPlayerRouteArgs(
            sourceId: 's',
            resume: ResumeStore(),
            resolveSources: (_) async => const <VideoSource>[],
          ),
          TvExoPlayerScreen,
        ),
        (
          AppRoutes.trailer,
          const TrailerRouteArgs(videoId: 'v'),
          TrailerScreen,
        ),
        (
          AppRoutes.onboarding,
          OnboardingRouteArgs(onDone: (_) {}),
          OnboardingScreen,
        ),
        (AppRoutes.hostChoosing, null, HostChoosingScreen),
        (AppRoutes.viewerProfiles, const ViewerProfilesRouteArgs(), ViewerProfilesScreen),
        (
          AppRoutes.profileEditor,
          const ProfileEditorRouteArgs(),
          ViewerProfileEditorScreen,
        ),
        (
          AppRoutes.tvSources,
          FadePageRouteArgs(
            pageBuilder: (_, _, _) => _marker,
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
          ),
          SizedBox,
        ),
        (
          AppRoutes.metaFilters,
          FadePageRouteArgs(
            pageBuilder: (_, _, _) => _marker,
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
          ),
          SizedBox,
        ),
        (
          AppRoutes.tvScreensaver,
          FadePageRouteArgs(
            pageBuilder: (_, _, _) => _marker,
            transitionDuration: Duration.zero,
            reverseTransitionDuration: Duration.zero,
          ),
          SizedBox,
        ),
        (AppRoutes.cover, null, SizedBox),
        (
          AppRoutes.manageSource,
          const ManageSourceRouteArgs(sourceId: 'cs:x'),
          CloudStreamSourcesScreen,
        ),
        (AppRoutes.hutatsuSources, const HutatsuSourcesRouteArgs(), HutatsuSourcesScreen),
        (AppRoutes.cloudstreamSources, null, CloudStreamSourcesScreen),
        (AppRoutes.aniyomiSources, null, AniyomiSourcesScreen),
        (AppRoutes.mangayomiSources, null, MangayomiSourcesScreen),
        (AppRoutes.stremioSources, null, StremioSourcesScreen),
        (AppRoutes.mihonSources, null, MihonSourcesScreen),
        (AppRoutes.lnreaderSources, null, LnReaderSourcesScreen),
        (
          AppRoutes.sourceSettings,
          const SourceSettingsRouteArgs(
            sourceId: 's',
            repoUrl: 'r',
            displayName: 'D',
          ),
          SourceSettingsScreen,
        ),
        (
          AppRoutes.sourcePrefs,
          SourcePrefsRouteArgs(title: 'T', prefs: const [], write: (_, _) async => true),
          SourcePrefsScreen,
        ),
        (AppRoutes.providersHub, null, ProvidersHubScreen),
      ];
      expect(cases, hasLength(62));
      for (final (name, args, screen) in cases) {
        expectResolves(name, args, screen);
      }
      // /detail is a Cue route (see expectResolvesCue): resolve + factory type.
      expectResolvesCue(AppRoutes.detail, DetailRouteArgs(item: _item(EntityId('1'))));
      // /party-player builds PopScope > PlayerScreen via its factory.
      final partyRoute = AppRoutes.onGenerateRoute(
        RouteSettings(
          name: AppRoutes.partyPlayer,
          arguments: PartyPlayerRouteArgs(room: _room()),
        ),
      );
      expect(partyRoute, isNotNull, reason: AppRoutes.partyPlayer);
      expect(partyRoute!.settings.name, AppRoutes.partyPlayer,
          reason: AppRoutes.partyPlayer);
      final partyPage = buildPage(partyRoute);
      expect(partyPage, isA<PopScope>(), reason: AppRoutes.partyPlayer);
      expect(
        (partyPage as PopScope).child,
        isA<PlayerScreen>(),
        reason: AppRoutes.partyPlayer,
      );
    });
  });

  group('arguments are validated in the one place', () {
    test('wrong-type arguments resolve to null', () {
      expect(
        AppRoutes.onGenerateRoute(
          const RouteSettings(name: AppRoutes.detail, arguments: 'not-args'),
        ),
        isNull,
      );
      expect(
        AppRoutes.onGenerateRoute(
          RouteSettings(name: AppRoutes.search, arguments: DetailRouteArgs(item: _item(EntityId('1')))),
        ),
        isNull,
      );
    });

    test('missing required arguments resolve to null', () {
      expect(
        AppRoutes.onGenerateRoute(const RouteSettings(name: AppRoutes.detail)),
        isNull,
      );
      expect(
        AppRoutes.onGenerateRoute(const RouteSettings(name: AppRoutes.person)),
        isNull,
      );
      expect(
        AppRoutes.onGenerateRoute(const RouteSettings(name: AppRoutes.player)),
        isNull,
      );
    });

    test('unknown names use the same fallback as before: null', () {
      expect(
        AppRoutes.onGenerateRoute(const RouteSettings(name: '/no-such-route')),
        isNull,
      );
      expect(
        AppRoutes.onUnknownRoute(const RouteSettings(name: '/no-such-route')),
        isNull,
      );
      expect(AppRoutes.onGenerateRoute(const RouteSettings()), isNull);
      expect(AppRoutes.onUnknownRoute(const RouteSettings()), isNull);
    });

    test('optional arguments default like the direct constructors did', () {
      // /search, /settings, /companion and friends take no required args.
      expect(
        AppRoutes.onGenerateRoute(const RouteSettings(name: AppRoutes.search)),
        isNotNull,
      );
      expect(
        AppRoutes.onGenerateRoute(const RouteSettings(name: AppRoutes.settings)),
        isNotNull,
      );
      expect(
        AppRoutes.onGenerateRoute(const RouteSettings(name: AppRoutes.companion)),
        isNotNull,
      );
      expect(
        AppRoutes.onGenerateRoute(const RouteSettings(name: AppRoutes.myList)),
        isNotNull,
      );
    });
  });

  group('deep-link targets still resolve', () {
    testWidgets('detail / pair-tv / send-trackers / companion / local-video',
        (tester) async {
      await captureContext(tester);
      // hutatsu://open?…
      expectResolvesCue(AppRoutes.detail, DetailRouteArgs(item: _item(EntityId('9'))));
      // hutatsu://pair?code=…&nonce=… (and https://…/pair/, hutatsu://pair)
      expectResolves(
        AppRoutes.pairTv,
        const PairTvRouteArgs(code: 'ABC123', nonce: 'n'),
        PairTvScreen,
      );
      // hutatsu://pair?code=…&nonce=… for the trackers hand-off
      expectResolves(
        AppRoutes.sendTrackers,
        const SendTrackersRouteArgs(code: 'X', nonce: 'Y'),
        SendTrackersToTvScreen,
      );
      // hutatsu-remote://remote
      expectResolves(
        AppRoutes.companion,
        const CompanionRouteArgs(),
        CompanionSettingsScreen,
      );
      // a local file opened from outside the app
      expectResolves(
        AppRoutes.localVideo,
        LocalVideoRouteArgs(uri: Uri.parse('file:///sdcard/x.mp4')),
        PlayerScreen,
      );
    });
  });

  group('pushNamed works through a real MaterialApp', () {
    testWidgets('pushNamed /cover lands on the cover route', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: AppRoutes.onGenerateRoute,
          onUnknownRoute: AppRoutes.onUnknownRoute,
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () =>
                    Navigator.pushNamed<void>(context, AppRoutes.cover),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      // The cover route paints a full-screen SizedBox.
      expect(find.byType(SizedBox), findsWidgets);
    });
  });
}
