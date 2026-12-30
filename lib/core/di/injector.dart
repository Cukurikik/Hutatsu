import 'package:app_links/app_links.dart';
import 'package:hutatsu/core/notify/app_badge_service.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/network/connectivity_gate.dart';
import 'package:hutatsu/core/network/catalog_http_cache.dart';
import 'package:hutatsu/core/notify/cs_notify.dart';
import 'package:hutatsu/core/backup/notifications_backup.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/notify/inbox_context.dart';
import 'package:hutatsu/core/notify/inbox_download_observer.dart';
import 'package:hutatsu/core/notify/inbox_log.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import '../hutatsu_plugin/hutatsu_plugin_gate.dart'
    show HutatsuPluginGateContext;
import '../hutatsu_plugin/consent/hutatsu_plugin_sensitive_consent.dart';
import '../hutatsu_plugin/install/hutatsu_plugin_install_writer.dart';
import '../hutatsu_plugin/install/hutatsu_plugin_install_manager.dart';
import '../hutatsu_plugin/install/hutatsu_plugin_installed_record_store.dart';
import '../hutatsu_plugin/executor_host/hutatsu_plugin_declarative_record_loader.dart'
    show HutatsuInstalledRecordsSource;
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/aniyomi/source_icon_store.dart';
import 'package:hutatsu/core/lnreader/novel_cloudflare.dart';

import 'package:dio/dio.dart';
import 'package:hutatsu/core/network/network_client.dart';
import 'package:hutatsu/core/network/public_http_cache.dart';
import 'package:hutatsu/core/network/guarded_http_fetch.dart';
import 'package:hutatsu/core/network/public_https_url.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart' show MethodChannel, rootBundle;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding;
import 'builtin_manga_seed.dart';
import 'init_listener_registry.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestClient;
import 'package:hutatsu_source_bridge/hutatsu_source_bridge.dart';

import '../analytics/analytics.dart';
import '../analytics/detail_funnel.dart';
import '../app_check/app_check_monitor.dart';
import '../performance/performance_monitor.dart';
import '../announce/announcement.dart';
import '../backup/backup_cloud.dart';
import '../logging/app_logger.dart';
import '../logging/log_redaction.dart';
import '../backup/backup_payload.dart';
import '../logging/log_report_service.dart';
import '../mangayomi/mangayomi_manager.dart';
import '../announce/announcement_service.dart';
import '../cache/app_image_cache.dart';
import '../state/session_snapshot.dart';
import '../cache/index_cache.dart';
import '../cache/media_cache.dart';
import '../cache/profile_cache_purge.dart';
import '../hutatsu_plugin/hutatsu_plugin_index_cache.dart';
import '../platform/apple_tv.dart';
import '../platform/app_paths.dart';
import '../playback/category_store.dart';
import '../collections/smart_collection_store.dart';
import '../playback/series_groups.dart';
import '../playback/list_status_store.dart';
import '../playback/my_list.dart';
import '../playback/playback_prefs.dart';
import '../poster_source/custom_poster_prefs.dart';
import '../playback/pinned_sources.dart';
import '../notify/alert_digest.dart';
import '../playback/search_history.dart';
import '../search/saved_search.dart';
import '../search/search_filter_preset.dart';
import '../playback/search_prefs.dart';
import '../prefs/home_rows_prefs.dart';
import '../tracker/tracker_switch_prefs.dart';
import '../discord/discord_token_store.dart';
import '../privacy/session_wipe.dart';
import '../prefs/data_saver_prefs.dart';
import '../prefs/streaming_prefs.dart';
import '../prefs/nav_prefs.dart';
import '../playback/search_source_prefs.dart';
import '../playback/source_health_store.dart';
import '../playback/source_transparency.dart';
import '../../features/player/mpv_player_pool.dart';
import '../../features/player/danmaku_provider.dart';
import '../schedule/airing_service.dart';
import '../schedule/coming_soon_service.dart';
import '../privacy/account_data.dart' hide AccountDataService;
import '../account/account_data_service.dart';
import '../account/supabase_account_remote.dart';
import '../account/sync_account_sink.dart';
import '../privacy/incognito_mode.dart';
import '../sync/profile_sync_lease_remote.dart';
import '../sync/personal_annotation_sync.dart';
import '../sync/sync_collection_prefs.dart';
import '../sync/sync_engine.dart';
import '../sync/sync_lease.dart';
import '../sync/sync_rows.dart';
import '../sync/sync_store.dart';
import '../sync/sync_transport.dart';
import '../sync/sync_trigger.dart';
import '../sync/sync_types.dart';
import '../remote_config/remote_config_service.dart';
import '../logging/crash_reports.dart';
import '../notify/push_service.dart';
import '../local_library/local_library_store.dart';
import '../platform/platform_info.dart';
import '../platform/display_refresh_rate_service.dart';
import '../app_intents/quick_actions_service.dart';
import '../app_intents/handoff_activity.dart';
import '../app_intents/spotlight_index.dart';
import '../share/local_video_link.dart';
import '../share/saved_links_store.dart';
import '../personal/personal_title_store.dart';
import '../schedule/next_episode_countdown.dart';
import '../widget/continue_widget_service.dart';
import '../widget/next_episode_widget_service.dart';
import '../widget/next_episode_widget_transport.dart';
import '../widget/continue_widget_snapshot.dart';
import '../background/background_refresh_gate.dart';
import '../widget/home_widget_transport.dart';
import '../tv/watch_next_channel.dart';
import '../tv/watch_next_service.dart';
import '../background/ios_background_tasks.dart';
import '../live_activity/local_live_activity.dart';
import '../notify/launcher_badge.dart';
import '../../features/companion/apple_companion.dart';
import '../profiles/viewer_profile.dart';
import '../profiles/profile_lock_store.dart';
import '../profiles/profile_lock_remote.dart';
import '../profiles/synced_profile_lock_store.dart';
import '../profiles/profile_avatar_uploader.dart';
import '../search/algolia_catalog_search.dart';
import '../search/title_suggestion_service.dart';
import '../prefs/animation_prefs.dart';
import '../prefs/haptics.dart';
import '../accessibility/accessibility_prefs.dart';
import '../prefs/coach_marks.dart';
import '../prefs/detail_prefs.dart';
import '../playback/parental_guide_service.dart';
import '../playback/skip_service.dart';
import '../playback/resume_store.dart';
import '../reading/read_history.dart';
import '../reading/read_store.dart';
import '../reading/reader_overrides.dart';
import '../reading/reader_prefs.dart';
import '../playback/title_prefs.dart';
import '../../features/detail/detail_restoration.dart';
import '../playback/watch_history.dart';
import '../stats/activity_ledger.dart';
import '../stats/streak_prefs.dart';
import '../provider/cf_clearance_store.dart';
import '../provider/cloudstream_provider.dart';
import '../provider/provider_downloader.dart';
import '../provider/provider_manager.dart';
import '../../features/player/local_video_route.dart';
import '../../features/share/open_link_service.dart';
import '../provider/default_repo_seed.dart';
import '../provider/provider_registry.dart';
import '../provider/provider_repo_registry.dart';
import '../repository/catalogue_repository.dart';
import '../repository/provider_settings_repository.dart';
import '../repository/source_domain_overrides.dart';
import '../nuvio/nuvio_manager.dart';
import '../seanime/seanime_manager.dart';
import '../shosetsu/shosetsu_manager.dart';
import '../hayase/hayase_manager.dart';
import '../echo/echo_library.dart';
import '../echo/echo_lrclib_source.dart';
import '../echo/echo_manager.dart';
import '../echo/echo_player.dart';
import '../echo/echo_crossfade.dart';
import '../echo/echo_gapless.dart';
import '../echo/echo_replay_gain.dart';
import '../echo/echo_eq_preset.dart';
import '../echo/echo_rate_store.dart';
import '../echo/music_library_store.dart';
import '../echo/echo_audio_download.dart';
import '../torrent/torrent_privacy.dart';
import '../anilist/anilist_api.dart';
import '../stremio/stremio_manager.dart';
import '../stremio/stremio_home_cache.dart';
import '../stremio/stremio_backup.dart';
import '../stremio/stremio_remote.dart';
import '../stremio/stremio_sync.dart';
import '../stremio/stremio_provider.dart';
import '../repository/source_repository.dart';
import '../state/active_source_cubit.dart';
import '../locale/locale_controller.dart';
import '../zmode/genre_catalog.dart';
import '../zmode/metadata_repository.dart';
import '../zmode/source_score_store.dart';
import '../zmode/zmode_ids.dart';
import '../zmode/zmode_prefs.dart';
import '../zmode/tmdb_catalogue.dart';
import '../theme/app_font_prefs.dart';
import '../theme/theme_controller.dart';
import '../metadata/episode_metadata_service.dart';
import '../metadata/metadata_enrichment.dart';
import '../metadata/jikan_kitsu_metadata.dart';
import '../metadata/people_service.dart';
import '../app_config.dart';
import '../environment.dart';
import '../metadata/tmdb.dart';
import 'package:hutatsu/core/metadata/tmdb_fallback.dart';
import '../metadata/title_logo_service.dart';
import '../mode/content_mode_cubit.dart';
import '../trailer/trailer_service.dart';
import '../anilist/anilist_graphql.dart';
import '../anilist/anilist_network_policy.dart';
import '../anilist/anilist_service.dart';
import '../anilist/anilist_store.dart';
import '../tracker/betaseries_service.dart';
import '../tracker/mal_service.dart';
import '../tracker/mangabaka_service.dart';
import '../tracker/simkl_service.dart';
import '../tracker/tracker_binding_store.dart';
import '../tracker/tracker_hub.dart';
import '../tracker/relay/tracker_relay.dart';
import '../app_mode.dart';
import '../backup/backup_service.dart';
import '../backup/sources_backup.dart';
import '../backup/library_backup.dart';
import '../backup/settings_backup.dart';
import '../download/chapter_download_store.dart';
import '../download/chapter_downloader.dart';
import '../download/download_manager.dart';
import '../offline/hive_offline_kv_store.dart';
import '../offline/offline_e2e.dart';
import '../download/download_prefs.dart';
import '../download/download_service.dart';
import '../download/metered_download.dart';
import '../download/metered_download_policy.dart';
import '../download/smart_download_service.dart';
import '../torrent/torrent_download_service.dart';
import '../torrent/torrent_prefs.dart';
import '../torrent/torrent_service.dart';
import '../notify/subscription_store.dart';
import '../schedule/release_subscription_store.dart';
import '../models/release_schedule.dart';
import '../notify/notification_service.dart';
import '../notify/subscription_checker.dart';
import '../discord/discord_rpc.dart';
import '../aniyomi/aniyomi_extension_service.dart';
import '../aniyomi/aniyomi_provider.dart';
import '../lnreader/lnreader_extension_service.dart';
import '../lnreader/lnreader_manager.dart';
import '../lnreader/novel_lang_prefs.dart';
import '../prefs/source_lang_prefs.dart';
import '../lnreader/lnreader_runtime.dart' show LnReaderHttpResponse;
import '../mihon/mihon_extension_service.dart';
import '../mihon/mihon_manager.dart';
import '../mihon/mihon_provider.dart';
import '../mihon/mihon_repo.dart';
import '../tsundoku/tsundoku_extension_service.dart';
import '../tsundoku/tsundoku_manager.dart';
import '../tsundoku/tsundoku_provider.dart';
import '../tsundoku/tsundoku_repo.dart';
import '../ireader/ireader_extension_service.dart';
import '../ireader/ireader_manager.dart';
import '../ireader/ireader_provider.dart';
import '../ireader/ireader_repo.dart';
import '../kotatsu/kotatsu_extension_service.dart';
import '../kotatsu/kotatsu_manager.dart';
import '../kotatsu/kotatsu_provider.dart';
import '../../features/auth/auth_cubit.dart';
import '../../features/auth/mfa_totp.dart';
import '../../features/auth/tv_pairing_service.dart';
import '../../features/home/cubit/home_cache.dart';
import '../../features/home/cubit/home_cubit.dart';
import '../../features/watch_together/watch_chat_moderation.dart';
import '../../features/home/library_bulk_smart.dart';
import '../../features/watch_together/watch_room_service.dart';
import '../storage/profile_key_value_store.dart';
import '../local_library/epub_metadata.dart';
import '../../features/watch_together/watch_together_controller.dart';
import '../../features/watch_together/watch_presence_gate.dart';
import '../../features/watch_together/watch_presence_prefs.dart';
import '../cast/cast_controller.dart';
import '../tv/tv_native_contract.dart';
import '../tv/tv_playback_prefs.dart';
import '../cast/cast_proxy.dart';
import '../cast/dart_cast_adapter.dart';
import '../cast/dart_cast_plugin_planner.dart';
import '../supabase/supabase_service.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'managed_extensions_production_di.dart';
import 'injector_zmode.dart';
import 'injector_network.dart';
import 'injector_init_once.dart';
export 'injector_init_once.dart';
import 'injector_download_gate.dart';
export 'injector_download_gate.dart';

export 'injector_network.dart' show applySimklConventions;
export 'injector_zmode.dart' show registerHutatsuMode;


// Ronde 74 fix H2: sources PROVEN non-NSFW across every
// ecosystem that carries a per-source flag. Anything not in
// this set — NSFW-flagged anywhere, cs:, ecosystems without a
// proof here, unknown ids — is never checked on iOS.
Set<SourceId> iosKnownSafeSourceIds() => {
  if (sl.isRegistered<ProviderRegistry>())
    ...sl<ProviderRegistry>().knownSafeSourceIds(),
  if (sl.isRegistered<AniyomiManager>())
    for (final provider in sl<AniyomiManager>().allInstalled)
      if (provider is AniyomiProvider && !provider.info.nsfw)
        provider.sourceId,
  if (sl.isRegistered<MihonManager>())
    for (final provider in sl<MihonManager>().allInstalled)
      if (!provider.info.nsfw) provider.sourceId,
  if (sl.isRegistered<KotatsuManager>())
    for (final provider in sl<KotatsuManager>().allInstalled)
      if (!provider.info.nsfw) provider.sourceId,
  if (sl.isRegistered<IReaderManager>())
    for (final provider in sl<IReaderManager>().allInstalled)
      if (!provider.info.nsfw) provider.sourceId,
  if (sl.isRegistered<TsundokuManager>())
    for (final provider in sl<TsundokuManager>().allInstalled)
      if (!provider.info.nsfw) provider.sourceId,
};
// Ronde 75 fix H2: NSFW flags from EVERY ecosystem, so a
// conflicting flag anywhere vetoes a safe claim elsewhere
// (widget allowlist, direct-continue classification). Top-
// level so every surface reads the SAME set instead of
// rebuilding its own copy and drifting.
Set<SourceId> allEcosystemNsfwSourceIds() => {
  if (sl.isRegistered<ProviderRegistry>())
    ...sl<ProviderRegistry>().nsfwSourceIds(),
  if (sl.isRegistered<AniyomiManager>())
    for (final provider in sl<AniyomiManager>().allInstalled)
      if (provider is AniyomiProvider && provider.info.nsfw)
        provider.sourceId,
  if (sl.isRegistered<MihonManager>())
    for (final provider in sl<MihonManager>().allInstalled)
      if (provider.info.nsfw) provider.sourceId,
  if (sl.isRegistered<KotatsuManager>())
    for (final provider in sl<KotatsuManager>().allInstalled)
      if (provider.info.nsfw) provider.sourceId,
  if (sl.isRegistered<IReaderManager>())
    for (final provider in sl<IReaderManager>().allInstalled)
      if (provider.info.nsfw) provider.sourceId,
  if (sl.isRegistered<TsundokuManager>())
    for (final provider in sl<TsundokuManager>().allInstalled)
      if (provider.info.nsfw) provider.sourceId,
};

/// Local sync ownership follows the visible account even while its session
/// needs reconnecting. An unfinished auth restore may still use the session.
/// A session that still owes a TOTP code owns nothing either way
/// (AY15): neither the cached identity nor the aal1 session id
/// may write or pull sync data until the challenge succeeds.
UserId? localSyncUserId(AuthState state, UserId? sessionUserId) {
  if (state.mfaChallengeRequired) return null;
  if (state.status == AuthStatus.unknown) return sessionUserId;
  return UserId.fromNullable(state.isLoggedIn ? state.user!.id : null);
}

/// TV-only deferred boot work. Must not run during [initDependencies] on
/// Apple TV (splash wedge). Android TV skips [loadAll] entirely — metadata
/// Home does not need JS providers, and evaluating hanging sources blocked
/// D-pad for seconds.
Future<void> Function()? _deferredAppleTvBoot;

/// Runs work queued by [initDependencies] on TV. Call only after the splash
/// gate ([HutatsuApp._boot]) has completed.
Future<void> runDeferredAppleTvBootTasks() async {
  final task = _deferredAppleTvBoot;
  _deferredAppleTvBoot = null;
  if (task == null) {
    tvosProvidersReady = true;
    return;
  }
  try {
    await task().timeout(const Duration(seconds: 30));
  } catch (e, st) {
    ErrorReporting.debug('tvOS deferred provider load failed: $e\n$st', context: 'boot');
  } finally {
    tvosProvidersReady = true;
  }
}

/// True once [runDeferredAppleTvBootTasks] has finished (success or failure).
/// Home must not call into provider JS before this on TV.
bool tvosProvidersReady = false;

/// Browser-like default headers for LNReader plugin requests — a straight
/// mirror of LNReader's own `makeInit` (src/plugins/helpers/fetch.ts). Some
/// novel hosts (e.g. webnovel.com) sit behind Cloudflare bot-fight that 403s
/// a bare request which doesn't look like a browser; it's a fingerprint check,
/// not a challenge to solve, so real LNReader passes these headers and works
/// with no CF solver. Merged UNDER each plugin's own headers so a plugin that
/// sets its own User-Agent (WebNovel ships a desktop-Chrome UA) still wins.
/// Pure headers → identical behaviour on Android and iOS, no WebView.
///
/// Accept-Encoding is intentionally left out: dart:io already sends `gzip` and
/// auto-decompresses it, whereas declaring `deflate` here would hand back a
/// body dart:io won't decode.
const Map<String, String> _lnreaderBrowserHeaders = {
  'User-Agent':
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
  'Accept': '*/*',
  'Accept-Language': 'en-US,en;q=0.9',
  'Sec-Fetch-Mode': 'cors',
  'Connection': 'keep-alive',
  'Cache-Control': 'max-age=0',
};

/// Headers alone don't clear webnovel.com's Cloudflare bot-fight — confirmed
/// on-device, still 403 with the full browser header block above. That gate
/// is on the TLS/JA3 fingerprint, and dart:io/Dio's doesn't pass it. Android's
/// native OkHttp (Conscrypt/BoringSSL) has a Chrome-like fingerprint that
/// does — it's how the real LNReader app (RN → OkHttp) gets through — so on
/// Android the LNReader fetch tries this channel (see NovelHttp.kt) before
/// falling back to Dio. iOS/other platforms never touch this and keep using
/// Dio as before.
const MethodChannel _novelHttp = MethodChannel('hutatsu/novel_http');

/// One-time app bootstrap: Hive boxes, Dio, the shared provider runtime,
/// the provider registry (built-in providers seeded from assets + any
/// repo-installed providers), and the bundled extractors.
const _deviceChannel = MethodChannel('com.hutatsu.app/device');

/// Fresh Managed Extensions gate context from real app
/// state: identity loaded + Kids from
/// [ViewerProfileStore] (unregistered/unloaded =
/// fail-closed), incognito from [IncognitoMode], the
/// explicit 18+ toggle from [PlaybackPrefs.nsfwSources]
/// (default off, unreadable = off), app version
/// [kAppVersion]. Same sources the declarative hub
/// wiring reads per load, so the install writer and
/// the hub loader can never disagree about the gate.
/// No sensitive capability is approved here:
/// approval is per-capability UI consent, supplied
/// per install request from the sensitive-consent
/// screen's grant (bound to the exact manifest and
/// active profile scope), so a manifest asking for
/// a sensitive capability is still rejected by the
/// writer fail-closed without that grant.
HutatsuPluginGateContext managedExtensionGateContext() {
  final profileStore =
      sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>()
          : null;
  var adultToggle = false;
  try {
    adultToggle = sl.isRegistered<PlaybackPrefs>() &&
        sl<PlaybackPrefs>().nsfwSources;
  } catch (_) {
    // Prefs not ready: toggle counts as off.
    adultToggle = false;
  }
  return HutatsuPluginGateContext(
    identityLoaded:
        profileStore?.isLoadedForCurrentUser ?? false,
    isKids: profileStore?.activeProfile.isKids ?? true,
    isIncognito: IncognitoMode.on,
    adultToggle18: adultToggle,
    currentAppVersion: kAppVersion,
  );
}

/// Active profile key (`owner:profileId`) for Managed
/// Extensions opt-in, explicit community selection,
/// and consent, read fresh per call and only once
/// identity is loaded for the current account —
/// otherwise null, so every approval resolves to
/// none (fail-closed). The installed-record store
/// and the install writer share this one provider,
/// so a record can never be written under a profile
/// scope the store would not read back.
String? managedExtensionProfileKey() {
  final profileStore =
      sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>()
          : null;
  if (profileStore == null ||
      !profileStore.isLoadedForCurrentUser) {
    return null;
  }
  return profileStore.torrentIdentity;
}

/// Re-register a fresh [SyncEngine] after the previous one
/// was disposed (jarum review58 #2): installs it as
/// [SyncEngine.shared] and replaces the GetIt singleton, so
/// `sl<SyncEngine>()` never hands out the dead instance
/// forever. Holders of the old instance (remotes, sink,
/// trigger closures) revive through `requireSyncEngine`.
/// Merge order: AY21 -> AYWIRING3 -> AY8 -> this hunk; one
/// injector writer at a time. Production never disposes the
/// shared engine in normal operation — this is the explicit
/// lifecycle/teardown revive path, not a hot swap.
/// Hook satu pintu (jarum review59 #2): setiap install
/// shared — langsung maupun lewat [reregisterSyncEngine] —
/// menyelaraskan singleton GetIt ke instance yang sama.
/// Penghapusan registrasi lama GetIt berjalan sinkron
/// sebelum future-nya selesai (tanpa disposing function),
/// jadi pembaca langsung sesudah install tidak melihat
/// instance lama.
void _syncEngineSharedInstallHook(SyncEngine fresh) {
  if (sl.isRegistered<SyncEngine>()) {
    final old = sl<SyncEngine>();
    if (identical(old, fresh)) return;
    unawaited(Future<void>.sync(
      () => sl.unregister<SyncEngine>(instance: old),
    ));
  }
  sl.registerSingleton<SyncEngine>(fresh);
}

Future<SyncEngine> reregisterSyncEngine(SyncEngine fresh) async {
  registerSharedSyncInstallHook(_syncEngineSharedInstallHook);
  return installSharedSyncEngine(fresh);
}

Future<void> initDependencies({bool Function()? isOffline}) =>
    runDependencyInitOnce(() => _initDependenciesOnce(isOffline: isOffline));

Future<void> _initDependenciesOnce({bool Function()? isOffline}) async {
  // Detect device class first so every subsequent registration can gate on it.
  // Wrapped in try/catch: no native handler (tests, iOS, web) → phone behavior.
  // tvOS has no Android `isTv` channel; [isAppleTv] covers Apple TV.
  bool isTv = false;
  try {
    isTv = (await _deviceChannel.invokeMethod<bool>('isTv')) ?? false;
  } catch (_) {
    isTv = false;
  }
  if (!isTv && isAppleTv) isTv = true;
  isTv = resolveIsTvMode(
    deviceIsTv: isTv,
    forceTvPreview: const bool.fromEnvironment('HUTATSU_TV_PREVIEW'),
    debugBuild: kDebugMode,
  );
  if (isTv) tvosProvidersReady = false;
  sl.registerSingleton<AppMode>(AppMode(isTv: isTv));

  await initHiveForApp();
  if (isAppleTv) await AppImageCache.init();
  // Cache of the signed-in user so the logged-in UI appears INSTANTLY on boot
  // (AuthCubit reads it before the network session check). See AuthCubit.restore.
  await openBoxSafely(AuthCubit.cacheBoxName);
  await ProviderDownloader.init();

  // Supabase is already Supabase.initialize()d in main.dart; this is just the
  // thin client wrapper the stores/services depend on.
  sl.registerSingleton<SupabaseService>(SupabaseService());
  sl.registerLazySingleton<TvPairingService>(
    () => TvPairingService(sl<SupabaseService>()),
  );
  // Resolved lazily so cached signed-in accounts can keep local offline writes.
  UserId? currentUserId() => sl.isRegistered<AuthCubit>()
      ? localSyncUserId(
          sl<AuthCubit>().state,
          UserId.fromNullable(sl<SupabaseService>().currentUserId()),
        )
      : sl<SupabaseService>().currentUserId();

  // The previous backend's VPS client remains only for the
  // profile PIN lock RPC, and only when VPS_SYNC_URL is explicitly
  // configured (R61 degradation otherwise).
  final endpoint = Uri.tryParse(Environment.vpsSyncUrl);
  if (endpoint == null ||
      endpoint.scheme != 'https' ||
      endpoint.host.isEmpty ||
      endpoint.userInfo.isNotEmpty ||
      endpoint.hasQuery ||
      endpoint.hasFragment) {
    throw StateError('VPS_SYNC_URL must be a valid HTTPS sync endpoint');
  }
  final vpsClient = PostgrestClient(
    endpoint.toString().replaceFirst(RegExp(r'/$'), ''),
  );
  String? cloudAccessToken() =>
      sl<SupabaseService>().client.auth.currentSession?.accessToken;
  // C5 backend: seed flags, pull cursors and last-pull markers from
  // the VPS era must not carry over — the sync collections start
  // empty on the new backend, so every store re-seeds local data
  // before its first destructive pull.
  const backendNamespace = 'c5';

  // Cloudflare C5 sync engine: persistent queue + mirror +
  // conflicts, push/pull through the hutatsu-sync Worker, C4
  // lease for exclusive mutations (viewer profiles, backup).
  // Gates are fail-closed and re-read on every enqueue/push/pull:
  // signed-in with a live token, profile identity loaded for this
  // account, not Kids, not incognito, not guest.
  await HiveSyncStateStore.init();
  // Shared fail-closed gate: sync and (BE11) watch-party broadcast
  // read the exact same snapshot logic, re-read live per action.
  SyncGateState syncGate() {
    final profileStore = sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>()
        : null;
    final token = cloudAccessToken();
    return SyncGateState(
      userId: currentUserId(),
      hasAccessToken: token != null && token.trim().isNotEmpty,
      identityLoaded: profileStore?.isLoadedForCurrentUser ?? false,
      incognito: IncognitoMode.on,
      isGuest:
          profileStore == null ||
          profileStore.dataProfileId == kGuestProfileId,
    );
  }

  // B3 personal rating/note/tags: opt-in per collection, default
  // OFF everywhere (owner data-scope gate). The store and the
  // engine share the exact same fail-closed gate.
  await PersonalAnnotationStore.init();
  final personalAnnotations = PersonalAnnotationStore(
    gate: syncGate,
    currentProfileId: () => sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>().dataProfileId.value
        : kDefaultProfileId.value,
  );
  PersonalAnnotationStore.shared = personalAnnotations;
  sl.registerSingleton<PersonalAnnotationStore>(personalAnnotations);
  // B3 per-collection opt-out flags live in the existing sync-meta
  // box; open it before the engine so its callback can read
  // synchronously at enqueue time.
  await openBoxSafely(SyncCollectionPrefs.boxName);
  final syncCollectionPrefs = SyncCollectionPrefs.hive();
  final syncEngine = SyncEngine(
    collectionEnabled: (collection) =>
        syncCollectionPrefs.isEnabled(currentUserId(), collection),
    transport: HttpSyncTransport(
      baseUrl: Uri.parse(Environment.syncWorkerUrl),
      accessToken: cloudAccessToken,
    ),
    store: HiveSyncStateStore(),
    leaseGate: ProfileSyncLeaseGate(
      PostgrestProfileSyncLeaseRemote(
        PostgrestClient(
          '${Environment.supabaseUrl}/rest/v1',
          headers: {'apikey': Environment.supabaseAnonKey},
        ),
        cloudAccessToken,
      ),
    ),
    gate: syncGate,
    personalSyncOptIn: personalAnnotations.isOptedIn,
  );
  // Opt-out / identity change strips queued personal fields.
  personalAnnotations.onIdentityChanged = (collection) async {
    // Jarum review58 #2: resolve hidup; tanpa engine hidup
    // antrean persisten tetap di store bersama dan strip
    // berikutnya pada engine revive yang sama store-nya.
    final live = liveSyncEngineOrNull(syncEngine);
    if (live != null) {
      await live.stripQueuedPersonalFields(collection: collection);
    }
  };
  registerSharedSyncInstallHook(_syncEngineSharedInstallHook);
  installSharedSyncEngine(syncEngine);
  // Audit R12: flush antrean saat connectivity kembali (stream
  // verdict gerbang yang sama dengan probe Home) dan saat resume
  // (dipanggil app_sync_controller), ter-debounce satu flush.
  // Gate dibaca dari engine sendiri — incognito/guest memblokir di
  // titik flush, lease tetap urusan engine, tidak diterobos.
  final syncTrigger = SyncTriggerController(
    connectivityChanges: ConnectivityGate.production().changes,
    // Jarum review58 #2: closure trigger resolve engine
    // hidup tiap flush — instance awal ter-dispose revive
    // ke shared hasil re-register, tanpa shared hidup
    // hasil sync_unavailable eksplisit (kontrak never-throws).
    syncNow: () async {
      final live = liveSyncEngineOrNull(syncEngine);
      if (live == null) {
        return const SyncRunResult(
          pushed: 0,
          pulled: 0,
          conflicts: 0,
          pending: 0,
          errorCode: 'sync_unavailable',
        );
      }
      return live.syncNow();
    },
    gateBlock: () =>
        liveSyncEngineOrNull(syncEngine)?.gateBlock ??
        SyncGateBlock.signInRequired,
  );
  sl.registerSingleton<SyncTriggerController>(syncTrigger);
  syncTrigger.start();

  await ViewerProfileStore.init();
  sl.registerSingleton<ViewerProfileStore>(
    ViewerProfileStore(
      remote: ViewerProfileRemote(engine: syncEngine),
      currentUserId: currentUserId,
      onProfileDataDeleted: (owner, id) async {
        if (sl.isRegistered<ProfileLockStore>()) {
          await sl<ProfileLockStore>().forgetDeletedProfile(owner, id);
        }
        // A deleted profile must stop counting as a source owner.
        if (sl.isRegistered<ProfileSources>()) {
          await sl<ProfileSources>().forgetProfile(id);
        }
        if (sl.isRegistered<EchoManager>()) {
          await sl<EchoManager>().forgetProfile(id.value);
        }
        // AY23 remainder (AY14): a deleted profile's Seanime
        // switches/config/$store/master flag must not resurrect
        // under a reused id. Guarded like its siblings because
        // SeanimeManager registers after ViewerProfileStore.
        if (sl.isRegistered<SeanimeManager>()) {
          await sl<SeanimeManager>().forgetProfile(id.value);
        }
        // The session snapshot purge runs through the store's own
        // queue, so a save enqueued before deletion cannot land
        // after the box sweep and resurrect the snapshot.
        if (sl.isRegistered<SessionSnapshotStore>()) {
          await sl<SessionSnapshotStore>().purgeProfile(id.value);
        }
        if (sl.isRegistered<SavedLinksStore>()) await sl<SavedLinksStore>().purgeProfile(id);
        // Smart collection definitions are per-profile local data;
        // a deleted profile's bucket must not resurrect (ronde 70).
        if (sl.isRegistered<SmartCollectionStore>()) {
          await sl<SmartCollectionStore>().forgetProfile(id);
        }
        // Favorites/playlists/history/queue are per-profile
        // local data too (ronde 76); purge the deleted bucket.
        if (sl.isRegistered<EchoLibraryStore>()) {
          await sl<EchoLibraryStore>().forgetProfile(id);
        }
        // Release-schedule opt-ins are per account+profile; a deleted
        // profile's rows and scheduled alerts must not outlive it.
        if (sl.isRegistered<ReleaseSubscriptionStore>()) {
          final removed = await sl<ReleaseSubscriptionStore>()
              .forgetProfile(owner, id);
          for (final row in removed) {
            await NotificationService.instance.cancelReleaseAlert(
              EntityNumericId(
                releaseNotificationId(
                  '${row.owner}|${row.profileId}|${row.sourceId}|${row.url}',
                ),
              ),
            );
          }
        }
        // The persisted Echo playback rate is keyed by
        // owner+profile; purge the deleted profile's rate
        // so a reused id never resurrects it.
        if (sl.isRegistered<EchoRateStore>()) {
          await sl<EchoRateStore>().forgetProfile(owner, id.value);
        }
        // Deleting a non-active profile bumps no context, but
        // its remembered rows/previews must not linger.
        unawaited(
          ProfileCachePurge.shared.purge(
            ProfileCachePurgeReason.identityTransition,
          ),
        );
        // A deleted profile's managed-extension opt-in,
        // explicit community selection, and consent must
        // not resurrect if the profile id is reused.
        if (sl.isRegistered<HutatsuInstalledRecordStore>()) {
          await sl<HutatsuInstalledRecordStore>()
              .forgetProfile('$owner:${id.value}');
        }
        if (sl.isRegistered<
            HutatsuSensitiveConsentSessionStore>()) {
          sl<HutatsuSensitiveConsentSessionStore>()
              .clearProfile('$owner:${id.value}');
        }
        // Local library books are per-profile files; a deleted
        // profile bucket must not resurrect (audit skills C3).
        if (sl.isRegistered<LocalLibraryStore>()) {
          await sl<LocalLibraryStore>().forgetProfile(owner, id.value);
        }
        // Personal rating/note/tags are per-profile private data;
        // a deleted profile's bucket is purged, never inherited.
        if (sl.isRegistered<PersonalAnnotationStore>()) {
          await sl<PersonalAnnotationStore>().purgeProfile(owner, id.value);
        }
        // UX4: the deleted profile's inbox rows die with it, so a
        // recycled profile id cannot resurrect its titles.
        if (sl.isRegistered<AnnouncementStore>() &&
            Hive.isBoxOpen(AnnouncementStore.boxName)) {
          await sl<AnnouncementStore>().purgeProfile(id.value);
        }
        // AY15: personal titles (`o:owner:profile::` keys) and
        // the music library (`kind:profileId` keys) are
        // per-profile stores whose key schemes the prefix sweep
        // in ViewerProfileStore can never match; purge them here,
        // guarded like their siblings (both register after
        // ViewerProfileStore), so a reused id resurrects neither.
        if (sl.isRegistered<PersonalTitleStore>()) {
          await sl<PersonalTitleStore>().forgetProfile(owner, id.value);
        }
        if (sl.isRegistered<MusicLibraryStore>()) {
          await sl<MusicLibraryStore>().forgetProfile(id.value);
        }
        // AY16: smart lists (box library_smart_lists, kunci
        // sl:<sha256(owner:profile)>) sama tidak terjangkau
        // prefix sapuan; purge identitas persis, ter-guard
        // seperti saudaranya (terdaftar sesudah
        // ViewerProfileStore), supaya id pakai ulang tidak
        // membangkitkan daftar profil terhapus.
        if (sl.isRegistered<SmartListStore>()) {
          await sl<SmartListStore>().forgetProfile(owner, id.value);
        }
        // AY20 hashed owner+profile stores (rotasi RB2
        // vc23891): party-chat mutes and EPUB progress are
        // keyed by a hash the prefix sweep can never match;
        // purge the exact identity here, guarded like their
        // siblings, so a reused id resurrects neither.
        if (sl.isRegistered<WatchRoomService>()) {
          await sl<WatchRoomService>().moderation.purgeProfile(
            ownerKey: owner,
            profileId: id.value,
          );
        }
        try {
          final readerBox = await openBoxSafely(ReaderPrefs.boxName);
          await EpubProgressStore(
            HiveProfileKeyValueStore(readerBox),
          ).purgeProfile(ownerKey: owner, profileId: id.value);
        } catch (_) {
          // Delete must not fail because EPUB progress could
          // not be purged; the row stays hashed and unreadable
          // to any other profile in the meantime.
        }
      },
      deleteAvatar: (url) async {
        final token =
            sl<SupabaseService>().client.auth.currentSession?.accessToken;
        if (token == null) return false;
        return ProfileAvatarUploader(sl<Dio>()).delete(url: url, token: token);
      },
    ),
  );
  // Managed Extensions installed-record provider: the
  // device-local store the production record loader
  // reads through the hub wiring, plus the install
  // writer that is the only way a record enters it.
  // Registered here (the only registration site) so
  // the hub is no longer honestly empty once records
  // are installed; with none installed it stays empty
  // with its explanation, and no record is invented.
  // Store and writer share the one profile-key
  // provider and the writer reads the same fresh gate
  // context sources as the hub wiring: identity
  // unloaded, Kids, or incognito blocks the write
  // before anything is stored, the pinned
  // entrySha256 is verified before any parsing, and
  // community records stay explicit-selection +
  // quarantine + labelled unverified. The install
  // manager/index must call the writer's install,
  // never the store's raw put. The box is not in any
  // backup/sync allowlist.
  final managedExtensionRecords =
      await HutatsuInstalledRecordStore.open(
    profileKeyProvider: managedExtensionProfileKey,
  );
  sl.registerSingleton<HutatsuInstalledRecordStore>(
    managedExtensionRecords,
  );
  sl.registerSingleton<HutatsuInstalledRecordsSource>(
    managedExtensionRecords.source,
  );
  sl.registerSingleton<HutatsuInstallStoreWriter>(
    HutatsuInstallStoreWriter(
      store: managedExtensionRecords,
      contextProvider: managedExtensionGateContext,
      profileKeyProvider: managedExtensionProfileKey,
    ),
  );
  // Sensitive-consent grants live in memory only:
  // an incognito grant is session-only and never
  // persisted, a persistent grant only passes
  // through here until the install manager hands
  // it to the writer above. Revoke/profile-switch/
  // logout clear it immediately.
  final consentSessionStore =
      HutatsuSensitiveConsentSessionStore();
  sl.registerSingleton<
      HutatsuSensitiveConsentSessionStore>(
    consentSessionStore,
  );
  // Profile switch / Kids-incognito flip drops
  // every in-memory grant immediately: a grant
  // approved under one profile scope (or in
  // incognito) must never be reusable under
  // another. Persistent consent bindings in the
  // record store are unaffected here; their purge
  // stays with the writer APIs.
  sl<ViewerProfileStore>()
      .active
      .addInitListener(consentSessionStore.clearAll);
  IncognitoMode.notifier
      .addInitListener(consentSessionStore.clearAll);
  // Install manager: the one install/activate path
  // from a verified index/catalog candidate to the
  // writer above. A sensitive manifest must pass a
  // fresh per-permission consent first (the UI
  // wiring binds the requester to the sensitive
  // consent screen; reject/cancel/profile-Kids-
  // toggle-quarantine flip installs and activates
  // nothing, an incognito session grant is never
  // persisted, a manifest without sensitive
  // capabilities is not forced through consent,
  // community stays explicit-selection + quarantine
  // + labelled unverified, and official never skips
  // sensitive consent). Same store, session store,
  // gate context, and profile key as the writer, so
  // consent scope can never drift from write scope.
  sl.registerSingleton<HutatsuInstallManager>(
    HutatsuInstallManager(
      writer: sl<HutatsuInstallStoreWriter>(),
      store: managedExtensionRecords,
      sessionStore: consentSessionStore,
      contextProvider: managedExtensionGateContext,
      profileKeyProvider: managedExtensionProfileKey,
    ),
  );
  sl.registerLazySingleton<LocalLibraryStore>(
    LocalLibraryStore.production,
  );
  sl.registerSingleton<ProfileLockStore>(
    SyncedProfileLockStore(
      remote: PostgrestProfileLockRemote(vpsClient, cloudAccessToken),
      currentUserId: currentUserId,
      isOffline: isOffline,
      onGrantsChanged: (grants) {
        if (grants.isEmpty) {
          vpsClient.headers.remove('x-profile-grants');
        } else {
          vpsClient.headers['x-profile-grants'] = jsonEncode(grants);
        }
      },
      isolateGuestData: () => sl<ViewerProfileStore>().isolateGuestData(),
    ),
  );
  ProfileId currentProfileId() => sl<ViewerProfileStore>().dataProfileId;

  // Which profile has which source on. The files stay shared; this is only
  // the per-profile list (see ProfileSources).
  await ProfileSources.init();
  final profileSources = ProfileSources(
    activeProfileId: currentProfileId,
    onContextChanged: () =>
        sl<ViewerProfileStore>().contextRevision.value++,
  );
  sl.registerSingleton<ProfileSources>(profileSources);
  // Switching profile changes which sources are on, so caches must rebuild.
  sl<ViewerProfileStore>().contextRevision.addInitListener(
    profileSources.profileChanged,
  );

  await ResumeStore.init();
  sl.registerSingleton<ResumeStore>(
    ResumeStore(currentProfileId: currentProfileId),
  );
  await ReadStore.init();
  sl.registerSingleton<ReadStore>(
    ReadStore(currentProfileId: currentProfileId),
  );
  // P4 state restoration: exact player/reader session for process death.
  await SessionSnapshotStore.init();
  sl.registerSingleton<SessionSnapshotStore>(
    SessionSnapshotStore(currentProfileId: currentProfileId),
  );
  // Local statistics ledger (ronde 67): daily aggregates per profile,
  // credited from the history save hooks below. Genre/format snapshots
  // come from My List when the title is saved there; otherwise they stay
  // honestly unknown. Nothing is synced or sent anywhere.
  await ActivityLedger.init();
  final activityLedger = ActivityLedger(
    currentProfileId: currentProfileId,
    metadataLookup: (sourceId, showId, showUrl) {
      if (!sl.isRegistered<MyListStore>()) return null;
      for (final item in sl<MyListStore>().all()) {
        if (item.sourceId == sourceId &&
            (item.id == showId || (showUrl != null && item.url == showUrl))) {
          return (
            genres: item.genres,
            format: item.type.name,
            // The saved title's own flag is the adult proof the
            // ledger seed gate needs; its catalogue ids let the
            // finished title exclude its twin under another source.
            isAdult: item.isAdult,
            externalKeys: [
              if (item.malId != null) 'mal:${item.malId}',
              if (item.anilistId != null) 'al:${item.anilistId}',
              if (item.tmdbId != null)
                // Link kind wins over a lost flag, as everywhere the
                // TMDB namespace is spelled (MediaItem.tmdbNamespaceIsTv).
                'tmdb:${item.tmdbNamespaceIsTv ? 'tv' : 'movie'}:'
                    '${item.tmdbId}',
              if (item.imdbId != null && item.imdbId!.isNotEmpty)
                'imdb:${item.imdbId}',
            ],
          );
        }
      }
      return null;
    },
  );
  sl.registerSingleton<ActivityLedger>(activityLedger);
  unawaited(activityLedger.ensureRecordingStarted());
  await WatchHistory.init();
  sl.registerSingleton<WatchHistory>(
    WatchHistory(
      sl<SupabaseService>(),
      currentUserId,
      remote: HistoryRemote(engine: syncEngine),
      currentProfileId: currentProfileId,
      backendNamespace: backendNamespace,
      activityLedger: activityLedger,
    ),
  );
  await ReadHistory.init();
  sl.registerSingleton<ReadHistory>(
    ReadHistory(
      sl<SupabaseService>(),
      currentUserId,
      remote: ReadingHistoryRemote(engine: syncEngine),
      currentProfileId: currentProfileId,
      backendNamespace: backendNamespace,
      activityLedger: activityLedger,
    ),
  );
  // AY8: persist the per-profile party mute list in its own
  // Hive box through the AY20 profile KV contract. Identity is
  // read live (this singleton is born before login/profile
  // load): guest, unloaded identity and incognito never write,
  // a profile switch reloads instead of leaking the old list.
  final watchMuteBox = await openBoxSafely(WatchChatModeration.boxName);
  sl.registerSingleton<WatchRoomService>(
    WatchRoomService(
      sl<SupabaseService>(),
      gate: syncGate,
      moderation: WatchChatModeration(
        store: HiveProfileKeyValueStore(watchMuteBox),
        identity: () {
          final profileStore = sl.isRegistered<ViewerProfileStore>()
              ? sl<ViewerProfileStore>()
              : null;
          final loaded =
              profileStore != null && profileStore.isLoadedForCurrentUser;
          final profileId = loaded ? profileStore.dataProfileId : null;
          return WatchMuteIdentity(
            ownerKey: currentUserId()?.value ?? '',
            profileId: (profileId == null ||
                    profileId == kGuestProfileId)
                ? ''
                : profileId.value,
            incognito: IncognitoMode.on,
          );
        },
      ),
    ),
  );
  sl.registerSingleton<WatchTogetherController>(
    WatchTogetherController(
      sl<WatchRoomService>(),
      // C2 privacy gate: same fail-closed inputs as sync, plus the
      // explicit Presence opt-in (default off). Re-read live.
      gate: () {
        final g = syncGate();
        return WatchPartyGateState(
          userId: g.userId,
          hasAccessToken: g.hasAccessToken,
          identityLoaded: g.identityLoaded,
          incognito: g.incognito,
          isGuest: g.isGuest,
          presenceOptIn: WatchPresencePrefs.optedIn,
        );
      },
    ),
  );
  // ListStatusStore is registered BEFORE MyListStore so the latter can wire the
  // status read/hydrate seams straight to it (keeps My List's cloud row + the
  // deliberately-local status store in sync without either importing the other).
  await ListStatusStore.init();
  sl.registerSingleton<ListStatusStore>(
    ListStatusStore(currentProfileId: currentProfileId),
  );
  // User-made categories for My List. Its own box, beside the status store and
  // for the same reason: a cloud pull clears the list box, and a category must
  // not go with it.
  await CategoryStore.init();
  sl.registerSingleton<CategoryStore>(
    CategoryStore(
      remote: CategoryRemote(engine: syncEngine),
      currentUserId: currentUserId,
      currentProfileId: currentProfileId,
      backendNamespace: backendNamespace,
    ),
  );
  // Smart collections (ronde 70): rule-based views over My List.
  // Local per profile by design — definitions are not sent to the
  // category cloud tables, which have no rule column.
  // Saved links from the iOS Share Extension (ronde 75): local
  // per profile, never fetched/synced/indexed.
  await SavedLinksStore.init();
  sl.registerSingleton<SavedLinksStore>(
    SavedLinksStore(currentProfileId: currentProfileId),
  );
  // Personal rating/notes/tags (Detail v2): local per
  // owner+profile, never synced — its own box beside the
  // saved-links store. Identity is the owner-scoped
  // torrentIdentity (<owner>:<dataProfileId>), never the bare
  // profile id: every account has a `default` profile, and keying
  // by profile alone leaked one account's notes to the next.
  // Before the profile loads for the current user the identity is
  // null and the store reads/writes nothing (fail-closed).
  await PersonalTitleStore.init();
  sl.registerSingleton<PersonalTitleStore>(
    PersonalTitleStore(
      currentIdentity: () {
        final profiles = sl<ViewerProfileStore>();
        return profiles.isLoadedForCurrentUser
            ? profiles.torrentIdentity
            : null;
      },
    ),
  );
  await SmartCollectionStore.init();
  sl.registerSingleton<SmartCollectionStore>(
    SmartCollectionStore(currentProfileId: currentProfileId),
  );
  // Smart lists (UX20/AY16): rule-based Library lists, local
  // per owner+profile identity (torrentIdentity, hashed into
  // the Hive key). Registered in production so the box is
  // opened and profile deletion can purge the bucket; before
  // the profile loads for the current user the identity is
  // null and the gate stays closed (fail-closed), and
  // incognito closes it too. No age/profile-type gate.
  await SmartListStore.init();
  sl.registerSingleton<SmartListStore>(
    SmartListStore(
      identity: () {
        final profiles = sl<ViewerProfileStore>();
        return profiles.isLoadedForCurrentUser
            ? profiles.torrentIdentity
            : null;
      },
      gateOpen: () => libraryBulkGateOpen(
        identityLoaded:
            sl<ViewerProfileStore>().isLoadedForCurrentUser,
        incognito: IncognitoMode.on,
      ),
    ),
  );
  // Series groups: manual card-merge for My List. Its own box, beside the
  // category store and for the same reason: a cloud pull clears the list
  // box, and a series group must not go with it.
  await SeriesGroupStore.init();
  sl.registerSingleton<SeriesGroupStore>(
    SeriesGroupStore(
      remote: SeriesGroupRemote(engine: syncEngine),
      currentUserId: currentUserId,
    ),
  );
  await MyListStore.init();
  sl.registerSingleton<MyListStore>(
    MyListStore(
      sl<SupabaseService>(),
      currentUserId,
      remote: MyListRemote(engine: syncEngine, annotations: personalAnnotations),
      currentProfileId: currentProfileId,
      backendNamespace: backendNamespace,
      statusOf: (m) => sl<ListStatusStore>().statusOf(m)?.name,
      onStatusPulled: (key, name) =>
          sl<ListStatusStore>().setStatusRaw(key, name),
    ),
  );
  sl.registerSingleton<BackupCloud>(
    BackupCloud(remote: BackupRemote(engine: syncEngine)),
  );
  await TitlePrefsStore.init();
  await DetailRestorationStore.init();
  // UX15: per-series audio/subtitle memory is per profile and
  // fail-closed — no read/write while identity is not loaded.
  sl.registerSingleton<TitlePrefsStore>(
    TitlePrefsStore(
      currentProfileId: () => sl<ViewerProfileStore>().dataProfileId,
      trackMemoryAllowed: () =>
          sl<ViewerProfileStore>().isLoadedForCurrentUser,
    ),
  );
  await HomeCache.init();
  // Remembered Home rows are partitioned by profile scope:
  // unloaded identity or incognito reads/writes nothing.
  HomeCache.setScopeProvider(() {
    final store = sl<ViewerProfileStore>();
    if (!store.isLoadedForCurrentUser || IncognitoMode.on) return null;
    return '${store.ownerKey}:${store.dataProfileId}';
  });
  await PlaybackPrefs.init();
  await CustomPosterPrefs.init();
  // One-time: Android phones default to the native ExoPlayer player. Absent
  // choices (fresh installs) AND the old Built-in default (empty string —
  // that was the default, not a stance) both move; real external apps stay.
  // v2: the first pass stamped the flag before empty-string boxes were
  // covered, so bump the key to run the wider rule once. TV never reads
  // externalPlayerPackage so no TV gate is needed beyond isTv.
  final playbackBox = Hive.box<dynamic>(PlaybackPrefs.boxName);
  const migrationKey = 'playerEngineMigratedV2';
  final defaultEngine = resolveDefaultPlayerPackage(
    isAndroidPhone: Platform.isAndroid && !isTv,
    storedPackage: playbackBox.get('externalPlayerPackage') as String?,
    alreadyMigrated: playbackBox.containsKey(migrationKey),
  );
  await playbackBox.put(migrationKey, true);
  if (defaultEngine != null) {
    await playbackBox.put('externalPlayerPackage', defaultEngine);
    await playbackBox.put('externalPlayerLabel', 'Android Player');
  }
  sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
  // Danmaku provider wiring: intentionally empty until a real source
  // is chosen. The player only queries this registry after explicit
  // opt-in and the fail-closed danmaku gate pass.
  sl.registerSingleton<DanmakuProviderRegistry>(DanmakuProviderRegistry());
  // TV Leanback seam (Audit Skills C8): per-profile choices are
  // owner-scoped like the download opt-in (empty owner while
  // identity is unloaded = safe defaults, writes dropped). The
  // native client is contract-only until a Leanback handler and a
  // physical TV prove it; its fallback reports unknown/failed.
  await TvPlaybackPrefs.init();
  sl.registerSingleton<TvPlaybackPrefs>(
    TvPlaybackPrefs(
      currentProfileId: currentProfileId,
      ownerId: () => sl<ViewerProfileStore>().isLoadedForCurrentUser
          ? sl<ViewerProfileStore>().ownerKey
          : '',
    ),
  );
  sl.registerSingleton<TvNativeClient>(TvNativeClient());
  sl.registerLazySingleton<MpvPlayerPool>(
    MpvPlayerPool.new,
    dispose: (pool) => pool.clear(),
  );
  await ReaderPrefs.init();
  sl.registerSingleton<ReaderPrefs>(ReaderPrefs());
  await ReaderOverrideStore.init();
  sl.registerSingleton<ReaderOverrideStore>(ReaderOverrideStore());
  // Apply the saved accent colour before the first frame (default = coral).
  await ThemeController.init();
  // Before the first frame: applying it later would paint one font and swap.
  await AppFontPrefs.init();
  await LocaleController.init();
  await ZModePrefs.init();
  await GenreCatalog.init();
  await HomeRowsPrefs.init();
  await TrackerSwitchPrefs.init();
  await StreamingPrefs.init();
  await DataSaverPrefs.init();
  await DownloadPrefs.init();
  sl.registerSingleton<DownloadPrefs>(
    DownloadPrefs(
      currentProfileId: currentProfileId,
      // Background opt-in is owner+profile scoped: profile ids
      // collide across accounts (`default` everywhere), so an
      // account switch must not inherit the previous opt-in.
      // Empty while identity is unloaded = opt-in reads OFF.
      ownerId: () => sl<ViewerProfileStore>().isLoadedForCurrentUser
          ? sl<ViewerProfileStore>().ownerKey
          : '',
    ),
  );
  await TorrentPrefs.init();
  sl.registerSingleton<TorrentPrefs>(TorrentPrefs());
  // Per-profile P2P consent gate (ronde 58): no torrent stream
  // or download contacts a peer before the active profile has
  // accepted the privacy warning. Consent is keyed by the
  // OWNER-SCOPED actual profile identity (torrentIdentity:
  // <owner>:<dataProfileId>), never the source bucket
  // ProfileSources.effective() (ronde 58 re-review HIGH 1): a
  // new/kids/guest profile that reads the primary's source list
  // must not inherit the primary's consent, and its downloads
  // are tagged with its own identity so a profile switch
  // cannot revive another profile's downloads. Owner-scoping
  // also separates two accounts' same-id profiles (both
  // `default`): an authenticated -> authenticated account
  // switch must not resume account A's downloads under
  // account B with A's consent (re-review ke-3 HIGH 1).
  await TorrentPrivacy.init();
  final torrentPrivacy = TorrentPrivacy(
    // Before the profile load lands (boot, or an auth
    // transition whose load is still in flight) the identity
    // is the never-consented sentinel, NOT dataProfileId:
    // pre-load dataProfileId reads as the default profile
    // whatever profile is actually stored, which once let
    // boot resume revive the default profile's downloads
    // under a stored kids profile (re-review ke-2 HIGH 1).
    profileId: () {
      if (!sl.isRegistered<ViewerProfileStore>()) {
        return TorrentPrivacy.notLoadedProfileId;
      }
      final store = sl<ViewerProfileStore>();
      return store.isLoadedForCurrentUser
          ? store.torrentIdentity
          : TorrentPrivacy.notLoadedProfileId;
    },
  );
  sl.registerSingleton<TorrentPrivacy>(torrentPrivacy);
  sl.registerSingleton<TorrentService>(
    TorrentService(privacy: torrentPrivacy, prefs: sl<TorrentPrefs>()),
  );
  sl.registerSingleton<TorrentDownloadService>(
    TorrentDownloadService(privacy: torrentPrivacy, prefs: sl<TorrentPrefs>()),
  );
  await SearchHistory.init();
  sl.registerSingleton<SearchHistory>(
    SearchHistory(
      // Fail-closed history gate, live on every add/read: identity not
      // loaded yet or the isolated guest bucket records
      // and shows NOTHING. Profile switch re-gates with no rewiring.
      canRecord: () {
        if (!sl.isRegistered<ViewerProfileStore>()) return false;
        final store = sl<ViewerProfileStore>();
        return store.isLoadedForCurrentUser &&
            store.dataProfileId != kGuestProfileId;
      },
    ),
  );
  // Audit B9: profile-scoped saved searches (typo-tolerant alerts).
  // AY11: AY31 preset box finally opened at boot (sheet UI reads it).
  await SearchFilterPresetStore.init();
  await SavedSearchStore.init();
  sl.registerSingleton<SavedSearchStore>(
    SavedSearchStore(
      currentProfileId: () =>
          ProfileId(sl<ViewerProfileStore>().activeId),
    ),
  );
  await AnimationPrefs.init(); // list/grid reveal toggle (phone/iOS only)
  await HapticsPrefs.init(); // haptic opt-out (Appearance toggle)
  AppHaptics.registerGate(
    identityLoaded: () =>
        sl<ViewerProfileStore>().isLoadedForCurrentUser,
  );
  await StreakPrefs.init(); // D8 streak opt-out/show-hide (per identity)
  await AccessibilityPrefs.init(); // UX18 font scale + high contrast
  await DetailPrefs.init(); // episode lists open reversed when enabled
  await CoachMarks.init(); // one-time contextual hints, per profile
  await IncognitoMode.init(); // privacy: pause history/tracking/RPC when on
  // Remote Config device-wide opt-out must be loaded before the
  // service below can sync, or a first sync could fetch for a
  // device that opted out.
  await RemoteConfigOptOut.init();
  // Crashlytics device-wide opt-out likewise, before its gate
  // service below can sync.
  await CrashlyticsOptOut.init();
  // Push (FCM) device-wide opt-out likewise, before its gate
  // service below can sync.
  await PushOptOut.init();
  await WatchPresencePrefs.init(); // watch-party presence opt-in, default off
  // Deleted-account tombstones live in their own box that no
  // account wipe clears, so a deleted identity stays refused.
  await AccountTombstoneStore.init();
  sl.registerSingleton<AccountTombstoneStore>(AccountTombstoneStore());
  await PinnedSources.init(); // favourite sources pinned atop the source picker
  await SearchSourcePrefs.init();
  sl.registerSingleton<SearchSourcePrefs>(SearchSourcePrefs());
  await NovelLangPrefs.init(); // which languages show in the LNReader catalog
  sl.registerSingleton<NovelLangPrefs>(NovelLangPrefs());
  // Same idea for the Mihon/Aniyomi catalogs (ISO-code langs, separate boxes).
  final mangaLangPrefs = MangaLangPrefs();
  await mangaLangPrefs.init();
  sl.registerSingleton<MangaLangPrefs>(mangaLangPrefs);
  final animeLangPrefs = AnimeLangPrefs();
  await animeLangPrefs.init();
  sl.registerSingleton<AnimeLangPrefs>(animeLangPrefs);
  final mangayomiLangPrefs = MangayomiLangPrefs();
  await mangayomiLangPrefs.init();
  sl.registerSingleton<MangayomiLangPrefs>(mangayomiLangPrefs);
  await SearchPrefs.init();
  // AY13: remembered filter/sort/genre/scope is per profile and
  // fail-closed while identity is not loaded or incognito is on
  // (layout/TV style stay device-global inside SearchPrefs).
  sl.registerSingleton<SearchPrefs>(
    SearchPrefs(
      currentProfileId: () => sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>().dataProfileId
          : kDefaultProfileId,
      identityLoaded: () =>
          sl.isRegistered<ViewerProfileStore>() &&
          sl<ViewerProfileStore>().isLoadedForCurrentUser,
    ),
  );
  await NavPrefs.init();
  await NavPrefs().seedDockLabelsDefaultOn();
  sl.registerSingleton<NavPrefs>(NavPrefs());
  // Per-source reliability: orders search healthy-first, recoverably skips dead
  // sources, and backs the "Source health" test screen.
  await SourceHealthStore.init();
  sl.registerSingleton<SourceHealthStore>(SourceHealthStore());
  // Detail source transparency: per-profile last source that
  // returned playable links (id/name/quality/time only).
  await LastSuccessfulSourceStore.init();
  sl.registerSingleton<LastSuccessfulSourceStore>(
    LastSuccessfulSourceStore(),
  );
  final sourceScores = await SourceScoreStore.open();
  sl.registerSingleton<SourceScoreStore>(sourceScores);

  // Read by SourceRepository.baseUrlFor / cfSolveTargetFor, so it has to be
  // registered before that repository is used, not just before it is built.
  sl.registerSingleton<SourceDomainOverrides>(
    await SourceDomainOverrides.open(),
  );
  // Persisted Cloudflare clearances: JS sources reuse a solved cf_clearance
  // across restarts instead of re-popping the "Verifying…" solver each session.
  await CfClearanceStore.init();

  // 8s bounds every provider/extractor fetch (incl. embed hosts that hang,
  // e.g. streamlare's anti-bot endpoint) so source resolution can't stall ~20s.
  final dio = NetworkClientProfile.sharedProvider.create();
  // TMDB v3 auth: attach our api_key to every TMDB request (the old keyless
  // proxy died with a 1027). Per-IP limits, so one key scales to all users.
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        // Nuvio scraper/manifest and JS provider traffic is
        // third-party: Hutatsu's
        // TMDB api_key and AniList/Simkl conventions never attach
        // to it, even when a scraper fetches a TMDB host itself.
        if (options.extra['hutatsu.nuvioScraper'] == true ||
            options.extra['hutatsu.seanimeExtension'] == true ||
            options.extra['hutatsu.shosetsuExtension'] == true ||
            options.extra['hutatsu.hayaseExtension'] == true ||
            options.extra['hutatsu.echoExtension'] == true ||
            options.extra['hutatsu.indexCache'] == true ||
            options.extra['hutatsu.providerFetch'] == true) {
          handler.next(options);
          return;
        }
        if (options.uri.host == AniListGraphql.host) {
          options.headers.addAll(AniListGraphql.headers);
        }
        if (options.uri.host == Tmdb.host ||
            options.uri.host == Tmdb.fallbackHost) {
          options.queryParameters = {
            ...options.queryParameters,
            'api_key': Tmdb.apiKey,
          };
        }
        applySimklConventions(options);
        handler.next(options);
      },
    ),
  );
  // One retry on TMDB's other host when a network blocks the usual one.
  dio.interceptors.add(TmdbFallbackInterceptor(dio));
  // Bounded HTTP cache for public catalogue GETs (audit skills
  // B2 sisa): TMDB rows/detail/credits/discover only, scoped per
  // owner+profile, total bypass while identity is unloaded, on a
  // Kids profile, or in incognito. Registered after the auth
  // interceptor (so the app api_key can be stripped before
  // keying) and after the fallback host retry (so a blocked
  // primary still tries the live fallback before any stale
  // entry is served). No DI registration, like IndexCache, so
  // the injector pin does not move; identity/profile/incognito
  // changes purge the previous scope.
  await CatalogHttpCache.init();
  String? catalogScope() {
    final store = sl<ViewerProfileStore>();
    if (!store.isLoadedForCurrentUser || IncognitoMode.on) {
      return null;
    }
    return store.torrentIdentity;
  }

  final catalogCache = CatalogHttpCache(scope: catalogScope);
  dio.interceptors.add(catalogCache);
  var lastCatalogScope = catalogScope();
  void syncCatalogScope() {
    final next = catalogScope();
    final previous = lastCatalogScope;
    if (next == previous) return;
    lastCatalogScope = next;
    if (previous != null) {
      catalogCache.purgeScope(previous).catchError((_) {});
    }
  }

  final catalogProfiles = sl<ViewerProfileStore>();
  catalogProfiles.revision.addInitListener(syncCatalogScope);
  catalogProfiles.contextRevision.addInitListener(syncCatalogScope);
  catalogProfiles.active.addInitListener(syncCatalogScope);
  IncognitoMode.notifier.addInitListener(syncCatalogScope);
  // AniList gets a longer read than the 8s above and honours 429 — see
  // AniListNetworkPolicy. Registered so the UI can ask how long the wait is.
  final aniListPolicy = AniListNetworkPolicy();
  dio.interceptors.add(aniListPolicy);
  sl.registerSingleton<AniListNetworkPolicy>(aniListPolicy);
  sl.registerSingleton<Dio>(dio);
  // Ronde 55: one persistent index cache for every ecosystem.
  // Opened before any manager that reads it; no DI registration
  // (static shared, like the DEX pin store) so the injector pin
  // does not move. Fetchers carry the indexCache extra marker so
  // the interceptor above never attaches Hutatsu credentials to
  // third-party repo hosts.
  await IndexCache.init();
  final indexCache = IndexCache.shared;
  final indexFetcher = dioIndexFetcher(
    dio: dio,
    // JUNI-SEC2: legacy Mangayomi/LNReader indexes are
    // third-party URLs whose bodies are read — public hosts
    // only, initial URL and every redirect hop alike.
    blockPrivateHosts: true,
    extra: const {'hutatsu.indexCache': true},
  );
  // Sends the diagnostic log when someone taps Settings → Share logs. Falls
  // back to the share sheet when no intake URL is configured, so it is safe to
  // register in every build.
  sl.registerSingleton<LogReportService>(LogReportService(sl<Dio>()));
  sl.registerSingleton<AiringService>(AiringService(sl<Dio>()));
  sl.registerSingleton<ComingSoonService>(ComingSoonService(sl<Dio>()));

  // Lightweight title autocomplete for the search field (one fast AniList call
  // per debounced keystroke — NOT the heavy multi-source provider search).
  sl.registerSingleton<TitleSuggestionService>(TitleSuggestionService(dio));

  // BE8 Algolia global-catalog search. Unconfigured (no network, honest
  // status) until the owner provisions a search-only key at build time.
  // The gate is read fresh per search: identity loaded and
  // incognito off -- otherwise the query never leaves.
  sl.registerSingleton<AlgoliaCatalogSearch>(
    AlgoliaCatalogSearch(
      dio,
      gate: () =>
          !IncognitoMode.on &&
          sl.isRegistered<ViewerProfileStore>() &&
          sl<ViewerProfileStore>().isLoadedForCurrentUser,
    ),
  );

  // Discord Rich Presence (opt-in; off until the user connects + enables it).
  await DiscordRpc.init();
  sl.registerSingleton<DiscordRpc>(DiscordRpc(dio));
  // Restore the saved token + reconnect now (before the UI), so presence resumes
  // promptly after a restart instead of looking disconnected.
  await sl<DiscordRpc>().start();

  // Metadata-API trailer lookups (AniList for anime, TMDB for movie/TV).
  sl.registerSingleton<TrailerService>(TrailerService(dio));

  // Detail-screen Cast + Relations enrichment (AniList for anime, TMDB for
  // movie/TV). Keys off the malId/tmdbId the providers already expose.
  // Pass the AniList token (lazily — AniListService is registered below) so the
  // enrichment's searches authenticate; AniList now 403s anonymous API calls.
  sl.registerSingleton<MetadataEnrichment>(
    MetadataEnrichment.withFallback(
      dio,
      anilistToken: () => sl<AniListService>().store.token,
      // Key-less Jikan/Kitsu MAL-id fallback (audit skills B2): the
      // gate is read live and fails closed — identity unloaded or
      // incognito means no request leaves the device, and adult
      // results are never allowed on this path.
      jikanKitsu: JikanKitsuMetadataClient(
        dio,
        gate: () =>
            sl<ViewerProfileStore>().isLoadedForCurrentUser &&
            !IncognitoMode.on,
      ),
    ),
  );

  // Per-episode descriptions for the episode list (AniZip for anime, TMDB
  // season for movie-source TV series). Best-effort; shares the TMDB-keyed dio.
  sl.registerSingleton<EpisodeMetadataService>(EpisodeMetadataService(dio));

  // Person pages (characters + voice actors/staff from AniList, movie/TV people
  // from TMDB), opened from the Detail screen's Cast tab.
  sl.registerSingleton<PeopleService>(PeopleService(dio));

  // TMDB title-logo lookup for the home hero (stylized title art; falls back to
  // text when absent). Cached per title (in-memory + a persisted Hive box, so
  // the logo doesn't re-resolve / pop-in on later launches).
  await TitleLogoService.init();
  sl.registerSingleton<TitleLogoService>(
    TitleLogoService(
      dio,
      addonLogoFor: (item) => sl.isRegistered<StremioProvider>()
          ? sl<StremioProvider>().titleLogoFor(item)
          : Future.value(null),
    ),
  );

  // Accurate OP/ED skip times for anime (AniList → MAL id → AniSkip).
  sl.registerSingleton<SkipService>(SkipService(dio));
  // Content-warnings card shown when playback starts (IMDb parents guide).
  sl.registerSingleton<ParentalGuideService>(ParentalGuideService(dio));

  // AniList account sync (auto-scrobble watched episodes + list import). The
  // box holds the OAuth token; the service listens for the OAuth redirect.
  await AniListStore.init();
  sl.registerSingleton<AniListService>(AniListService(dio));
  // Retry any scrobbles that queued while offline/disconnected last session.
  sl<AniListService>().flushPending();

  // Additional trackers (MyAnimeList, Simkl) + the fan-out hub. Each writes to
  // its own service; the hub pushes every list/progress change to all connected.
  await MalService.init();
  sl.registerSingleton<MalService>(MalService(dio));
  await SimklService.init();
  sl.registerSingleton<SimklService>(SimklService(dio));
  await MangaBakaService.init();
  sl.registerSingleton<MangaBakaService>(MangaBakaService(dio));
  // BetaSeries (shows + movies). The OAuth code swap needs the app secret,
  // so it runs in the betaseries-oauth Edge Function — the secret lives in
  // that function's server env, never in the client. Identity gate is
  // fail-closed (Kids / unloaded identity), token is per account+profile,
  // and incognito keeps it session-only.
  await BetaSeriesService.init();
  sl.registerSingleton<BetaSeriesService>(
    BetaSeriesService(
      dio,
      exchangeCode: (code) async {
        try {
          final res = await sl<SupabaseService>().client.functions.invoke(
            'betaseries-oauth',
            body: {
              'code': code,
              'redirect_uri': Environment.betaSeriesRedirectUri,
            },
          );
          final d = res.data;
          if (d is Map && d['ok'] == true) {
            return d['access_token'] as String?;
          }
        } catch (_) {}
        return null;
      },
      identityLoaded: () =>
          sl.isRegistered<ViewerProfileStore>() &&
          sl<ViewerProfileStore>().isLoadedForCurrentUser,
      isKids: () =>
          !sl.isRegistered<ViewerProfileStore>() ||
          sl<ViewerProfileStore>().activeProfile.isKids,
      incognito: () => IncognitoMode.on,
      scopeKey: () => sl.isRegistered<ViewerProfileStore>()
          ? sl<ViewerProfileStore>().torrentIdentity
          : 'unloaded',
    ),
  );
  sl.registerSingleton<TrackerHub>(
    await TrackerHub.withPersistentQueue([
      sl<AniListService>(),
      sl<MalService>(),
      sl<SimklService>(),
      // Reading-only: MangaBaka has no anime library, so TrackerHub.forMode
      // keeps it out of anime contexts the way it already keeps Simkl out of
      // reading ones.
      sl<MangaBakaService>(),
      sl<BetaSeriesService>(),
    ]),
  );
  // Manual match corrections (the sync sheet's "Change match"): show → chosen
  // tracker entry id, persisted so a fixed match sticks.
  await TrackerBindingStore.init();
  sl.registerSingleton<TrackerBindingStore>(TrackerBindingStore());
  // TV relay: packs/unpacks tracker sessions to move a login from phone to TV.
  sl.registerLazySingleton<TrackerRelay>(
    () => TrackerRelay({
      'anilist': sl<AniListService>(),
      'mal': sl<MalService>(),
      'simkl': sl<SimklService>(),
      'mangabaka': sl<MangaBakaService>(),
      'betaseries': sl<BetaSeriesService>(),
    }),
  );

  // Share deep links (hutatsu://open?…): opens a shared title's
  // Detail, or
  // Share deep links (hutatsu://open?…): opens a shared title's Detail, or
  // reports an uninstalled source. Eager so its AppLinks listener is live from
  // boot; navigation is deferred until the root Navigator exists.
  LocalVideoLink.routeBuilder = localVideoRoute; // audit R19
  sl.registerSingleton<OpenLinkService>(OpenLinkService());

  // Logout wipes linked-account credentials (A2 T-LOGOUT): tracker
  // sessions + chat token, so the next account on this device inherits
  // none of them. Each disconnect removes tokens only, never library.
  final sessionWipe = SessionWipe([
    if (sl.isRegistered<AniListService>())
      SessionWiper('anilist', () => sl<AniListService>().disconnect()),
    if (sl.isRegistered<MalService>())
      SessionWiper('mal', () => sl<MalService>().disconnect()),
    if (sl.isRegistered<SimklService>())
      SessionWiper('simkl', () => sl<SimklService>().disconnect()),
    if (sl.isRegistered<MangaBakaService>())
      SessionWiper('mangabaka', () => sl<MangaBakaService>().disconnect()),
    const SessionWiper('discord', DiscordTokenStore.clear),
  ]);
  // AuthCubit is global so widgets can gate on login. The MFA
  // gate reads the viewer context live (incognito / identity
  // loaded; no age gate), fail-closed when the profile store
  // is not registered yet.
  sl.registerSingleton<AuthCubit>(
    AuthCubit(
      sl<SupabaseService>(),
      mfaGateContext: () {
        final profileStore = sl.isRegistered<ViewerProfileStore>()
            ? sl<ViewerProfileStore>()
            : null;
        return MfaGateContext(
          identityLoaded: profileStore?.isLoadedForCurrentUser ?? false,
          incognito: IncognitoMode.on,
        );
      },
      isAccountTombstoned: (accountId) =>
          sl.isRegistered<AccountTombstoneStore>() &&
          sl<AccountTombstoneStore>().isTombstoned(accountId),
      sessionWipe: sessionWipe,
      // Provider sign-in callback watcher (auth_callback.dart):
      // the raw link stream + cold-start link, so a callback the
      // Supabase observer drops still exchanges or errors visibly.
      // app_links has no tvOS implementation; TV pairs by QR.
      authCallbackLinks: isAppleTv ? null : AppLinks().uriLinkStream,
      initialAuthCallbackLink:
          isAppleTv ? null : () => AppLinks().getInitialLink(),
    ),
  );

  final manager = ProviderManager(dio: dio);
  sl.registerSingleton<ProviderManager>(manager);
  final downloader = ProviderDownloader(dio: dio);
  sl.registerSingleton<ProviderDownloader>(downloader);

  // CloudStream sources route through a native MethodChannel (Android-only).
  // The repo box (persisted owner/repo grouping) MUST be opened before the
  // manager touches it. Loading the installed .cs3 plugins (DexClassLoad +
  // instantiate) is deferred to a microtask AFTER boot (see the guarded step
  // near the end of this function) so the splash is instant regardless of how
  // many extensions are installed — and a slow/misbehaving plugin can't stall
  // startup. Sources register a moment after launch; a saved `cs:` active
  // source is restored via reapplySaved + a Home reload.
  await CloudStreamManager.init();
  final csManager = CloudStreamManager(profiles: profileSources, indexCache: indexCache);
  sl.registerSingleton<CloudStreamManager>(csManager);

  // Aniyomi extension registry — empty on first launch; populated by the
  // guarded boot step below once the box and the channel are ready.
  final aniyomiManager = AniyomiManager(profiles: profileSources, indexCache: indexCache);
  sl.registerSingleton<AniyomiManager>(aniyomiManager);

  // Mihon manga-extension registry — the manga twin of AniyomiManager above,
  // populated by the guarded boot step further down.
  //
  // The singleton itself is registered on EVERY platform: it's an in-memory
  // map that touches no channel, so registering it unconditionally means
  // `sl<MihonManager>()` can never throw and no caller needs an isRegistered
  // dance. The Android gate lives on the boot step instead (see below) — the
  // only place BOOT constructs a MihonProvider. One check there covers
  // everything downstream: nothing loads, so nothing registers, so the source
  // picker lists nothing, and every `mihon:` data call fails to resolve.
  // (MihonExtensionService.installFromRepo also constructs providers and is
  // deliberately NOT gated — like the anime path, its native call throws first
  // off-Android and its own try/catch degrades that to `[]`.)
  final mihonManager = MihonManager(profiles: profileSources, indexCache: indexCache);
  sl.registerSingleton<MihonManager>(mihonManager);

  // Tsundoku novel-DEX registry (ronde 53): same unconditional
  // in-memory singleton, Android gate on the boot step below.
  final tsundokuManager = TsundokuManager(profiles: profileSources, indexCache: indexCache);
  sl.registerSingleton<TsundokuManager>(tsundokuManager);
  // IReader novel-DEX registry (ronde 54): same unconditional
  // in-memory singleton, Android gate on the boot step below.
  final ireaderManager = IReaderManager(profiles: profileSources, indexCache: indexCache);
  sl.registerSingleton<IReaderManager>(ireaderManager);
  // Kotatsu plugin-JAR registry (ronde 57): same unconditional
  // in-memory singleton, Android gate on the boot step below.
  final kotatsuManager = KotatsuManager(profiles: profileSources, indexCache: indexCache);
  sl.registerSingleton<KotatsuManager>(kotatsuManager);

  // LNReader novel-extension registry — the novel twin of MihonManager above.
  // Unlike Mihon, LNReader plugins are plain JS (no native APK/DEX), so there's
  // no Platform.isAndroid gate here — same reasoning as the JS provider path.
  // `lnrManager.init()` only opens the `lnreader_plugins` Hive box; it deliberately
  // never builds the ~450KB QuickJS runtime (see LnReaderManager's doc comment)
  // — that only happens lazily the first time a `lnr:` source's data method runs.
  // httpGet/fetch reuse the app's shared `dio` (8s timeout + browser UA already
  // set above) rather than standing up a second HTTP client.
  final lnrService = LnReaderExtensionService(
    indexCache: indexCache,
    indexFetcher: indexFetcher,
    httpGet: (url) async {
      // JUNI-SEC2: index/code URLs are third-party input and
      // the body is read (code is stored + executed later) —
      // public hosts only, every redirect hop checked first.
      final res = await guardedPublicHttpFetch(dio, url);
      if ((res.statusCode ?? 0) < 200 || (res.statusCode ?? 0) >= 300) {
        throw StateError('LNReader download failed (${res.statusCode})');
      }
      return res.data ?? '';
    },
  );
  final lnrManager = LnReaderManager(
    profiles: profileSources,
    service: lnrService,
    fetch: (url, init) async {
      // JUNI-SEC2: the plugin chooses this URL and reads the
      // body. Refuse non-public targets before any transport
      // (native or Dio) can read a private response; the
      // native clients additionally guard redirect hops.
      final parsedFetchUrl = Uri.tryParse(url);
      if (parsedFetchUrl == null || !isPublicHttpUrl(parsedFetchUrl)) {
        throw StateError('LNReader fetch blocked: non-public URL');
      }
      // Send LNReader's own browser-like header block UNDER the plugin's
      // headers. Some novel hosts (webnovel.com) sit behind Cloudflare's
      // bot-fight, which 403s a bare request that doesn't look like a browser
      // — it's not a real challenge to solve, just a fingerprint check. The
      // real LNReader app passes these same headers and works with no CF
      // solver at all. Plugin headers win the merge (WebNovel sets its own
      // desktop-Chrome UA).
      final pluginHeaders = init['headers'] is Map
          ? Map<String, dynamic>.from(init['headers'] as Map)
          : const <String, dynamic>{};
      final mergedHeaders = {..._lnreaderBrowserHeaders, ...pluginHeaders};
      final method = (init['method'] as String?)?.toUpperCase() ?? 'GET';

      // Native HTTP first on mobile: headers alone don't get past
      // webnovel.com's Cloudflare check (confirmed on-device — still 403 with
      // the block above), because that gate is on the TLS fingerprint, not the
      // request shape. The native stacks present a browser-like fingerprint
      // that gets through — OkHttp/Conscrypt on Android, URLSession on iOS.
      // Any failure here (missing channel, thrown exception, desktop/web/tests)
      // just falls through to the same Dio request that ran before this existed.
      if (Platform.isAndroid || Platform.isIOS) {
        try {
          final res = await _novelHttp.invokeMapMethod<String, dynamic>(
            'request',
            {
              'url': url,
              'method': method,
              'headers': mergedHeaders.map((k, v) => MapEntry(k, v.toString())),
              'body': init['body'] is String
                  ? init['body'] as String
                  : init['body']?.toString(),
            },
          );
          if (res != null) {
            // Cloudflare wants a human to pass a challenge. Latched rather than
            // thrown: the plugin is JS and swallows its own fetch failures, so
            // an exception never leaves the runtime. HomeCubit reads the latch
            // when a load comes back empty and offers the solver.
            if (res['cloudflare'] == true) {
              NovelCloudflare.needsSolve(WebUrl(res['url'] as String? ?? url));
            }
            return LnReaderHttpResponse(
              status: (res['status'] as num?)?.toInt() ?? 0,
              body: res['body'] as String? ?? '',
              url: WebUrl(res['url'] as String? ?? url),
              headers: res['headers'] is Map
                  ? (res['headers'] as Map).map(
                      (k, v) => MapEntry(k.toString(), v.toString()),
                    )
                  : const {},
            );
          }
        } catch (_) {
          // Fall through to Dio below.
        }
      }

      // JUNI-SEC2: manual redirects with a public-host check
      // per hop (guardedPublicHttpFetch keeps fetch()'s
      // never-throw-on-status semantics).
      final res = await guardedPublicHttpFetch(
        dio,
        url,
        method: method,
        headers: mergedHeaders.map(
          (k, v) => MapEntry(k, v.toString()),
        ),
        body: init['body'],
      );
      return LnReaderHttpResponse(
        status: res.statusCode ?? 0,
        body: res.data ?? '',
        url: WebUrl(res.realUri.toString()),
        // Dio hands back a list per header (a name may repeat); join them the
        // way HTTP does rather than keeping only the first.
        headers: res.headers.map.map((k, v) => MapEntry(k, v.join(', '))),
      );
    },
  );
  sl.registerSingleton<LnReaderExtensionService>(lnrService);
  sl.registerSingleton<LnReaderManager>(lnrManager);
  await lnrManager.init();
  // Repo-URL box too, so Backup's sync build() can read it any time — the
  // novel twin of the mihon_repos/aniyomi_repos opens below. Unlike those
  // (opened inside a guarded, Android-only microtask), LNReader has no
  // platform gate, so this can just run inline here.
  if (!Hive.isBoxOpen('lnreader_repos')) {
    await openBoxSafely<String>('lnreader_repos');
  }

  // Mangayomi is a separate, on-device runtime. Boot only reads its local
  // repository/install metadata; extension code and both runtimes stay lazy
  // until the user opens or calls an installed source.
  final mangayomiManager = MangayomiManager(
    MangayomiExtensionService(await writableAppSubdir('mangayomi')),
    profiles: profileSources,
    indexCache: indexCache,
    indexFetcher: indexFetcher,
  );
  await mangayomiManager.init();
  sl.registerSingleton<MangayomiManager>(mangayomiManager);

  // --- Provider registry data layer ---------------------------------
  await ProviderReposRegistry.init();
  await ProviderRegistry.init();
  await ProviderSettingsRepository.init();
  final repos = ProviderReposRegistry(dio: dio, profiles: profileSources, indexCache: indexCache);
  final settings = ProviderSettingsRepository();
  final registry = ProviderRegistry(
    downloader: downloader,
    manager: manager,
    repos: repos,
    profiles: profileSources,
  );
  sl.registerSingleton<ProviderReposRegistry>(repos);
  sl.registerSingleton<ProviderSettingsRepository>(settings);
  sl.registerSingleton<ProviderRegistry>(
    registry,
    dispose: (registry) => registry.dispose(),
  );
  sl.registerSingleton<BackupService>(
    BackupService(
      SourcesBackup(
        sl<ProviderReposRegistry>(),
        sl<ProviderRegistry>(),
        sl.isRegistered<CloudStreamManager>() ? sl<CloudStreamManager>() : null,
        aniyomi: AniyomiExtensionService(),
        mihon: MihonExtensionService(),
        tsundoku: TsundokuExtensionService(),
        ireader: IReaderExtensionService(),
        kotatsu: KotatsuExtensionService(),
        lnreader: lnrService,
        mangayomi: mangayomiManager,
      ),
      LibraryBackup(
        // Smart collections back up / restore for the active
        // profile only - never a profile named by the file.
        currentProfileId: () => sl<ViewerProfileStore>().dataProfileId,
      ),
      SettingsBackup(
        // title_prefs exports/imports for the active profile only.
        currentProfileId: () => sl<ViewerProfileStore>().dataProfileId,
      ),
      notifications: NotificationsBackup(
        subscriptions: () => sl<SubscriptionStore>(),
        announcements: () => sl<AnnouncementStore>(),
        // CloudStream alerts run in a native background job, which has to learn
        // about restored subscriptions.
        onSubscriptionsChanged: CsNotify.sync,
      ),
      stremio: () => sl<StremioBackup>(),
      authorize: () => (sl<ProfileLockStore>() as SyncedProfileLockStore)
          .requireBackupAccess(),
    ),
  );

  // B16: account deletion + full data export + sync tombstones, on
  // the existing Supabase auth, C5 sync engine and backup bundles.
  // The gate reads the same sources as the sync engine gate above,
  // fresh per call, fail-closed (Kids/incognito/guest/identity).
  sl.registerSingleton<AccountDataService>(
    AccountDataService(
      gate: () {
        final profileStore = sl.isRegistered<ViewerProfileStore>()
            ? sl<ViewerProfileStore>()
            : null;
        final token = cloudAccessToken();
        return SyncGateState(
          userId: currentUserId(),
          hasAccessToken: token != null && token.trim().isNotEmpty,
          identityLoaded:
              profileStore?.isLoadedForCurrentUser ?? false,
          incognito: IncognitoMode.on,
          isGuest:
              profileStore == null ||
              profileStore.dataProfileId == kGuestProfileId,
        );
      },
      account: () {
        if (!sl.isRegistered<AuthCubit>()) return null;
        final user = sl<AuthCubit>().state.user;
        if (user == null) return null;
        return (
          id: '${user.id}',
          email: user.email,
          name: user.name,
          avatarPath: user.avatarPath,
        );
      },
      profiles: () => !sl.isRegistered<ViewerProfileStore>()
          ? const []
          : [
              for (final profile in sl<ViewerProfileStore>().profiles)
                {
                  'id': '${profile.id}',
                  'name': profile.name,
                  'bio': profile.bio,
                  'avatar': profile.avatar,
                  'isKids': profile.isKids,
                  'photoUrl': profile.photoUrl?.toString(),
                  'coverUrl': profile.coverUrl?.toString(),
                  'accentColor': profile.accentColor,
                },
            ],
      backupPayload: () async {
        final backup = sl<BackupService>();
        await backup.authorize();
        return backup.buildProtected(BackupBundle.values.toSet());
      },
      remote: SupabaseAccountRemote(sl<SupabaseService>()),
      sync: SyncAccountSink(sl<SyncEngine>()),
      onDeletedLocal: () => sl<AuthCubit>().markAccountDeleted(),
    ),
  );

  // Load bundled extractor BEFORE the providers so getVideoSources can resolve.
  // Extractors are NOT providers — they stay loaded directly on the manager.
  final extractorJs = await rootBundle.loadString(
    'extractors/example_embed.js',
  );
  await manager.loadExtractor(
    extractorId: ExtractorId('example_embed'),
    jsSource: extractorJs,
  );

  // Real embed-host extractors. Order doesn't matter; each registers its
  // own hosts in __extractors and is reached via extractVideo().
  for (final ex in [
    'okru',
    'mp4upload',
    'streamlare',
    'doodstream',
    // Blogger: Samehadaku/Anoboy episode embeds (27 Dec 2026).
    'blogger',
  ]) {
    final js = await rootBundle.loadString('extractors/$ex.js');
    await manager.loadExtractor(extractorId: ExtractorId(ex), jsSource: js);
  }

  await seedBuiltinSources(registry);
  await scheduleDefaultRepoSeed(
    repos: repos,
    registry: registry,
    onLoadExtractor: (id, js) =>
        manager.loadExtractor(extractorId: id, jsSource: js),
  );
  // Push every saved per-provider settings row into the runtime so the
  // first provider call sees the user's choices. Strip the repoUrl prefix
  // off the composite key → sourceId.
  for (final entry in settings.getAll().entries) {
    final sourceId = ProviderRegistry.sourceIdOf(entry.key);
    manager.setSettings(SourceId(sourceId), entry.value);
  }

  // Guarded Aniyomi boot step — reload any previously installed extensions.
  // This runs on a microtask so it never blocks or slows app startup. Any
  // failure is caught and logged; it must never propagate to the caller.
  Future.microtask(() async {
    try {
      if (!Hive.isBoxOpen(AniyomiExtensionService.installedBoxName)) {
        await openBoxSafely<dynamic>(AniyomiExtensionService.installedBoxName);
      }
      // Repo-URL box too, so Backup's sync build() can read it any time.
      if (!Hive.isBoxOpen('aniyomi_repos')) {
        await openBoxSafely<String>('aniyomi_repos');
      }
      await ensureDefaultAniyomiRepoSeed();
      // Icon URLs picked up from repo indexes, read synchronously by the
      // source picker. Shared with Mihon.
      if (!Hive.isBoxOpen(SourceIconStore.boxName)) {
        await openBoxSafely<String>(SourceIconStore.boxName);
      }
      final support = await getWritableAppDirectory();
      final aniyomiDir = Directory('${support.path}/aniyomi');
      final service = AniyomiExtensionService();
      // DEX trust gate (ronde 52): verify every on-disk extension against
      // its pin before anything loads. Legacy/unpinned or mismatched
      // files are quarantined for explicit confirmation in the sources
      // UI — never loaded, never pinned silently. Runs even when the
      // installed box is empty so orphan files are quarantined, not
      // resurrected. Async in this microtask: boot is never blocked.
      final verified = await service.verifyInstalled(aniyomiDir);
      await service.loadInstalled(aniyomiDir.path, files: verified);
      final sources = await service.listSources();
      final providers = sources.map((s) => AniyomiProvider(info: s)).toList();
      aniyomiManager.registerAll(providers);
      // Honor the user's saved active source when it's an Aniyomi source that
      // wasn't loaded yet at boot (ActiveSourceCubit fell back to a JS source).
      // A saved NSFW Aniyomi source is treated as absent when the pref is off
      // so it falls back gracefully rather than staying as the active source.
      if (sl.isRegistered<ActiveSourceCubit>()) {
        final showNsfw = sl.isRegistered<PlaybackPrefs>()
            ? sl<PlaybackPrefs>().showNsfwAniyomi
            : false;
        final changed = sl<ActiveSourceCubit>().reapplySaved((id) {
          final p = aniyomiManager.get(SourceId(id));
          if (p == null) return false;
          if (p is AniyomiProvider && p.info.nsfw && !showNsfw) return false;
          return true;
        });
        if (changed && sl.isRegistered<HomeCubit>()) {
          sl<HomeCubit>().load(); // reload Home for the restored source
        }
      }
    } catch (e, st) {
      ErrorReporting.debug('boot step failed (non-fatal): $e\n$st', context: 'aniyomi');
    }
  });

  // Guarded Mihon boot step — the manga twin of the Aniyomi step above.
  // Same shape: its own microtask so it never blocks startup, and a try/catch
  // so any failure is logged and never propagates.
  //
  // Two things this step is load-bearing for beyond reloading extensions:
  //
  //  1. It OPENS the `mihon_installed` box. MihonExtensionService.installFromRepo
  //     only persists `pkg -> apkPath` when that box is open, so without this
  //     an install would "succeed" and then silently vanish on the next launch
  //     — no error anywhere. The box is opened BEFORE the isEmpty early-return
  //     so a first-ever install still has somewhere to write.
  //  2. It is the single Platform.isAndroid gate for the whole Mihon stack.
  //     MihonProvider deliberately carries no in-provider guards (the anime
  //     twin's are dead code — a missing channel already degrades to empty),
  //     so the check lives here, where it covers boot-reload, the source
  //     picker's listing, and every data call in one place: on iOS nothing is
  //     ever loaded, so no MihonProvider is ever constructed.
  Future.microtask(() async {
    if (!Platform.isAndroid) return; // Mihon extensions are Android-only (DEX)
    try {
      if (!Hive.isBoxOpen(MihonExtensionService.installedBoxName)) {
        await openBoxSafely<dynamic>(MihonExtensionService.installedBoxName);
      }
      // Repo-URL box too, so Backup's sync build() can read it any time.
      if (!Hive.isBoxOpen('mihon_repos')) {
        await openBoxSafely<String>('mihon_repos');
      }
      if (!Hive.isBoxOpen(SourceIconStore.boxName)) {
        await openBoxSafely<String>(SourceIconStore.boxName);
      }
      final support = await getWritableAppDirectory();
      final mihonDir = Directory('${support.path}/mihon');
      final service = MihonExtensionService();
      // DEX trust gate (ronde 52): verify every on-disk extension against
      // its pin before anything loads. Legacy/unpinned or mismatched
      // files are quarantined for explicit confirmation in the sources
      // UI — never loaded, never pinned silently. Runs even when the
      // installed box is empty so orphan files are quarantined, not
      // resurrected. Async in this microtask: boot is never blocked.
      final verified = await service.verifyInstalled(mihonDir);
      await service.loadInstalled(mihonDir.path, files: verified);
      final sources = await service.listSources();
      final providers = sources.map((s) => MihonProvider(info: s)).toList();
      mihonManager.registerAll(providers);
      // Nothing else reads a Mihon repo index at launch — Aniyomi gets its
      // icons for free off the update check, Mihon would show letters until
      // the user next opened its Sources screen. So read each index once, and
      // only while we have no icon at all for what's installed.
      if (providers.isNotEmpty &&
          providers.every((p) => SourceIconStore.urlFor(p.pkg) == null)) {
        // Ronde 55 fix: boot icon fetch is an index fetch — it
        // runs only behind the auto-update toggle and only for
        // the active profile's repos, so toggle-off boot really
        // is zero index fetches.
        final repoUrls =
            (sl.isRegistered<PlaybackPrefs>() &&
                    sl<PlaybackPrefs>().autoUpdateExtensions &&
                    Hive.isBoxOpen('mihon_repos'))
                ? profileSources.ownedOf(
                    ProfileSources.nsMihonRepo,
                    Hive.box<String>('mihon_repos').values,
                  )
                : const <String>[];
        unawaited(() async {
          for (final url in repoUrls) {
            // fetchIndex records the icons on its way past; the entries
            // themselves are of no use here.
            try {
              await MihonRepo.fetchIndex(RepoUrl(url));
            } catch (_) {
              /* an icon is never worth a boot failure */
            }
          }
        }());
      }
      // Honor a saved `mihon:` active source (the user quit while in manga
      // mode) that wasn't loaded yet at boot. reapplySaved only swaps when the
      // saved id is now valid and never resets an already-restored source, so
      // this composes cleanly with the Aniyomi and CloudStream steps.
      if (sl.isRegistered<ActiveSourceCubit>()) {
        final showNsfw = sl.isRegistered<PlaybackPrefs>()
            ? sl<PlaybackPrefs>().nsfwSources
            : false;
        final changed = sl<ActiveSourceCubit>().reapplySaved((id) {
          final p = mihonManager.get(SourceId(id));
          if (p == null) return false;
          if (p.info.nsfw && !showNsfw) return false;
          return true;
        });
        if (changed && sl.isRegistered<HomeCubit>()) {
          sl<HomeCubit>().load(); // reload Home for the restored source
        }
      }
    } catch (e, st) {
      ErrorReporting.debug('boot step failed (non-fatal): $e\n$st', context: 'mihon');
    }
  });

  // Guarded Tsundoku boot step (ronde 53): twin of the Mihon step.
  // Opens boxes, verifies installed APKs against tsundoku: pins, and
  // loads only the verified allowlist. Quarantined files stay
  // unloaded for explicit confirmation in the Tsundoku screen.
  Future.microtask(() async {
    if (!Platform.isAndroid) return;
    try {
      if (!Hive.isBoxOpen(TsundokuExtensionService.installedBoxName)) {
        await openBoxSafely<dynamic>(
          TsundokuExtensionService.installedBoxName,
        );
      }
      if (!Hive.isBoxOpen('tsundoku_repos')) {
        await openBoxSafely<String>('tsundoku_repos');
      }
      final support = await getWritableAppDirectory();
      final dir = Directory('${support.path}/tsundoku');
      final service = TsundokuExtensionService();
      final verified = await service.verifyInstalled(dir);
      await service.loadInstalled(dir.path, files: verified);
      final sources = await service.listSources();
      final providers = sources
          .map((s) => TsundokuProvider(info: s))
          .toList();
      tsundokuManager.registerAll(providers);
      if (providers.isNotEmpty &&
          providers.every((p) => SourceIconStore.urlFor(p.pkg) == null)) {
        // Ronde 55 fix: boot icon fetch is an index fetch — it
        // runs only behind the auto-update toggle and only for
        // the active profile's repos, so toggle-off boot really
        // is zero index fetches.
        final repoUrls =
            (sl.isRegistered<PlaybackPrefs>() &&
                    sl<PlaybackPrefs>().autoUpdateExtensions &&
                    Hive.isBoxOpen('tsundoku_repos'))
                ? profileSources.ownedOf(
                    ProfileSources.nsTsundokuRepo,
                    Hive.box<String>('tsundoku_repos').values,
                  )
                : const <String>[];
        unawaited(() async {
          for (final url in repoUrls) {
            try {
              await TsundokuRepo.fetchIndex(RepoUrl(url));
            } catch (_) {}
          }
        }());
      }
      if (sl.isRegistered<ActiveSourceCubit>()) {
        final showNsfw = sl.isRegistered<PlaybackPrefs>()
            ? sl<PlaybackPrefs>().nsfwSources
            : false;
        final changed = sl<ActiveSourceCubit>().reapplySaved((id) {
          final p = tsundokuManager.get(SourceId(id));
          if (p == null) return false;
          if (p.info.nsfw && !showNsfw) return false;
          return true;
        });
        if (changed && sl.isRegistered<HomeCubit>()) {
          sl<HomeCubit>().load();
        }
      }
    } catch (e, st) {
      ErrorReporting.debug(
        'boot step failed (non-fatal): $e\n$st',
        context: 'tsundoku',
      );
    }
  });
  // Guarded IReader boot step (ronde 54): twin of the Mihon step.
  // Opens boxes, verifies installed APKs against ireader: pins, and
  // loads only the verified allowlist. Quarantined files stay
  // unloaded for explicit confirmation in the IReader screen.
  Future.microtask(() async {
    if (!Platform.isAndroid) return;
    try {
      if (!Hive.isBoxOpen(IReaderExtensionService.installedBoxName)) {
        await openBoxSafely<dynamic>(
          IReaderExtensionService.installedBoxName,
        );
      }
      if (!Hive.isBoxOpen('ireader_repos')) {
        await openBoxSafely<String>('ireader_repos');
      }
      // Index NSFW labels recorded at install; listSources ORs
      // them with the manifest flag (ronde 54 MEDIUM-2).
      if (!Hive.isBoxOpen(IReaderExtensionService.nsfwBoxName)) {
        await openBoxSafely<dynamic>(IReaderExtensionService.nsfwBoxName);
      }
      final support = await getWritableAppDirectory();
      final dir = Directory('${support.path}/ireader');
      final service = IReaderExtensionService();
      final verified = await service.verifyInstalled(dir);
      await service.loadInstalled(dir.path, files: verified);
      final sources = await service.listSources();
      final providers = sources
          .map((s) => IReaderProvider(info: s))
          .toList();
      ireaderManager.registerAll(providers);
      if (providers.isNotEmpty &&
          providers.every((p) => SourceIconStore.urlFor(p.pkg) == null)) {
        // Ronde 55 fix: boot icon fetch is an index fetch — it
        // runs only behind the auto-update toggle and only for
        // the active profile's repos, so toggle-off boot really
        // is zero index fetches.
        final repoUrls =
            (sl.isRegistered<PlaybackPrefs>() &&
                    sl<PlaybackPrefs>().autoUpdateExtensions &&
                    Hive.isBoxOpen('ireader_repos'))
                ? profileSources.ownedOf(
                    ProfileSources.nsIReaderRepo,
                    Hive.box<String>('ireader_repos').values,
                  )
                : const <String>[];
        unawaited(() async {
          for (final url in repoUrls) {
            try {
              await IReaderRepo.fetchIndex(RepoUrl(url));
            } catch (_) {}
          }
        }());
      }
      if (sl.isRegistered<ActiveSourceCubit>()) {
        final showNsfw = sl.isRegistered<PlaybackPrefs>()
            ? sl<PlaybackPrefs>().nsfwSources
            : false;
        final changed = sl<ActiveSourceCubit>().reapplySaved((id) {
          final p = ireaderManager.get(SourceId(id));
          if (p == null) return false;
          if (p.info.nsfw && !showNsfw) return false;
          return true;
        });
        if (changed && sl.isRegistered<HomeCubit>()) {
          sl<HomeCubit>().load();
        }
      }
    } catch (e, st) {
      ErrorReporting.debug(
        'boot step failed (non-fatal): $e\n$st',
        context: 'ireader',
      );
    }
  });
  // Guarded Kotatsu boot step (ronde 57): twin of the IReader
  // step. Opens boxes (installed/repos/nsfw/enabled before
  // listSources), verifies installed JARs against kotatsu:
  // pins, and loads only the verified allowlist. Quarantined
  // files stay unloaded for explicit confirmation in the
  // Kotatsu screen; no source is enabled by boot.
  Future.microtask(() async {
    if (!Platform.isAndroid) return;
    try {
      if (!Hive.isBoxOpen(KotatsuExtensionService.installedBoxName)) {
        await openBoxSafely<dynamic>(
          KotatsuExtensionService.installedBoxName,
        );
      }
      if (!Hive.isBoxOpen('kotatsu_repos')) {
        await openBoxSafely<String>('kotatsu_repos');
      }
      if (!Hive.isBoxOpen(KotatsuExtensionService.nsfwBoxName)) {
        await openBoxSafely<dynamic>(KotatsuExtensionService.nsfwBoxName);
      }
      if (!Hive.isBoxOpen(KotatsuManager.enabledBoxName)) {
        await openBoxSafely<dynamic>(KotatsuManager.enabledBoxName);
      }
      final support = await getWritableAppDirectory();
      final dir = Directory('${support.path}/kotatsu');
      final service = KotatsuExtensionService();
      final verified = await service.verifyInstalled(dir);
      await service.loadInstalled(dir.path, files: verified);
      final sources = await service.listSources();
      final providers = sources
          .map((s) => KotatsuProvider(info: s))
          .toList();
      kotatsuManager.registerAll(providers);
      if (sl.isRegistered<ActiveSourceCubit>()) {
        final showNsfw = sl.isRegistered<PlaybackPrefs>()
            ? sl<PlaybackPrefs>().nsfwSources
            : false;
        final changed = sl<ActiveSourceCubit>().reapplySaved((id) {
          final p = kotatsuManager.get(SourceId(id));
          if (p == null) return false;
          if (p.info.nsfw && !showNsfw) return false;
          return true;
        });
        if (changed && sl.isRegistered<HomeCubit>()) {
          sl<HomeCubit>().load();
        }
      }
    } catch (e, st) {
      ErrorReporting.debug(
        'boot step failed (non-fatal): $e\n$st',
        context: 'kotatsu',
      );
    }
  });

  // Global cubit so any widget can read/write the active source id and
  // descendants can react via BlocBuilder/BlocListener. Persists the pick to a
  // Hive box and restores it on launch. On phones, installed JS sources
  // can be selected before their runtime has loaded.
  await ActiveSourceCubit.init();
  sl.registerSingleton<ActiveSourceCubit>(
    ActiveSourceCubit(
      box: Hive.box(ActiveSourceCubit.boxName),
      // CloudStream, Aniyomi and Mihon can restore the saved pick later via
      // reapplySaved as their extensions register.
      valid: {
        if (!isTv)
          for (final entry in registry.getAllInstalled())
            if (entry.enabled) entry.name,
        ...csManager.all.map((p) => p.sourceId),
        ...lnrManager.installedSources.map((s) => s.id),
        ...mangayomiManager.all.map((p) => p.sourceId),
      },
    ),
  );

  // App-wide content mode (anime/manga/novel), persisted, with a separate
  // remembered active source per mode so switching modes never disturbs the
  // anime source pick. Registered right after ActiveSourceCubit since it
  // wraps it.
  sl.registerSingleton<ContentModeCubit>(
    await ContentModeCubit.create(sl<ActiveSourceCubit>()),
  );

  // Configured addon URLs stay in secure storage on this device.
  // Plain-http addons (home server, LAN) are allowed, same as http streams.
  final stremioManager = StremioManager(
    profiles: sl.isRegistered<ProfileSources>() ? sl<ProfileSources>() : null,
    allowHttp: true,
    indexCache: indexCache,
    indexFetcher: dioIndexFetcher(
      dio: dio,
      // JUNI-SEC2: configured LAN addon stays reachable, a
      // redirect to a different private host is refused.
      blockPrivateRedirects: true,
      extra: const {'hutatsu.indexCache': true},
      timeout: const Duration(seconds: 12),
      maxBytes: 5 * 1024 * 1024,
    ),
  );
  await stremioManager.init();
  // Stremio bukan bawaan: cabut seed metadata lama (manual utuh).
  await stremioManager.removeDefaultMetadataSeed();
  sl.registerSingleton<StremioManager>(stremioManager);
  final stremioRemote = StremioRemote(
    endpoint: endpoint,
    accessToken: cloudAccessToken,
    currentUserId: currentUserId,
  );
  sl.registerSingleton<StremioRemote>(
    stremioRemote,
    dispose: (remote) => remote.dispose(),
  );
  sl.registerSingleton<StremioBackup>(
    StremioBackup(
      manager: stremioManager,
      remote: stremioRemote,
      currentUserId: currentUserId,
    ),
  );
  final stremioSync = StremioSync(
    manager: stremioManager,
    remote: stremioRemote,
  );
  sl.registerSingleton<StremioSync>(
    stremioSync,
    dispose: (sync) => sync.dispose(),
  );
  stremioSync.start(
    currentUserId(),
    sl<AuthCubit>().stream
        .where((state) => state.status != AuthStatus.unknown)
        .map((state) => state.hasUsableSession ? state.user?.id : null),
  );
  sl.registerSingleton<StremioHomeCache>(StremioHomeCache());
  sl.registerSingleton<StremioProvider>(StremioProvider(stremioManager));

  // Nuvio plugin repos (ronde 49): registration only opens the
  // local box — no manifest or scraper code is fetched at boot,
  // and adding a repo later enables no scraper by itself.
  final nuvioManager = NuvioManager(
    indexCache: indexCache,
    indexFetcher: dioIndexFetcher(
      dio: dio,
      publicHttpsOnly: true,
      extra: const {
        'hutatsu.nuvioScraper': true,
        'hutatsu.indexCache': true,
      },
      timeout: NuvioManager.fetchTimeout,
      maxBytes: NuvioManager.maxManifestBytes,
    ),
    dio: dio,
    providerManager: manager,
    catalogue: TmdbCatalogue(TmdbCatalogue.dioGet(dio)),
    profiles: sl.isRegistered<ProfileSources>()
        ? sl<ProfileSources>()
        : null,
  );
  await nuvioManager.init();
  sl.registerSingleton<NuvioManager>(nuvioManager);

  // Seanime marketplaces (ronde 51): registration only opens
  // the local box — no index, manifest, or extension code is
  // fetched at boot, and adding a marketplace later enables no
  // extension by itself. The 18+ gate reads the same pref the
  // catalogue filter uses.
  final seanimeManager = SeanimeManager(
    indexCache: indexCache,
    indexFetcher: dioIndexFetcher(
      dio: dio,
      publicHttpsOnly: true,
      extra: const {
        'hutatsu.seanimeExtension': true,
        'hutatsu.indexCache': true,
      },
      timeout: SeanimeManager.defaultFetchTimeout,
      maxBytes: SeanimeManager.maxMarketplaceBytes,
    ),
    dio: dio,
    profiles: sl.isRegistered<ProfileSources>()
        ? sl<ProfileSources>()
        : null,
    // Kids closes the adult gate even when the device-wide
    // 18+ toggle is on (ronde 76): an adult-flagged extension
    // or explicit track must never be reachable from a Kids
    // profile. The profile-switch stop above covers the
    // transition into Kids.
    nsfwAllowed: () =>
        sl<PlaybackPrefs>().nsfwSources &&
        !sl<ViewerProfileStore>().activeProfile.isKids,
  );
  await seanimeManager.init();
  sl.registerSingleton<SeanimeManager>(seanimeManager);

  // Shosetsu repositories (ronde 56): registration only opens
  // the local box — no index or Lua is fetched at boot, and
  // adding a repository later enables no extension by itself.
  // The 18+ gate reads the same pref the catalogue filter uses.
  final shosetsuManager = ShosetsuManager(
    indexCache: indexCache,
    indexFetcher: dioIndexFetcher(
      dio: dio,
      publicHttpsOnly: true,
      extra: const {
        'hutatsu.shosetsuExtension': true,
        'hutatsu.indexCache': true,
      },
      timeout: ShosetsuManager.defaultFetchTimeout,
      maxBytes: ShosetsuManager.maxIndexBytes,
    ),
    dio: dio,
    profiles: sl.isRegistered<ProfileSources>()
        ? sl<ProfileSources>()
        : null,
    // Kids closes the adult gate even when the device-wide
    // 18+ toggle is on (ronde 76): an adult-flagged extension
    // or explicit track must never be reachable from a Kids
    // profile. The profile-switch stop above covers the
    // transition into Kids.
    nsfwAllowed: () =>
        sl<PlaybackPrefs>().nsfwSources &&
        !sl<ViewerProfileStore>().activeProfile.isKids,
  );
  await shosetsuManager.init();
  sl.registerSingleton<ShosetsuManager>(shosetsuManager);

  // Hayase torrent indexes (ronde 58): registration only opens
  // the local box — no index or extension code is fetched at
  // boot, adding an index enables nothing, and no peer is
  // contacted until the user picks a release and the profile
  // has accepted the P2P privacy warning. The catalogue side
  // is AniList search; the 18+ gate reads the same pref the
  // catalogue filter uses.
  final hayaseManager = HayaseManager(
    indexCache: indexCache,
    indexFetcher: dioIndexFetcher(
      dio: dio,
      publicHttpsOnly: true,
      extra: const {
        'hutatsu.hayaseExtension': true,
        'hutatsu.indexCache': true,
      },
      timeout: HayaseManager.defaultFetchTimeout,
      maxBytes: HayaseManager.maxIndexBytes,
    ),
    dio: dio,
    profiles: sl.isRegistered<ProfileSources>()
        ? sl<ProfileSources>()
        : null,
    // Kids closes the adult gate even when the device-wide
    // 18+ toggle is on (ronde 76): an adult-flagged extension
    // or explicit track must never be reachable from a Kids
    // profile. The profile-switch stop above covers the
    // transition into Kids.
    nsfwAllowed: () =>
        sl<PlaybackPrefs>().nsfwSources &&
        !sl<ViewerProfileStore>().activeProfile.isKids,
    catalogueSearch: (query) => AniListApi(
      dio,
      () => sl.isRegistered<AniListService>()
          ? sl<AniListService>().store.token
          : null,
    ).searchMedia(query, perPage: 25),
  );
  await hayaseManager.init();
  sl.registerSingleton<HayaseManager>(hayaseManager);

  // Echo music extensions (ronde 59): registration only opens
  // the local box — no index or APK is fetched at boot, adding
  // an index enables nothing, and an APK downloads only on
  // explicit enable through the DEX gate. The player is lazy
  // so no media engine starts until the music surface opens.
  final echoManager = EchoManager(
    indexCache: indexCache,
    indexFetcher: dioIndexFetcher(
      dio: dio,
      publicHttpsOnly: true,
      extra: const {
        'hutatsu.echoExtension': true,
        'hutatsu.indexCache': true,
      },
      timeout: EchoManager.defaultFetchTimeout,
      maxBytes: EchoManager.maxIndexBytes,
    ),
    dio: dio,
    profiles: sl.isRegistered<ProfileSources>()
        ? sl<ProfileSources>()
        : null,
    // No age gate (owner removed it 20 Dec): Echo takes no
    // 18+ toggle input at all; only identity/guest/incognito
    // context legs remain below.
    // Combined gate inputs: catalog/radio fail closed for
    // guest / unloaded identity. Read live on every check;
    // captured per catalog call.
    identityLoaded: () =>
        sl.isRegistered<ViewerProfileStore>() &&
        sl<ViewerProfileStore>().isLoadedForCurrentUser,
    isGuest: () =>
        sl.isRegistered<ViewerProfileStore>() &&
        sl<ViewerProfileStore>().dataProfileId == kGuestProfileId,
    incognito: () => IncognitoMode.on,
    // Actual viewer identity for snapshot same/opening:
    // owner + dataProfileId (the torrentIdentity shape),
    // NEVER ProfileSources.effective() — the bucket aliases
    // uses-primary/guest/other-account-default onto
    // `default`, which made those switches look like the
    // same profile (no clear) or a gate opening (auto
    // reload) in the catalog guard (R78 review MEDIUM).
    // Read live like the gate inputs above; before the
    // first load ownerKey/dataProfileId already read as
    // the stored owner/default, so a first load landing on
    // that same viewer still counts as opening.
    viewerIdentity: () => sl.isRegistered<ViewerProfileStore>()
        ? sl<ViewerProfileStore>().torrentIdentity
        : 'unloaded',
    lyricsBlocked: () => IncognitoMode.on,
  );
  await echoManager.init();
  sl.registerSingleton<EchoManager>(echoManager);
  // Local music library (ronde 76): favorites, playlists,
  // listening history and the persisted queue, per profile.
  // Registration only opens its box; nothing is fetched, no
  // stream URL is ever stored, and the box is never backed up
  // (trackJson is extension-opaque). Incognito refuses every
  // write; there is no age gate on library rows.
  await EchoLibraryStore.init();
  final echoLibrary = EchoLibraryStore(
    currentProfileId: currentProfileId,
    incognito: () => IncognitoMode.on,
  );
  sl.registerSingleton<EchoLibraryStore>(echoLibrary);
  // LRCLIB synced-lyrics source for the Echo full player:
  // lazy, so nothing is fetched until the player asks for
  // the current track behind its fail-closed gate. Cache is
  // memory-only inside the source.
  sl.registerLazySingleton<EchoLrclibLyricsSource>(
    () => EchoLrclibLyricsSource(),
  );
  // Persisted Echo playback rate, per account+profile: the
  // identity is owner-scoped (torrentIdentity) and null
  // while unloaded, so nothing reads or writes under an
  // unknown identity; incognito keeps the rate session-only.
  // Only the rate number is stored, in the existing
  // backup-excluded echo_library box.
  final echoRateStore = EchoRateStore(
    currentIdentity: () {
      final profiles = sl<ViewerProfileStore>();
      return profiles.isLoadedForCurrentUser
          ? profiles.torrentIdentity
          : null;
    },
    incognito: () => IncognitoMode.on,
  );
  sl.registerSingleton<EchoRateStore>(echoRateStore);
  sl.registerLazySingleton<EchoPlayer>(
    () => EchoPlayer(
      manager: echoManager,
      rateStore: echoRateStore,
      eqStore: EchoEqStore(
        currentIdentity: () {
          final profiles = sl<ViewerProfileStore>();
          return profiles.isLoadedForCurrentUser
              ? profiles.torrentIdentity
              : null;
        },
        incognito: () => IncognitoMode.on,
      ),
      // Crossfade choice, per account+profile like EQ:
      // only the seconds number is stored, incognito is
      // session-only, default off.
      crossfadeStore: EchoCrossfadeStore(
        currentIdentity: () {
          final profiles = sl<ViewerProfileStore>();
          return profiles.isLoadedForCurrentUser
              ? profiles.torrentIdentity
              : null;
        },
        incognito: () => IncognitoMode.on,
      ),
      // Gapless choice, per account+profile like crossfade:
      // only the bool is stored, incognito is session-only,
      // default off, mutually exclusive with crossfade.
      gaplessStore: EchoGaplessStore(
        currentIdentity: () {
          final profiles = sl<ViewerProfileStore>();
          return profiles.isLoadedForCurrentUser
              ? profiles.torrentIdentity
              : null;
        },
        incognito: () => IncognitoMode.on,
      ),
      // Replay-gain choice, per account+profile like
      // gapless: only the bool is stored, incognito is
      // session-only, default off.
      replayGainStore: EchoReplayGainStore(
        currentIdentity: () {
          final profiles = sl<ViewerProfileStore>();
          return profiles.isLoadedForCurrentUser
              ? profiles.torrentIdentity
              : null;
        },
        incognito: () => IncognitoMode.on,
      ),
      onTrackStarted: (track, profileId) {
        // History records only a track that actually started,
        // under the profile playback started in; the store
        // refuses if that profile is no longer active, and
        // itself refuses incognito and gated explicit tracks.
        unawaited(
          echoLibrary.recordHistory(
            track,
            expectedProfileId: profileId == null
                ? null
                : ProfileId(profileId),
          ),
        );
      },
      onQueueChanged: (queue, index, shuffle, repeat, sourceOrder, profileId) {
        unawaited(
          echoLibrary.saveQueue(
            queue,
            index,
            shuffle: shuffle,
            repeat: repeat,
            sourceOrder: sourceOrder,
            expectedProfileId: profileId == null
                ? null
                : ProfileId(profileId),
          ),
        );
      },
    ),
  );
  // EA2 music dashboard library (favourites/history/playlists/
  // downloads): metadata only, per profile, local box only.
  await MusicLibraryStore.init();
  sl.registerSingleton<MusicLibraryStore>(
    MusicLibraryStore(profileId: () => echoManager.currentProfileId),
  );
  // Echo offline downloads (P0 RB5): real LibriVox chapter MP3s
  // under the writable app directory; index + files load lazily
  // when the audio dashboard first shows them.
  sl.registerLazySingleton<EchoAudioDownloadStore>(
    () => EchoAudioDownloadStore(
      rootDir: () => writableAppSubdir('echo_downloads'),
    ),
  );
  // Stop means stop (R59 review HIGH-1/HIGH-2): switching
  // profile or turning the 18+ toggle off stops Echo music
  // started under the old context, like torrent downloads
  // park on a context change below.
  sl<ViewerProfileStore>().contextRevision.addInitListener(
    echoManager.handleProfileContextChanged,
  );
  PlaybackPrefs.nsfwSourcesChanges.addInitListener(() {
    if (!sl<PlaybackPrefs>().nsfwSources) {
      echoManager.handleNsfwGateClosed();
    } else {
      echoManager.handleNsfwGateReopened();
    }
    // Either direction: open catalog surfaces clear state
    // captured under the old gate.
    echoManager.handleGateContextChanged();
  });
  IncognitoMode.notifier.addInitListener(echoManager.handleGateContextChanged);
  // First identity load does not bump contextRevision, but
  // it opens the catalog gate: refresh open surfaces.
  sl<ViewerProfileStore>().identityRevision.addInitListener(
    echoManager.handleGateContextChanged,
  );
  // Incognito turning on cancels an armed Echo sleep timer
  // (armed under the old context); playback itself and the
  // session rate are untouched, and turning it off never
  // re-arms the timer.
  IncognitoMode.notifier.addInitListener(() {
    if (IncognitoMode.on) echoManager.handleIncognitoGateClosed();
  });
  // DEX trust gate (ronde 52/59): verify installed Echo APKs
  // against their echo: pins in a microtask; changed or
  // unpinned files are quarantined for explicit confirmation
  // in the Echo screen and never loaded. Nothing loads at
  // boot — an extension loads on first search/play, after the
  // native pin-mirror check.
  Future.microtask(() async {
    if (!Platform.isAndroid) return;
    try {
      await echoManager.service.verifyInstalled();
    } catch (e, st) {
      ErrorReporting.debug(
        'boot step failed (non-fatal): $e\n$st',
        context: 'echo',
      );
    }
  });

  sl.registerSingleton<SourceRepository>(
    SourceRepository(
      manager: manager,
      csManager: csManager,
      aniManager: aniyomiManager,
      mihonManager: mihonManager,
      tsundokuManager: tsundokuManager,
      ireaderManager: ireaderManager,
      kotatsuManager: kotatsuManager,
      lnrManager: lnrManager,
      mangayomiManager: mangayomiManager,
      activeSource: sl<ActiveSourceCubit>(),
      prefs: sl<PlaybackPrefs>(),
      // The language sets the sources screens already filter their lists by.
      // Without these the repo hands search every language a multi-language
      // extension installs, so choosing English still returned Hebrew.
      mangaLangs: mangaLangPrefs,
      animeLangs: animeLangPrefs,
    ),
  );

  // Z Mode: the catalogue router and its metadata side. Off by default;
  // registering it costs nothing but makes the toggle instant.
  await registerHutatsuMode(sl);

  // TV loads JS providers on demand. Reapply any source already available
  // when its shell opens.
  if (isTv) {
    _deferredAppleTvBoot = () async {
      sl<ActiveSourceCubit>().reapplySaved(
        (id) => manager.installedIds.contains(id),
      );
    };
    tvosProvidersReady = true;
  }

  // Now that SourceRepository can enumerate loaded sources, make sure the
  // restored content mode points at a source that belongs to it (e.g. a
  // novel-mode launch shouldn't show an anime source). No-op for anime mode
  // and for any already-correct pick. Mihon (manga) loads async and is handled
  // by its own reapply step below; lnr (novel) is already loaded here.
  sl<ContentModeCubit>().ensureSourceForMode();

  // "New episode" subscriptions (CloudStream-style): the store + the checker
  // that re-fetches subscribed episodes through the catalogue router (so Z
  // Mode titles resolve too) and notifies on an increase. Triggered on app
  // launch/resume.
  await SubscriptionStore.init();
  sl.registerSingleton<SubscriptionStore>(SubscriptionStore());
  // Per-title release-schedule opt-ins (Detail), local per account+profile.
  await ReleaseSubscriptionStore.init();
  sl.registerSingleton<ReleaseSubscriptionStore>(ReleaseSubscriptionStore());
  // The alert log writes into the Notifications list. The store is only a
  // wrapper over its Hive box, which is opened a few lines below, before any
  // check can run.
  sl.registerSingleton<EpisodeAlertLog>(EpisodeAlertLog(AnnouncementStore()));
  sl.registerSingleton<SubscriptionChecker>(
    SubscriptionChecker(
      sl<CatalogueRepository>(),
      sl<SubscriptionStore>(),
      sl<EpisodeAlertLog>(),
      // Ronde 74 iOS gates (foreground resume + BGTask refresh):
      // incognito / unloaded identity check nothing, and
      // only proven-safe sources are ever checked on iOS
      // (fail-closed allowlist, fix H2).
      // Android keeps its existing behaviour exactly.
      (sub) {
        if (!iosBackgroundTasksSupported) return true;
        if (IncognitoMode.on ||
            !sl<ViewerProfileStore>().isLoadedForCurrentUser) {
          return false;
        }
        return iosBgSubscriptionAllowed(sub, iosKnownSafeSourceIds());
      },
      // Generic Lock Screen title while any adult/NSFW switch
      // is on, under incognito, or when the subscription's
      // source is not proven safe.
      (sub) {
        if (!iosBackgroundTasksSupported) return false;
        final prefs = sl<PlaybackPrefs>();
        return iosBgTitleRedacted(
          anyNsfwSwitchOn:
              prefs.nsfwSources ||
              prefs.adultMetadata ||
              prefs.showNsfwAniyomi ||
              prefs.posterAdultBadge ||
              IncognitoMode.on ||
              !sl<ViewerProfileStore>().isLoadedForCurrentUser,
          sourceProvenSafe: iosKnownSafeSourceIds().contains(sub.sourceId),
        );
      },
    ),
  );

  // Audit B9: one digest notification per subscription sweep,
  // planned under the live profile/incognito gate at emit.
  sl<SubscriptionChecker>().digestPolicy = () {
    final profiles = sl<ViewerProfileStore>();
    // Adult digest titles follow the global adult-metadata
    // switch plus a loaded identity, the same shape
    // because-you/smart facts/metadata enforce; no
    // profile-kind leg. Unregistered/unreadable prefs or an
    // unloaded identity fail closed (adult titles dropped).
    var adultMetadata = false;
    try {
      adultMetadata =
          sl.isRegistered<PlaybackPrefs>() &&
          Hive.isBoxOpen(PlaybackPrefs.boxName) &&
          sl<PlaybackPrefs>().adultMetadata;
    } catch (_) {
      adultMetadata = false;
    }
    return DigestPolicy(
      activeProfileId: ProfileId(profiles.activeId),
      adultAllowed: adultMetadata && profiles.isLoadedForCurrentUser,
      incognito: IncognitoMode.on,
    );
  };

  // Developer announcements: read a public JSON feed on launch and surface new
  // messages as a bottom sheet + a Notifications-screen history entry.
  await AnnouncementStore.init();
  sl.registerSingleton<AnnouncementStore>(AnnouncementStore());
  // UX4 inbox writer for download/extension outcomes. The
  // download observer that feeds it starts below, once both
  // download engines exist.
  sl.registerSingleton<InboxLog>(
    InboxLog(
      sl<AnnouncementStore>(),
      context: () => inboxContextOf(
        sl.isRegistered<ViewerProfileStore>()
            ? sl<ViewerProfileStore>()
            : null,
      ),
    ),
  );
  // Subscribed shows and the Notifications list follow the account, so they come
  // back after a reinstall. Needs both stores above.
  sl.registerSingleton<NotifySync>(
    NotifySync(
      remote: CloudNotifyRemote(engine: syncEngine),
      subscriptions: sl<SubscriptionStore>(),
      announcements: sl<AnnouncementStore>(),
      currentUserId: currentUserId,
      // CloudStream's background job (native) has to learn about shows that
      // arrived from the account.
      onSubscriptionsChanged: CsNotify.sync,
      sourceName: (id) {
        final name = sl<CatalogueRepository>().displayName(id);
        return name.isEmpty || name == id ? null : name;
      },
    )..start(),
  );
  sl.registerSingleton<AnnouncementService>(
    AnnouncementService(sl<Dio>(), sl<AnnouncementStore>()),
  );

  // Offline downloads (background_downloader). setup() restores persisted
  // records and starts listening for task progress/status updates.
  await DownloadManager.init();
  await DownloadService.initialize(); // configure the foreground-service host
  // The manager MUST receive the gated torrent-download
  // singleton (ronde 58 review HIGH 1): constructing its own
  // service here once bypassed the per-profile consent gate on
  // every torrent download.
  // B8: penjaga metered/Wi-Fi unduhan manual + antre tunda per
  // scope (registry hash saja, tanpa URL/token) di store offline
  // B17. Scope dibaca live: identitas belum termuat / incognito
  // fail-closed di kebijakan; tidak ada kunci umur di scope.
  final meteredGuard = MeteredDownloadGuard(
    networkGate: PlatformNetworkGate(appleChannel: AppleCompanion.native),
    scope: () {
      final store = sl<ViewerProfileStore>();
      return OfflineScope(
        ownerKey: store.isLoadedForCurrentUser ? store.ownerKey : '',
        profileId: store.dataProfileId,
        incognito: IncognitoMode.on,
        identityKnown: store.isLoadedForCurrentUser,
      );
    },
    prefs: () => sl<DownloadPrefs>().metered,
    store: HiveOfflineKvStore(),
  );
  sl.registerSingleton<MeteredDownloadGuard>(meteredGuard);
  sl.registerSingleton<DownloadManager>(
    DownloadManager(
      sl<CatalogueRepository>(),
      downloadPrefs: sl<DownloadPrefs>(),
      torrentSvc: sl<TorrentDownloadService>(),
      parentalDownloadBlocked: parentalDownloadsBlocked,
      meteredGuard: meteredGuard,
    )..setup(), dispose: (manager) => manager.dispose()); // S6/R29
  // Offline ujung-ke-ujung (B17): cache katalog/Detail/cari per
  // scope + antre aksi offline. Lazy: tidak ada baca/tulis sebelum
  // identitas profil diketahui; gerbang scope fail-closed di modul.
  sl.registerLazySingleton<OfflineCatalogCache>(
    () => OfflineCatalogCache(HiveOfflineKvStore()),
  );
  sl.registerLazySingleton<OfflineActionQueue>(OfflineActionQueue.new);
  // Boot resume is deliberately NOT triggered here: at this
  // point AuthCubit.restore + ViewerProfileStore.loadForUser
  // have not run, so the profile identity does not exist yet
  // and a resume would read it as the default profile —
  // reviving the default profile's parked downloads under a
  // stored kids/guest profile that never consented (ronde 58
  // re-review ke-2 HIGH 1). hutatsu_app triggers the gated
  // boot resume right after loadForUser, under the actual
  // loaded profile. Identity-changing loads after that bump
  // contextRevision (see ViewerProfileStore._finishLoad), so
  // the listener below also parks torrents on in-session
  // auth transitions, not only on switchTo.
  // Switching profile stops the previous profile's downloads
  // and may resume the new profile's own interrupted ones. It
  // also stops any torrent STREAM (ronde 58 re-review MEDIUM
  // 4): the privacy dialog promises switching profile closes
  // the connections, so a stream left seeding in the
  // background under the new profile would break that promise.
  // clearCache always reaches native, even when Dart has no
  // active stream id recorded.
  // Ronde 72: local download/playback Live Activity (iOS 16.2+; no-op on
  // Android/tvOS). Privacy is read live at snapshot time: incognito ends
  // it, Kids only ever gets the generic label, titles need opt-in plus a
  // proven-safe title (downloads never qualify).
  sl.registerSingleton<LocalLiveActivity>(
    LocalLiveActivity(
      sender: (snapshot) async {
        try {
          await AppleCompanion.native.invokeMethod<void>(
            'localActivity',
            snapshot,
          );
        } catch (_) {
          /* Optional OS surface; never interrupt downloads/playback. */
        }
      },
      privacy: () => LocalActivityPrivacy(
        incognito: IncognitoMode.on,
        showTitlesOptIn: sl<PlaybackPrefs>().liveActivityShowTitles,
      ),
    ),
  );
  sl<DownloadManager>().addInitListener(() {
    sl<LocalLiveActivity>().onDownloadsChanged(sl<DownloadManager>().all);
  });
  // Launch reconciliation: end any orphan activity a killed previous
  // run left on the Lock Screen, then rebuild from the downloads that
  // actually exist now (suppressed entirely while incognito is on).
  unawaited(() async {
    await sl<LocalLiveActivity>().endNow();
    sl<LocalLiveActivity>().onDownloadsChanged(sl<DownloadManager>().all);
  }());
  // TV-remote Live Activity: generic title under incognito /
  // any NSFW switch, real title otherwise (ronde 72).
  AppleCompanion.instance.remoteTitleRedacted = () {
    final prefs = sl<PlaybackPrefs>();
    return IncognitoMode.on ||
        prefs.nsfwSources ||
        prefs.adultMetadata ||
        prefs.showNsfwAniyomi;
  };
  IncognitoMode.notifier.addInitListener(() {
    if (IncognitoMode.on) {
      unawaited(sl<LocalLiveActivity>().endNow());
    } else {
      sl<LocalLiveActivity>()
          .onDownloadsChanged(sl<DownloadManager>().all);
    }
  });
  // Ronde 73: Spotlight index of the active profile's library
  // (iOS only; App Intents live in the native bridge). The gate is
  // read live at rebuild time: adult/NSFW never index, incognito / unloaded identity / opt-out clear.
  sl.registerSingleton<SpotlightIndexService>(
    SpotlightIndexService(
      // Errors propagate to the service, which swallows them and
      // forgets its signature so the next refresh retries; swallowing
      // here would make a failed index look successful forever.
      sender: (items) => AppleCompanion.native.invokeMethod<void>(
        items.isEmpty ? 'spotlightClear' : 'spotlightIndex',
        [for (final item in items) item.toMap()],
      ),
      gate: () => SpotlightGate(
        supported: localLiveActivityPlatformSupported,
        incognito: IncognitoMode.on,
        identityLoaded: sl<ViewerProfileStore>().isLoadedForCurrentUser,
        optedIn: sl<PlaybackPrefs>().spotlightIndexing,
        nsfwSourceIds: {
          if (sl.isRegistered<ProviderRegistry>())
            ...sl<ProviderRegistry>().nsfwSourceIds(),
          // Aniyomi NSFW providers live outside ProviderRegistry.
          if (sl.isRegistered<AniyomiManager>())
            for (final provider in sl<AniyomiManager>().all)
              if (provider is AniyomiProvider && provider.info.nsfw)
                SourceId(provider.sourceId),
        },
      ),
      library: () =>
          sl.isRegistered<MyListStore>() ? sl<MyListStore>().all() : const [],
      description: () => SiriSpotlightLabels.current().inLibrary,
    ),
  );
  if (sl.isRegistered<MyListStore>()) {
    sl<MyListStore>().revision.addInitListener(
      sl<SpotlightIndexService>().refresh,
    );
  }
  PlaybackPrefs.nsfwSourcesChanges.addInitListener(
    sl<SpotlightIndexService>().refresh,
  );
  IncognitoMode.notifier.addInitListener(() {
    if (IncognitoMode.on) {
      unawaited(sl<SpotlightIndexService>().clearNow());
    } else {
      sl<SpotlightIndexService>().refresh();
    }
  });
  // Launch reconciliation: identity is not loaded yet at this
  // point, so the gate refuses and this clears any index a
  // previous account/profile left behind; the contextRevision
  // listener below rebuilds once the real identity loads.
  unawaited(sl<SpotlightIndexService>().clearAndRefresh());
  // UX22: Apple Handoff of the Detail page on screen (iOS only).
  // Same privacy gate as Spotlight, read live at publish time;
  // the Detail wiring publishes, identity/incognito transitions
  // clear so a previous title never stays current elsewhere.
  sl.registerSingleton<HandoffActivityService>(
    HandoffActivityService(
      sender: (payload) => AppleCompanion.native.invokeMethod<void>(
        payload == null ? 'handoffClear' : 'handoffPublish',
        payload?.toMap(),
      ),
      gate: () => SpotlightGate(
        supported: localLiveActivityPlatformSupported,
        incognito: IncognitoMode.on,
        identityLoaded: sl<ViewerProfileStore>().isLoadedForCurrentUser,
        optedIn: sl<PlaybackPrefs>().spotlightIndexing,
        nsfwSourceIds: {
          if (sl.isRegistered<ProviderRegistry>())
            ...sl<ProviderRegistry>().nsfwSourceIds(),
          if (sl.isRegistered<AniyomiManager>())
            for (final provider in sl<AniyomiManager>().all)
              if (provider is AniyomiProvider && provider.info.nsfw)
                SourceId(provider.sourceId),
        },
      ),
    ),
  );
  IncognitoMode.notifier.addInitListener(() {
    if (IncognitoMode.on) {
      unawaited(sl<HandoffActivityService>().clearNow());
    }
  });
  sl<ViewerProfileStore>().contextRevision.addInitListener(() {
    unawaited(sl<HandoffActivityService>().clearNow());
  });

  // Firebase Remote Config (F3): non-personal feature flags and
  // kill switches behind the same fail-closed gate as Analytics
  // (F2) — loaded identity, signed in and healthy, non-Kids,
  // incognito off, no device-wide opt-out. Guest/unknown/Kids/
  // incognito/opt-out never touch the SDK; the first sync below
  // runs before identity loads, so it closes without fetching.
  RemoteConfigGate remoteConfigGate() => RemoteConfigGate(
    supported: remoteConfigPlatformSupported,
    firebaseReady: remoteConfigFirebaseReady.value,
    identityLoaded: sl<ViewerProfileStore>().isLoadedForCurrentUser,
    signedInHealthy:
        sl<AuthCubit>().state.isLoggedIn &&
        !sl<AuthCubit>().state.needsReconnect,
    isKids: !sl<ViewerProfileStore>().isLoadedForCurrentUser,
    incognito: IncognitoMode.on,
    optedOut: RemoteConfigOptOut.optedOut,
  );
  sl.registerSingleton<RemoteConfigService>(
    RemoteConfigService(gate: remoteConfigGate),
  );
  void syncRemoteConfig() => unawaited(sl<RemoteConfigService>().sync());
  // Every input of the gate re-evaluates it: identity load/switch,
  // profile edit, incognito, opt-out, Firebase readiness, and any
  // auth emission (login/logout/reconnect flag).
  sl<ViewerProfileStore>().contextRevision.addInitListener(syncRemoteConfig);
  sl<ViewerProfileStore>().identityRevision.addInitListener(syncRemoteConfig);
  sl<ViewerProfileStore>().active.addInitListener(syncRemoteConfig);
  IncognitoMode.notifier.addInitListener(syncRemoteConfig);
  RemoteConfigOptOut.notifier.addInitListener(syncRemoteConfig);
  remoteConfigFirebaseReady.addInitListener(syncRemoteConfig);
  sl<AuthCubit>().stream.listenInit((_) => syncRemoteConfig());
  syncRemoteConfig();

  // Firebase Crashlytics (F1): crash reporting behind the same
  // fail-closed gate as Analytics (F2) / Remote Config (F3) —
  // loaded identity, signed in and healthy, non-Kids, incognito
  // off, no device-wide opt-out, non-debug. Native collection
  // defaults off; the service enables it only gate-open, and a
  // definitively closed state disables + deletes unsent reports.
  CrashlyticsGate crashlyticsGate() => CrashlyticsGate(
    supported: crashlyticsPlatformSupported,
    firebaseReady: crashlyticsFirebaseReady.value,
    identityLoaded: sl<ViewerProfileStore>().isLoadedForCurrentUser,
    signedInHealthy:
        sl<AuthCubit>().state.isLoggedIn &&
        !sl<AuthCubit>().state.needsReconnect,
    isKids: !sl<ViewerProfileStore>().isLoadedForCurrentUser,
    incognito: IncognitoMode.on,
    optedOut: CrashlyticsOptOut.optedOut,
    debugBuild: kDebugMode,
  );
  final crashlyticsService = CrashlyticsService(gate: crashlyticsGate);
  sl.registerSingleton<CrashlyticsService>(crashlyticsService);
  CrashReports.attach(crashlyticsService);
  void syncCrashlytics() => unawaited(crashlyticsService.sync());
  // Every gate input re-evaluates it. A profile/account context
  // change additionally closes + deletes the previous context's
  // unsent reports before re-evaluating.
  sl<ViewerProfileStore>().contextRevision.addInitListener(
    () => unawaited(crashlyticsService.identityContextChanged()),
  );
  sl<ViewerProfileStore>().identityRevision.addInitListener(syncCrashlytics);
  sl<ViewerProfileStore>().active.addInitListener(syncCrashlytics);
  IncognitoMode.notifier.addInitListener(syncCrashlytics);
  CrashlyticsOptOut.notifier.addInitListener(syncCrashlytics);
  crashlyticsFirebaseReady.addInitListener(syncCrashlytics);
  sl<AuthCubit>().stream.listenInit((_) => syncCrashlytics());
  syncCrashlytics();

  // Firebase Cloud Messaging (F4): broadcast push behind the
  // same fail-closed gate as Analytics (F2) / Remote Config
  // (F3) / Crashlytics (F1) — loaded identity, signed in and
  // healthy, non-Kids, incognito off, no device-wide opt-out.
  // Native auto-init defaults off; the service asks permission
  // and subscribes to the broadcast topic only gate-open, and
  // a definitively closed state unsubscribes + deletes the
  // token a previous session (or a pre-F4 build) left behind.
  PushGate pushGate() => PushGate(
    supported: pushPlatformSupported,
    firebaseReady: pushFirebaseReady.value,
    identityLoaded: sl<ViewerProfileStore>().isLoadedForCurrentUser,
    signedInHealthy:
        sl<AuthCubit>().state.isLoggedIn &&
        !sl<AuthCubit>().state.needsReconnect,
    isKids: !sl<ViewerProfileStore>().isLoadedForCurrentUser,
    incognito: IncognitoMode.on,
    optedOut: PushOptOut.optedOut,
  );
  final pushService = PushService(
    gate: pushGate,
    // Readable even if the gate closure throws, so the
    // protective close can guard its SDK contact.
    supportedProbe: () => pushPlatformSupported,
    firebaseReadyProbe: () => pushFirebaseReady.value,
  );
  sl.registerSingleton<PushService>(pushService);
  void syncPush() => unawaited(pushService.sync());
  // Every gate input re-evaluates it. A profile/account
  // context change additionally closes the previous context's
  // subscription definitively before re-evaluating.
  sl<ViewerProfileStore>().contextRevision.addInitListener(
    () => unawaited(pushService.identityContextChanged()),
  );
  sl<ViewerProfileStore>().identityRevision.addInitListener(syncPush);
  sl<ViewerProfileStore>().active.addInitListener(syncPush);
  IncognitoMode.notifier.addInitListener(syncPush);
  PushOptOut.notifier.addInitListener(syncPush);
  pushFirebaseReady.addInitListener(syncPush);
  sl<AuthCubit>().stream.listenInit((_) => syncPush());
  syncPush();

  sl<ViewerProfileStore>().contextRevision.addInitListener(() {
    // Profile switch / logout / account transition: clear the
    // previous identity's index first, then rebuild under the new.
    unawaited(sl<SpotlightIndexService>().clearAndRefresh());
  });
  // Home-screen quick actions behind the Spotlight identity gate.
  sl.registerSingleton<QuickActionsService>(
    QuickActionsService(
      gate: () => QuickActionsGate(
        supported: PlatformInfo.system().isMobile && !isAppleTv,
        identityLoaded: sl<ViewerProfileStore>().isLoadedForCurrentUser,
        incognito: IncognitoMode.on,
      ),
      labels: QuickActionsLabels.current,
      onIntent: sl<OpenLinkService>().handleIntentLink,
    ),
  );
  IncognitoMode.notifier.addInitListener(() {
    unawaited(sl<QuickActionsService>().sync());
  // Android display refresh rate (flutter_displaymode): request the
  // fastest mode at the active resolution only. Android phone/tablet
  // only; TV mode switching can blank some panels and the native TV
  // player owns its surface. Plugin failure is swallowed by the
  // service and never blocks boot.
  sl.registerSingleton<DisplayRefreshRateService>(
    DisplayRefreshRateService(
      supported: () => PlatformInfo.system().isAndroid && !sl<AppMode>().isTv,
    ),
  );
  unawaited(sl<DisplayRefreshRateService>().sync());
  });
  LocaleController.revision.addInitListener(() {
    unawaited(sl<QuickActionsService>().sync());
  });
  sl<ViewerProfileStore>().contextRevision.addInitListener(() {
    unawaited(sl<QuickActionsService>().clearAndSync());
  });
  unawaited(sl<QuickActionsService>().sync());
  // Ronde 75: continue-watching widget (Android + iOS WidgetKit
  // in the RemoteActivity appex via the App Group). One shared
  // privacy gate: title/cover only on opt-in, never Kids, only
  // a proven-safe source (fix H2 allowlist), never an
  // adult-marked title; incognito and
  // identity transitions clear totally. This also gates the
  // Android widget, which used to print Kids/NSFW titles.
  sl.registerSingleton<ContinueWidgetService>(
    ContinueWidgetService(
      gate: () => ContinueWidgetGate(
        incognito: IncognitoMode.on,
        identityLoaded: sl<ViewerProfileStore>().isLoadedForCurrentUser,
        isKids: sl<ViewerProfileStore>().activeProfile.isKids,
        showTitlesOptIn: sl<PlaybackPrefs>().widgetShowTitles,
        // Fix H2: proven-safe allowlist across every ecosystem
        // (ronde 74 pattern), not an NSFW denylist — Mihon /
        // Kotatsu / IReader / Tsundoku / CS / unknown sources
        // were titled by absence before. A conflicting NSFW
        // flag in any ecosystem vetoes the safe claim.
        provenSafeSourceIds: iosKnownSafeSourceIds(),
        nsfwSourceIds: allEcosystemNsfwSourceIds(),
      ),
      entry: () => sl.isRegistered<WatchHistory>()
          ? sl<WatchHistory>().recent(limit: 1).firstOrNull
          : null,
      labels: ContinueWidgetLabels.current,
      androidSender: (payload) async {
        // Legacy Kotlin channel first (the providers render from
        // it today), then the home_widget seam mirrors the same
        // gated payload into plugin storage and re-renders both
        // providers. A mirror failure throws so the service
        // forgets its signature and retries both honestly.
        await ContinueWidgetService.androidChannelSend(payload);
        await const HomeWidgetTransport().send(payload);
      },
      iosSender: (payload) async {
        final ok = await AppleCompanion.native.invokeMethod<bool>(
          'widgetSnapshot',
          payload,
        );
        // App Group suite unavailable (provisioning): throw so
        // the service forgets its signature and retries on the
        // next refresh instead of believing the widget updated.
        if (ok != true) throw StateError('widget App Group unavailable');
      },
      isTv: () => sl.isRegistered<AppMode>() && sl<AppMode>().isTv,
    ),
  );
  PlaybackPrefs.nsfwSourcesChanges.addInitListener(
    sl<ContinueWidgetService>().refresh,
  );
  sl<ViewerProfileStore>().contextRevision.addInitListener(() {
    // Identity transition: clear totally first, then rebuild
    // under the new identity's gate.
    unawaited(() async {
      await sl<ContinueWidgetService>().clearNow();
      sl<ContinueWidgetService>().refresh();
    }());
  });
  // Launch reconciliation: identity is not loaded yet, so the
  // gate clears any snapshot a previous account/profile left;
  // the contextRevision listener rebuilds once identity loads.
  unawaited(sl<ContinueWidgetService>().clearNow());
  sl.registerSingleton<NextEpisodeWidgetService>(
    NextEpisodeWidgetService(
      gate: () => ContinueWidgetGate(
        incognito: IncognitoMode.on,
        identityLoaded: sl<ViewerProfileStore>().isLoadedForCurrentUser,
        isKids: sl<ViewerProfileStore>().activeProfile.isKids,
        showTitlesOptIn: sl<PlaybackPrefs>().widgetShowTitles,
        provenSafeSourceIds: iosKnownSafeSourceIds(),
        nsfwSourceIds: allEcosystemNsfwSourceIds(),
      ),
      candidates: () => sl.isRegistered<ReleaseSubscriptionStore>()
          ? [
              for (final sub in sl<ReleaseSubscriptionStore>().allFor(
                sl<ViewerProfileStore>().ownerKey,
                '${sl<ViewerProfileStore>().dataProfileId}',
              ))
                NextReleaseCandidate.fromSubscription(sub),
            ]
          : const [],
      labels: NextEpisodeWidgetLabels.current,
      sender: const NextEpisodeWidgetTransport().send,
      isTv: () => sl.isRegistered<AppMode>() && sl<AppMode>().isTv,
    ),
  );
  PlaybackPrefs.nsfwSourcesChanges.addInitListener(
    sl<NextEpisodeWidgetService>().refresh,
  );
  sl<ViewerProfileStore>().contextRevision.addInitListener(() {
    unawaited(() async {
      await sl<NextEpisodeWidgetService>().clearNow();
      sl<NextEpisodeWidgetService>().refresh();
    }());
  });
  unawaited(sl<NextEpisodeWidgetService>().clearNow());

  // Audit Skills C8: Android TV Watch Next + Leanback preview
  // channel from Continue Watching. TV only; same fail-closed
  // identity discipline as the widget — Kids/incognito/unloaded
  // identity purges the launcher rows, adult-marked titles never
  // publish, NSFW sources need the 18+ toggle and a clean title.
  sl.registerSingleton<WatchNextService>(
    WatchNextService(
      gate: () => WatchNextGate(
        identityLoaded: sl<ViewerProfileStore>().isLoadedForCurrentUser,
        incognito: IncognitoMode.on,
        adultToggleEnabled: sl<PlaybackPrefs>().nsfwSources,
        nsfwSourceIds: allEcosystemNsfwSourceIds(),
      ),
      entries: () => sl.isRegistered<WatchHistory>()
          ? sl<WatchHistory>().recent(limit: 20)
          : const [],
      channelName: () => ContinueWidgetLabels.current().continueWatching,
      episodeLabel: (number) => number == null
          ? ContinueWidgetLabels.current().episode
          : ContinueWidgetLabels.current().episodeNumber(
              number == number.truncate()
                  ? '${number.toInt()}'
                  : '$number',
            ),
      sender: WatchNextService.channelSend,
      isTv: () => sl.isRegistered<AppMode>() && sl<AppMode>().isTv,
    ),
  );
  PlaybackPrefs.nsfwSourcesChanges.addInitListener(
    sl<WatchNextService>().refresh,
  );
  // History recorded/removed/finished: republish the row.
  WatchHistory.revision.addInitListener(sl<WatchNextService>().refresh);
  IncognitoMode.notifier.addInitListener(() {
    if (IncognitoMode.on) {
      unawaited(sl<WatchNextService>().purgeNow());
    } else {
      sl<WatchNextService>().refresh();
    }
  });
  sl<ViewerProfileStore>().contextRevision.addInitListener(() {
    // Logout / profile switch / profile delete: purge the
    // previous identity's launcher rows first, then rebuild
    // under the new identity's gate.
    unawaited(() async {
      await sl<WatchNextService>().purgeNow();
      sl<WatchNextService>().refresh();
    }());
  });
  // Launch reconciliation: identity not loaded yet, so purge any
  // rows a previous account/profile left on the launcher.
  unawaited(sl<WatchNextService>().purgeNow());
  // Launcher icon badge (audit skills B2): the unseen-notification
  // total behind the in-app bell, capped, behind a total
  // fail-closed gate — identity unloaded or incognito clear
  // it, and any unseen content alert of unknown adult status
  // clears it whole while the explicit 18+ toggles are off (both
  // toggles: an alert can come from an NSFW source or an
  // adult-metadata title, and its origin is not recorded). No
  // notification permission is requested for the badge and nothing
  // is logged. TV has no launcher badge; the gate resolves to 0
  // there so nothing stale survives.
  sl.registerSingleton<LauncherBadgeService>(
    LauncherBadgeService.production(
      gate: () => LauncherBadgeGate(
        supported: !(sl.isRegistered<AppMode>() && sl<AppMode>().isTv),
        identityLoaded: sl<ViewerProfileStore>().isLoadedForCurrentUser,
        incognito: IncognitoMode.on,
        adultContentEnabled: sl<PlaybackPrefs>().nsfwSources &&
            sl<PlaybackPrefs>().adultMetadata,
      ),
      summary: () => Hive.isBoxOpen(AnnouncementStore.boxName)
          ? sl<AnnouncementStore>().unseenSummary(
              profileId: sl<ViewerProfileStore>().dataProfileId.value,
            )
          : (unseenTotal: 0, hasUnseenContentAlert: false),
    ),
  );
  // Any notification arriving, being seen, or being deleted moves
  // the unseen total; the service dedupes unchanged numbers.
  if (Hive.isBoxOpen(AnnouncementStore.boxName)) {
    Hive.box(AnnouncementStore.boxName).watch().listenInit((_) {
      unawaited(sl<LauncherBadgeService>().refresh());
    });
  }
  PlaybackPrefs.nsfwSourcesChanges.addInitListener(
    sl<LauncherBadgeService>().refresh,
  );
  PlaybackPrefs.adultMetadataChanges.addInitListener(
    sl<LauncherBadgeService>().refresh,
  );
  IncognitoMode.notifier.addInitListener(() {
    if (IncognitoMode.on) {
      unawaited(sl<LauncherBadgeService>().clearNow());
    } else {
      unawaited(sl<LauncherBadgeService>().refresh());
    }
  });
  sl<ViewerProfileStore>().contextRevision.addInitListener(() {
    // Profile switch / logout / account transition: clear the
    // previous identity's number first, then rebuild under the new.
    unawaited(sl<LauncherBadgeService>().clearAndRefresh());
  });
  // Launch reconciliation: identity is not loaded yet, so this
  // clears any badge a previous account/profile/run left behind;
  // the contextRevision listener rebuilds once identity loads.
  unawaited(sl<LauncherBadgeService>().clearNow());

  sl<ViewerProfileStore>().contextRevision.addInitListener(() {
    unawaited(sl<TorrentService>().clearCache());
    unawaited(sl<DownloadManager>().onProfileContextChanged());
    // Profile switch / logout / account transition: end the previous
    // identity's activity immediately, then rebuild under the new one.
    unawaited(() async {
      await sl<LocalLiveActivity>().endNow();
      sl<LocalLiveActivity>()
          .onDownloadsChanged(sl<DownloadManager>().all);
    }());
  });

  // Profile-cache purge: caches that are not partitioned per
  // profile (images, extension index bodies, the managed
  // index) plus the partitioned remembered rows/previews are
  // purged on every profile switch, logout/account transition,
  // Kids policy flip and incognito entry/exit. The gate blocks
  // partitioned reads synchronously at the switch; a failed
  // purge stays blocked and is logged, never claimed clean.
  ProfileCachePurge.shared.configure({
    'home': HomeCache.purgeAll,
    'stremioHome': () async {
      if (sl.isRegistered<StremioHomeCache>()) {
        await sl<StremioHomeCache>().purgeAll();
      }
    },
    'index': IndexCache.shared.purgeAll,
    // Same on-disk cache the hub fetcher uses; its write
    // serialisation is per-path static, so this purge cannot
    // be overtaken by an in-flight hub write.
    'managedIndex': () =>
        HutatsuPluginIndexDeviceCache.production().purge(),
    'images': MediaCache.purgeImagesStrict,
  });
  void purgeProfileCaches(ProfileCachePurgeReason reason) {
    unawaited(
      ProfileCachePurge.shared.purge(reason).then((result) {
        if (!result.clean) {
          ErrorReporting.debug(
            'profile cache purge incomplete: '
            '${result.failures.join(',')}',
            context: 'privacy',
          );
        }
      }),
    );
  }

  sl<ViewerProfileStore>().contextRevision.addInitListener(() {
    purgeProfileCaches(ProfileCachePurgeReason.profileSwitch);
  });
  IncognitoMode.notifier.addInitListener(() {
    purgeProfileCaches(
      IncognitoMode.on
          ? ProfileCachePurgeReason.kidsOrIncognito
          : ProfileCachePurgeReason.incognitoExit,
    );
  });
  // Cold start straight into incognito: the first load
  // bumps no contextRevision, so purge the previous session's
  // unpartitioned caches once identity first lands gated.
  var firstIdentityChecked = false;
  sl<ViewerProfileStore>().identityRevision.addInitListener(() {
    if (firstIdentityChecked) return;
    final store = sl<ViewerProfileStore>();
    if (!store.isLoadedForCurrentUser) return;
    firstIdentityChecked = true;
    if (IncognitoMode.on) {
      purgeProfileCaches(ProfileCachePurgeReason.kidsOrIncognito);
    }
  });
  if (IncognitoMode.on) {
    purgeProfileCaches(ProfileCachePurgeReason.kidsOrIncognito);
  }

  // Offline manga/novel chapters. Foreground-only, so no service to start —
  // just the index plus the fetch queue. Anything a kill interrupted last run
  // is picked back up here; it's unawaited so a slow disk can't hold up boot.
  await ChapterDownloadStore.init();
  sl.registerSingleton<ChapterDownloadStore>(ChapterDownloadStore());
  sl.registerSingleton<ChapterDownloader>(
    ChapterDownloader(
      sl<SourceRepository>(),
      sl<ChapterDownloadStore>(),
      parentalDownloadBlocked: parentalDownloadsBlocked,
      meteredGuard: sl<MeteredDownloadGuard>(),
      // B8: interrupted manual chapters auto-resume only when the
      // profile metered policy allows automatic work on this network.
      resumeGate: () async {
        final network = await PlatformNetworkGate(
          appleChannel: AppleCompanion.native,
        ).detailed();
        return decideDownloadStart(
              policy: sl<DownloadPrefs>().meteredPolicy,
              network: network,
              automatic: true,
            ) ==
            DownloadStartVerdict.allow;
      },
    ),
  );
  // UX4: terminal download transitions land in the notification
  // inbox. Baseline-first, so finished history does not flood
  // the inbox at boot; gated at record time by InboxLog.
  sl.registerSingleton<InboxDownloadObserver>(
    InboxDownloadObserver(
      log: sl<InboxLog>(),
      videoChanges: sl<DownloadManager>(),
      videoRecords: () => sl<DownloadManager>().all,
      chapterChanges: sl<ChapterDownloadStore>().listenable(),
      chapterRecords: () => sl<ChapterDownloadStore>().all(),
    )..start(),
  );
  // iOS: a BGTask cold launch must not resume manual chapters
  // before identity/gates exist (fix2 F2/F3). Foreground iOS
  // resumes after identity loads (hutatsu_app); the gated
  // BGProcessingTask window resumes inside the window.
  if (!iosBackgroundTasksSupported) {
    unawaited(sl<ChapterDownloader>().resumeInterrupted());
  }

  // Smart downloads (ronde 68): opt-in rules over the engines above.
  // Default OFF per profile, so registering this changes nothing until
  // the user enables it in download settings. Triggers: subscription
  // checker callback, prefs/profile changes, app resume, and smart
  // done/failed engine transitions (wired in the builder).
  final smartDownloads = buildSmartDownloadService(
    manager: sl<DownloadManager>(),
    chapterDownloader: sl<ChapterDownloader>(),
    chapterStore: sl<ChapterDownloadStore>(),
    repo: sl<CatalogueRepository>(),
    watchHistory: sl<WatchHistory>(),
    readHistory: sl<ReadHistory>(),
    subscriptions: sl<SubscriptionStore>(),
    prefs: sl<DownloadPrefs>(),
    profileId: currentProfileId,
    // Ronde 74: iOS Wi-Fi signal via the Apple bridge, so
    // Wi-Fi-only smart downloads can actually run on iPhone.
    networkGate: PlatformNetworkGate(appleChannel: AppleCompanion.native),
    // Fix2/fix3: on iOS a smart cycle runs only in the
    // foreground or inside an actually-open BGProcessingTask
    // window — opt-in alone is not a window, so a process
    // merely alive in the background (audio, a retry timer,
    // an engine-change trigger) must not run smart cycles
    // ungated by battery/Wi-Fi/deadline. Never from a cold
    // BG launch before identity loads, an auth transition
    // in the background, or incognito.
    workAllowed: () {
      if (!iosBackgroundTasksSupported) return true;
      final store = sl<ViewerProfileStore>();
      if (!store.isLoadedForCurrentUser || IncognitoMode.on) {
        return false;
      }
      if (WidgetsBinding.instance.lifecycleState ==
          AppLifecycleState.resumed) {
        return true;
      }
      return sl.isRegistered<IosBackgroundTaskService>() &&
          sl<IosBackgroundTaskService>().isProcessingWindowActive;
    },
  );
  sl.registerSingleton<SmartDownloadService>(smartDownloads);
  sl<SubscriptionChecker>().onEpisodes = smartDownloads.onSubscriptionEpisodes;
  sl<ViewerProfileStore>().contextRevision.addInitListener(
    smartDownloads.onProfileChanged,
  );

  // Ronde 74: iOS BGTaskScheduler — BGAppRefreshTask checks
  // subscriptions, BGProcessingTask continues smart downloads +
  // journaled HLS. Opt-in per profile, default off; iOS decides
  // if/when windows happen (stated in Privacy settings). No-op on
  // Android/tvOS. The native half registers with BGTaskScheduler
  // in AppDelegate before launch finishes and parks a cold-launch
  // task until start() picks it up here.
  sl.registerSingleton<IosBackgroundTaskService>(
    IosBackgroundTaskService(
      sender: (method, args) =>
          AppleCompanion.native.invokeMethod<Object?>(method, args),
      gate: () => IosBgGate(
        supported: iosBackgroundTasksSupported,
        identityLoaded: sl<ViewerProfileStore>().isLoadedForCurrentUser,
        optedIn: sl<DownloadPrefs>().bgTasksEnabled,
        wifiOnly: sl<DownloadPrefs>().bgWifiOnly,
        incognito: IncognitoMode.on,
        isKids: !sl<ViewerProfileStore>().isLoadedForCurrentUser,
        identityKey:
            '${sl<ViewerProfileStore>().ownerKey}:'
            '${sl<ViewerProfileStore>().dataProfileId}',
      ),
      // Refresh: bounded by the window deadline, cooperatively
      // cancelled on timeout, and NEVER triggers smart
      // downloads — enqueueing belongs to the processing task
      // under its Wi-Fi/battery gates (fix M2).
      onRefresh: (context) => sl<SubscriptionChecker>().checkAll(
        deadline: context.deadline,
        isCancelled: () => context.isCancelled,
        notifySmart: false,
      ),
      onProcessing: (context) async {
        final profileId = currentProfileId();
        final ownerKey = sl<ViewerProfileStore>().ownerKey;
        final manager = sl<DownloadManager>();
        final chapters = sl<ChapterDownloader>();
        bool stale() =>
            context.isCancelled ||
            !sl<ViewerProfileStore>().isLoadedForCurrentUser ||
            sl<ViewerProfileStore>().ownerKey != ownerKey ||
            currentProfileId() != profileId;
        Future<void> pauseAll() async {
          await manager.pauseBackgroundDownloads(profileId);
          await chapters.pauseForProfile(profileId);
        }

        try {
          if (stale()) return;
          // Resume this profile's journaled HLS first, then let
          // smart downloads plan/enqueue, then kick the journal
          // again so anything smart just queued starts in-window.
          await manager.recoverBackgroundHlsJobs(
            activeProfileId: profileId,
          );
          if (stale()) {
            await pauseAll();
            return;
          }
          // Gates may have closed during recovery (Wi-Fi lost,
          // incognito, profile switch): do not enqueue into a
          // closed gate.
          if (await sl<IosBackgroundTaskService>().currentHold(
                IosBgTaskKind.processing,
                context: context,
              ) !=
              IosBgHold.none) {
            await pauseAll();
            return;
          }
          // Interrupted chapters (manual + this profile's
          // smart) resume inside the gated window; smart
          // planning is bound to this profile and cancelled
          // with the window — no evict/enqueue after the
          // deadline or under a switched profile (fix2 F4/F5).
          await chapters.resumeInterrupted(smartProfileId: profileId);
          await sl<SmartDownloadService>().runOnce(
            isCancelled: stale,
            expectedProfileId: profileId,
          );
          if (stale()) {
            await pauseAll();
            return;
          }
          await manager.recoverBackgroundHlsJobs(
            activeProfileId: profileId,
          );
          if (stale()) {
            await pauseAll();
            return;
          }
          // Stay in the window until the downloads actually run
          // idle (fix H3) — completing right after enqueue let
          // iOS suspend the process before bytes moved. Gates
          // are re-read while waiting; if they close or the
          // deadline lands, pause HLS + chapters and leave the
          // rest journaled/part-downloaded for the next window
          // (fix2 F2/F4).
          await iosBgWaitForDownloads(
            context: context,
            hasActiveDownloads: () =>
                manager.hasActiveBackgroundDownloads(profileId) ||
                chapters.inFlight.values.any(
                  (c) => c.profileId == null || c.profileId == profileId,
                ),
            currentHold: () async {
              if (stale()) return IosBgHold.identityNotLoaded;
              return sl<IosBackgroundTaskService>().currentHold(
                IosBgTaskKind.processing,
                context: context,
              );
            },
            onHold: pauseAll,
          );
        } finally {
          // Deadline / profile switch / opt-out while a step
          // above was in flight: never leave this profile's
          // downloads running past the window.
          if (context.isCancelled) await pauseAll();
          await manager.clearBackgroundJournalProfile(
            onlyIfProfile: profileId,
          );
        }
      },
    ),
  );
  AppleCompanion.native.setMethodCallHandler(
    sl<IosBackgroundTaskService>().handleNativeCall,
  );
  unawaited(sl<IosBackgroundTaskService>().start());
  void bgContextChanged() {
    // Profile switch / logout / account transition: the schedule
    // follows the new profile's opt-in, never the previous one's,
    // an owed cold-launch pickup retries once identity loads
    // instead of having been discarded before it (fix H1), and
    // a run started under the old identity is cancelled (F5).
    unawaited(sl<IosBackgroundTaskService>().onContextChanged());
  }

  sl<ViewerProfileStore>().contextRevision.addInitListener(bgContextChanged);
  // Fix2 F1 (HIGH): the FIRST boot load deliberately does not
  // bump contextRevision, so listening only there meant the
  // cold-launch pickup never ran in production order
  // (start() before loadForUser, then silence). identityRevision
  // bumps on every landed load, first included; the service
  // compares identity keys so a same-identity reload does not
  // cancel a run in flight. An identity-replacing load bumps
  // BOTH revisions synchronously — onContextChanged coalesces
  // the duplicate instead of disarming/syncing twice (fix3 LOW).
  sl<ViewerProfileStore>().identityRevision.addInitListener(bgContextChanged);
  IncognitoMode.notifier.addInitListener(() {
    // Incognito on cancels the schedule; off re-syncs it under
    // the profile's opt-in. Wakeups must not keep firing into
    // an incognito session.
    unawaited(sl<IosBackgroundTaskService>().syncSchedule());
  });

  // Android background refresh gate (pub.dev background_fetch
  // round; the package itself was rejected as a duplicate
  // scheduler — see background_refresh_gate.dart). The native
  // WorkManager CS worker mirror now decides through the same
  // fail-closed shape as iOS: Kids / incognito / unloaded
  // identity mirror nothing (empty list disarms the worker and
  // clears its titles), NSFW-flagged CS sources mirror only
  // behind the adult toggle, unknown sources never mirror.
  CsNotify.gateProvider = () {
    final nsfw = sl.isRegistered<CloudStreamManager>()
        ? sl<CloudStreamManager>().nsfwSourceIds()
        : const <SourceId>{};
    return BackgroundRefreshGate(
      identityLoaded: sl.isRegistered<ViewerProfileStore>() &&
          sl<ViewerProfileStore>().isLoadedForCurrentUser,
      isKids: !sl.isRegistered<ViewerProfileStore>() ||
          sl<ViewerProfileStore>().activeProfile.isKids,
      incognito: IncognitoMode.on,
      adultSourcesEnabled: sl.isRegistered<PlaybackPrefs>() &&
          sl<PlaybackPrefs>().nsfwSources,
      knownSafeSourceIds: {
        if (sl.isRegistered<CloudStreamManager>())
          for (final provider in sl<CloudStreamManager>().all)
            if (!nsfw.contains(provider.sourceId)) provider.sourceId,
      },
      nsfwSourceIds: nsfw,
    );
  };
  Timer? csMirrorDebounce;
  void resyncCsBackgroundMirror() {
    if (!sl.isRegistered<SubscriptionStore>()) return;
    // Coalesce bursts (CS provider loads notify repeatedly and
    // the gate reads the manager's NSFW set, which rebuilds repo
    // groups): one mirror decision per quiet window is enough,
    // and a hold still lands within seconds, not at the next
    // subscription edit.
    csMirrorDebounce?.cancel();
    csMirrorDebounce = Timer(const Duration(seconds: 2), () {
      if (!sl.isRegistered<SubscriptionStore>()) return;
      unawaited(CsNotify.sync(sl<SubscriptionStore>().all()));
    });
  }

  // A hold must disarm the worker NOW, not at the next
  // subscription edit: profile/account transitions, incognito
  // flips, adult-toggle changes and CS provider loads (the
  // allowlist grows as plugins register) all re-sync. CsNotify
  // dedupes an unchanged mirror, so this stays cheap.
  sl<ViewerProfileStore>().contextRevision.addInitListener(
    resyncCsBackgroundMirror,
  );
  sl<ViewerProfileStore>().identityRevision.addInitListener(
    resyncCsBackgroundMirror,
  );
  IncognitoMode.notifier.addInitListener(resyncCsBackgroundMirror);
  PlaybackPrefs.nsfwSourcesChanges.addInitListener(resyncCsBackgroundMirror);
  if (sl.isRegistered<CloudStreamManager>()) {
    sl<CloudStreamManager>().addInitListener(resyncCsBackgroundMirror);
  }
  // Reconcile whatever a pre-gate sync (or a previous profile)
  // left mirrored native-side.
  resyncCsBackgroundMirror();

  // Chromecast session controller. Wraps the native hutatsu/cast channel.
  // init() is guarded: if the native side is absent (non-Android, test) the
  // controller stays in CastState.unavailable and never throws.
  sl.registerSingleton<CastController>(CastController());
  // The TV plays in its own native player, which has no cast button, so it
  // skips starting Google Cast: that start ran on the main thread and cost
  // about half a second of every TV launch.
  if (!sl<AppMode>().isTv) {
    try {
      await sl<CastController>().init();
    } catch (_) {
      // Native side missing or init failed — state already defaults to unavailable.
    }
  }

  // On-device HTTP proxy that lets the Chromecast play header-locked streams
  // (it injects the request headers the Cast receiver can't send). Lazily
  // started only when a cast hand-off actually happens.
  sl.registerLazySingleton<CastProxyServer>(() => CastProxyServer());

  // Pure-Dart AirPlay/DLNA/Chromecast path (dart_cast) behind the
  // fail-closed DartCastAdapter host seam. Lazy: no discovery provider
  // or socket exists until a gated cast surface actually asks, and the
  // native CastController above stays the working default.
  sl.registerLazySingleton<DartCastAdapter>(() => DartCastAdapter());

  // Plugin Cast planner wired to the dart_cast adapter: declarative
  // target profiles in, gated discovery/session/transport out through
  // the adapter seam. Lazy like the adapter; the native CastController
  // above stays the working default and is not replaced.
  sl.registerLazySingleton<DartCastPluginPlanner>(
    () => DartCastPluginPlanner(adapter: sl<DartCastAdapter>()),
  );

  // Public catalog HTTP cache (dio_cache_interceptor) behind the
  // fail-closed PublicHttpCache host seam. Lazy: no client or store
  // exists until a gated catalog surface asks, and the shared
  // provider Dio above (which injects credentials) never caches.
  sl.registerLazySingleton<PublicHttpCache>(() => PublicHttpCache());

  // Launcher-icon badge count (app_badge_plus) behind the
  // fail-closed AppBadgeService seam. Lazy: no platform channel is
  // touched until a gated surface syncs, and the count reader is
  // the real unseen-notifications total behind the in-app bell
  // (null = store not open yet, which the seam treats as unknown
  // and clears fail-closed rather than guessing).
  sl.registerLazySingleton<AppBadgeService>(
    () => AppBadgeService(
      unseenCount: () =>
          Hive.isBoxOpen(AnnouncementStore.boxName) &&
              sl.isRegistered<AnnouncementStore>()
          ? sl<AnnouncementStore>().unseenCount(
              profileId: sl.isRegistered<ViewerProfileStore>()
                  ? sl<ViewerProfileStore>().dataProfileId.value
                  : null,
            )
          : null,
    ),
  );

  // Home data cubit as a singleton so the splash can warm it (preload the
  // rows for the active source) while the intro animation plays — Home then
  // appears already populated instead of flashing skeletons.
  sl.registerLazySingleton<HomeCubit>(
    () => HomeCubit(
      sl<CatalogueRepository>(),
      connectivityGate: ConnectivityGate.production(),
    ),
  );

  sl<MetadataRepository>().onStreamHomeCached = (kind, rows) {
    if (!sl.isRegistered<HomeCubit>()) return;
    final streamKind = kind == ZKind.movie
        ? StreamKind.movie
        : StreamKind.anime;
    sl<HomeCubit>().rememberStreamKindRows(streamKind, rows);
  };

  // Guarded CloudStream boot step — load the installed .cs3 plugins OFF the
  // splash path (see the note where csManager is registered) so startup is
  // instant and a heavy/misbehaving plugin can't stall it. Scheduled here,
  // after ActiveSourceCubit + HomeCubit exist, so the restore below is safe.
  // Any failure is caught and logged; it must never propagate to the caller.
  Future.microtask(() async {
    try {
      await csManager.loadInstalled();
      // Honor a saved `cs:` active source that wasn't loaded yet at boot
      // (ActiveSourceCubit fell back to a JS source). reapplySaved only swaps
      // when the saved id is now valid — it never resets an already-restored
      // source — so this composes cleanly with the Aniyomi step above.
      if (sl.isRegistered<ActiveSourceCubit>()) {
        final changed = sl<ActiveSourceCubit>().reapplySaved(
          (id) => csManager.get(SourceId(id)) != null,
        );
        if (changed && sl.isRegistered<HomeCubit>()) {
          sl<HomeCubit>().load(); // reload Home for the restored source
        }
      }
    } catch (e, st) {
      ErrorReporting.debug('deferred load failed (non-fatal): $e\n$st', context: 'cloudstream');
    }
  });

  // Firebase F2 Analytics gate. One snapshot function, re-evaluated on
  // every input that can close it: auth, profile context/identity,
  // incognito, and the device-wide opt-out. Guests/unknown identity,
  // Kids, incognito, and opt-out all fail closed; only a loaded
  // signed-in non-Kids profile may open collection. The identity key
  // stays in memory and is never sent to Firebase — it only forces a
  // reset when queued data belongs to a previous identity.
  void syncAnalyticsGate() {
    final auth = sl<AuthCubit>().state;
    final profiles = sl<ViewerProfileStore>();
    unawaited(
      Analytics.sync(
        AnalyticsGate(
          firebaseReady: Analytics.firebaseReady,
          identityLoaded:
              auth.status != AuthStatus.unknown &&
              profiles.isLoadedForCurrentUser,
          signedIn: auth.isLoggedIn && !auth.needsReconnect,
          isKids: !profiles.isLoadedForCurrentUser,
          incognito: IncognitoMode.on,
          optedOut: sl<PlaybackPrefs>().analyticsOptOut,
          identityKey: auth.isLoggedIn
              ? '${auth.user?.id}:${profiles.activeId}'
              : null,
        ),
      ),
    );
  }

  // Firebase F5 App Check monitor gate. Same privacy inputs as the
  // Analytics gate minus the Analytics opt-out (that switch controls
  // Analytics only): attestation starts only for a loaded signed-in
  // non-Kids profile with incognito off, sends no profile/account
  // data, and gates nothing — monitor mode, fail-open. Closing the
  // gate after activation stops token requests/auto-refresh.
  void syncAppCheckGate() {
    final auth = sl<AuthCubit>().state;
    final profiles = sl<ViewerProfileStore>();
    unawaited(
      AppCheckMonitor.sync(
        AppCheckGate(
          firebaseReady: Analytics.firebaseReady,
          identityLoaded:
              auth.status != AuthStatus.unknown &&
              profiles.isLoadedForCurrentUser,
          signedIn: auth.isLoggedIn && !auth.needsReconnect,
          isKids: !profiles.isLoadedForCurrentUser,
          incognito: IncognitoMode.on,
        ),
      ),
    );
  }

  // Firebase F6 Performance gate. Exactly the F2 Analytics inputs,
  // including the same device-wide opt-out switch: collection opens
  // only for a loaded signed-in non-Kids profile with incognito off
  // and no opt-out. Custom traces carry static names only (see
  // performance_monitor.dart); the identity key stays in memory and
  // only discards traces spanning an identity change.
  void syncPerformanceGate() {
    final auth = sl<AuthCubit>().state;
    final profiles = sl<ViewerProfileStore>();
    unawaited(
      PerformanceMonitor.sync(
        PerformanceGate(
          firebaseReady: Analytics.firebaseReady,
          identityLoaded:
              auth.status != AuthStatus.unknown &&
              profiles.isLoadedForCurrentUser,
          signedIn: auth.isLoggedIn && !auth.needsReconnect,
          isKids: !profiles.isLoadedForCurrentUser,
          incognito: IncognitoMode.on,
          optedOut: sl<PlaybackPrefs>().analyticsOptOut,
          identityKey: auth.isLoggedIn
              ? '${auth.user?.id}:${profiles.activeId}'
              : null,
        ),
      ),
    );
  }

  // Log privacy gate. An incognito session drops log bodies fail-closed
  // (static tag only) and clears the pre-switch buffer/file, so titles
  // and queries never reach the log export, the log-intake upload or
  // Crashlytics.
  void syncLogPrivacyGate() {
    AppLogger.instance.setPrivacyMode(
      IncognitoMode.on ? LogPrivacyMode.incognito : LogPrivacyMode.normal,
    );
  }

  void syncFirebaseGates() {
    syncAnalyticsGate();
    syncAppCheckGate();
    syncPerformanceGate();
    syncLogPrivacyGate();
  }

  sl<AuthCubit>().stream.listenInit((_) => syncFirebaseGates());
  sl<ViewerProfileStore>().contextRevision.addInitListener(syncFirebaseGates);
  sl<ViewerProfileStore>().identityRevision.addInitListener(syncFirebaseGates);
  IncognitoMode.notifier.addInitListener(syncFirebaseGates);
  // The opt-out switch controls Analytics and Performance (F6).
  PlaybackPrefs.analyticsOptOutChanges.addInitListener(syncFirebaseGates);
  // Detail funnel: the Crashlytics opt-out reader is re-read at
  // record time and again inside the queued Analytics operation,
  // and flipping the switch invalidates funnel events still queued,
  // so a flip stops new and queued funnel events alike (the
  // breadcrumb is synchronous and never queues). This does not
  // touch the CrashReports (F1) gate itself. Unwired fails closed.
  // AY68 satu sumber: sakelar Settings menulis CrashlyticsOptOut,
  // reader funnel wajib sumber yang sama (disclosure = perilaku).
  DetailFunnel.crashOptedOutReader =
      () => CrashlyticsOptOut.optedOut;
  CrashlyticsOptOut.notifier.addInitListener(
    DetailFunnel.crashOptOutChanged,
  );
  Analytics.onResumeSync = syncFirebaseGates;
  syncFirebaseGates();

  // Ekstensi Terkelola: tepat satu panggilan adapter
  // registrasi fetcher produksi (rantai origin publik
  // R2 -> cache terakhir bagus -> index bawaan)
  // menjadi seam katalog + penjadwal boot fetch.
  // Sinkron dan non-blocking: registrasi nol fetch,
  // percobaan pertama lewat timer jeda awal di
  // belakang gerbang Kids/incognito/identitas
  // fail-closed, jadi init dan splash
  // Retry/Lanjutkan tidak ditunda dan tidak ada
  // timeout auto-Continue baru. Idempoten: holder/
  // seam yang sudah terdaftar lebih dulu tidak
  // ditimpa diam-diam. Deploy index R2 belum diklaim
  // live; origin gagal = status gagal/retry atau
  // katalog cache/bawaan offline jujur. Kegagalan
  // penjadwal tidak pernah menjatuhkan init.
  try {
    registerManagedExtensionsProductionFetcher();
  } catch (_) {}
}
