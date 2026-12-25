// Z Mode registration cluster, split out of injector.dart
// (god-file ratchet): the composition root stays in
// lib/core/di/, registration order and lifetimes unchanged.
// injector.dart re-exports registerHutatsuMode so existing
// callers and tests keep importing it from there.

import 'package:dio/dio.dart';
import 'package:get_it/get_it.dart';

import '../metadata/streaming_providers.dart';
import '../mode/content_mode_cubit.dart';
import '../playback/playback_prefs.dart';
import '../playback/source_health_store.dart';
import '../profiles/viewer_profile.dart';
import '../repository/catalogue_repository.dart';
import '../repository/catalogue_router.dart';
import '../repository/source_repository.dart';
import '../notify/app_toast.dart';
import '../notify/global_messenger.dart';
import '../zmode/anilist_catalogue.dart';
import '../zmode/mal_catalogue.dart';
import '../zmode/match_store.dart';
import '../zmode/metadata_provider_prefs.dart';
import '../zmode/metadata_repository.dart';
import '../zmode/playback_resolver.dart';
import '../zmode/simkl_catalogue.dart';
import '../zmode/source_matcher.dart';
import '../zmode/source_order_prefs.dart';
import '../zmode/tmdb_catalogue.dart';
import '../zmode/zmode_module.dart';
import '../zmode/zmode_prefs.dart';
import '../zmode/zmode_source_prefs.dart';

/// Everything Z Mode needs, registered in one place.
///
/// Registered even when the toggle is off: the router reads the pref per call,
/// so flipping the toggle never re-registers anything. Call once from
/// `initDependencies`, after `SourceRepository` and `ContentModeCubit`.
Future<void> registerHutatsuMode(GetIt sl) async {
  final matchStore = await MatchStore.open();
  sl.registerSingleton<MatchStore>(matchStore);

  final sourcePrefs = await ZSourcePrefs.open();
  sl.registerSingleton<ZSourcePrefs>(sourcePrefs);

  final sourceOrderPrefs = await SourceOrderPrefs.open();
  sl.registerSingleton<SourceOrderPrefs>(sourceOrderPrefs);

  sl.registerSingleton<SourceMatcher>(
    SourceMatcher(
      sources: sl<SourceRepository>(),
      store: matchStore,
      prefs: sourcePrefs,
      candidates: orderedCandidates,
      sweepCandidates: sweepList,
    ),
  );

  final providerPrefs = await MetadataProviderPrefs.open();
  sl.registerSingleton<MetadataProviderPrefs>(providerPrefs);

  // Shares the catalogue's transport: the API key is attached by the Dio
  // interceptor, so neither of them ever passes `api_key` by hand.
  sl.registerLazySingleton<StreamingProvidersService>(
    () => StreamingProvidersService(TmdbCatalogue.dioGet(sl<Dio>())),
  );

  sl.registerSingleton<MetadataRepository>(
    MetadataRepository(
      anilist: AniListCatalogue(
        AniListCatalogue.dioGql(sl<Dio>()),
        adultAllowed: () =>
            sl<PlaybackPrefs>().adultMetadata &&
            sl<ViewerProfileStore>().isLoadedForCurrentUser,
      ),
      tmdb: TmdbCatalogue(TmdbCatalogue.dioGet(sl<Dio>())),
      searchCandidates: sweepCandidates,
      mal: MalCatalogue(sl<Dio>()),
      simkl: SimklCatalogue(sl<Dio>()),
      providerPrefs: providerPrefs,
      // Say it out loud when the chosen provider was unreachable — silently
      // serving different data is how "why do my rows look wrong" starts.
      onProviderFallback: (name) {
        // A toast, not a SnackBar: the app uses toasts everywhere else, and a
        // SnackBar shoves the layout up and sits under the floating dock.
        //
        // Straight into the overlay, because there is no screen context here:
        // `showAppToast` resolves one with `Overlay.of`, and every context a
        // navigator key can hand back is either above the overlay or is the
        // overlay itself. Both threw "Overlay is null", so the warning never
        // actually reached anyone.
        final overlay = rootNavigatorKey.currentState?.overlay;
        if (overlay != null) {
          showAppToastIn(overlay, 'Showing results from $name');
        }
      },
      sources: sl<SourceRepository>(),
      matcher: sl<SourceMatcher>(),
      matchStore: matchStore,
      sourcePrefs: sourcePrefs,
      health: sl<SourceHealthStore>(),
      candidates: orderedCandidates,
      browseKind: () =>
          browseKindFor(sl<ContentModeCubit>().state, ZModePrefs.streamKind),
    ),
  );

  // Changing a title's source has to drop the resolver's cached winners for
  // it, or playback keeps serving the source that played last. Bound here
  // rather than injected because the resolver is built FROM the matcher.
  sl<SourceMatcher>().bindSourceChanged(
    sl<MetadataRepository>().playbackResolver.invalidateShow,
  );

  sl.registerSingleton<CatalogueRepository>(
    CatalogueRouter(
      source: sl<SourceRepository>(),
      metadata: sl<MetadataRepository>(),
      enabled: () => ZModePrefs.enabled,
    ),
  );

  // Expose PlaybackResolver directly so TvNativePlayer can invalidate the
  // winner cache when the native player reports a playback error.
  sl.registerSingleton<PlaybackResolver>(
    sl<MetadataRepository>().playbackResolver,
  );
}
