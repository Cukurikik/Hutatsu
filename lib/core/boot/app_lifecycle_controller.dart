import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:hutatsu/core/analytics/analytics.dart';
import 'package:hutatsu/core/performance/performance_monitor.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/discord/discord_rpc.dart';
import 'package:hutatsu/core/download/smart_download_service.dart';
import 'package:hutatsu/core/background/ios_background_tasks.dart';
import 'package:hutatsu/core/download/chapter_downloader.dart';
import 'package:hutatsu/core/download/download_manager.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/remote_config/remote_config_service.dart';
import 'package:hutatsu/core/logging/crash_reports.dart';
import 'package:hutatsu/core/notify/push_service.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/network/network_status.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';

import 'app_sync_controller.dart';

/// App-lifecycle handling that used to live inside the HutatsuApp state
/// (`didChangeAppLifecycleState` + the resume timer).
///
/// Extracted verbatim (ronde 4): no behaviour change. The widget registers
/// this controller as the [WidgetsBindingObserver] and disposes it; the
/// controller itself never touches the widget tree, holds no BuildContext,
/// and delegates all sync work to the injected [HutatsuAppSyncController].
/// [resumeDelay] is the 1500 ms settle delay from the original code, exposed
/// only so tests can shorten it.
class HutatsuAppLifecycleController with WidgetsBindingObserver {
  HutatsuAppLifecycleController({
    required HutatsuAppSyncController sync,
    this.resumeDelay = const Duration(milliseconds: 1500),
  }) : _sync = sync;

  final HutatsuAppSyncController _sync;

  final Duration resumeDelay;

  Timer? _resumeWork;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final discord = sl.isRegistered<DiscordRpc>() ? sl<DiscordRpc>() : null;
    if (state == AppLifecycleState.resumed) {
      // F2: re-evaluate the Analytics gate on every resume; profile,
      // incognito, or opt-out may have changed while backgrounded.
      // F6: Performance resume first, then the Analytics resume sync
      // re-evaluates every Firebase gate with fresh inputs.
      unawaited(PerformanceMonitor.resumeFromLifecycle());
      unawaited(Analytics.resumeFromLifecycle());
      discord?.onForeground();
      // Crashlytics (F1): resume re-evaluates the whole privacy
      // gate immediately, not after the settle delay.
      if (sl.isRegistered<CrashlyticsService>()) {
        unawaited(sl<CrashlyticsService>().resume());
      }
      // Push (F4): resume re-evaluates the whole gate
      // immediately — a denied OS permission is re-checked
      // (without prompting) in case it was granted in system
      // settings, and a revoked one closes the subscription.
      if (sl.isRegistered<PushService>()) {
        unawaited(sl<PushService>().resume());
      }
      // A blink of no network makes the startup session check fail, which
      // raises the "Reconnect to sync" banner — and nothing re-tested it,
      // because restore() only runs at launch. No-op unless that banner is up.
      if (sl.isRegistered<AuthCubit>()) {
        unawaited(sl<AuthCubit>().revalidateIfFlagged());
      }
      // Let the first frames after resume draw before the cloud pulls, Hive
      // writes and subscription checks start — they share the UI isolate, and
      // after idle they all fire at once. Re-armed on each resume so a quick
      // app-switch never stacks them.
      _resumeWork?.cancel();
      _resumeWork = Timer(resumeDelay, () {
        _sync.syncOnResume();
        unawaited(_sync.checkSubscriptions());
        // Progress may have moved since the last cycle (finished an
        // episode in the player); replan smart downloads. No-op while
        // the opt-in is off.
        if (sl.isRegistered<SmartDownloadService>()) {
          unawaited(sl<SmartDownloadService>().runOnce());
        }
        // Foreground again on iOS: downloads a BG window
        // paused (journaled HLS, interrupted manual chapters)
        // resume under the loaded identity. Kids/incognito
        // never resume them (fix2 F2/F3).
        if (iosBackgroundTasksSupported &&
            sl.isRegistered<ViewerProfileStore>() &&
            sl<ViewerProfileStore>().isLoadedForCurrentUser &&
            !sl<ViewerProfileStore>().activeProfile.isKids &&
            !IncognitoMode.on) {
          if (sl.isRegistered<DownloadManager>()) {
            unawaited(
              sl<DownloadManager>().recoverBackgroundHlsJobs(
                activeProfileId:
                    sl<ViewerProfileStore>().dataProfileId,
              ),
            );
          }
          if (sl.isRegistered<ChapterDownloader>()) {
            unawaited(sl<ChapterDownloader>().resumeInterrupted());
          }
        }
        unawaited(NetworkStatus.refresh());
        // Remote Config: re-evaluate the privacy gate on resume
        // (it may have closed while backgrounded) and refetch
        // only if the gate is open and the last fetch is stale.
        if (sl.isRegistered<RemoteConfigService>()) {
          unawaited(sl<RemoteConfigService>().sync());
        }
      });
      // The wallpaper may have changed while we were away. No-op unless
      // Material You is on, and only rebuilds if the colours actually moved.
      ThemeController.refresh();
    } else if (state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      // F2/F6: collection-enabled persists in the Firebase SDK across
      // sessions. Close it before backgrounding so the next launch
      // cannot collect before Dart re-checks Kids/incognito/opt-out.
      unawaited(Analytics.suspendForLifecycle());
      unawaited(PerformanceMonitor.suspendForLifecycle());
      // Crashlytics (F1): suspend closes collection so the SDK's
      // persisted enabled flag cannot collect under whoever
      // launches next (Kids/guest after a force-stop). Unsent
      // reports are kept for a gate-open resume.
      if (sl.isRegistered<CrashlyticsService>()) {
        unawaited(sl<CrashlyticsService>().suspend());
      }
      if (state == AppLifecycleState.paused) {
        // Opening the in-app player (native surface / immersive) fires paused
        // even though the user is still watching. Do not drop Rich Presence.
        discord?.onPaused();
      } else if (state == AppLifecycleState.detached) {
        discord?.onDetached();
        // S6: detached is the final teardown (engine/view going
        // away), so the app-lifetime DownloadManager finally gets
        // its dispose() called — cancelling every subscription
        // setup() opened. Deliberately NOT on paused/hidden:
        // background downloads must keep running there. The DI
        // registration also carries a dispose callback, so a
        // boot-retry sl.reset() disposes it too; dispose() itself
        // is idempotent, so both paths firing is safe.
        if (sl.isRegistered<DownloadManager>()) {
          sl<DownloadManager>().dispose();
        }
      }
    }
  }

  /// Cancels the pending resume work. The widget calls this from `dispose`;
  /// the observer itself is removed by the widget.
  void dispose() {
    _resumeWork?.cancel();
  }
}
