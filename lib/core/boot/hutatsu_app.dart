import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show ValueListenable, ValueNotifier;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'package:hutatsu/core/analytics/analytics.dart';
import 'package:hutatsu/core/performance/performance_monitor.dart';
import 'package:hutatsu/core/app_config.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/boot/app_lifecycle_controller.dart';
import 'package:hutatsu/core/boot/app_listeners_controller.dart';
import 'package:hutatsu/core/boot/app_sync_controller.dart';
import 'package:hutatsu/core/boot/auth_boot.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/di/managed_extensions_boot_di.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/background/ios_background_tasks.dart';
import 'package:hutatsu/core/download/chapter_downloader.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/accessibility/accessibility_prefs.dart';
import 'package:hutatsu/features/auth/auth_connection_screen.dart';
import 'package:hutatsu/core/platform/apple_tv.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/ui/route_observer.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/security/secure_screen.dart';
import 'package:hutatsu/core/ui/poster_card.dart';
import 'package:hutatsu/core/playback/history_merge.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/locale/locale_controller.dart';
import 'package:hutatsu/core/zmode/match_store.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/app_theme.dart';
import 'package:hutatsu/core/tv/tv_keyboard_bridge.dart';
import 'package:hutatsu/core/tv/tv_route_pop_guard.dart';
import 'package:hutatsu/core/tv/tv_viewport.dart';
import 'package:hutatsu/features/player/in_app_mini_player.dart';
import 'package:hutatsu/features/player/native_player_freeze.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/core/network/network_banner.dart';
import 'package:hutatsu/core/ui/mode_indicator.dart';
import 'package:hutatsu/core/network/network_status.dart';
import 'package:hutatsu/core/ui/global_messenger.dart';
import 'package:hutatsu/core/theme/theme_repaint_observer.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';
import 'package:hutatsu/features/onboarding/boot_error_screen.dart';
import 'package:hutatsu/features/onboarding/onboarding_screen.dart';
import 'package:hutatsu/features/profiles/profile_launch_gate.dart';
import 'package:hutatsu/features/shell/root_shell.dart';
import 'package:hutatsu/features/watch_together/ui/party_bar.dart';
import 'package:hutatsu/features/companion/companion_catalogue.dart';
import 'package:hutatsu/features/sources/hutatsu_plugin_boot_registration.dart';
import 'package:hutatsu/features/sources/hutatsu_plugin_index_hub_wiring.dart';
import 'package:hutatsu/features/companion/remote_session.dart';
import 'package:hutatsu/features/transfer/transfer_store.dart';
import 'package:hutatsu/features/watch_together/watch_together_controller.dart';
import 'package:hutatsu/core/widget/continue_widget_service.dart';
import 'package:hutatsu/core/widget/next_episode_widget_service.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/logging/observability.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Boots the app: runs [initDependencies] behind a splash, then builds the
/// real app with the global cubits provided ABOVE the [MaterialApp]'s Navigator
/// so pushed routes (login, profile, …) can read them. Providing them below the
/// Navigator would scope them out of any `Navigator.push`ed route.
///
/// Listeners, lifecycle handling and cloud sync live in the controllers in
/// `app_listeners_controller.dart`, `app_lifecycle_controller.dart` and
/// `app_sync_controller.dart`; this widget only owns boot orchestration and
/// the UI itself.
class HutatsuApp extends StatefulWidget {
  const HutatsuApp({super.key, this.bootOffline = false});

  /// True when the pre-runApp probe found no connectivity: boot stays
  /// local-only instead of burning serial network timeouts on the splash.
  final bool bootOffline;

  @override
  State<HutatsuApp> createState() => _HutatsuAppState();
}

class _HutatsuAppState extends State<HutatsuApp> {
  /// Startup, with a watchdog. NOT `late final` — Try again reassigns it.
  late Future<void> _boot = _startBoot();
  bool _bootReady = false;

  /// True once [initDependencies] finishes — cubits exist for the shell route.
  bool _depsReady = false;

  /// True once [Navigator.pushReplacement] has swapped splash → shell (non-tvOS).
  bool _shellRoutePushed = false;

  /// Drives the already-mounted tvOS initial route directly. Rebuilding
  /// MaterialApp does not update that route on physical Apple TV.
  /// Rebuilds live routes when the theme's mutable colours change.
  final ThemeRepaintObserver _themeRepaint = ThemeRepaintObserver();
  final SecureScreenObserver _secureScreen = SecureScreenObserver();

  final ValueNotifier<bool> _tvShellGate = ValueNotifier<bool>(false);
  bool _bootFailed = false;
  Object? _bootError;
  StackTrace? _bootStack;

  /// R4: bumped on every Try again. A watchdog timeout does not cancel
  /// the old _run(), so a stale run must not touch state, Home, or the
  /// shell after a newer run has taken over.
  int _bootGeneration = 0;

  /// R4: Try again re-entry guard -- double taps must not run two
  /// resets / two boots concurrently.
  bool _retryingBoot = false;

  /// Cloud sync + subscription work (see `app_sync_controller.dart`).
  late final HutatsuAppSyncController _sync;

  /// App-lifecycle handling, registered as the WidgetsBindingObserver.
  late final HutatsuAppLifecycleController _lifecycle;

  /// Preference / network listeners (see `app_listeners_controller.dart`).
  late final HutatsuAppListenersController _listeners;

  Future<void> _startBoot() =>
      _run(_bootGeneration).timeout(const Duration(seconds: 45));

  void _watchBoot(Future<void> boot) {
    boot
        .then((_) {
          // R4: a stale run finishing late must not mark the new boot
          // ready or push the shell under it.
          if (!mounted || !identical(boot, _boot)) return;
          setState(() => _bootReady = true);
          if (authConnectionPhase.value == AuthConnectionPhase.preparing) {
            authConnectionPhase.value = authConnectionVerified
                ? AuthConnectionPhase.ready
                : AuthConnectionPhase.failed;
          }
          if (isAppleTv) {
            // Never mount RootShell during pushReplacement on tvOS — building the
            // full shell synchronously wedged the isolate for seconds while the
            // splash frame stayed composited. Load provider JS first, then reveal
            // the already-mounted [_TvBootGate].
            WidgetsBinding.instance.addPostFrameCallback((_) {
              unawaited(_finishTvProviderBoot());
            });
          } else {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _pushShellRouteIfNeeded();
              if (sl.isRegistered<AppMode>() && sl<AppMode>().isTv) {
                unawaited(_finishTvProviderBoot());
              }
            });
          }
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              unawaited(
                _sync.syncBootCloud(
                  bootOffline: widget.bootOffline,
                  isAlive: () => mounted,
                ),
              );
            }
          });
          if (!_handledLaunchTaps) {
            _handledLaunchTaps = true;
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => NotificationService.instance.handleLaunch(),
            );
          }
        })
        .catchError((Object e, StackTrace st) {
          if (!mounted || !identical(boot, _boot)) return;
          // Logged once here, not on every rebuild of the error screen.
          ErrorReporting.logError(e, st);
          if (authConnectionPhase.value == AuthConnectionPhase.preparing) {
            authConnectionPhase.value = AuthConnectionPhase.failed;
          }
          setState(() {
            _bootFailed = true;
            _bootError = e;
            _bootStack = st;
          });
        });
  }

  /// tvOS-only second boot phase: provider eval, then reveal the shell.
  Future<void> _finishTvProviderBoot() async {
    await runDeferredAppleTvBootTasks();
    if (!mounted || !_bootReady || _bootFailed || !_depsReady) {
      ErrorReporting.debug(
        '[boot] TV provider boot skipped · mounted=$mounted '
        'boot=$_bootReady deps=$_depsReady failed=$_bootFailed',
      );
      return;
    }
    if (isAppleTv) {
      _tvShellGate.value = true;
      setState(() {});
    }
  }

  /// Re-runs startup after a failure. GetIt must be cleared first — every
  /// registerSingleton in initDependencies throws if the type is already
  /// registered, so a bare retry over a partly-built container would fail for
  /// a second, misleading reason.
  Future<void> _retryBoot() async {
    if (_retryingBoot) return;
    _retryingBoot = true;
    // Invalidate the previous run before resetting under it.
    _bootGeneration++;
    try {
      await sl.reset();
    } catch (_) {
      /* nothing registered yet — fine */
    }
    if (!mounted) {
      _retryingBoot = false;
      return;
    }
    if (!isAppleTv) {
      rootNavigatorKey.currentState?.pushReplacement(
        MaterialPageRoute<void>(builder: (_) => const SplashScreen()),
      );
    }
    setState(() {
      _bootReady = false;
      _depsReady = false;
      _shellRoutePushed = false;
      _bootFailed = false;
      _bootError = null;
      _bootStack = null;
      _handledLaunchTaps = false;
      _boot = _startBoot();
    });
    _tvShellGate.value = false;
    _watchBoot(_boot);
    _retryingBoot = false;
  }

  bool? _onboardedOverride; // set true once onboarding finishes this session
  bool _handledLaunchTaps = false; // route a notification-tap launch once

  @override
  void initState() {
    super.initState();
    _sync = HutatsuAppSyncController();
    _lifecycle = HutatsuAppLifecycleController(sync: _sync);
    _listeners = HutatsuAppListenersController(
      onRebuild: () {
        if (mounted) setState(() {});
      },
    );
    WidgetsBinding.instance.addObserver(_lifecycle);
    _listeners.attach();
    unawaited(NetworkStatus.refresh());
    _watchBoot(_boot);
  }

  @override
  void dispose() {
    _listeners.detach();
    // Ronde 5: the repaint observer registered its own
    // ThemeController.revision listener; release it with the rest.
    _themeRepaint.dispose();
    stopManagedExtensionsBootFetch();
    _lifecycle.dispose();
    WidgetsBinding.instance.removeObserver(_lifecycle);
    _tvShellGate.dispose();
    super.dispose();
  }

  /// Init deps, then (for returning users) kick off the Home fetch so its rows
  /// stream in WHILE the splash plays — Home appears already populated. Holds
  /// the splash for a minimum so the intro animation reads even on fast boots.
  Future<void> _run(int generation) async {
    bool stale() => generation != _bootGeneration;
    final start = DateTime.now();
    // Boot-gate offline hint expires after a couple of minutes: the launch
    // lock check happens seconds after boot, while later checks (profile
    // switches) are user-initiated and should see remote lock changes.
    final offlineUntil = start.add(const Duration(minutes: 2));
    await initDependencies(
      isOffline: () =>
          widget.bootOffline && DateTime.now().isBefore(offlineUntil),
    );
    // R4: Try again superseded this run while deps were building; the
    // new run owns the container and the UI from here.
    if (stale()) return;
    // A transfer commit interrupted by a crash leaves a journal
    // entry; roll it back now that Hive is ready, before the shell
    // or profile load reads the half-written state. Bounded and
    // guarded: recovery must never trap boot. A timeout here does
    // not orphan the run: recoverPending shares one in-flight
    // future, and the transfer screen/commit join that same run
    // before touching the store.
    try {
      await TransferHiveStore()
          .recoverPending()
          .timeout(const Duration(seconds: 5));
    } catch (_) {
      // Recovery is best-effort at boot; the transfer screen retries
      // it and commit still fails loudly if the journal is unusable.
    }
    // Phone remote wiring. The TV side answers phone requests and brings back
    // its saved Wi-Fi/Bluetooth receiver; the phone side starts its session
    // poller so the remote reconnects to the last TV on its own.
    // R3: phone-remote wiring is non-critical -- its failure must not
    // fail a boot whose shell can already show.
    try {
      CompanionCatalogue.bind();
      if (Platform.isAndroid || Platform.isIOS) {
        if (sl<AppMode>().isTv) {
          unawaited(
            CompanionCatalogue.channel
                .invokeMethod<void>('restoreReceiver')
                .catchError((Object e, StackTrace st) {
              ErrorReporting.logError(e, st);
            }),
          );
          // Serves the phone keyboard for TV text boxes (TV builds only).
          TvKeyboardBridge.instance.start();
        } else {
          unawaited(
            RemoteSession.instance.start().catchError((
              Object e,
              StackTrace st,
            ) {
              ErrorReporting.logError(e, st);
            }),
          );
        }
      }
    } catch (e, st) {
      ErrorReporting.logError(e, st);
    }
    if (mounted) {
      setState(() => _depsReady = true);
      if (_bootReady) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _pushShellRouteIfNeeded();
        });
      }
    }
    // Show the real build version in Settings/About instead of a stale literal.
    try {
      final info = await PackageInfo.fromPlatform().timeout(
        const Duration(seconds: 3),
      );
      kAppVersion = info.version;
      kAppBuild = info.buildNumber;
      ErrorReporting.info(
        '===== session started · v${info.version} (build ${info.buildNumber}) =====',
      );
    } catch (_) {}
    // Restore cached identity and profiles before mounting the profile/PIN gate.
    // Remote profile and library requests run after the splash is dismissed.
    try {
      await sl<AuthCubit>().restore().timeout(const Duration(seconds: 5));
    } catch (_) {}
    // R3: profile load falls back internally on throw, but a Hive hang
    // would eat the whole watchdog. Bound it; the shell can show with
    // the fallback profile and the identity loads catch up after.
    try {
      await sl<ViewerProfileStore>()
          .loadForUser(
            displayName: sl<AuthCubit>().state.displayName,
            attemptRemote: false,
          )
          .timeout(const Duration(seconds: 10));
    } catch (e, st) {
      ErrorReporting.logError(e, st);
    }
    if (stale()) return;
    // Managed-extension index boot fetch init: consumes the production
    // fetch chain handed to the app (if any) into the catalog seam +
    // background scheduler, only now that the profile is loaded, and
    // purely as a background timer — boot never waits for the fetch,
    // the splash Retry/Continue gate is unchanged, and the first UI is
    // not delayed (first attempt after a short delay).
    // Kids/incognito/unloaded identity fetch nothing. Until the
    // production fetch chain is registered this is an honest no-op
    // and the catalog stays "not published"; registering it later
    // still starts the background refresh. Guarded so a scheduler
    // failure can never trap boot.
    try {
      initManagedExtensionsBootFetchAdapter();
    } catch (_) {}
    // Managed-extension community byte fetcher: register the
    // production fetcher into the shared hub synchronously.
    // Registration touches no network or disk and never
    // throws, so boot and the splash Retry/Continue choice
    // are unchanged and no auto-Continue timeout is added;
    // package bytes are fetched only after the user explicit
    // install tap plus unverified-label confirmation, behind
    // the fail-closed Kids/incognito/unloaded-identity gate,
    // and community extensions are never installed
    // automatically at boot.
    try {
      registerHutatsuPluginProductionFetcherAtBoot(
        hutatsuPluginIndexHub(),
      );
      // Community catalog sources per ecosystem,
      // first-wins; registration touches no network/disk
      // and loading a catalog never installs anything.
      registerHutatsuPluginProductionCatalogAtBoot(
        hutatsuPluginIndexHub(),
      );
    } catch (_) {
      // Registration failure leaves community install
      // honestly not connected; boot must never trap.
    }
    // iOS foreground recovery (ronde 74 fix2 F3): HLS journal
    // + interrupted manual chapters resume only now that the
    // actual identity is loaded, restricted to this profile —
    // and only on a FOREGROUND launch. A BGTask cold launch
    // (lifecycle not resumed) must not revive downloads
    // outside the gated BGProcessingTask window / opt-in;
    // its pickup is released by identityRevision instead.
    if (iosBackgroundTasksSupported &&
        WidgetsBinding.instance.lifecycleState ==
            AppLifecycleState.resumed &&
        !IncognitoMode.on &&
        !sl<ViewerProfileStore>().activeProfile.isKids) {
      if (sl.isRegistered<DownloadManager>()) {
        unawaited(
          sl<DownloadManager>().recoverBackgroundHlsJobs(
            activeProfileId: sl<ViewerProfileStore>().dataProfileId,
          ),
        );
      }
      if (sl.isRegistered<ChapterDownloader>()) {
        unawaited(sl<ChapterDownloader>().resumeInterrupted());
      }
    }
    // Gated boot resume of torrent downloads, only now that
    // the actual profile is loaded: only downloads persisted
    // as active/profilePaused under THIS profile run again,
    // and only if this profile consented to P2P. Triggering
    // it from initDependencies read the identity as the
    // default profile before the load, reviving the default
    // profile's downloads under a stored kids/guest profile
    // (ronde 58 re-review ke-2 HIGH 1).
    if (sl.isRegistered<DownloadManager>()) {
      final auth = sl<AuthCubit>();
      // Restore may have timed out above: the owner is not
      // known yet, so the loaded local identity may still be
      // replaced by the account's stored profile. Defer the
      // resume until auth resolves; the identity-changing load
      // that follows parks/resumes under the actual profile
      // via contextRevision, and the consent sentinel blocks
      // any resume that races ahead of that load.
      runWhenAuthKnown(
        current: auth.state,
        stream: auth.stream,
        action: () => sl<DownloadManager>().resumePersistedTorrents(),
      );
    }
    // Rows saved under a source before the browse screen started resolving
    // titles to the catalogue: move them onto the show they belong to.
    // Online startup does this after cloud sync so imported rows are covered.
    if ((widget.bootOffline || !sl<AuthCubit>().state.isLoggedIn) &&
        sl.isRegistered<MatchStore>()) {
      unawaited(
        HistoryCanonicalMerge.runOnce(
          history: sl<WatchHistory>(),
          resume: sl<ResumeStore>(),
          matches: sl<MatchStore>(),
        ),
      );
    }
    if (isOnboarded()) {
      // tvOS: Home fetch waits until provider JS is loaded (deferred boot task).
      // R3: a synchronous Home load throw must not fail boot; Home has
      // its own error/empty states once the shell shows.
      try {
        if (!isAppleTv) sl<HomeCubit>().load();
      } catch (e, st) {
        ErrorReporting.logError(e, st);
      }
      // CloudStream-style "new episode" check: once the app is up, re-fetch
      // each subscribed show's episodes (JS or CS) and notify on any increase.
      // Fire-and-forget + delayed so it doesn't compete with the splash/home.
      Future.delayed(const Duration(seconds: 6), () async {
        try {
          await NotificationService.instance.init();
          // Mirror CS subs to native + (re)schedule the background worker, then
          // run the launch/resume sweep: JS sources here, CS via native worker.
          await _sync.checkSubscriptions(syncCloudStream: true);
        } catch (_) {}
      });
    }
    // FCM broadcasts (F4) are gate-owned by PushService in the
    // injector: permission + topic subscription happen only
    // for a loaded, signed-in, non-Kids, non-incognito,
    // non-opted-out profile, re-evaluated on every gate input.
    // Nothing starts here, so launch is never delayed by push.
    // R3: home-widget init is non-critical and its async errors must
    // not surface as fatal zone errors.
    try {
      if (sl.isRegistered<ContinueWidgetService>()) {
        unawaited(
          sl<ContinueWidgetService>().init().catchError((
            Object e,
            StackTrace st,
          ) {
            ErrorReporting.logError(e, st);
          }),
        );
      }
      if (sl.isRegistered<NextEpisodeWidgetService>()) {
        unawaited(
          sl<NextEpisodeWidgetService>().init().catchError((
            Object e,
            StackTrace st,
          ) {
            ErrorReporting.logError(e, st);
          }),
        );
      }
    } catch (e, st) {
      ErrorReporting.logError(e, st);
    }
    final elapsed = DateTime.now().difference(start);
    // The intro animation is 1600ms, so anything past that is just dead
    // waiting. Give it a hair over (1700) so the logo lands, then go — used
    // to be 2000ms, which sat there doing nothing for ~400ms.
    const minSplash = Duration(milliseconds: 1700);
    if (elapsed < minSplash) await Future.delayed(minSplash - elapsed);
  }

  Widget _buildShellHome() {
    final onboarded = _onboardedOverride ?? isOnboarded();
    return onboarded
        ? ProfileLaunchGate(child: RootShell())
        : OnboardingScreen(
            onDone: () {
              setState(() => _onboardedOverride = true);
              if (isAppleTv) {
                // The Navigator retains its initial _TvBootGate route. Its
                // boolean is already true, so parent setState alone cannot
                // replace the Onboarding child; notify the mounted gate again.
                _tvShellGate
                  ..value = false
                  ..value = true;
              } else {
                rootNavigatorKey.currentState?.pushReplacement(
                  MaterialPageRoute<void>(
                    builder: (_) => ProfileLaunchGate(child: RootShell()),
                  ),
                );
              }
            },
          );
  }

  /// Swaps the splash route for the real shell (phone / Android TV only).
  void _pushShellRouteIfNeeded() {
    if (isAppleTv) return;
    if (_shellRoutePushed || !_bootReady || _bootFailed || !_depsReady) return;
    final nav = rootNavigatorKey.currentState;
    if (nav == null) return;
    nav.pushReplacement(
      PageRouteBuilder<void>(
        pageBuilder: (_, _, _) => _buildShellHome(),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
    );
    _shellRoutePushed = true;
    if (sl.isRegistered<AppMode>() && !sl<AppMode>().isTv) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !sl.isRegistered<ProviderRegistry>()) return;
        final registry = sl<ProviderRegistry>();
        final selected = sl<ActiveSourceCubit>().state;
        final repo = sl<SourceRepository>();
        final readyAtStart = repo.hasSource(SourceId(selected));
        unawaited(() async {
          try {
            await registry.loadAll(
              preferredSourceId: SourceId(selected),
              perEntryTimeout: const Duration(seconds: 6),
            );
          } catch (error, stack) {
            ErrorReporting.logError(error, stack);
          }
          // Screens opened during the warm-up saw a short source list; give
          // them the full one. Home only reloads if its source wasn't ready.
          if (!mounted) return;
          sl<ActiveSourceCubit>().reapplySaved(((EntityId v) => (repo.hasSource)(SourceId(v))));
          if (!readyAtStart && repo.hasSource(SourceId(sl<ActiveSourceCubit>().state))) {
            sl<HomeCubit>().load();
          }
        }());
      });
    }
    // The shell is up, so a link held since boot can finally navigate without
    // the pushReplacement above throwing its route away.
    markAppShellReady();
    if (mounted) setState(() {});
  }

  Widget _buildHome() {
    if (_bootFailed) {
      // No logging in build: _watchBoot already logged this failure
      // once; logging here duplicated it on every rebuild.
      return BootErrorScreen(
        details: '$_bootError\n\n${_bootStack ?? ''}'.trim(),
        onRetry: _retryBoot,
      );
    }
    if (isAppleTv) {
      // Keep ONE widget as [MaterialApp.home] for the app lifetime — changing
      // `home` from SplashScreen to RootShell does not replace the Navigator's
      // initial route on tvOS (logs show "shell visible" while splash stays up).
      return _TvBootGate(
        showShell: _tvShellGate,
        shellBuilder: _buildShellHome,
      );
    }
    return const SplashScreen();
  }

  Widget _buildMaterialApp({required bool shellFeatures}) {
    return LiquidGlassWidgets.wrap(
      child: MaterialApp(
        title: kAppName,
        theme: buildAppTheme(locale: LocaleController.locale),
        debugShowCheckedModeBanner: false,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: LocaleController.locale,
        localeResolutionCallback: (locale, supported) =>
            resolveAppLocale(locale, supported),
        scaffoldMessengerKey: shellFeatures ? rootMessengerKey : null,
        navigatorKey: rootNavigatorKey,
        navigatorObservers: [
          _themeRepaint,
          _secureScreen,
          if (shellFeatures) ...[
            Analytics.observer,
            PerformanceMonitor.observer,
            RouteBreadcrumbObserver(),
            appRouteObserver,
            TvRoutePopGuardObserver(),
          ],
        ],
        home: _buildHome(),
        onGenerateRoute: AppRoutes.onGenerateRoute,
        onUnknownRoute: AppRoutes.onUnknownRoute,
        builder: (builderContext, child) {
          final content = shellFeatures
              ? Stack(
                  children: [
                    ?child,
                    const Positioned(
                      top: 0,
                      left: 0,
                      right: 0,
                      child: NetworkBanner(),
                    ),
                    // UX19: persistent Kids/incognito/offline chips in
                    // the top corner of every screen. Never takes taps
                    // or D-pad focus; mode labels only.
                    const PositionedDirectional(
                      top: 0,
                      end: 0,
                      child: SafeArea(
                        child: Padding(
                          padding: EdgeInsetsDirectional.only(top: 8, end: 8),
                          child: ModeIndicator(),
                        ),
                      ),
                    ),
                    // TV only: "On your phone · <title>" banner while a paired
                    // phone is browsing a title. Never takes taps or focus.
                    if (sl.isRegistered<AppMode>() && sl<AppMode>().isTv)
                      Positioned(
                        bottom: 24,
                        left: 48,
                        right: 48,
                        child: IgnorePointer(
                          child: ValueListenableBuilder<String>(
                            valueListenable: CompanionCatalogue.browsing,
                            builder: (context, title, _) => title.isEmpty
                                ? const SizedBox.shrink()
                                : Center(
                                    child: Material(
                                      color: AppColors.surface,
                                      borderRadius: BorderRadius.circular(18),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 20,
                                          vertical: 12,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.phonelink_rounded,
                                              size: 20,
                                            ),
                                            const SizedBox(width: 12),
                                            Flexible(
                                              child: Text(
                                                'On your phone · $title',
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    if (WatchTogetherController.isEnabled)
                      const Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: SafeArea(
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: PartyBar(),
                          ),
                        ),
                      ),
                  ],
                )
              : (child ?? const SizedBox.shrink());
          final isTv = sl.isRegistered<AppMode>() && sl<AppMode>().isTv;
          // UX18 accessibility: the confirmed font scale multiplies
          // the system scaler (total clamped so 200% system text
          // stays usable), high contrast and reduced motion OR with
          // the system flags — the app never weakens a system
          // accessibility setting, it only adds to it.
          final mq = MediaQuery.of(builderContext);
          return MediaQuery(
            data: mq.copyWith(
              textScaler: TextScaler.linear(
                (mq.textScaler.scale(1) * AccessibilityPrefs.fontScale)
                    .clamp(0.8, 2.0),
              ),
              highContrast: AccessibilityPrefs.highContrast || mq.highContrast,
              disableAnimations:
                  AccessibilityPrefs.reduceMotion || mq.disableAnimations,
            ),
            child: PosterCardScope(
            child: AuthConnectionOverlay(
              phase: authConnectionPhase,
              child: isTv
                  ? TvViewport(child: content)
                  : (Platform.isAndroid || Platform.isIOS) && shellFeatures
                  ? InAppMiniPlayerHost(
                      dockedPlayer: dockedPlayer,
                      child: NativePlayerFreeze(child: content),
                    )
                  : content,
            ),
            ),
          );
        },
      ),
      brightnessResolver: Theme.maybeBrightnessOf,
    );
  }

  @override
  Widget build(BuildContext context) {
    final shellFeatures = isAppleTv
        ? (_tvShellGate.value && _depsReady && !_bootFailed)
        : (_shellRoutePushed && !_bootFailed);
    final app = _buildMaterialApp(shellFeatures: shellFeatures);

    if (!_depsReady) return app;

    return MultiBlocProvider(
      providers: [
        BlocProvider<ActiveSourceCubit>.value(value: sl<ActiveSourceCubit>()),
        BlocProvider<AuthCubit>.value(value: sl<AuthCubit>()),
      ],
      child: BlocListener<AuthCubit, AuthState>(
        // Status change OR user-id change: an authenticated ->
        // authenticated account switch (cached restore A then
        // validated session B, TV adoptCurrentSession, login
        // over an old session) must load the new account's
        // profile and park the old account's torrents exactly
        // like a login/logout does (re-review ke-3 HIGH 1).
        listenWhen: authIdentityChanged,
        listener: (context, state) {
          unawaited(_sync.onAuthChange(state));
        },
        child: app,
      ),
    );
  }
}

/// tvOS boot gate: always the [MaterialApp.home] route so toggling [showShell]
/// swaps children in-place instead of changing `home` (which does not replace
/// the Navigator's initial route after first paint on physical Apple TV).
class _TvBootGate extends StatelessWidget {
  const _TvBootGate({required this.showShell, required this.shellBuilder});

  final ValueListenable<bool> showShell;
  final Widget Function() shellBuilder;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: showShell,
      builder: (_, visible, _) {
        if (visible) return RepaintBoundary(child: shellBuilder());
        return const SplashScreen();
      },
    );
  }
}
