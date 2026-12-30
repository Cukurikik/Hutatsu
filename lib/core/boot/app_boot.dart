import 'dart:async';
import 'dart:convert';
import 'dart:io' show File, Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import 'package:hutatsu/core/analytics/analytics.dart';
import 'package:hutatsu/core/cache/image_decode_budget.dart';
import 'package:hutatsu/core/app_check/app_check_monitor.dart';
import 'package:hutatsu/core/performance/performance_monitor.dart';
import 'package:hutatsu/core/remote_config/remote_config_service.dart';
import 'package:hutatsu/core/boot/auth_boot.dart';
import 'package:hutatsu/core/boot/boot_progress.dart';
import 'package:hutatsu/core/boot/boot_gate.dart';
import 'package:hutatsu/core/boot/boot_splash_screen.dart';
import 'package:hutatsu/core/boot/hutatsu_app.dart';
import 'package:hutatsu/core/boot_network.dart';
import 'package:hutatsu/core/ui/splash_style.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/supabase/auth_route.dart';
import 'package:hutatsu/features/auth/auth_connection_screen.dart';
import 'package:hutatsu/core/logging/crash_reports.dart';
import 'package:hutatsu/core/notify/push_service.dart';
import 'package:hutatsu/core/notify/onesignal_service.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';
import 'package:hutatsu/core/logging/observability.dart';
import 'package:hutatsu/core/platform/apple_tv.dart';
import 'package:hutatsu/core/platform/android_mpv.dart';
import 'package:hutatsu/core/platform/trusted_certificates.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Image cache budget in MB: about 2% of the phone's RAM, kept between 80 and
/// 200. Android only (reads /proc/meminfo); anywhere else it is the old 80.
int _imageCacheBudgetMb() {
  if (!Platform.isAndroid) return 80;
  try {
    final line = File(
      '/proc/meminfo',
    ).readAsLinesSync().firstWhere((l) => l.startsWith('MemTotal:'));
    final kb = int.parse(RegExp(r'\d+').firstMatch(line)!.group(0)!);
    return imageCacheBudgetMbForRamMb((kb / 1024).round());
  } catch (_) {
    return 80;
  }
}

/// Firebase Analytics + Crashlytics. Guarded so a build without
/// google-services.json (or a device without Play Services) still boots —
/// analytics just stays off. Returns false when init failed, so the boot
/// splash can offer a retry instead of silently proceeding.
Future<bool> _initFirebase() async {
  // A Retry after a timed-out first attempt whose native init landed
  // late must not call initializeApp again (duplicate-app): reuse the
  // app that is already up and just re-apply the ready gates below.
  final init = Firebase.apps.isNotEmpty
      ? Future<FirebaseApp>.value(Firebase.app())
      : Firebase.initializeApp();
  try {
    await init.timeout(const Duration(seconds: 8));
  } catch (e, st) {
    // A timeout does not cancel native initialization. If it lands
    // late, the gates must still be applied (reset first) instead of
    // leaving an orphan SDK collecting under persisted state.
    unawaited(
      init.then(
        (_) async {
          await Analytics.markFirebaseReady();
          await AppCheckMonitor.markFirebaseReady();
          await PerformanceMonitor.markFirebaseReady();
          remoteConfigFirebaseReady.value = true;
          crashlyticsFirebaseReady.value = true;
          pushFirebaseReady.value = true;
        },
        onError: (Object _) async {
          await Analytics.markFirebaseUnavailable();
          await AppCheckMonitor.markFirebaseUnavailable();
          await PerformanceMonitor.markFirebaseUnavailable();
          remoteConfigFirebaseReady.value = false;
          crashlyticsFirebaseReady.value = false;
          pushFirebaseReady.value = false;
        },
      ),
    );
    await Analytics.markFirebaseUnavailable()
        .timeout(const Duration(seconds: 3), onTimeout: () {});
    await AppCheckMonitor.markFirebaseUnavailable()
        .timeout(const Duration(seconds: 3), onTimeout: () {});
    await PerformanceMonitor.markFirebaseUnavailable()
        .timeout(const Duration(seconds: 3), onTimeout: () {});
    remoteConfigFirebaseReady.value = false;
    crashlyticsFirebaseReady.value = false;
    pushFirebaseReady.value = false;
    ErrorReporting.logError(e, st);
    return false;
  }
  // F2: Firebase being ready does NOT open Analytics. Native config
  // starts collection disabled; this re-applies the current gate
  // (closed until identity/Kids/incognito/opt-out are known) and
  // clears any queue left by a pre-F2 build before collection can
  // ever open. Bounded so a hung platform channel cannot hang boot;
  // the queued gate operation still completes in order.
  await Analytics.markFirebaseReady()
      .timeout(const Duration(seconds: 3), onTimeout: () {});
  // F5: App Check monitor re-applies its gate with Firebase ready;
  // activation still waits for a loaded signed-in non-Kids profile
  // with incognito off (injector sync), and never gates boot.
  await AppCheckMonitor.markFirebaseReady()
      .timeout(const Duration(seconds: 3), onTimeout: () {});
  // F6: Performance re-applies its gate with Firebase ready; a closed
  // gate issues the one protective disable (persisted collection
  // from a force-stopped session), an open gate still waits for a
  // loaded signed-in non-Kids profile with incognito off and no
  // opt-out (injector sync). Never gates boot.
  await PerformanceMonitor.markFirebaseReady()
      .timeout(const Duration(seconds: 3), onTimeout: () {});
  // Remote Config may only fetch once Firebase is really up;
  // until this flips its gate stays closed on local defaults.
  remoteConfigFirebaseReady.value = true;
  // Crashlytics (F1) is NOT enabled here: native collection
  // defaults off and the gate service enables it only for a
  // loaded, signed-in, non-Kids, non-incognito, non-opted-out
  // profile. This flag only says the SDK may be touched.
  crashlyticsFirebaseReady.value = true;
  // Push (F4) likewise is NOT started here: native auto-init
  // defaults off and the gate service asks permission and
  // subscribes only for a loaded, signed-in, non-Kids,
  // non-incognito, non-opted-out profile. This flag only
  // says the SDK may be touched.
  pushFirebaseReady.value = true;
  return true;
}

/// media_kit (libmpv) has no tvOS libs — Apple TV plays via AVPlayer instead.
/// Calling ensureInitialized here prints + throws and used to derail boot.
/// On old Android 8 / Fire TV the native libs can also fail to load; guard
/// those so the UI still comes up (playback may be unavailable there).
/// Chains off [appleTvFuture] so it can start the moment Apple TV detection
/// lands, while the group still waits for both.
Future<bool> _initMediaKit(Future<bool> appleTvFuture) async {
  // Degraded, never gated: a libmpv failure must not stop boot on a
  // Retry/Continue tap (owner HP 29 Dec, splash stuck at 67%). The UI
  // comes up, mediaKitAvailable=false, playback surfaces say so.
  try {
    if (await appleTvFuture) return true;
    final library = Platform.isAndroid
        ? await resolveAndroidMpvLibrary()
        : null;
    try {
      MediaKit.ensureInitialized(libmpv: library);
    } catch (e) {
      if (library == null) rethrow;
      // Absolute-path dlopen can fail where the basename through the
      // linker namespace succeeds; try that once before degrading.
      MediaKit.ensureInitialized();
    }
    mediaKitAvailable.value = true;
    ErrorReporting.info('[media] Native playback library initialized');
    return true;
  } catch (e, st) {
    ErrorReporting.logError(e, st);
    mediaKitAvailable.value = false;
    return true;
  }
}

/// The splash is drawn while initDependencies() is still opening boxes, so
/// the one box it reads (which animation to play) has to be open before that.
/// Tiny local file; bounded and swallowed like everything else out here,
/// because a splash preference is never worth delaying or failing boot over —
/// SplashStyle falls back to the default if this didn't land.
/// initDependencies re-opens it, which Hive serves from cache.
Future<bool> _openSplashBox(Future<bool> appleTvFuture) async {
  try {
    // B4: chain off the detection answer (bounded by the stage
    // watchdog); guessing here sent tvOS Hive into unwritable Documents
    // and produced a false failed gate. A detection error still opens
    // the box on the guess, like the media_kit fallback.
    try {
      await appleTvFuture;
    } catch (_) {}
    await initHiveForApp();
    // No inner timeout here: abandoning a slow open after 2s marked the
    // stage failed while Hive kept opening in the background, and Retry
    // then joined that same in-flight open — a failure the user was
    // asked to decide on that was really just a cold device (Emuly
    // 21 Dec: 67% "Couldn't start Local storage" after a restart). The
    // stage watchdog (10s) and retry watchdog (25s) still bound the
    // decision honestly, and the shared single-flight init/open means
    // Retry and initDependencies join this work instead of duplicating
    // it.
    await openBoxSafely(SplashStyle.boxName);
    return true;
  } catch (e, st) {
    ErrorReporting.logError(e, st);
    return false;
  }
}

/// Result of [readStoredAuthSession]: whether a session was stored, and
/// the user id it belongs to (null when there is none or it is malformed).
class StoredAuthSession {
  const StoredAuthSession({required this.hadSession, this.userId});

  final bool hadSession;
  final UserId? userId;
}

/// Reads the stored Supabase session for the auth-route change check in
/// [bootHutatsu]. The preferences source is injectable so tests can supply
/// a throwing one (ronde 20). A failed read means "no stored session": boot
/// continues logged-out instead of trapping on the splash.
Future<StoredAuthSession> readStoredAuthSession({
  Future<SharedPreferences> Function()? getPreferences,
}) async {
  try {
    final prefs = await (getPreferences ?? SharedPreferences.getInstance)()
        .timeout(const Duration(seconds: 3));
    final storedSession = prefs.getString(
      Environment.supabaseSessionStorageKey,
    );
    final hadSession = storedSession?.isNotEmpty ?? false;
    UserId? userId;
    if (hadSession) {
      try {
        final stored = jsonDecode(storedSession!);
        userId = UserId.fromNullable(stored['user']['id'] as String?);
      } catch (_) {
        /* A malformed saved session must not produce a success message. */
      }
    }
    return StoredAuthSession(hadSession: hadSession, userId: userId);
  } catch (e, stack) {
    ErrorReporting.logError(e, stack);
    return const StoredAuthSession(hadSession: false);
  }
}

void bootHutatsu() {
  // Run inside a guarded zone so uncaught async errors land in the shareable
  // in-app log (binding + runApp must share this zone — hence both inside).
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      // Android 15 (targetSdk 35+) enforces edge-to-edge: the window
      // always draws behind the status/navigation bars. Opt in
      // explicitly on every version so Flutter's insets, the system
      // bars, and the app's SafeArea/dock padding stay in sync
      // instead of the enforced mode fighting the legacy decor-fit
      // layout. Bars stay transparent over the app background with
      // light icons (dark UI); player/reader immersive modes still
      // override and restore to this.
      unawaited(
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge),
      );
      SystemChrome.setSystemUIOverlayStyle(
        const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
      );
      // F6: startup-trace clock only; no SDK is touched here.
      PerformanceMonitor.noteProcessStart();
      // Ronde 24: the one bloc observer (type names only, no contents).
      Bloc.observer = AppBlocObserver();
      final bootStart = DateTime.now();
      // Splash FIRST, before any await (owner video vc23956): the log
      // init + TLS roots below can each burn their 5s timeout, and while
      // they ran before runApp the phone sat on the native launch window
      // — a black/empty screen with no status. The splash (logo + small
      // status line, e.g. "Penyimpanan lokal · 67%") is now the first
      // frame; every stage below reports into it. It is replaced by
      // runApp(HutatsuApp(...)) at the end.
      final bootProgress = BootProgressController();
      // Shared by both gates and by the splash: a stage the user Continued
      // (or whose retries ran out) is never asked about again, and its
      // failure block must not keep showing while gate 2 waits on Supabase.
      final dismissedStages = <BootStage>{};
      void showBootSplash() {
        runApp(
          BootSplashApp(
            progress: bootProgress,
            onRetry: bootProgress.decideRetry,
            onContinue: bootProgress.decideContinue,
            dismissed: dismissedStages,
          ),
        );
      }

      showBootSplash();
      unawaited(
        LiquidGlassWidgets.initialize(enablePerformanceMonitor: false)
            .catchError((Object e, StackTrace st) {
          ErrorReporting.logError(e, st);
        }),
      );
      // B1: pra-splash work is bounded too -- a hung log file read must
      // not leave a blank native screen before the splash even rises.
      try {
        await ErrorReporting.init().timeout(const Duration(seconds: 5));
      } catch (e, st) {
        ErrorReporting.logError(e, st);
      }
      // Mirror debugPrint into the log (still prints to the console too).
      final origDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) ErrorReporting.info(message);
        origDebugPrint(message, wrapWidth: wrapWidth);
      };
      // Flutter framework errors → log + crash report + normal presentation.
      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        ErrorReporting.reportError(details.exception, details.stack);
        origOnError?.call(details);
      };
      // Never the stock release ErrorWidget (pale grey box read as a
      // white/empty page on the owner phone, 29 Dec): a dark surface
      // in theme colours with an honest message instead.
      ErrorWidget.builder = (details) => const ColoredBox(
        color: Color(0xFF04121F),
        child: Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Bagian ini gagal dimuat. Coba kembali atau buka ulang aplikasi.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Color(0xFF9FC3DE), fontSize: 14),
            ),
          ),
        ),
      );
      // Errors from the engine that never reach a Dart zone — a failed
      // platform-channel reply, for one. Without this they are invisible.
      PlatformDispatcher.instance.onError = (error, stack) {
        ErrorReporting.reportError(error, stack, fatal: true);
        return true;
      };
      // Install public roots before Firebase, Supabase, images, or providers
      // create HTTPS clients. A broken asset falls back to platform validation.
      if (Platform.isAndroid) {
        try {
          await installSupplementalTrustRoots().timeout(
            const Duration(seconds: 5),
          );
          ErrorReporting.info('[tls] Supplemental public CA roots loaded');
        } catch (e, st) {
          ErrorReporting.logError(e, st);
        }
      }
      // OneSignal (owner 23 Des 2026): fire-and-forget beside the
      // boot stages. initialize() is timeout-bounded, never throws,
      // never requests permission and its failure is a degraded log
      // line only -- no Retry gate, no boot/Home block, no prompt on
      // a fresh install. Push stays undeliverable until the owner
      // configures FCM/APNs in the OneSignal dashboard.
      unawaited(OneSignalPushService.instance.initialize());
      // B2: the auth route is awaited before gate 1, so a throw or hang
      // here used to kill boot on the splash with the gate unreachable.
      // Fall back to the owner's cloud route (the resolver's own answer
      // for a corrupted legacy cache) and log loudly.
      final authRouteFuture = guardBootValue<AuthRouteDecision>(
        selectLaunchAuthRoute,
        timeout: const Duration(seconds: 5),
        fallback: const AuthRouteDecision(AuthRoute.cloud, changed: false),
        onError: ErrorReporting.logError,
      );
      // Cap the in-memory image cache so a heavy source's posters + heroes can't
      // pile up and OOM-crash (default is 100 MB; libmpv adds a big native
      // baseline). On-screen images stay full quality; far-off-screen ones reload
      // from the disk cache.
      // Scaled to the phone: a flat 80 MB let the Detail page's big images push
      // Home's posters out, so they reloaded on the way back. Small-RAM phones
      // keep the 80 MB floor.
      final imageCacheMb = _imageCacheBudgetMb();
      PaintingBinding.instance.imageCache.maximumSizeBytes = imageCacheMb << 20;
      // Cap the count too — the byte ceiling alone lets lots of small images
      // (cast photos, credits) pile up.
      PaintingBinding.instance.imageCache.maximumSize =
          imageCacheMaxEntriesForBudgetMb(imageCacheMb);
      // Fire the list-reveal animations promptly as items scroll in — the
      // detector defaults to a 500ms batch interval, which would blank-flash each
      // card before it reveals.
      VisibilityDetectorController.instance.updateInterval = const Duration(
        milliseconds: 80,
      );
      // Independent boot stages, run concurrently. Firebase, Apple TV
      // detection, the offline probe, media_kit, and the Hive splash box do
      // not depend on each other — awaiting them one by one stacked their
      // timeouts before the shell could show. Ordering guarantees kept:
      // - TLS roots are installed above, before any HTTPS client exists.
      // - resolveAppleTv still completes before Supabase.initialize below
      //   (awaited after the group); media_kit chains off it for the same
      //   reason (app_links has no tvOS plugin).
      // - The splash box is open before runApp (awaited in the group).
      // Each stage reports its real outcome into [bootProgress] (completed
      // moves the splash bar; failed opens the Retry / Continue gate), and a
      // failed stage never blocks or fails the others or the boot itself —
      // Apple TV detection is guarded like the rest now instead of letting
      // its throw reach the zone handler.
      final parallelStart = DateTime.now();
      // Dart reports tvOS as iOS, and the version string often has no "tvos"
      // token, so we ask the native runner. Must run before Supabase: its
      // default auth deep-link observer uses app_links, which has no tvOS
      // plugin (MissingPluginException).
      final appleTvFuture = resolveAppleTv();
      // Probe once: on a blackholed network (Wi-Fi with no internet) every
      // cloud stage below hangs until its multi-second timeout instead of
      // failing fast, stacking ~40s of serial waiting before the shell shows.
      // When the probe says offline, boot stays local-only; the retry loop,
      // resume sync, and lock-status cache cover the reconnect.
      final probeHost = Uri.tryParse(Environment.vpsSyncUrl)?.host ?? '';
      final bootOfflineFuture = probeBootOffline(host: HostName(probeHost));
      // The Apple TV answer, captured by whichever attempt lands it — the
      // raw future may complete with an error, so it is never awaited twice.
      var appleTv = false;
      Future<bool> runAppleTvDetection() async {
        try {
          appleTv = await appleTvFuture;
          return true;
        } catch (e, st) {
          ErrorReporting.logError(e, st);
          return false;
        }
      }

      // B1: per-stage watchdog. The timeout only marks the stage
      // failed so the gate can offer Retry / Continue -- it never
      // continues boot on its own (owner decision: tap to continue).
      const stageTimeouts = <BootStage, Duration>{
        // 8s init + three bounded 3s gate marks, with margin.
        BootStage.firebase: Duration(seconds: 25),
        BootStage.appleTv: Duration(seconds: 5),
        BootStage.offlineProbe: Duration(seconds: 5),
        BootStage.mediaKit: Duration(seconds: 10),
        BootStage.hiveSplashBox: Duration(seconds: 10),
        BootStage.supabase: Duration(seconds: 15),
      };

      Future<bool> runStage(
        BootStage stage,
        Future<bool> Function() work,
      ) async {
        bootProgress.markRunning(stage);
        Observability.bootStage(stage.name, 'running');
        // B3: a throw escaping a stage function is a failed stage,
        // enforced here instead of relying on each stage's discipline.
        final ok = await guardBootStage(
          work,
          timeout: stageTimeouts[stage] ?? const Duration(seconds: 15),
          onError: ErrorReporting.logError,
        );
        if (ok) {
          bootProgress.markCompleted(stage);
          Observability.bootStage(stage.name, 'completed');
        } else {
          bootProgress.markFailed(stage);
          Observability.bootStage(stage.name, 'failed');
        }
        return ok;
      }

      // One re-run per stage for the splash Retry button. Each re-runs only
      // its own stage; Supabase joins the map below, once its attempt
      // function exists. MediaKit's entry uses the latest Apple TV answer
      // ([appleTv]) instead of the group's [appleTvFuture]: a failed
      // detection makes that future always throw, so retrying through it
      // could never succeed. The parallel group still chains off the
      // future (see the runStage call below), so on Apple TV the first
      // MediaKit attempt still waits for detection.
      final retryStage = <BootStage, Future<bool> Function()>{
        BootStage.firebase: _initFirebase,
        BootStage.appleTv: () async {
          try {
            appleTv = await resolveAppleTv();
            return true;
          } catch (e, st) {
            ErrorReporting.logError(e, st);
            return false;
          }
        },
        // No offlineProbe entry: its stage always returns true (see the
        // runStage call below), so it can never fail and never be retried
        // -- the gate only retries failed stages (ronde 17).
        BootStage.mediaKit: () => _initMediaKit(Future.value(appleTv)),
        BootStage.hiveSplashBox: () =>
            _openSplashBox(Future.value(appleTv)),
      };
      await Future.wait<dynamic>([
        runStage(BootStage.firebase, retryStage[BootStage.firebase]!),
        runStage(BootStage.appleTv, runAppleTvDetection),
        runStage(BootStage.offlineProbe, () async {
          await bootOfflineFuture;
          return true;
        }),
        runStage(BootStage.mediaKit, () => _initMediaKit(appleTvFuture)),
        runStage(
          BootStage.hiveSplashBox,
          () => _openSplashBox(appleTvFuture),
        ),
      ]);
      final parallelElapsed = DateTime.now().difference(parallelStart);
      final bootOffline = await bootOfflineFuture;
      // The auth route resolver runs concurrently from the start and may
      // have put its own 'Connection settings unavailable' screen over
      // the splash while retrying -- so the gate MUST NOT wait for a
      // splash tap before the resolver is done: the tap would be
      // invisible, and the resolver's own retry button unreachable
      // behind the splash. Await the resolver first, then put the
      // splash back for the gate.
      final authDecision = await authRouteFuture;
      AuthRoute.active = authDecision.route;
      if (authDecision.changed) {
        final stored = await readStoredAuthSession();
        hadStoredAuthSession = stored.hadSession;
        expectedAuthUserId = stored.userId;
        authConnectionPhase.value = AuthConnectionPhase.preparing;
      }
      // The route resolver may have shown its own "Connection settings
      // unavailable" screen over the boot splash while retrying — put the
      // splash back (progress preserved in the controller) so the Supabase
      // stage reports on it. HutatsuApp's AuthConnectionOverlay takes over
      // the preparing/ready/failed feedback once it mounts.
      showBootSplash();
      // A failed parallel stage pauses boot on the splash until the user
      // retries it or continues with the fallback. [dismissedStages] is
      // shared by both gates (declared above, next to [bootProgress]): a
      // stage the user Continued (or whose retries ran out) in gate 1 is
      // never asked about again in gate 2.
      await awaitBootDecisions(
        bootProgress,
        retryStage,
        dismissed: dismissedStages,
        onRetryError: ErrorReporting.logError,
      );
      // Bounded + guarded like Firebase/MediaKit: on a dead/slow network the
      // session-restore inside initialize can HANG (a hang never throws, so a
      // try/catch alone wouldn't save us), and this runs BEFORE runApp — an
      // unbounded hang here traps the app on the splash forever. Time it out so
      // boot always proceeds; cloud features degrade to local-only until the next
      // launch on a live network (SupabaseService.currentUserId tolerates an
      // uninitialized client).
      Future<bool> trySupabaseInit() async {
        try {
          // initialize() sets the singleton's client synchronously and only
          // then awaits session restore — a timeout still leaves a usable
          // client behind (registrations below dereference it), so even a
          // probed-offline boot runs it with a short fuse instead of skipping.
          await Supabase.initialize(
            url: AuthRoute.active.url,
            publishableKey: AuthRoute.active.anonKey,
            // TV auth uses QR pairing, not OAuth redirect deep links.
            // Keep the same saved session across auth hosts and startup retries.
            authOptions: FlutterAuthClientOptions(
              detectSessionInUri: !appleTv,
              localStorage: SharedPreferencesLocalStorage(
                persistSessionKey: Environment.supabaseSessionStorageKey,
              ),
            ),
          ).timeout(Duration(seconds: bootOffline ? 2 : 8));
          return true;
        } catch (e, st) {
          ErrorReporting.logError(e, st);
          return false;
        }
      }

      retryStage[BootStage.supabase] = trySupabaseInit;
      bootProgress.markRunning(BootStage.supabase);
      Observability.bootStage(BootStage.supabase.name, 'running');
      var supabaseOk = await trySupabaseInit();
      if (supabaseOk) {
        bootProgress.markCompleted(BootStage.supabase);
        Observability.bootStage(BootStage.supabase.name, 'completed');
      } else {
        bootProgress.markFailed(BootStage.supabase);
        Observability.bootStage(BootStage.supabase.name, 'failed');
      }
      // Manual Supabase retries are single initialize attempts (max 3) —
      // they do NOT touch the 15x15s background auto-retry below, whose
      // semantics are unchanged: it still runs as the fallback, and only
      // once the manual path ends (Continue, or retries exhausted).
      // Gate 2 asks about Supabase only: the parallel stages were already
      // decided in gate 1 (see [dismissedStages] above) and must not be
      // re-asked here, even if Supabase failed too.
      await awaitBootDecisions(
        bootProgress,
        retryStage,
        dismissed: dismissedStages,
        onlyStages: const {BootStage.supabase},
        onRetryError: ErrorReporting.logError,
      );
      supabaseOk = bootProgress.value.completed.contains(BootStage.supabase);
      if (authDecision.changed) {
        authConnectionVerified =
            supabaseOk && await verifyLaunchAuthConnection();
      }
      // Boot init failed (dead/slow network) → keep retrying in the background so
      // login + cloud sync self-heal when the network returns, no restart needed.
      if (!supabaseOk) unawaited(retrySupabaseInit());
      // Dependency init happens inside the boot gate so the splash shows
      // immediately instead of a blank screen.
      ErrorReporting.info(
        '[boot] parallel stages done in ${parallelElapsed.inMilliseconds}ms · '
        'total pre-runApp ${DateTime.now().difference(bootStart).inMilliseconds}ms',
      );
      runApp(HutatsuApp(bootOffline: bootOffline));
    },
    (error, stack) {
      ErrorReporting.reportError(error, stack, fatal: true);
    },
  );
}
