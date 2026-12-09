import 'dart:async';
import 'dart:convert';
import 'dart:io' show File, Platform;
import 'dart:ui' show PlatformDispatcher;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';
import 'package:media_kit/media_kit.dart';
import 'package:visibility_detector/visibility_detector.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide AuthState;

import 'package:hutatsu/core/analytics/analytics.dart';
import 'package:hutatsu/core/boot/auth_boot.dart';
import 'package:hutatsu/core/boot/hutatsu_app.dart';
import 'package:hutatsu/core/boot_network.dart';
import 'package:hutatsu/core/ui/splash_style.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/environment.dart';
import 'package:hutatsu/core/supabase/auth_route.dart';
import 'package:hutatsu/features/auth/auth_connection_screen.dart';
import 'package:hutatsu/core/logging/app_logger.dart';
import 'package:hutatsu/core/logging/crash_reports.dart';
import 'package:hutatsu/core/platform/apple_tv.dart';
import 'package:hutatsu/core/platform/android_mpv.dart';
import 'package:hutatsu/core/platform/trusted_certificates.dart';

/// Image cache budget in MB: about 2% of the phone's RAM, kept between 80 and
/// 200. Android only (reads /proc/meminfo); anywhere else it is the old 80.
int _imageCacheBudgetMb() {
  if (!Platform.isAndroid) return 80;
  try {
    final line = File(
      '/proc/meminfo',
    ).readAsLinesSync().firstWhere((l) => l.startsWith('MemTotal:'));
    final kb = int.parse(RegExp(r'\d+').firstMatch(line)!.group(0)!);
    return (kb / 1024 * 0.02).round().clamp(80, 200);
  } catch (_) {
    return 80;
  }
}

/// Firebase Analytics + Crashlytics. Guarded so a build without
/// google-services.json (or a device without Play Services) still boots —
/// analytics just stays off.
Future<void> _initFirebase() async {
  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 8));
    Analytics.enabled = true;
    // After initializeApp, and only if it worked — a build with no
    // google-services.json has no Firebase to report to.
    await CrashReports.enable();
  } catch (e, st) {
    AppLogger.instance.logError(e, st);
  }
}

/// media_kit (libmpv) has no tvOS libs — Apple TV plays via AVPlayer instead.
/// Calling ensureInitialized here prints + throws and used to derail boot.
/// On old Android 8 / Fire TV the native libs can also fail to load; guard
/// those so the UI still comes up (playback may be unavailable there).
/// Chains off [appleTvFuture] so it can start the moment Apple TV detection
/// lands, while the group still waits for both.
Future<void> _initMediaKit(Future<bool> appleTvFuture) async {
  try {
    if (await appleTvFuture) return;
    final library = Platform.isAndroid
        ? await resolveAndroidMpvLibrary()
        : null;
    MediaKit.ensureInitialized(libmpv: library);
    AppLogger.instance.log('[media] Native playback library initialized');
  } catch (e, st) {
    AppLogger.instance.logError(e, st);
  }
}

/// The splash is drawn while initDependencies() is still opening boxes, so
/// the one box it reads (which animation to play) has to be open before that.
/// Tiny local file; bounded and swallowed like everything else out here,
/// because a splash preference is never worth delaying or failing boot over —
/// SplashStyle falls back to the default if this didn't land.
/// initDependencies re-opens it, which Hive serves from cache.
Future<void> _openSplashBox() async {
  try {
    await initHiveForApp();
    await openBoxSafely(
      SplashStyle.boxName,
    ).timeout(const Duration(seconds: 2));
  } catch (e, st) {
    AppLogger.instance.logError(e, st);
  }
}

void bootHutatsu() {
  // Run inside a guarded zone so uncaught async errors land in the shareable
  // in-app log (binding + runApp must share this zone — hence both inside).
  runZonedGuarded(
    () async {
      WidgetsFlutterBinding.ensureInitialized();
      final bootStart = DateTime.now();
      unawaited(LiquidGlassWidgets.initialize(enablePerformanceMonitor: false));
      await AppLogger.instance.init();
      // Mirror debugPrint into the log (still prints to the console too).
      final origDebugPrint = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {
        if (message != null) AppLogger.instance.log(message);
        origDebugPrint(message, wrapWidth: wrapWidth);
      };
      // Flutter framework errors → log + crash report + normal presentation.
      final origOnError = FlutterError.onError;
      FlutterError.onError = (details) {
        AppLogger.instance.logError(details.exception, details.stack);
        CrashReports.record(details.exception, details.stack);
        origOnError?.call(details);
      };
      // Errors from the engine that never reach a Dart zone — a failed
      // platform-channel reply, for one. Without this they are invisible.
      PlatformDispatcher.instance.onError = (error, stack) {
        AppLogger.instance.logError(error, stack);
        CrashReports.record(error, stack, fatal: true);
        return true;
      };
      // Install public roots before Firebase, Supabase, images, or providers
      // create HTTPS clients. A broken asset falls back to platform validation.
      if (Platform.isAndroid) {
        try {
          await installSupplementalTrustRoots();
          AppLogger.instance.log('[tls] Supplemental public CA roots loaded');
        } catch (e, st) {
          AppLogger.instance.logError(e, st);
        }
      }
      final authRouteFuture = selectLaunchAuthRoute();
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
      PaintingBinding.instance.imageCache.maximumSize = imageCacheMb >= 120
          ? 600
          : 300;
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
      // Each stage guards its own failure (try/catch + log), exactly as
      // before, so one stage failing can never block or fail the others
      // or the boot itself.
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
      final bootOfflineFuture = probeBootOffline(
        host: Uri.tryParse(Environment.vpsSyncUrl)?.host ?? '',
      );
      await Future.wait<dynamic>([
        _initFirebase(),
        appleTvFuture,
        bootOfflineFuture,
        _initMediaKit(appleTvFuture),
        _openSplashBox(),
      ]);
      final parallelElapsed = DateTime.now().difference(parallelStart);
      final appleTv = await appleTvFuture;
      final bootOffline = await bootOfflineFuture;
      final authDecision = await authRouteFuture;
      AuthRoute.active = authDecision.route;
      if (authDecision.changed) {
        final storedSession = (await SharedPreferences.getInstance()).getString(
          Environment.supabaseSessionStorageKey,
        );
        hadStoredAuthSession = storedSession?.isNotEmpty ?? false;
        if (hadStoredAuthSession) {
          try {
            final stored = jsonDecode(storedSession!);
            expectedAuthUserId = stored['user']['id'] as String?;
          } catch (_) {
            /* A malformed saved session must not produce a success message. */
          }
        }
        authConnectionPhase.value = AuthConnectionPhase.preparing;
        runApp(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            home: const AuthConnectionScreen(
              phase: AuthConnectionPhase.preparing,
            ),
          ),
        );
      }
      // Bounded + guarded like Firebase/MediaKit: on a dead/slow network the
      // session-restore inside initialize can HANG (a hang never throws, so a
      // try/catch alone wouldn't save us), and this runs BEFORE runApp — an
      // unbounded hang here traps the app on the splash forever. Time it out so
      // boot always proceeds; cloud features degrade to local-only until the next
      // launch on a live network (SupabaseService.currentUserId tolerates an
      // uninitialized client).
      var supabaseOk = false;
      try {
        // initialize() sets the singleton's client synchronously and only
        // then awaits session restore — a timeout still leaves a usable
        // client behind (registrations below dereference it), so even a
        // probed-offline boot runs it with a short fuse instead of skipping.
        await Supabase.initialize(
          url: AuthRoute.active.url,
          anonKey: AuthRoute.active.anonKey,
          // TV auth uses QR pairing, not OAuth redirect deep links.
          // Keep the same saved session across auth hosts and startup retries.
          authOptions: FlutterAuthClientOptions(
            detectSessionInUri: !appleTv,
            localStorage: SharedPreferencesLocalStorage(
              persistSessionKey: Environment.supabaseSessionStorageKey,
            ),
          ),
        ).timeout(Duration(seconds: bootOffline ? 2 : 8));
        supabaseOk = true;
      } catch (e, st) {
        AppLogger.instance.logError(e, st);
      }
      if (authDecision.changed) {
        authConnectionVerified =
            supabaseOk && await verifyLaunchAuthConnection();
      }
      // Boot init failed (dead/slow network) → keep retrying in the background so
      // login + cloud sync self-heal when the network returns, no restart needed.
      if (!supabaseOk) unawaited(retrySupabaseInit());
      // Dependency init happens inside the boot gate so the splash shows
      // immediately instead of a blank screen.
      AppLogger.instance.log(
        '[boot] parallel stages done in ${parallelElapsed.inMilliseconds}ms · '
        'total pre-runApp ${DateTime.now().difference(bootStart).inMilliseconds}ms',
      );
      runApp(HutatsuApp(bootOffline: bootOffline));
    },
    (error, stack) {
      AppLogger.instance.logError(error, stack);
      CrashReports.record(error, stack, fatal: true);
    },
  );
}
