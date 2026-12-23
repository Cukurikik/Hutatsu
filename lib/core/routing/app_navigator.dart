import 'package:flutter/widgets.dart';

import '../focus/tv_focus_restore.dart';
import 'app_routes.dart';

/// Typed caller side of the route table (ronde 35).
///
/// The receiving side was already typed: [AppRoutes.onGenerateRoute]
/// checks each route's arguments against its `*RouteArgs` class and
/// resolves a mismatch to null, so a wrong pairing at a call site used
/// to fail silently (the screen simply never opened). These per-route
/// methods close that hole at compile time: the route name and the
/// arguments type are bound together in one signature, so passing
/// another route's arguments, omitting required arguments, or passing
/// arguments to a route that takes none is a compile error.
///
/// Every method is a verbatim forward to the named-route call it
/// replaces, with the same static route name, the same arguments
/// object, and the same generic result type, so the stamped
/// `RouteSettings.name` (Analytics screen_view, ronde 13; route
/// breadcrumb, ronde 24) and every pop result are unchanged. Routes
/// whose arguments are optional in the table take an optional
/// positional argument here and forward it untouched: omitting it
/// forwards null exactly as a bare named push did, and the table
/// applies its own default. The cover route stays unnamed because
/// the table builds it that way; pushing it through here changes
/// nothing.
///
/// Raw named pushes belong only in this file (locked by
/// `test/core/routing/app_navigator_test.dart`). Adding a route to
/// the table means adding its two methods here; that sweep fails
/// until the method set matches the table's 64 route constants.
extension TypedAppNavigation on NavigatorState {
  // UR15: Detail is the excursion every rail card makes; popping it
  // restores the exact card that opened it (TV only, fail-closed).
  // Route name, arguments object and pop result are untouched.
  Future<T?> pushDetail<T>(DetailRouteArgs args) => runWithTvFocusRestore<T>(
    () => pushNamed<T>(AppRoutes.detail, arguments: args),
  );
  Future<T?> pushDetailPlain<T>(DetailRouteArgs args) =>
      runWithTvFocusRestore<T>(
        () => pushNamed<T>(AppRoutes.detailPlain, arguments: args),
      );
  Future<T?> pushPlayer<T>(PlayerRouteArgs args) =>
      pushNamed<T>(AppRoutes.player, arguments: args);
  Future<T?> pushLocalVideo<T>(LocalVideoRouteArgs args) =>
      pushNamed<T>(AppRoutes.localVideo, arguments: args);
  Future<T?> pushSearch<T>([SearchRouteArgs? args]) =>
      pushNamed<T>(AppRoutes.search, arguments: args);
  Future<T?> pushSeeAll<T>(SeeAllRouteArgs args) =>
      pushNamed<T>(AppRoutes.seeAll, arguments: args);
  Future<T?> pushSeeAllTv<T>(SeeAllTvRouteArgs args) =>
      pushNamed<T>(AppRoutes.seeAllTv, arguments: args);
  Future<T?> pushSettings<T>([SettingsRouteArgs? args]) =>
      pushNamed<T>(AppRoutes.settings, arguments: args);
  Future<T?> pushSettingsPlain<T>() => pushNamed<T>(AppRoutes.settingsPlain);
  Future<T?> pushSettingsLeaf<T>(SettingsLeafRouteArgs args) =>
      pushNamed<T>(AppRoutes.settingsLeaf, arguments: args);
  Future<T?> pushProfilePicker<T>(ProfilePickerRouteArgs args) =>
      pushNamed<T>(AppRoutes.profilePicker, arguments: args);
  Future<T?> pushPairTv<T>([PairTvRouteArgs? args]) =>
      pushNamed<T>(AppRoutes.pairTv, arguments: args);
  Future<T?> pushSendTrackers<T>([SendTrackersRouteArgs? args]) =>
      pushNamed<T>(AppRoutes.sendTrackers, arguments: args);
  Future<T?> pushCompanion<T>([CompanionRouteArgs? args]) =>
      pushNamed<T>(AppRoutes.companion, arguments: args);
  Future<T?> pushPerson<T>(PersonRouteArgs args) =>
      pushNamed<T>(AppRoutes.person, arguments: args);
  Future<T?> pushLogin<T>() => pushNamed<T>(AppRoutes.login);
  Future<T?> pushLoginTv<T>() => pushNamed<T>(AppRoutes.loginTv);
  Future<T?> pushSignup<T>() => pushNamed<T>(AppRoutes.signup);
  Future<T?> pushSignupTv<T>() => pushNamed<T>(AppRoutes.signupTv);
  Future<T?> pushTvPair<T>() => pushNamed<T>(AppRoutes.tvPair);
  Future<T?> pushBackup<T>() => pushNamed<T>(AppRoutes.backup);
  Future<T?> pushSchedule<T>() => pushNamed<T>(AppRoutes.schedule);
  Future<T?> pushBrowseSources<T>() => pushNamed<T>(AppRoutes.browseSources);
  Future<T?> pushBrowseSourcesTv<T>() =>
      pushNamed<T>(AppRoutes.browseSourcesTv);
  Future<T?> pushBrowseSource<T>(BrowseSourceRouteArgs args) =>
      pushNamed<T>(AppRoutes.browseSource, arguments: args);
  Future<T?> pushBrowseSourceTv<T>(BrowseSourceRouteArgs args) =>
      pushNamed<T>(AppRoutes.browseSourceTv, arguments: args);
  Future<T?> pushGenresTv<T>([GenresTvRouteArgs? args]) =>
      pushNamed<T>(AppRoutes.genresTv, arguments: args);
  Future<T?> pushMyList<T>([MyListRouteArgs? args]) =>
      pushNamed<T>(AppRoutes.myList, arguments: args);
  Future<T?> pushHistory<T>([HistoryRouteArgs? args]) =>
      pushNamed<T>(AppRoutes.history, arguments: args);
  Future<T?> pushSeries<T>(SeriesRouteArgs args) =>
      pushNamed<T>(AppRoutes.series, arguments: args);
  Future<T?> pushArrangeTabs<T>(ArrangeTabsRouteArgs args) =>
      pushNamed<T>(AppRoutes.arrangeTabs, arguments: args);
  Future<T?> pushStreamingServices<T>() =>
      pushNamed<T>(AppRoutes.streamingServices);
  Future<T?> pushStreamingServicesTv<T>() =>
      pushNamed<T>(AppRoutes.streamingServicesTv);
  Future<T?> pushSubscriptions<T>() => pushNamed<T>(AppRoutes.subscriptions);
  Future<T?> pushDownloads<T>() => pushNamed<T>(AppRoutes.downloads);
  Future<T?> pushDownloadLocation<T>() =>
      pushNamed<T>(AppRoutes.downloadLocation);
  Future<T?> pushDownloadedChapters<T>(PageBuilderRouteArgs args) =>
      pushNamed<T>(AppRoutes.downloadedChapters, arguments: args);
  Future<T?> pushDownloadedShow<T>(PageBuilderRouteArgs args) =>
      pushNamed<T>(AppRoutes.downloadedShow, arguments: args);
  Future<T?> pushReader<T>(PageBuilderRouteArgs args) =>
      pushNamed<T>(AppRoutes.reader, arguments: args);
  Future<T?> pushTitleSearch<T>(PageBuilderRouteArgs args) =>
      pushNamed<T>(AppRoutes.titleSearch, arguments: args);
  Future<T?> pushMangayomiSourcePrefs<T>(PageBuilderRouteArgs args) =>
      pushNamed<T>(AppRoutes.mangayomiSourcePrefs, arguments: args);
  Future<T?> pushDrmPlayer<T>(DrmPlayerRouteArgs args) =>
      pushNamed<T>(AppRoutes.drmPlayer, arguments: args);
  Future<T?> pushTvPlayer<T>(TvPlayerRouteArgs args) =>
      pushNamed<T>(AppRoutes.tvPlayer, arguments: args);
  Future<T?> pushTrailer<T>(TrailerRouteArgs args) =>
      pushNamed<T>(AppRoutes.trailer, arguments: args);
  Future<T?> pushOnboarding<T>(OnboardingRouteArgs args) =>
      pushNamed<T>(AppRoutes.onboarding, arguments: args);
  Future<T?> pushHostChoosing<T>() => pushNamed<T>(AppRoutes.hostChoosing);
  Future<T?> pushViewerProfiles<T>([ViewerProfilesRouteArgs? args]) =>
      pushNamed<T>(AppRoutes.viewerProfiles, arguments: args);
  Future<T?> pushProfileEditor<T>([ProfileEditorRouteArgs? args]) =>
      pushNamed<T>(AppRoutes.profileEditor, arguments: args);
  Future<T?> pushTvSources<T>(FadePageRouteArgs args) =>
      pushNamed<T>(AppRoutes.tvSources, arguments: args);
  Future<T?> pushMetaFilters<T>(FadePageRouteArgs args) =>
      pushNamed<T>(AppRoutes.metaFilters, arguments: args);
  Future<T?> pushTvScreensaver<T>(FadePageRouteArgs args) =>
      pushNamed<T>(AppRoutes.tvScreensaver, arguments: args);
  Future<T?> pushPartyPlayer<T>(PartyPlayerRouteArgs args) =>
      pushNamed<T>(AppRoutes.partyPlayer, arguments: args);
  Future<T?> pushCover<T>() => pushNamed<T>(AppRoutes.cover);
  Future<T?> pushManageSource<T>(ManageSourceRouteArgs args) =>
      pushNamed<T>(AppRoutes.manageSource, arguments: args);
  Future<T?> pushHutatsuSources<T>([HutatsuSourcesRouteArgs? args]) =>
      pushNamed<T>(AppRoutes.hutatsuSources, arguments: args);
  Future<T?> pushCloudstreamSources<T>() =>
      pushNamed<T>(AppRoutes.cloudstreamSources);
  Future<T?> pushAniyomiSources<T>() => pushNamed<T>(AppRoutes.aniyomiSources);
  Future<T?> pushMangayomiSources<T>() =>
      pushNamed<T>(AppRoutes.mangayomiSources);
  Future<T?> pushStremioSources<T>() => pushNamed<T>(AppRoutes.stremioSources);
  Future<T?> pushMihonSources<T>() => pushNamed<T>(AppRoutes.mihonSources);
  Future<T?> pushLnreaderSources<T>() =>
      pushNamed<T>(AppRoutes.lnreaderSources);
  Future<T?> pushSourceSettings<T>(SourceSettingsRouteArgs args) =>
      pushNamed<T>(AppRoutes.sourceSettings, arguments: args);
  Future<T?> pushSourcePrefs<T>(SourcePrefsRouteArgs args) =>
      pushNamed<T>(AppRoutes.sourcePrefs, arguments: args);
  Future<T?> pushProvidersHub<T>() => pushNamed<T>(AppRoutes.providersHub);

  // Replacement variants: same pairing, plus the pop result handed
  // to the route being replaced, forwarded untouched.
  Future<T?> pushReplacementDetail<T, TO>({required DetailRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.detail, arguments: args, result: result);
  Future<T?> pushReplacementDetailPlain<T, TO>({required DetailRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.detailPlain, arguments: args, result: result);
  Future<T?> pushReplacementPlayer<T, TO>({required PlayerRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.player, arguments: args, result: result);
  Future<T?> pushReplacementLocalVideo<T, TO>({required LocalVideoRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.localVideo, arguments: args, result: result);
  Future<T?> pushReplacementSearch<T, TO>({SearchRouteArgs? args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.search, arguments: args, result: result);
  Future<T?> pushReplacementSeeAll<T, TO>({required SeeAllRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.seeAll, arguments: args, result: result);
  Future<T?> pushReplacementSeeAllTv<T, TO>({required SeeAllTvRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.seeAllTv, arguments: args, result: result);
  Future<T?> pushReplacementSettings<T, TO>({SettingsRouteArgs? args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.settings, arguments: args, result: result);
  Future<T?> pushReplacementSettingsPlain<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.settingsPlain, result: result);
  Future<T?> pushReplacementSettingsLeaf<T, TO>({required SettingsLeafRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.settingsLeaf, arguments: args, result: result);
  Future<T?> pushReplacementProfilePicker<T, TO>({required ProfilePickerRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.profilePicker, arguments: args, result: result);
  Future<T?> pushReplacementPairTv<T, TO>({PairTvRouteArgs? args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.pairTv, arguments: args, result: result);
  Future<T?> pushReplacementSendTrackers<T, TO>({SendTrackersRouteArgs? args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.sendTrackers, arguments: args, result: result);
  Future<T?> pushReplacementCompanion<T, TO>({CompanionRouteArgs? args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.companion, arguments: args, result: result);
  Future<T?> pushReplacementPerson<T, TO>({required PersonRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.person, arguments: args, result: result);
  Future<T?> pushReplacementLogin<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.login, result: result);
  Future<T?> pushReplacementLoginTv<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.loginTv, result: result);
  Future<T?> pushReplacementSignup<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.signup, result: result);
  Future<T?> pushReplacementSignupTv<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.signupTv, result: result);
  Future<T?> pushReplacementTvPair<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.tvPair, result: result);
  Future<T?> pushReplacementBackup<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.backup, result: result);
  Future<T?> pushReplacementSchedule<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.schedule, result: result);
  Future<T?> pushReplacementBrowseSources<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.browseSources, result: result);
  Future<T?> pushReplacementBrowseSourcesTv<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.browseSourcesTv, result: result);
  Future<T?> pushReplacementBrowseSource<T, TO>({required BrowseSourceRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.browseSource, arguments: args, result: result);
  Future<T?> pushReplacementBrowseSourceTv<T, TO>({required BrowseSourceRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.browseSourceTv, arguments: args, result: result);
  Future<T?> pushReplacementGenresTv<T, TO>({GenresTvRouteArgs? args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.genresTv, arguments: args, result: result);
  Future<T?> pushReplacementMyList<T, TO>({MyListRouteArgs? args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.myList, arguments: args, result: result);
  Future<T?> pushReplacementHistory<T, TO>({HistoryRouteArgs? args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.history, arguments: args, result: result);
  Future<T?> pushReplacementSeries<T, TO>({required SeriesRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.series, arguments: args, result: result);
  Future<T?> pushReplacementArrangeTabs<T, TO>({required ArrangeTabsRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.arrangeTabs, arguments: args, result: result);
  Future<T?> pushReplacementStreamingServices<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.streamingServices, result: result);
  Future<T?> pushReplacementStreamingServicesTv<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.streamingServicesTv, result: result);
  Future<T?> pushReplacementSubscriptions<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.subscriptions, result: result);
  Future<T?> pushReplacementDownloads<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.downloads, result: result);
  Future<T?> pushReplacementDownloadLocation<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.downloadLocation, result: result);
  Future<T?> pushReplacementDownloadedChapters<T, TO>({required PageBuilderRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.downloadedChapters, arguments: args, result: result);
  Future<T?> pushReplacementDownloadedShow<T, TO>({required PageBuilderRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.downloadedShow, arguments: args, result: result);
  Future<T?> pushReplacementReader<T, TO>({required PageBuilderRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.reader, arguments: args, result: result);
  Future<T?> pushReplacementTitleSearch<T, TO>({required PageBuilderRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.titleSearch, arguments: args, result: result);
  Future<T?> pushReplacementMangayomiSourcePrefs<T, TO>({required PageBuilderRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.mangayomiSourcePrefs, arguments: args, result: result);
  Future<T?> pushReplacementDrmPlayer<T, TO>({required DrmPlayerRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.drmPlayer, arguments: args, result: result);
  Future<T?> pushReplacementTvPlayer<T, TO>({required TvPlayerRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.tvPlayer, arguments: args, result: result);
  Future<T?> pushReplacementTrailer<T, TO>({required TrailerRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.trailer, arguments: args, result: result);
  Future<T?> pushReplacementOnboarding<T, TO>({required OnboardingRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.onboarding, arguments: args, result: result);
  Future<T?> pushReplacementHostChoosing<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.hostChoosing, result: result);
  Future<T?> pushReplacementViewerProfiles<T, TO>({ViewerProfilesRouteArgs? args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.viewerProfiles, arguments: args, result: result);
  Future<T?> pushReplacementProfileEditor<T, TO>({ProfileEditorRouteArgs? args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.profileEditor, arguments: args, result: result);
  Future<T?> pushReplacementTvSources<T, TO>({required FadePageRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.tvSources, arguments: args, result: result);
  Future<T?> pushReplacementMetaFilters<T, TO>({required FadePageRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.metaFilters, arguments: args, result: result);
  Future<T?> pushReplacementTvScreensaver<T, TO>({required FadePageRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.tvScreensaver, arguments: args, result: result);
  Future<T?> pushReplacementPartyPlayer<T, TO>({required PartyPlayerRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.partyPlayer, arguments: args, result: result);
  Future<T?> pushReplacementCover<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.cover, result: result);
  Future<T?> pushReplacementManageSource<T, TO>({required ManageSourceRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.manageSource, arguments: args, result: result);
  Future<T?> pushReplacementHutatsuSources<T, TO>({HutatsuSourcesRouteArgs? args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.hutatsuSources, arguments: args, result: result);
  Future<T?> pushReplacementCloudstreamSources<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.cloudstreamSources, result: result);
  Future<T?> pushReplacementAniyomiSources<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.aniyomiSources, result: result);
  Future<T?> pushReplacementMangayomiSources<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.mangayomiSources, result: result);
  Future<T?> pushReplacementStremioSources<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.stremioSources, result: result);
  Future<T?> pushReplacementMihonSources<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.mihonSources, result: result);
  Future<T?> pushReplacementLnreaderSources<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.lnreaderSources, result: result);
  Future<T?> pushReplacementSourceSettings<T, TO>({required SourceSettingsRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.sourceSettings, arguments: args, result: result);
  Future<T?> pushReplacementSourcePrefs<T, TO>({required SourcePrefsRouteArgs args, TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.sourcePrefs, arguments: args, result: result);
  Future<T?> pushReplacementProvidersHub<T, TO>({TO? result}) =>
      pushReplacementNamed<T, TO>(AppRoutes.providersHub, result: result);
}
