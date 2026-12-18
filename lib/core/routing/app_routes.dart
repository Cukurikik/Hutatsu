/// The single route table: every navigable destination in the app, in one
/// place. [MaterialApp] wires [AppRoutes.onGenerateRoute] /
/// [AppRoutes.onUnknownRoute]; call sites navigate with
/// `Navigator.pushNamed(context, AppRoutes.<name>, arguments: <Args>)` and
/// never build a [Route] for a destination inline.
///
/// Design notes (all deliberate, all behavior-preserving):
///
/// * Names are lookup keys AND the analytics screen name (ronde 13). Every
///   builder stamps `settings:` onto the route it builds — the static table
///   name plus the caller arguments, untouched — so `FirebaseAnalyticsObserver`
///   (whose default name extractor reads `routeSettings.name`) logs a
///   `screen_view` for exactly this destination on every push/pop. The name is
///   always the static table constant: never an argument, so no content id,
///   title, username, or any other user data ever reaches the route name (locked
///   by test/core/routing/app_routes_analytics_test.dart). The one exception
///   is /cover: a blank overlay, not a screen, so it stays unnamed and the
///   observer skips it.
/// * Unknown names, and arguments of the wrong type (or missing required
///   arguments), resolve to null — the same outcome as today, where there is
///   no named-route table at all and `pushNamed` to an undefined route throws.
///   No new screen is ever introduced as a fallback.
/// * Argument objects are plain data plus the callbacks the destination
///   screen already takes (`onTap`, `onLoadMore`, `write`, `resolveSources`,
///   ...). Callbacks pass through untouched; nothing is serialized, so the
///   screens are invoked exactly as before, only from one place.
/// * A few destinations cannot go through `pushNamed` because the call site
///   needs the [Route] object itself (`ProfilePickerRoute.completed`, the TV
///   screensaver `removeRoute`, the subtitle cover `removeRoute`). Those use
///   the factories below ([profilePickerRoute], [tvScreensaverRoute],
///   [coverRoute]); the route still comes from this table.
/// * Some screen constructors take parameters the table deliberately does
///   NOT forward: `SearchScreen.showBack` / `focusSignal`,
///   `SeeAllScreen` / `SeeAllScreenTv.initialFilters` / `surface`, and
///   `HistoryScreen.showBack`. No push site uses a non-default value for any
///   of them — the only non-default uses are the shell's embedded tabs
///   (`root_shell.dart`), which never go through the route table — so the
///   table builds those screens with the constructor defaults.
/// * Boot (splash to shell), the PIN dialog route, the player loading dialog
///   route and the `EpisodePlayerRoute` dock-restore are NOT in this table:
///   they are boot orchestration, dialogs, or the route class own machinery,
///   not navigable destinations. See `ROUTE-MAP-R9.md` in Hutatsu-exploration.
library;

import 'package:flutter/material.dart';

import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/person.dart';
import 'package:hutatsu/core/models/source_pref.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/category_store.dart';
import 'package:hutatsu/core/collections/smart_collection.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/playback/series_groups.dart';
import 'package:hutatsu/core/profiles/klipy_gif_service.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/share/local_video_link.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/zmode/metadata_filters.dart';
import 'package:hutatsu/core/zmode/metadata_provider_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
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
import 'package:hutatsu/features/player/episode_player_route.dart';
import 'package:hutatsu/features/player/tv_exo_player_screen.dart';
import 'package:hutatsu/features/profiles/viewer_profile_editor_screen.dart';
import 'package:hutatsu/features/profiles/viewer_profiles_screen.dart';
import 'package:hutatsu/features/schedule/schedule_screen.dart';
import 'package:hutatsu/features/search/browse_source_screen.dart';
import 'package:hutatsu/features/search/browse_source_screen_tv.dart';
import 'package:hutatsu/features/search/browse_sources_screen.dart';
import 'package:hutatsu/features/search/browse_sources_screen_tv.dart';
import 'package:hutatsu/features/settings/download_location_screen.dart';
import 'package:hutatsu/features/settings/settings_route.dart';
import 'package:hutatsu/features/settings/settings_screen.dart';
import 'package:hutatsu/features/settings/streaming_services_screen.dart';
import 'package:hutatsu/features/settings/streaming_services_screen_tv.dart';
import 'package:hutatsu/features/sources/aniyomi_sources_screen.dart';
import 'package:hutatsu/features/sources/cloudstream_sources_screen.dart';
import 'package:hutatsu/features/sources/hutatsu_sources_screen.dart';
import 'package:hutatsu/features/sources/lnreader_sources_screen.dart';
import 'package:hutatsu/features/sources/manage_source_route.dart';
import 'package:hutatsu/features/sources/mangayomi_sources_screen.dart';
import 'package:hutatsu/features/sources/mihon_sources_screen.dart';
import 'package:hutatsu/features/sources/providers_hub_screen.dart';
import 'package:hutatsu/features/sources/source_prefs_screen.dart';
import 'package:hutatsu/features/sources/source_settings_screen.dart';
import 'package:hutatsu/features/sources/stremio_sources_screen.dart';
import 'package:hutatsu/features/trailer/trailer_screen.dart';
import 'package:hutatsu/features/watch_together/model/room_state.dart';
import 'package:hutatsu/features/watch_together/ui/host_choosing_screen.dart';
import 'package:hutatsu/features/watch_together/ui/party_player_route.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Route names. One constant per destination; call sites use the constant,
// never a string literal.
abstract final class AppRoutes {
  static const String detail = '/detail';
  static const String detailPlain = '/detail-plain';
  static const String player = '/player';
  static const String localVideo = '/local-video';
  static const String search = '/search';
  static const String seeAll = '/see-all';
  static const String seeAllTv = '/see-all-tv';
  static const String settings = '/settings';
  static const String settingsPlain = '/settings-plain';
  static const String settingsLeaf = '/settings-leaf';
  static const String profilePicker = '/profile-picker';
  static const String pairTv = '/pair-tv';
  static const String sendTrackers = '/send-trackers';
  static const String companion = '/companion';
  static const String person = '/person';
  static const String login = '/login';
  static const String loginTv = '/login-tv';
  static const String signup = '/signup';
  static const String signupTv = '/signup-tv';
  static const String tvPair = '/tv-pair';
  static const String backup = '/backup';
  static const String schedule = '/schedule';
  static const String browseSources = '/browse-sources';
  static const String browseSourcesTv = '/browse-sources-tv';
  static const String browseSource = '/browse-source';
  static const String browseSourceTv = '/browse-source-tv';
  static const String genresTv = '/genres-tv';
  static const String myList = '/my-list';
  static const String history = '/history';
  static const String series = '/series';
  static const String arrangeTabs = '/arrange-tabs';
  static const String streamingServices = '/streaming-services';
  static const String streamingServicesTv = '/streaming-services-tv';
  static const String subscriptions = '/subscriptions';
  static const String downloads = '/downloads';
  static const String downloadLocation = '/download-location';
  static const String downloadedChapters = '/downloaded-chapters';
  static const String downloadedShow = '/downloaded-show';
  static const String reader = '/reader';
  static const String titleSearch = '/title-search';
  static const String mangayomiSourcePrefs = '/mangayomi-source-prefs';
  static const String drmPlayer = '/drm-player';
  static const String tvPlayer = '/tv-player';
  static const String trailer = '/trailer';
  static const String onboarding = '/onboarding';
  static const String hostChoosing = '/host-choosing';
  static const String viewerProfiles = '/viewer-profiles';
  static const String profileEditor = '/profile-editor';
  static const String tvSources = '/tv-sources';
  static const String metaFilters = '/meta-filters';
  static const String tvScreensaver = '/tv-screensaver';
  static const String partyPlayer = '/party-player';
  static const String cover = '/cover';
  static const String manageSource = '/manage-source';
  static const String hutatsuSources = '/hutatsu-sources';
  static const String cloudstreamSources = '/cloudstream-sources';
  static const String aniyomiSources = '/aniyomi-sources';
  static const String mangayomiSources = '/mangayomi-sources';
  static const String stremioSources = '/stremio-sources';
  static const String mihonSources = '/mihon-sources';
  static const String lnreaderSources = '/lnreader-sources';
  static const String sourceSettings = '/source-settings';
  static const String sourcePrefs = '/source-prefs';
  static const String providersHub = '/providers-hub';

  // The RouteSettings a table-built route carries: the static route name
  // (never any argument) plus the caller arguments, untouched.
  // FirebaseAnalyticsObserver default name extractor reads settings.name,
  // so stamping the name is what turns a push into a screen_view for exactly
  // this destination; a null name makes the observer skip the push, as every
  // route did before ronde 13.
  static RouteSettings _stamped(RouteSettings source) =>
      RouteSettings(name: source.name, arguments: source.arguments);

  // Resolves a named route from the table. Returns null for an unknown name
  // or for arguments that do not match the route (missing required
  // arguments, or the wrong arguments type) — the caller then falls through
  // to [onUnknownRoute], exactly as if the route did not exist.
  static Route<dynamic>? onGenerateRoute(RouteSettings routeSettings) {
    switch (routeSettings.name) {
      case detail:
        final args = routeSettings.arguments;
        if (args is! DetailRouteArgs) return null;
        return DetailScreen.route(args.item, prefer: args.prefer, settings: _stamped(routeSettings), initialTab: args.initialTab, initialSeason: args.initialSeason, initialCategory: args.initialCategory, initialEpisodeId: args.initialEpisodeId, initialEpisodeNumber: args.initialEpisodeNumber, initialScrollFraction: args.initialScrollFraction);
      case detailPlain:
        final args = routeSettings.arguments;
        if (args is! DetailRouteArgs) return null;
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => DetailScreen(item: args.item, prefer: args.prefer, initialTab: args.initialTab, initialSeason: args.initialSeason, initialCategory: args.initialCategory, initialEpisodeId: args.initialEpisodeId, initialEpisodeNumber: args.initialEpisodeNumber, initialScrollFraction: args.initialScrollFraction),
        );
      case player:
        final args = routeSettings.arguments;
        if (args is! PlayerRouteArgs) return null;
        return episodePlayerRoute(
          builder: args.builder,
          nativeHandoff: args.nativeHandoff,
          settings: _stamped(routeSettings),
        );
      case localVideo:
        final args = routeSettings.arguments;
        if (args is! LocalVideoRouteArgs) return null;
        return LocalVideoLink.route(args.uri, settings: _stamped(routeSettings));
      case search:
        final args = routeSettings.arguments;
        if (args != null && args is! SearchRouteArgs) return null;
        final a = (args as SearchRouteArgs?) ?? const SearchRouteArgs();
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => SearchScreen(
            initialQuery: a.initialQuery,
            initialFilters: a.initialFilters,
            forceSources: a.forceSources,
            forceMode: a.forceMode,
            fixedSourceId: SourceId.fromNullable(a.fixedSourceId),
          ),
        );
      case seeAll:
        final args = routeSettings.arguments;
        if (args is! SeeAllRouteArgs) return null;
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => SeeAllScreen(
            title: args.title,
            items: args.items,
            onTap: args.onTap,
            onLongPress: args.onLongPress,
            tagsFor: args.tagsFor,
            onLoadMore: args.onLoadMore,
            lazyFixedList: args.lazyFixedList,
            onSearch: args.onSearch,
            filterKind: args.filterKind,
          ),
        );
      case seeAllTv:
        final args = routeSettings.arguments;
        if (args is! SeeAllTvRouteArgs) return null;
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => SeeAllScreenTv(
            title: args.title,
            items: args.items,
            onTap: args.onTap,
            onLongPress: args.onLongPress,
            tagsFor: args.tagsFor,
            onLoadMore: args.onLoadMore,
            onSearch: args.onSearch,
            filterKind: args.filterKind,
          ),
        );
      case settings:
        final args = routeSettings.arguments;
        if (args != null && args is! SettingsRouteArgs) return null;
        final a = (args as SettingsRouteArgs?) ?? const SettingsRouteArgs();
        return settingsRoute(
          showBackButton: a.showBackButton,
          originRect: a.originRect,
          fromIcon: a.fromIcon,
          settings: _stamped(routeSettings),
        );
      case settingsPlain:
        return MaterialPageRoute<void>(settings: _stamped(routeSettings), builder: (_) => const SettingsScreen());
      case settingsLeaf:
        final args = routeSettings.arguments;
        if (args is! SettingsLeafRouteArgs) return null;
        return settingsLeafRoute(
          builder: args.builder,
          originRect: args.originRect,
          settings: _stamped(routeSettings),
        );
      case profilePicker:
        final args = routeSettings.arguments;
        if (args is! ProfilePickerRouteArgs) return null;
        return profilePickerRoute(
          reduceMotion: args.reduceMotion,
          builder: args.builder,
          settings: _stamped(routeSettings),
        );
      case pairTv:
        final args = routeSettings.arguments;
        if (args != null && args is! PairTvRouteArgs) return null;
        final a = (args as PairTvRouteArgs?) ?? const PairTvRouteArgs();
        return PairTvScreen.route(code: a.code, nonce: a.nonce, settings: _stamped(routeSettings));
      case sendTrackers:
        final args = routeSettings.arguments;
        if (args != null && args is! SendTrackersRouteArgs) return null;
        final a =
            (args as SendTrackersRouteArgs?) ?? const SendTrackersRouteArgs();
        return SendTrackersToTvScreen.route(a.code, a.nonce, settings: _stamped(routeSettings));
      case companion:
        final args = routeSettings.arguments;
        if (args != null && args is! CompanionRouteArgs) return null;
        final a = (args as CompanionRouteArgs?) ?? const CompanionRouteArgs();
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => CompanionSettingsScreen(
            showBack: a.showBack,
            phonePlayback: a.phonePlayback,
            active: a.active,
          ),
        );
      case person:
        final args = routeSettings.arguments;
        if (args is! PersonRouteArgs) return null;
        return PersonPage.route(
          args.person,
          sourceId: SourceId.fromNullable(args.sourceId),
          tvBackdrop: args.tvBackdrop,
          settings: _stamped(routeSettings),
        );
      case login:
        return MaterialPageRoute<void>(settings: _stamped(routeSettings), builder: (_) => const LoginScreen());
      case loginTv:
        return MaterialPageRoute<void>(settings: _stamped(routeSettings), builder: (_) => const LoginScreenTv());
      case signup:
        return MaterialPageRoute<void>(settings: _stamped(routeSettings), builder: (_) => const SignupScreen());
      case signupTv:
        return MaterialPageRoute<void>(settings: _stamped(routeSettings), builder: (_) => const SignupScreenTv());
      case tvPair:
        return MaterialPageRoute<bool>(settings: _stamped(routeSettings), builder: (_) => const TvPairScreen());
      case backup:
        return MaterialPageRoute<void>(settings: _stamped(routeSettings), builder: (_) => const BackupScreen());
      case schedule:
        return MaterialPageRoute<void>(settings: _stamped(routeSettings), builder: (_) => const ScheduleScreen());
      case browseSources:
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => const BrowseSourcesScreen(),
        );
      case browseSourcesTv:
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => const BrowseSourcesScreenTv(),
        );
      case browseSource:
        final args = routeSettings.arguments;
        if (args is! BrowseSourceRouteArgs) return null;
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) =>
              BrowseSourceScreen(sourceId: SourceId(args.sourceId), title: args.title),
        );
      case browseSourceTv:
        final args = routeSettings.arguments;
        if (args is! BrowseSourceRouteArgs) return null;
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) =>
              BrowseSourceScreenTv(sourceId: SourceId(args.sourceId), title: args.title),
        );
      case genresTv:
        final args = routeSettings.arguments;
        if (args != null && args is! GenresTvRouteArgs) return null;
        final a = (args as GenresTvRouteArgs?) ?? const GenresTvRouteArgs();
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => GenresScreenTv(prefer: a.prefer),
        );
      case myList:
        final args = routeSettings.arguments;
        if (args != null && args is! MyListRouteArgs) return null;
        final a = (args as MyListRouteArgs?) ?? const MyListRouteArgs();
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => MyListScreen(
            initialTracker: a.initialTracker,
            initialKind: a.initialKind,
            initialStatus: a.initialStatus,
          ),
        );
      case history:
        final args = routeSettings.arguments;
        if (args != null && args is! HistoryRouteArgs) return null;
        final a = (args as HistoryRouteArgs?) ?? const HistoryRouteArgs();
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => HistoryScreen(initialIndex: a.initialIndex),
        );
      case series:
        final args = routeSettings.arguments;
        if (args is! SeriesRouteArgs) return null;
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) =>
              SeriesScreen(group: args.group, members: args.members),
        );
      case arrangeTabs:
        final args = routeSettings.arguments;
        if (args is! ArrangeTabsRouteArgs) return null;
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => ArrangeTabsScreen(
            categories: args.categories,
            smartCollections: args.smartCollections,
            profileId: ProfileId(args.profileId),
            reading: args.reading,
          ),
        );
      case streamingServices:
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => const StreamingServicesScreen(),
        );
      case streamingServicesTv:
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => const StreamingServicesScreenTv(),
        );
      case subscriptions:
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => const SubscriptionsScreen(),
        );
      case downloads:
        return MaterialPageRoute<void>(settings: _stamped(routeSettings), builder: (_) => const DownloadsScreen());
      case downloadLocation:
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => const DownloadLocationScreen(),
        );
      case downloadedChapters:
      case downloadedShow:
      case reader:
      case titleSearch:
      case mangayomiSourcePrefs:
        final args = routeSettings.arguments;
        if (args is! PageBuilderRouteArgs) return null;
        return MaterialPageRoute<void>(settings: _stamped(routeSettings), builder: args.builder);
      case drmPlayer:
        final args = routeSettings.arguments;
        if (args is! DrmPlayerRouteArgs) return null;
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => DrmPlayerScreen(
            sources: args.sources,
            initial: args.initial,
            title: args.title,
            subtitle: args.subtitle,
          ),
        );
      case tvPlayer:
        final args = routeSettings.arguments;
        if (args is! TvPlayerRouteArgs) return null;
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => TvExoPlayerScreen(
            sourceId: SourceId(args.sourceId),
            episodes: args.episodes,
            startIndex: args.startIndex,
            resume: args.resume,
            resolveSources: args.resolveSources,
            pollSources: args.pollSources,
            showUrl: ShowUrl.fromNullable(args.showUrl),
            showTitle: args.showTitle,
            cover: ImageUrl.fromNullable(args.cover),
            coverHeaders: args.coverHeaders,
            category: args.category,
            availableCategories: args.availableCategories,
            malId: MalId.fromNullable(args.malId),
            scrobbleTitle: args.scrobbleTitle,
            tmdbId: TmdbId.fromNullable(args.tmdbId),
            tmdbIsTv: args.tmdbIsTv,
            imdbId: ImdbId.fromNullable(args.imdbId),
            showGenres: args.showGenres,
            showIsAdult: args.showIsAdult,
          ),
        );
      case trailer:
        final args = routeSettings.arguments;
        if (args is! TrailerRouteArgs) return null;
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => TrailerScreen(videoId: VideoId(args.videoId)),
        );
      case onboarding:
        final args = routeSettings.arguments;
        if (args is! OnboardingRouteArgs) return null;
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (context) => OnboardingScreen(
            replay: args.replay,
            onDone: () => args.onDone(context),
          ),
        );
      case hostChoosing:
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => const HostChoosingScreen(),
        );
      case viewerProfiles:
        final args = routeSettings.arguments;
        if (args != null && args is! ViewerProfilesRouteArgs) return null;
        final a =
            (args as ViewerProfilesRouteArgs?) ??
            const ViewerProfilesRouteArgs();
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => ViewerProfilesScreen(
            selectionOnly: a.selectionOnly,
            onSelected: a.onSelected,
            onProfilePrepared: a.onProfilePrepared,
            onSwitchProfile: a.onSwitchProfile,
          ),
        );
      case profileEditor:
        final args = routeSettings.arguments;
        if (args != null && args is! ProfileEditorRouteArgs) return null;
        final a =
            (args as ProfileEditorRouteArgs?) ?? const ProfileEditorRouteArgs();
        return MaterialPageRoute<ProfileEditorResult>(
          settings: _stamped(routeSettings),
          builder: (_) => ViewerProfileEditorScreen(
            profile: a.profile,
            initialAvatar: a.initialAvatar,
            klipyGifService: a.klipyGifService,
            onDelete: a.onDelete,
          ),
        );
      case tvSources:
        final args = routeSettings.arguments;
        if (args is! FadePageRouteArgs) return null;
        return PageRouteBuilder<Set<String>>(
          settings: _stamped(routeSettings),
          opaque: true,
          transitionDuration: args.transitionDuration,
          reverseTransitionDuration: args.reverseTransitionDuration,
          pageBuilder: args.pageBuilder,
          transitionsBuilder: _fadeTransition,
        );
      case metaFilters:
        final args = routeSettings.arguments;
        if (args is! FadePageRouteArgs) return null;
        return PageRouteBuilder<MetaFilters>(
          settings: _stamped(routeSettings),
          transitionDuration: args.transitionDuration,
          reverseTransitionDuration: args.reverseTransitionDuration,
          pageBuilder: args.pageBuilder,
          transitionsBuilder: _fadeTransition,
        );
      case tvScreensaver:
        final args = routeSettings.arguments;
        if (args is! FadePageRouteArgs) return null;
        return tvScreensaverRoute(
          pageBuilder: args.pageBuilder,
          transitionDuration: args.transitionDuration,
          reverseTransitionDuration: args.reverseTransitionDuration,
          settings: _stamped(routeSettings),
        );
      case partyPlayer:
        final args = routeSettings.arguments;
        if (args is! PartyPlayerRouteArgs) return null;
        return buildPartyPlayerRoute(args.room, settings: _stamped(routeSettings));
      case cover:
        return coverRoute();
      case manageSource:
        final args = routeSettings.arguments;
        if (args is! ManageSourceRouteArgs) return null;
        final screen = manageSourceScreenFor(SourceId(args.sourceId));
        if (screen == null) return null;
        return MaterialPageRoute<void>(settings: _stamped(routeSettings), builder: (_) => screen);
      case hutatsuSources:
        final args = routeSettings.arguments;
        if (args != null && args is! HutatsuSourcesRouteArgs) return null;
        final a =
            (args as HutatsuSourcesRouteArgs?) ??
            const HutatsuSourcesRouteArgs();
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => HutatsuSourcesScreen(
            openToRepos: a.openToRepos,
            scopeToReading: a.scopeToReading,
          ),
        );
      case cloudstreamSources:
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => const CloudStreamSourcesScreen(),
        );
      case aniyomiSources:
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => const AniyomiSourcesScreen(),
        );
      case mangayomiSources:
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => const MangayomiSourcesScreen(),
        );
      case stremioSources:
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => const StremioSourcesScreen(),
        );
      case mihonSources:
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => const MihonSourcesScreen(),
        );
      case lnreaderSources:
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => const LnReaderSourcesScreen(),
        );
      case sourceSettings:
        final args = routeSettings.arguments;
        if (args is! SourceSettingsRouteArgs) return null;
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => SourceSettingsScreen(
            sourceId: SourceId(args.sourceId),
            repoUrl: RepoUrl(args.repoUrl),
            displayName: args.displayName,
          ),
        );
      case sourcePrefs:
        final args = routeSettings.arguments;
        if (args is! SourcePrefsRouteArgs) return null;
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => SourcePrefsScreen(
            title: args.title,
            prefs: args.prefs,
            write: args.write,
            onOpenNative: args.onOpenNative,
          ),
        );
      case providersHub:
        return MaterialPageRoute<void>(
          settings: _stamped(routeSettings),
          builder: (_) => const ProvidersHubScreen(),
        );
      default:
        return null;
    }
  }

  // Unknown routes resolve to nothing — the same as today, when no named
  // route table exists at all. [Navigator] then raises for the push; no
  // fallback screen is ever shown.
  static Route<dynamic>? onUnknownRoute(RouteSettings routeSettings) => null;

  static Widget _fadeTransition(
    _,
    Animation<double> animation,
    _,
    Widget child,
  ) => FadeTransition(opacity: animation, child: child);

  // Builds the blank cover route the native player sheets push over the
  // video while a sheet is open. Returned as an object because the caller
  // removes it with `removeRoute` when the sheet closes.
  static PageRouteBuilder<void> coverRoute() => PageRouteBuilder<void>(
    transitionDuration: Duration.zero,
    reverseTransitionDuration: Duration.zero,
    pageBuilder: (_, _, _) => const SizedBox.expand(),
  );

  // Builds a profile picker route. Returned as an object because callers
  // await `route.completed` before running their close callback.
  static ProfilePickerRoute profilePickerRoute({
    required bool reduceMotion,
    required WidgetBuilder builder,
    RouteSettings? settings,
  }) => ProfilePickerRoute(
    reduceMotion: reduceMotion,
    builder: builder,
    // Direct pushes (the picker needs route.completed) get the same static
    // name the table case passes explicitly; no call site may pass another.
    settings: settings ?? const RouteSettings(name: profilePicker),
  );

  // Builds the TV screensaver route. Returned as an object because the
  // screensaver removes it with `removeRoute` when idle ends.
  static PageRouteBuilder<void> tvScreensaverRoute({
    required Widget Function(BuildContext, Animation<double>, Animation<double>)
    pageBuilder,
    required Duration transitionDuration,
    required Duration reverseTransitionDuration,
    RouteSettings? settings,
  }) => PageRouteBuilder<void>(
    opaque: true,
    // Direct pushes (the screensaver needs removeRoute) get the same static
    // name the table case passes explicitly; no call site may pass another.
    settings: settings ?? const RouteSettings(name: tvScreensaver),
    transitionDuration: transitionDuration,
    reverseTransitionDuration: reverseTransitionDuration,
    pageBuilder: pageBuilder,
    transitionsBuilder: _fadeTransition,
  );

  // Builds a settings sub-screen route (container expand from [originRect]).
  static SettingsContainerExpandRoute<void> settingsLeafRoute({
    required WidgetBuilder builder,
    Rect? originRect,
    RouteSettings? settings,
  }) => SettingsContainerExpandRoute<void>(
    originRect: originRect,
    builder: builder,
    // Direct pushes through pushSettingsRoute get the same static name the
    // table case passes explicitly; no call site may pass another.
    settings: settings ?? const RouteSettings(name: settingsLeaf),
  );

  // Builds the settings route via the [SettingsScreen.route] factory.
  static Route<void> settingsRoute({
    bool showBackButton = false,
    Rect? originRect,
    bool fromIcon = false,
    RouteSettings? settings,
  }) => SettingsScreen.route(
    showBackButton: showBackButton,
    originRect: originRect,
    fromIcon: fromIcon,
    // The shell and the profile home push Settings directly, not through
    // the table: they get the same static name the table case passes.
    settings: settings ?? const RouteSettings(name: AppRoutes.settings),
  );
}

// Arguments for [AppRoutes.detail] and [AppRoutes.detailPlain].
class DetailRouteArgs {
  const DetailRouteArgs({
    required this.item,
    this.prefer,
    this.initialTab = 0,
    this.initialSeason = 1,
    this.initialCategory,
    this.initialEpisodeId,
    this.initialEpisodeNumber,
    this.initialScrollFraction = 0,
  });

  final MediaItem item;
  final PreferredProvider? prefer;

  /// Cross-device handoff restore position; defaults are the
  /// ordinary fresh-open behaviour.
  final int initialTab;
  final int initialSeason;
  final String? initialCategory;
  final String? initialEpisodeId;

  /// Exact-episode deep link fallback when [initialEpisodeId]
  /// is absent or belongs to another source's id space: the
  /// episode/chapter number to highlight in [initialSeason].
  final double? initialEpisodeNumber;
  final double initialScrollFraction;
}

// Arguments for [AppRoutes.player]: the [PlayerScreen] builder plus the
// native-handoff flag of [episodePlayerRoute]. The builder stays at the call
// site because it captures locals (repository, resume store, ...).
class PlayerRouteArgs {
  const PlayerRouteArgs({required this.builder, this.nativeHandoff = false});

  final WidgetBuilder builder;
  final bool nativeHandoff;
}

// Arguments for [AppRoutes.localVideo].
class LocalVideoRouteArgs {
  const LocalVideoRouteArgs({required this.uri});

  final Uri uri;
}

// Arguments for [AppRoutes.search]. All optional: a bare push opens the
// plain search screen.
class SearchRouteArgs {
  const SearchRouteArgs({
    this.initialQuery,
    this.initialFilters,
    this.forceSources = false,
    this.forceMode,
    this.fixedSourceId,
  });

  final String? initialQuery;
  final MetaFilters? initialFilters;
  final bool forceSources;
  final ContentMode? forceMode;
  final String? fixedSourceId;
}

// Arguments for [AppRoutes.seeAll].
class SeeAllRouteArgs {
  const SeeAllRouteArgs({
    required this.title,
    required this.items,
    required this.onTap,
    this.onLongPress,
    this.tagsFor,
    this.onLoadMore,
    this.lazyFixedList = false,
    this.onSearch,
    this.filterKind,
  });

  final String title;
  final List<MediaItem> items;
  final void Function(MediaItem) onTap;
  final void Function(MediaItem)? onLongPress;
  final List<String> Function(MediaItem)? tagsFor;
  final Future<List<MediaItem>> Function(int page)? onLoadMore;
  final bool lazyFixedList;
  final Future<MediaItemPage> Function(
    String query,
    MetaFilters filters,
    int page,
  )?
  onSearch;
  final ZKind? filterKind;
}

// Arguments for [AppRoutes.seeAllTv].
class SeeAllTvRouteArgs {
  const SeeAllTvRouteArgs({
    required this.title,
    required this.items,
    required this.onTap,
    this.onLongPress,
    this.tagsFor,
    this.onLoadMore,
    this.onSearch,
    this.filterKind,
  });

  final String title;
  final List<MediaItem> items;
  final void Function(MediaItem) onTap;
  final void Function(MediaItem)? onLongPress;
  final List<String> Function(MediaItem)? tagsFor;
  final Future<List<MediaItem>> Function(int page)? onLoadMore;
  final Future<MediaItemPage> Function(
    String query,
    MetaFilters filters,
    int page,
  )?
  onSearch;
  final ZKind? filterKind;
}

// Arguments for [AppRoutes.settings] (the [SettingsScreen.route] factory).
class SettingsRouteArgs {
  const SettingsRouteArgs({
    this.showBackButton = false,
    this.originRect,
    this.fromIcon = false,
  });

  final bool showBackButton;
  final Rect? originRect;
  final bool fromIcon;
}

// Arguments for [AppRoutes.settingsLeaf]: a settings sub-screen built by
// the call site, wrapped in a [SettingsContainerExpandRoute].
class SettingsLeafRouteArgs {
  const SettingsLeafRouteArgs({required this.builder, this.originRect});

  final WidgetBuilder builder;
  final Rect? originRect;
}

// Arguments for [AppRoutes.profilePicker].
class ProfilePickerRouteArgs {
  const ProfilePickerRouteArgs({
    required this.reduceMotion,
    required this.builder,
  });

  final bool reduceMotion;
  final WidgetBuilder builder;
}

// Arguments for [AppRoutes.pairTv].
class PairTvRouteArgs {
  const PairTvRouteArgs({this.code, this.nonce});

  final String? code;
  final String? nonce;
}

// Arguments for [AppRoutes.sendTrackers].
class SendTrackersRouteArgs {
  const SendTrackersRouteArgs({this.code, this.nonce});

  final String? code;
  final String? nonce;
}

// Arguments for [AppRoutes.companion].
class CompanionRouteArgs {
  const CompanionRouteArgs({
    this.showBack = true,
    this.phonePlayback,
    this.active = true,
  });

  final bool showBack;
  final Map<String, dynamic>? phonePlayback;
  final bool active;
}

// Arguments for [AppRoutes.person].
class PersonRouteArgs {
  const PersonRouteArgs({required this.person, this.sourceId, this.tvBackdrop});

  final PersonRef person;
  final String? sourceId;
  final Widget? tvBackdrop;
}

// Arguments for [AppRoutes.browseSource] and [AppRoutes.browseSourceTv].
class BrowseSourceRouteArgs {
  const BrowseSourceRouteArgs({required this.sourceId, required this.title});

  final String sourceId;
  final String title;
}

// Arguments for [AppRoutes.genresTv].
class GenresTvRouteArgs {
  const GenresTvRouteArgs({this.prefer});

  final PreferredProvider? prefer;
}

// Arguments for [AppRoutes.myList].
class MyListRouteArgs {
  const MyListRouteArgs({
    this.initialTracker,
    this.initialKind,
    this.initialStatus,
  });

  final Tracker? initialTracker;
  final ContentMode? initialKind;
  final WatchStatus? initialStatus;
}

// Arguments for [AppRoutes.history].
class HistoryRouteArgs {
  const HistoryRouteArgs({this.initialIndex = 0});

  final int initialIndex;
}

// Arguments for [AppRoutes.series].
class SeriesRouteArgs {
  const SeriesRouteArgs({required this.group, required this.members});

  final SeriesGroup group;
  final List<MediaItem> members;
}

// Arguments for [AppRoutes.arrangeTabs].
class ArrangeTabsRouteArgs {
  const ArrangeTabsRouteArgs({
    required this.categories,
    this.smartCollections = const [],
    required this.profileId,
    required this.reading,
  });

  final List<ListCategory> categories;
  final List<SmartCollection> smartCollections;
  final String profileId;
  final bool reading;
}

// Arguments for routes whose screen is built by the call site because the
// widget is private to its file, computed from locals, or both
// ([AppRoutes.downloadedChapters], [AppRoutes.downloadedShow],
// [AppRoutes.reader], [AppRoutes.titleSearch],
// [AppRoutes.mangayomiSourcePrefs]).
class PageBuilderRouteArgs {
  const PageBuilderRouteArgs({required this.builder});

  final WidgetBuilder builder;
}

// Arguments for fade-transition [PageRouteBuilder] routes
// ([AppRoutes.tvSources], [AppRoutes.metaFilters],
// [AppRoutes.tvScreensaver]). The transition itself (a plain fade) is fixed
// in the table; only the page builder and the durations come from the call
// site, exactly as before.
class FadePageRouteArgs {
  const FadePageRouteArgs({
    required this.pageBuilder,
    required this.transitionDuration,
    required this.reverseTransitionDuration,
  });

  final Widget Function(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  )
  pageBuilder;
  final Duration transitionDuration;
  final Duration reverseTransitionDuration;
}

// Arguments for [AppRoutes.drmPlayer].
class DrmPlayerRouteArgs {
  const DrmPlayerRouteArgs({
    required this.sources,
    required this.initial,
    this.title,
    this.subtitle,
  });

  final List<VideoSource> sources;
  final VideoSource initial;
  final String? title;
  final String? subtitle;
}

// Arguments for [AppRoutes.tvPlayer]. Mirrors the [TvExoPlayerScreen]
// constructor, defaults included.
class TvPlayerRouteArgs {
  const TvPlayerRouteArgs({
    required this.sourceId,
    required this.resume,
    required this.resolveSources,
    this.pollSources,
    this.episodes = const [],
    this.startIndex = 0,
    this.showUrl,
    this.showTitle,
    this.cover,
    this.coverHeaders,
    this.category = 'sub',
    this.availableCategories = const [],
    this.malId,
    this.scrobbleTitle,
    this.tmdbId,
    this.tmdbIsTv = false,
    this.imdbId,
    this.showGenres = const [],
    this.showIsAdult = false,
  });

  final String sourceId;
  final ResumeStore resume;
  final Future<List<VideoSource>> Function(String episodeUrl) resolveSources;
  final Future<List<VideoSource>> Function(String episodeUrl)? pollSources;
  final List<Episode> episodes;
  final int startIndex;
  final String? showUrl;
  final String? showTitle;
  final String? cover;
  final Map<String, String>? coverHeaders;
  final String category;
  final List<String> availableCategories;
  final int? malId;
  final String? scrobbleTitle;
  final int? tmdbId;
  final bool tmdbIsTv;
  final String? imdbId;

  /// Danmaku proven-safe gate inputs; empty/false = not proven safe.
  final List<String> showGenres;
  final bool showIsAdult;
}

// Arguments for [AppRoutes.trailer].
class TrailerRouteArgs {
  const TrailerRouteArgs({required this.videoId});

  final String videoId;
}

// Arguments for [AppRoutes.onboarding]. [onDone] receives the route build
// context, exactly as the old inline builder did.
class OnboardingRouteArgs {
  const OnboardingRouteArgs({this.replay = false, required this.onDone});

  final bool replay;
  final void Function(BuildContext context) onDone;
}

// Arguments for [AppRoutes.viewerProfiles].
class ViewerProfilesRouteArgs {
  const ViewerProfilesRouteArgs({
    this.selectionOnly = false,
    this.onSelected,
    this.onProfilePrepared,
    this.onSwitchProfile,
  });

  final bool selectionOnly;
  final VoidCallback? onSelected;
  final VoidCallback? onProfilePrepared;
  final VoidCallback? onSwitchProfile;
}

// Arguments for [AppRoutes.profileEditor].
class ProfileEditorRouteArgs {
  const ProfileEditorRouteArgs({
    this.profile,
    this.initialAvatar = 0,
    this.klipyGifService,
    this.onDelete,
  });

  final ViewerProfile? profile;
  final int initialAvatar;
  final KlipyGifService? klipyGifService;
  final Future<bool> Function(BuildContext)? onDelete;
}

// Arguments for [AppRoutes.partyPlayer].
class PartyPlayerRouteArgs {
  const PartyPlayerRouteArgs({required this.room});

  final RoomState room;
}

// Arguments for [AppRoutes.manageSource].
class ManageSourceRouteArgs {
  const ManageSourceRouteArgs({required this.sourceId});

  final String sourceId;
}

// Arguments for [AppRoutes.hutatsuSources].
class HutatsuSourcesRouteArgs {
  const HutatsuSourcesRouteArgs({
    this.openToRepos = false,
    this.scopeToReading = false,
  });

  final bool openToRepos;
  final bool scopeToReading;
}

// Arguments for [AppRoutes.sourceSettings].
class SourceSettingsRouteArgs {
  const SourceSettingsRouteArgs({
    required this.sourceId,
    required this.repoUrl,
    required this.displayName,
  });

  final String sourceId;
  final String repoUrl;
  final String displayName;
}

// Arguments for [AppRoutes.sourcePrefs].
class SourcePrefsRouteArgs {
  const SourcePrefsRouteArgs({
    required this.title,
    required this.prefs,
    required this.write,
    this.onOpenNative,
  });

  final String title;
  final List<SourcePref> prefs;
  final Future<bool> Function(String key, Object? value) write;
  final Future<void> Function()? onOpenNative;
}
