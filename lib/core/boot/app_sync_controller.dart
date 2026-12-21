import 'dart:async';

import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/cache/profile_cache_purge.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/notify/cs_notify.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/notify/subscription_checker.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/platform/apple_tv.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/playback/category_store.dart';
import 'package:hutatsu/core/playback/history_merge.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/playback/series_groups.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/security/logout_wipe.dart';
import 'package:hutatsu/core/stremio/stremio_sync.dart';
import 'package:hutatsu/core/sync/sync_engine.dart';
import 'package:hutatsu/core/sync/sync_trigger.dart';
import 'package:hutatsu/core/zmode/match_store.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';
import 'package:hutatsu/core/logging/error_reporting.dart';

/// Run [action] once the auth identity is known: immediately
/// when [current] has already resolved, otherwise deferred
/// until the first non-unknown state on [stream]. Boot torrent
/// resume uses this after a restore timeout: resuming while the
/// owner is still unknown could revive downloads under an
/// identity the resolved account is about to replace (ronde 58
/// re-review ke-2 HIGH 1). Extracted from hutatsu_app so the
/// deferral is behavior-tested, not only source-scanned
/// (re-review ke-3 LOW 3). Runs at most once.
void runWhenAuthKnown({
  required AuthState current,
  required Stream<AuthState> stream,
  required Future<void> Function() action,
}) {
  if (current.status != AuthStatus.unknown) {
    unawaited(action());
    return;
  }
  unawaited(
    stream
        .firstWhere((state) => state.status != AuthStatus.unknown)
        .then((_) => action()),
  );
}

/// Cloud-sync + subscription work that used to live inside HutatsuApp.
///
/// Extracted verbatim from the app state (ronde 4): no behaviour change,
/// no BuildContext is kept, and nothing here touches the widget tree. The
/// only widget-owned input is [syncBootCloud]'s `isAlive` callback, which
/// replaces the old `mounted` checks. Dependencies come from the [sl] GetIt
/// container exactly as before, so unit tests register fakes in [sl] the
/// same way other repo tests do.
class HutatsuAppSyncController {
  /// The Android gate reads the injected [PlatformInfo] (ronde 40,
  /// unifying the ronde-20 closure seam): production keeps the real
  /// platform answer; tests pass a const fake.
  HutatsuAppSyncController({
    PlatformInfo? platform,
    void Function()? onResumeSync,
    ReadHistory? readHistory,
  }) : _platform = platform ?? PlatformInfo.system(),
       _onResumeSync = onResumeSync ?? SyncTriggerController.resumeActive,
       _readHistoryOverride = readHistory;

  final PlatformInfo _platform;

  final ReadHistory? _readHistoryOverride;

  /// Riwayat baca untuk sync: injeksi konstruktor bila ada,
  /// selain itu lookup sl per akses (semantik lama persis —
  /// test yang mendaftarkan fake di sl tetap terbaca).
  /// Satu titik lookup menggantikan sembilan lookup ReadHistory
  /// berulang di kelas ini (ratchet GetIt vc23875).
  ReadHistory get _readHistory => _readHistoryOverride ?? sl<ReadHistory>();

  /// Flush antrean sync saat resume (audit R12), disuntik lewat
  /// konstruktor; bawaan produksi adalah pemicu aktif injector.
  final void Function() _onResumeSync;

  /// Maximum age of the local cloud snapshot before a launch/resume pull.
  /// This balances cross-device freshness against repeated database reads.
  static const Duration syncFreshness = Duration(minutes: 10);

  static const Duration subscriptionCheckCooldown = Duration(minutes: 15);

  DateTime? _lastSubscriptionCheck;

  Future<void> collectNativeAlerts() async {
    if (!sl.isRegistered<EpisodeAlertLog>() ||
        !sl.isRegistered<SubscriptionStore>()) {
      return;
    }
    try {
      await sl<EpisodeAlertLog>().recordPendingFromNative(
        sl<SubscriptionStore>(),
      );
    } catch (e) {
      ErrorReporting.info('[notify] collecting alerts failed · $e');
    }
  }

  Future<void> checkSubscriptions({bool syncCloudStream = false}) async {
    // Android (native worker + foreground) and iPhone/iPad (ronde 74:
    // foreground/resume here, BGTaskScheduler in the background).
    // tvOS reports as iOS in Dart but has neither surface.
    final supported =
        _platform.isAndroid || (_platform.isIos && !isAppleTv);
    if (!supported ||
        !sl.isRegistered<SubscriptionChecker>() ||
        !sl.isRegistered<SubscriptionStore>()) {
      return;
    }
    // Collect what the background CloudStream worker found while the app was
    // closed. Before the cooldown: resuming should always show them.
    // Android-only: the native worker does not exist on iOS.
    if (_platform.isAndroid) await collectNativeAlerts();
    final now = DateTime.now();
    if (_lastSubscriptionCheck != null &&
        now.difference(_lastSubscriptionCheck!) < subscriptionCheckCooldown) {
      return;
    }
    try {
      if (syncCloudStream && _platform.isAndroid) {
        await CsNotify.sync(sl<SubscriptionStore>().all());
      }
      await sl<SubscriptionChecker>().checkAll();
      if (_platform.isAndroid) await CsNotify.checkNow();
      // Only a completed check consumes the cooldown (ronde 20): stamping
      // it before the try meant a failed check still silenced the next
      // resume check for 15 minutes.
      _lastSubscriptionCheck = now;
      // That run finishes in the background a few seconds later.
      if (_platform.isAndroid) {
        unawaited(
          Future<void>.delayed(
            const Duration(seconds: 25),
            collectNativeAlerts,
          ),
        );
      }
    } catch (e) {
      ErrorReporting.info('[notify] foreground check failed · $e');
    }
  }

  /// Cross-device freshness: when the app returns to the foreground, re-pull
  /// the library if it's older than [syncFreshness] (debounced inside
  /// [MyListStore.pullFromCloudIfStale], so rapid app-switching doesn't hammer
  /// the DB). Also retries locally queued cloud writes.
  void syncOnResume() {
    // Audit R12: antrean engine utuh (bukan hanya retry store
    // perpustakaan di syncLibrary) ikut ter-flush saat resume,
    // ter-debounce bersama pemicu connectivity-kembali dan tetap
    // di belakang gate incognito/guest/lease engine.
    _onResumeSync();
    syncLibrary(maxAge: syncFreshness);
  }

  void syncLibrary({required Duration maxAge}) {
    if (sl.isRegistered<StremioSync>()) {
      unawaited(_refreshStremio(maxAge));
    }
    // TOTP-pending aal1 sessions do not sync (AY15).
    if (!sl.isRegistered<AuthCubit>() ||
        !sl<AuthCubit>().state.hasUsableSession) {
      return;
    }
    unawaited(() async {
      // Each phase is guarded on its own: one failing store must not cancel
      // the retries and the reconcile that follow it (ronde 12 audit), and
      // nothing here may escape as an uncaught zone error -- this closure
      // is fire-and-forget from the resume timer.
      // Bounded like the pull phase of syncBootCloud (6s, ronde 16) and
      // the retry phase below (6s, ronde 17): a pull is a cloud round-trip
      // whose first PostgREST call (MyListRemote.currentVersion) never
      // answers on a blackholed network, and pullFromCloud's own catch
      // never fires because the future never completes -- without a timeout
      // the pull traps this fire-and-forget resume sync, delaying
      // reconcile forever. 6s matches the syncBootCloud twin: the same
      // post-seed cloud round-trips over the same stores. A timed-out pull
      // is logged by the catch below, and retry + reconcile still run.
      try {
        await Future.wait([
          sl<MyListStore>().pullFromCloudIfStale(maxAge: maxAge),
          sl<WatchHistory>().pullFromCloudIfStale(maxAge: maxAge),
          _readHistory.pullFromCloudIfStale(maxAge: maxAge),
          // My List categories ride the same trigger -- two small SELECTs,
          // and they have to arrive with the list they label.
          sl<CategoryStore>().pullFromCloudIfStale(maxAge: maxAge),
          sl<SeriesGroupStore>().pullFromCloudIfStale(maxAge: maxAge),
        ]).timeout(const Duration(seconds: 6));
      } catch (error, stack) {
        ErrorReporting.logError(error, stack);
      }
      // Bounded like the retry phase of syncBootCloud (6s, ronde 16): a
      // retry replays queued writes with one RPC per entry, and on a
      // blackholed network those RPCs never answer -- without a timeout the
      // retry traps this fire-and-forget resume sync, delaying reconcile
      // forever. 6s matches the syncBootCloud twin: the same post-seed
      // cloud round-trips over the same stores. A timed-out retry is
      // logged by the catch below, and the entries stay queued for the
      // next resume retry.
      try {
        await Future.wait([
          sl<MyListStore>().retryPending(),
          sl<WatchHistory>().retryPending(),
          _readHistory.retryPending(),
        ]).timeout(const Duration(seconds: 6));
      } catch (error, stack) {
        ErrorReporting.logError(error, stack);
      }
      // Subscribed shows and notifications; their own, longer freshness.
      try {
        if (sl.isRegistered<NotifySync>()) {
          await sl<NotifySync>().reconcileIfStale();
        }
      } catch (error, stack) {
        ErrorReporting.logError(error, stack);
      }
    }());
  }

  /// Stremio refresh for a resume: a failing refresh must not escape as an
  /// uncaught zone error or cancel the library pull below.
  Future<void> _refreshStremio(Duration maxAge) async {
    try {
      await sl<StremioSync>().refresh(maxAge: maxAge);
    } catch (error, stack) {
      ErrorReporting.logError(error, stack);
    }
  }

  /// Fire-and-forget with a guard: an `unawaited` future must never escape
  /// as an uncaught zone error. The callee already swallows its own
  /// failures in the normal case (ronde 12 review); this is defense-in-depth
  /// at the call site, logging exactly like every other guarded phase.
  Future<void> _guarded(Future<void> work) async {
    try {
      await work;
    } catch (error, stack) {
      ErrorReporting.logError(error, stack);
    }
  }

  /// Refresh cloud data after local startup has released the splash.
  Future<void> syncBootCloud({
    required bool bootOffline,
    required bool Function() isAlive,
  }) async {
    if (bootOffline || !isAlive()) return;
    final auth = sl<AuthCubit>();
    final userId = auth.state.user?.id;
    if (!auth.state.hasUsableSession || userId == null) return;
    bool isCurrentUser() =>
        isAlive() &&
        auth.state.hasUsableSession &&
        auth.state.user?.id == userId;
    try {
      await sl<ViewerProfileStore>()
          .loadForUser(displayName: auth.state.displayName)
          .timeout(const Duration(seconds: 15));
      if (!isCurrentUser()) return;
      final profileId = sl<ViewerProfileStore>().activeId;
      // Before anything is pulled: if this phone last belonged to a different
      // account, its lists are wiped first so they can't be uploaded into this
      // one (see NotifySync.adoptUser).
      if (sl.isRegistered<NotifySync>()) {
        await sl<NotifySync>().adoptUser(userId);
        unawaited(_guarded(sl<NotifySync>().reconcileIfStale()));
      }
      await Future.wait([
        sl<MyListStore>().seedCloudIfNeeded(),
        sl<WatchHistory>().seedCloudIfNeeded(),
        _readHistory.seedCloudIfNeeded(),
        // C5: categories/groups seed absent-only before their
        // replacing pulls, same as the library stores.
        sl<CategoryStore>().seedCloudIfNeeded(),
        sl<SeriesGroupStore>().seedCloudIfNeeded(),
      ]).timeout(const Duration(seconds: 8));
      if (!isCurrentUser() || sl<ViewerProfileStore>().activeId != profileId) {
        return;
      }
      await Future.wait([
        sl<MyListStore>().pullFromCloudIfStale(maxAge: syncFreshness),
        sl<WatchHistory>().pullFromCloudIfStale(maxAge: syncFreshness),
        _readHistory.pullFromCloudIfStale(maxAge: syncFreshness),
        sl<CategoryStore>().pullFromCloudIfStale(maxAge: syncFreshness),
        sl<SeriesGroupStore>().pullFromCloudIfStale(maxAge: syncFreshness),
      ]).timeout(const Duration(seconds: 6));
      if (!isCurrentUser() || sl<ViewerProfileStore>().activeId != profileId) {
        return;
      }
      // Bounded like the seed (8s) and pull (6s) phases above: a retry
      // replays queued writes with one RPC per entry, and on a blackholed
      // network those RPCs never answer — without a timeout the retry
      // traps boot sync until the 45s watchdog. 6s matches the pull
      // phase: the same post-seed cloud round-trips over the same stores.
      // A timed-out retry is logged by the catch below, and the entries
      // stay queued for the next resume retry.
      await Future.wait([
        sl<MyListStore>().retryPending(),
        sl<WatchHistory>().retryPending(),
        _readHistory.retryPending(),
      ]).timeout(const Duration(seconds: 6));
    } catch (error, stack) {
      ErrorReporting.logError(error, stack);
    } finally {
      if (isCurrentUser() && sl.isRegistered<MatchStore>()) {
        unawaited(
          _guarded(
            HistoryCanonicalMerge.runOnce(
              history: sl<WatchHistory>(),
              resume: sl<ResumeStore>(),
              matches: sl<MatchStore>(),
            ),
          ),
        );
      }
    }
  }

  /// Cloud-sync the library on in-session auth changes: pull on login, wipe
  /// the local cache on logout. Boot-time restore uses the boot sequence and
  /// [syncBootCloud] in `hutatsu_app.dart`.
  ///
  /// Like [syncBootCloud], a failing store must never throw out of here: the
  /// only caller fires it with `unawaited` from the BlocListener, so a throw
  /// would escape as an uncaught zone error and abort the rest of the login
  /// sync. Failures are logged and the remaining steps are skipped, exactly
  /// like the boot sync.
  Future<void> onAuthChange(AuthState state) async {
    try {
      await _onAuthChange(state);
    } catch (error, stack) {
      ErrorReporting.logError(error, stack);
    }
  }

  Future<void> _onAuthChange(AuthState state) async {
    if (state.status == AuthStatus.authenticated) {
      await sl<ViewerProfileStore>().loadForUser(
        displayName: state.displayName,
      );
      Future<void> sync() async {
        await sl<MyListStore>().seedCloudIfNeeded();
        await sl<WatchHistory>().seedCloudIfNeeded();
        await _readHistory.seedCloudIfNeeded();
        await sl<CategoryStore>().seedCloudIfNeeded();
        await sl<SeriesGroupStore>().seedCloudIfNeeded();
        await sl<MyListStore>().pullFromCloud();
        await sl<WatchHistory>().pullFromCloud();
        await _readHistory.pullFromCloud();
        await sl<CategoryStore>().pullFromCloud();
        await sl<SeriesGroupStore>().pullFromCloud();
        unawaited(
          _guarded(
            Future.wait([
              sl<MyListStore>().retryPending(),
              sl<WatchHistory>().retryPending(),
              _readHistory.retryPending(),
            ]),
          ),
        );
        if (!sl.isRegistered<AppMode>() ||
            !sl<AppMode>().isTv ||
            tvosProvidersReady) {
          sl<HomeCubit>().load();
        }
      }

      // Subscribed shows and notifications follow the account: adopt it (which
      // wipes another account's leftovers first), then merge both ways.
      final uid = state.user?.id;
      if (uid != null && sl.isRegistered<NotifySync>()) {
        await sl<NotifySync>().adoptUser(uid);
        unawaited(_guarded(sl<NotifySync>().reconcile()));
      }
      if (isAppleTv) {
        unawaited(
          sync().timeout(const Duration(seconds: 20)).catchError((_) {}),
        );
      } else {
        await sync();
      }
    } else if (state.status == AuthStatus.unauthenticated) {
      // Logout wipe (A2): every step runs even if an earlier one
      // failed or hangs, and the report names failed steps instead
      // of silently claiming the device is clean.
      lastLogoutWipeReport = await const LogoutWipeRunner().run([
        // Purge profile caches first: the gate blocks remembered
        // rows synchronously, before the identity reload lands.
        WipeStep(
          name: 'profile_caches',
          category: WipeCategory.accountCache,
          run: () async {
            final result = await ProfileCachePurge.shared.purge(
              ProfileCachePurgeReason.logout,
            );
            if (!result.clean) {
              throw StateError(
                'logout cache purge incomplete: ${result.failures.join(',')}',
              );
            }
          },
        ),
        WipeStep(
          name: 'notifications',
          category: WipeCategory.notification,
          run: () async {
            if (sl.isRegistered<NotifySync>()) {
              await sl<NotifySync>().forgetUser();
            }
          },
        ),
        WipeStep(
          name: 'viewer_profiles',
          category: WipeCategory.accountCache,
          run: () => sl<ViewerProfileStore>().loadForUser(),
        ),
        WipeStep(
          name: 'my_list',
          category: WipeCategory.accountCache,
          run: () => sl<MyListStore>().clearLocal(),
        ),
        WipeStep(
          name: 'watch_history',
          category: WipeCategory.accountCache,
          run: () => sl<WatchHistory>().clearLocal(),
        ),
        WipeStep(
          name: 'read_history',
          category: WipeCategory.accountCache,
          run: () => _readHistory.clearLocal(),
        ),
        WipeStep(
          name: 'categories',
          category: WipeCategory.accountCache,
          run: () => sl<CategoryStore>().clearLocal(),
        ),
        WipeStep(
          name: 'series_groups',
          category: WipeCategory.accountCache,
          run: () => sl<SeriesGroupStore>().clearLocal(),
        ),
        // The sync queue/mirror/conflicts of the signed-out account
        // go with its local cache; the server copy is untouched.
        WipeStep(
          name: 'sync_state',
          category: WipeCategory.syncState,
          run: () async {
            if (sl.isRegistered<SyncEngine>()) {
              await sl<SyncEngine>().clearLoadedUser();
            }
          },
        ),
      ]);
      if (!lastLogoutWipeReport!.isClean) {
        ErrorReporting.logError(
          StateError(lastLogoutWipeReport!.summary),
          StackTrace.current,
        );
      }
    }
  }

  /// Result of the most recent logout wipe; null before the first
  /// unauthenticated transition. Partial failure is named here.
  LogoutWipeReport? lastLogoutWipeReport;
}
