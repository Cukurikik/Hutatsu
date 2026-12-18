// Ronde 4: HutatsuApp listeners/sync extracted into controllers.
// Unit tests for HutatsuAppSyncController in isolation: fakes registered in
// the GetIt container (the repo's DI pattern), no widget needed.

import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/boot/app_sync_controller.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/notify/subscription_checker.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/playback/category_store.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/playback/series_groups.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/stremio/stremio_sync.dart';
import 'package:hutatsu/core/supabase/auth_user.dart';
import 'package:hutatsu/core/zmode/match_store.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/home/cubit/home_cubit.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _user = AuthUser(
  id: EntityId('user-1'),
  name: 'Test user',
  email: 'test@example.com',
);

AuthState _authed() =>
    const AuthState(status: AuthStatus.authenticated, user: _user);

class _FakeAuthCubit extends Cubit<AuthState> implements AuthCubit {
  _FakeAuthCubit([AuthState? state]) : super(state ?? const AuthState());

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeViewerProfileStore implements ViewerProfileStore {
  @override
  EntityId activeId = EntityId('profile-1');
  final calls = <String>[];
  bool throwOnLoad = false;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> loadForUser({
    String displayName = 'Home',
    bool attemptRemote = true,
  }) async {
    if (throwOnLoad) throw StateError('profile load failed');
    calls.add('loadForUser:$displayName');
  }
}

class _FakeMyListStore implements MyListStore {
  final calls = <String>[];
  bool throwOnSeed = false;
  bool throwOnClearLocal = false;
  bool throwOnPullStale = false;
  bool throwOnRetry = false;
  void Function()? onSeed;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> seedCloudIfNeeded() async {
    if (throwOnSeed) throw StateError('seed failed');
    calls.add('seed');
    onSeed?.call();
  }

  bool hangOnPullStale = false;
  bool pullStarted = false;

  @override
  Future<void> pullFromCloudIfStale({
    Duration maxAge = const Duration(hours: 12),
  }) async {
    if (throwOnPullStale) throw StateError('pull failed');
    pullStarted = true;
    if (hangOnPullStale) return Completer<void>().future;
    calls.add('pullStale:$maxAge');
  }

  @override
  Future<void> pullFromCloud({ProfileId? forProfileId}) async => calls.add('pull');

  bool hangOnRetry = false;
  bool retryStarted = false;

  @override
  Future<void> retryPending() async {
    if (throwOnRetry) throw StateError('retry failed');
    retryStarted = true;
    if (hangOnRetry) return Completer<void>().future;
    calls.add('retry');
  }

  @override
  Future<void> clearLocal() async {
    if (throwOnClearLocal) throw StateError('clear failed');
    calls.add('clearLocal');
  }
}

class _FakeWatchHistory implements WatchHistory {
  final calls = <String>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> seedCloudIfNeeded() async => calls.add('seed');

  @override
  Future<void> pullFromCloudIfStale({
    Duration maxAge = const Duration(hours: 12),
  }) async => calls.add('pullStale:$maxAge');

  @override
  Future<void> pullFromCloud({ProfileId? forProfileId}) async => calls.add('pull');

  @override
  Future<void> retryPending() async => calls.add('retry');

  @override
  Future<void> clearLocal() async => calls.add('clearLocal');
}

class _FakeReadHistory implements ReadHistory {
  final calls = <String>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> seedCloudIfNeeded() async => calls.add('seed');

  @override
  Future<void> pullFromCloudIfStale({
    Duration maxAge = const Duration(hours: 12),
  }) async => calls.add('pullStale:$maxAge');

  @override
  Future<void> pullFromCloud({ProfileId? forProfileId}) async => calls.add('pull');

  @override
  Future<void> retryPending() async => calls.add('retry');

  @override
  Future<void> clearLocal() async => calls.add('clearLocal');
}

class _FakeCategoryStore implements CategoryStore {
  final calls = <String>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<bool> seedCloudIfNeeded() async {
    calls.add('seed');
    return true;
  }

  @override
  Future<void> pullFromCloudIfStale({
    Duration maxAge = const Duration(hours: 12),
  }) async => calls.add('pullStale:$maxAge');

  @override
  Future<void> pullFromCloud() async => calls.add('pull');

  @override
  Future<void> clearLocal() async => calls.add('clearLocal');
}

class _FakeSeriesGroupStore implements SeriesGroupStore {
  final calls = <String>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<bool> seedCloudIfNeeded() async {
    calls.add('seed');
    return true;
  }

  @override
  Future<void> pullFromCloudIfStale({
    Duration maxAge = const Duration(hours: 12),
  }) async => calls.add('pullStale:$maxAge');

  @override
  Future<void> pullFromCloud() async => calls.add('pull');

  @override
  Future<void> clearLocal() async => calls.add('clearLocal');
}

class _FakeNotifySync implements NotifySync {
  final calls = <String>[];
  bool throwOnAdopt = false;
  bool throwOnForget = false;
  bool throwOnReconcile = false;
  bool throwOnReconcileIfStale = false;
  void Function()? onReconcileIfStale;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> adoptUser(String uid) async {
    if (throwOnAdopt) throw StateError('adopt failed');
    calls.add('adopt:$uid');
  }

  @override
  Future<void> reconcileIfStale({
    Duration maxAge = const Duration(hours: 6),
  }) async {
    if (throwOnReconcileIfStale) throw StateError('reconcileIfStale failed');
    calls.add('reconcileIfStale');
    onReconcileIfStale?.call();
  }

  @override
  Future<void> reconcile() async {
    if (throwOnReconcile) throw StateError('reconcile failed');
    calls.add('reconcile');
  }

  @override
  Future<void> forgetUser() async {
    if (throwOnForget) throw StateError('forget failed');
    calls.add('forget');
  }
}

class _FakeStremioSync implements StremioSync {
  final calls = <String>[];
  bool throwOnRefresh = false;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> refresh({Duration maxAge = Duration.zero}) async {
    if (throwOnRefresh) throw StateError('refresh failed');
    calls.add('refresh:$maxAge');
  }
}

class _FakeMatchStore implements MatchStore {
  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeResumeStore implements ResumeStore {
  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeHomeCubit extends Cubit<HomeState> implements HomeCubit {
  _FakeHomeCubit() : super(const HomeInitial());

  final calls = <String>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> load({bool reset = false}) async =>
      calls.add('load reset=$reset');
}

class _FakeSubscriptionChecker implements SubscriptionChecker {
  final calls = <String>[];
  bool throwOnCheckAll = false;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> checkAll({
    DateTime? deadline,
    bool Function()? isCancelled,
    bool notifySmart = true,
  }) async {
    calls.add('checkAll');
    if (throwOnCheckAll) throw StateError('check failed');
  }
}

class _FakeSubscriptionStore implements SubscriptionStore {
  final calls = <String>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  List<Subscription> all() {
    calls.add('all');
    return const [];
  }
}

class _FakeEpisodeAlertLog implements EpisodeAlertLog {
  final calls = <String>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> recordPendingFromNative(SubscriptionStore subs) async =>
      calls.add('recordPending');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late HutatsuAppSyncController controller;

  setUp(() async {
    await sl.reset();
    controller = HutatsuAppSyncController();
  });

  tearDown(() async {
    await sl.reset();
  });

  void registerStores({
    AuthState? authState,
    _FakeViewerProfileStore? profiles,
    _FakeMyListStore? myList,
    _FakeWatchHistory? history,
    _FakeReadHistory? reading,
    _FakeCategoryStore? categories,
    _FakeSeriesGroupStore? groups,
    _FakeNotifySync? notify,
    _FakeStremioSync? stremio,
    _FakeHomeCubit? home,
  }) {
    sl.registerSingleton<AuthCubit>(_FakeAuthCubit(authState));
    sl.registerSingleton<ViewerProfileStore>(
      profiles ?? _FakeViewerProfileStore(),
    );
    sl.registerSingleton<MyListStore>(myList ?? _FakeMyListStore());
    sl.registerSingleton<WatchHistory>(history ?? _FakeWatchHistory());
    sl.registerSingleton<ReadHistory>(reading ?? _FakeReadHistory());
    sl.registerSingleton<CategoryStore>(categories ?? _FakeCategoryStore());
    sl.registerSingleton<SeriesGroupStore>(groups ?? _FakeSeriesGroupStore());
    sl.registerSingleton<MatchStore>(_FakeMatchStore());
    sl.registerSingleton<ResumeStore>(_FakeResumeStore());
    if (notify != null) sl.registerSingleton<NotifySync>(notify);
    if (stremio != null) sl.registerSingleton<StremioSync>(stremio);
    if (home != null) sl.registerSingleton<HomeCubit>(home);
  }

  group('syncBootCloud', () {
    test('does nothing when boot is offline', () async {
      final myList = _FakeMyListStore();
      registerStores(authState: _authed(), myList: myList);
      await controller.syncBootCloud(bootOffline: true, isAlive: () => true);
      expect(myList.calls, isEmpty);
    });

    test('does nothing when the widget is gone', () async {
      final myList = _FakeMyListStore();
      registerStores(authState: _authed(), myList: myList);
      await controller.syncBootCloud(bootOffline: false, isAlive: () => false);
      expect(myList.calls, isEmpty);
    });

    test('does nothing when not logged in', () async {
      sl.registerSingleton<AuthCubit>(_FakeAuthCubit());
      await controller.syncBootCloud(bootOffline: false, isAlive: () => true);
      // No stores registered: would throw if the code went past the guard.
    });

    test('seeds, pulls stale, then retries, in order', () async {
      final profiles = _FakeViewerProfileStore();
      final myList = _FakeMyListStore();
      final history = _FakeWatchHistory();
      final reading = _FakeReadHistory();
      final categories = _FakeCategoryStore();
      final groups = _FakeSeriesGroupStore();
      final notify = _FakeNotifySync();
      registerStores(
        authState: _authed(),
        profiles: profiles,
        myList: myList,
        history: history,
        reading: reading,
        categories: categories,
        groups: groups,
        notify: notify,
      );
      await controller.syncBootCloud(bootOffline: false, isAlive: () => true);
      expect(profiles.calls, ['loadForUser:Test user']);
      expect(notify.calls, ['adopt:user-1', 'reconcileIfStale']);
      expect(myList.calls, [
        'seed',
        'pullStale:${HutatsuAppSyncController.syncFreshness}',
        'retry',
      ]);
      expect(history.calls, [
        'seed',
        'pullStale:${HutatsuAppSyncController.syncFreshness}',
        'retry',
      ]);
      expect(reading.calls, [
        'seed',
        'pullStale:${HutatsuAppSyncController.syncFreshness}',
        'retry',
      ]);
      // C5: categories/groups seed absent-only before pulling.
      expect(categories.calls, [
        'seed',
        'pullStale:${HutatsuAppSyncController.syncFreshness}',
      ]);
      expect(groups.calls, [
        'seed',
        'pullStale:${HutatsuAppSyncController.syncFreshness}',
      ]);
    });

    test(
      'stops before pulling when the active profile flips mid-sync',
      () async {
        final profiles = _FakeViewerProfileStore();
        final myList = _FakeMyListStore();
        final history = _FakeWatchHistory();
        // The profile flips while the seed runs, i.e. after profileId was
        // captured: the guard must stop the pull phase.
        myList.onSeed = () => profiles.activeId = EntityId('profile-2');
        registerStores(
          authState: _authed(),
          profiles: profiles,
          myList: myList,
          history: history,
        );
        await controller.syncBootCloud(bootOffline: false, isAlive: () => true);
        expect(myList.calls, ['seed']);
        expect(history.calls, ['seed']);
      },
    );

    test('a failing reconcileIfStale does not escape syncBootCloud', () async {
      // Ronde 15: reconcileIfStale is fired with unawaited inside the try
      // of syncBootCloud, so a throwing callee would escape as an uncaught
      // zone error even though the sync itself continues. The call-site
      // guard must swallow it; the phases after it still run.
      final myList = _FakeMyListStore();
      final notify = _FakeNotifySync()..throwOnReconcileIfStale = true;
      registerStores(
        authState: _authed(),
        myList: myList,
        history: _FakeWatchHistory(),
        reading: _FakeReadHistory(),
        categories: _FakeCategoryStore(),
        groups: _FakeSeriesGroupStore(),
        notify: notify,
      );
      await controller.syncBootCloud(bootOffline: false, isAlive: () => true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(myList.calls, [
        'seed',
        'pullStale:${HutatsuAppSyncController.syncFreshness}',
        'retry',
      ]);
    });

    test('a failing store does not throw out of syncBootCloud', () async {
      // No stores at all beyond auth: the first sl<MyListStore>() throws
      // inside the try, and the controller must swallow it like the old code.
      sl.registerSingleton<AuthCubit>(_FakeAuthCubit(_authed()));
      sl.registerSingleton<ViewerProfileStore>(_FakeViewerProfileStore());
      await controller.syncBootCloud(bootOffline: false, isAlive: () => true);
    });

    test(
      'a hanging retry does not trap boot sync (ronde 16)',
      () async {
        // Ronde 12 audit, dugaan #4: the retry phase of syncBootCloud had
        // no timeout, unlike seed (8s) / pull (6s). On a blackholed network
        // a store's retryPending can hang forever (its RPC never answers),
        // trapping boot sync until the 45s watchdog fires BootErrorScreen.
        // The retry phase must be bounded like the phases around it: a
        // hung retry is logged and boot proceeds, and the entries stay
        // queued for the next resume retry.
        final myList = _FakeMyListStore()..hangOnRetry = true;
        registerStores(
          authState: _authed(),
          myList: myList,
          history: _FakeWatchHistory(),
          reading: _FakeReadHistory(),
          categories: _FakeCategoryStore(),
          groups: _FakeSeriesGroupStore(),
        );
        final stopwatch = Stopwatch()..start();
        await controller.syncBootCloud(bootOffline: false, isAlive: () => true);
        stopwatch.stop();
        expect(myList.retryStarted, isTrue);
        expect(myList.calls, [
          'seed',
          'pullStale:${HutatsuAppSyncController.syncFreshness}',
        ]);
        expect(stopwatch.elapsed, lessThan(const Duration(seconds: 15)));
      },
      timeout: const Timeout(Duration(seconds: 15)),
    );
  });

  group('syncLibrary / syncOnResume', () {
    test('refreshes Stremio but skips stores when logged out', () async {
      final stremio = _FakeStremioSync();
      final myList = _FakeMyListStore();
      sl.registerSingleton<StremioSync>(stremio);
      sl.registerSingleton<AuthCubit>(_FakeAuthCubit());
      sl.registerSingleton<MyListStore>(myList);
      controller.syncOnResume();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(stremio.calls, [
        'refresh:${HutatsuAppSyncController.syncFreshness}',
      ]);
      expect(myList.calls, isEmpty);
    });

    test('pulls stale + retries + reconciles when logged in', () async {
      final stremio = _FakeStremioSync();
      final myList = _FakeMyListStore();
      final history = _FakeWatchHistory();
      final reading = _FakeReadHistory();
      final categories = _FakeCategoryStore();
      final groups = _FakeSeriesGroupStore();
      final notify = _FakeNotifySync();
      registerStores(
        authState: _authed(),
        myList: myList,
        history: history,
        reading: reading,
        categories: categories,
        groups: groups,
        notify: notify,
        stremio: stremio,
      );
      controller.syncLibrary(maxAge: const Duration(minutes: 10));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(myList.calls, ['pullStale:0:10:00.000000', 'retry']);
      expect(history.calls, ['pullStale:0:10:00.000000', 'retry']);
      expect(reading.calls, ['pullStale:0:10:00.000000', 'retry']);
      expect(categories.calls, ['pullStale:0:10:00.000000']);
      expect(groups.calls, ['pullStale:0:10:00.000000']);
      expect(notify.calls, ['reconcileIfStale']);
    });

  test('resume pull failure does not cancel retries or reconcile',
      () async {
    // Ronde 12 audit: one failing pull aborted the whole resume sync --
    // retryPending + reconcile never ran, and the error escaped as an
    // uncaught zone error from the unawaited closure.
    final stremio = _FakeStremioSync();
    final myList = _FakeMyListStore()..throwOnPullStale = true;
    final notify = _FakeNotifySync();
    registerStores(
      authState: _authed(),
      myList: myList,
      history: _FakeWatchHistory(),
      reading: _FakeReadHistory(),
      categories: _FakeCategoryStore(),
      groups: _FakeSeriesGroupStore(),
      notify: notify,
      stremio: stremio,
    );
    controller.syncLibrary(maxAge: const Duration(minutes: 10));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(myList.calls, contains('retry'));
    expect(notify.calls, contains('reconcileIfStale'));
  });

  test('resume retry failure does not cancel reconcile', () async {
    final stremio = _FakeStremioSync();
    final myList = _FakeMyListStore()..throwOnRetry = true;
    final notify = _FakeNotifySync();
    registerStores(
      authState: _authed(),
      myList: myList,
      history: _FakeWatchHistory(),
      reading: _FakeReadHistory(),
      categories: _FakeCategoryStore(),
      groups: _FakeSeriesGroupStore(),
      notify: notify,
      stremio: stremio,
    );
    controller.syncLibrary(maxAge: const Duration(minutes: 10));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(notify.calls, contains('reconcileIfStale'));
  });

  test('resume Stremio refresh failure does not cancel the pull',
      () async {
    final stremio = _FakeStremioSync()..throwOnRefresh = true;
    final myList = _FakeMyListStore();
    registerStores(
      authState: _authed(),
      myList: myList,
      history: _FakeWatchHistory(),
      reading: _FakeReadHistory(),
      categories: _FakeCategoryStore(),
      groups: _FakeSeriesGroupStore(),
      stremio: stremio,
    );
    controller.syncLibrary(maxAge: const Duration(minutes: 10));
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(myList.calls, contains('pullStale:0:10:00.000000'));
  });

  test('a hanging resume retry does not trap reconcile (ronde 17)', () async {
    // Follow-up ronde 16 review LOW-1: the retry phase of syncLibrary had
    // no timeout, like syncBootCloud's retry before ronde 16. A store's
    // retryPending can hang forever on a blackholed network (its RPC never
    // answers); syncLibrary is fire-and-forget, so the hang only delays
    // reconcileIfStale -- but without a bound it delays it forever. The
    // retry phase must be bounded like its syncBootCloud twin (6s): a hung
    // retry is logged and reconcile still runs, and the entries stay
    // queued for the next resume retry.
    final myList = _FakeMyListStore()..hangOnRetry = true;
    final notify = _FakeNotifySync();
    final reconciled = Completer<void>();
    notify.onReconcileIfStale = () {
      if (!reconciled.isCompleted) reconciled.complete();
    };
    registerStores(
      authState: _authed(),
      myList: myList,
      history: _FakeWatchHistory(),
      reading: _FakeReadHistory(),
      categories: _FakeCategoryStore(),
      groups: _FakeSeriesGroupStore(),
      notify: notify,
      stremio: _FakeStremioSync(),
    );
    final stopwatch = Stopwatch()..start();
    controller.syncLibrary(maxAge: const Duration(minutes: 10));
    await reconciled.future;
    stopwatch.stop();
    expect(myList.retryStarted, isTrue);
    expect(myList.calls, ['pullStale:0:10:00.000000']);
    expect(notify.calls, contains('reconcileIfStale'));
    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 15)));
  }, timeout: const Timeout(Duration(seconds: 15)));

  test('a hanging resume pull does not trap reconcile (ronde 19)', () async {
    // Follow-up ronde 17 review LOW-1: the pull phase of syncLibrary had
    // no timeout, unlike its syncBootCloud twin (6s, ronde 16) and the
    // retry phase right below it (6s, ronde 17). A store's
    // pullFromCloudIfStale can hang forever on a blackholed network: the
    // first PostgREST call (MyListRemote.currentVersion) never answers,
    // and pullFromCloud's own catch never fires because the future never
    // completes. syncLibrary is fire-and-forget, so the hang only delays
    // reconcileIfStale -- but without a bound it delays it forever. The
    // pull phase must be bounded like its twins (6s): a hung pull is
    // logged and retry + reconcile still run.
    final myList = _FakeMyListStore()..hangOnPullStale = true;
    final notify = _FakeNotifySync();
    final reconciled = Completer<void>();
    notify.onReconcileIfStale = () {
      if (!reconciled.isCompleted) reconciled.complete();
    };
    registerStores(
      authState: _authed(),
      myList: myList,
      history: _FakeWatchHistory(),
      reading: _FakeReadHistory(),
      categories: _FakeCategoryStore(),
      groups: _FakeSeriesGroupStore(),
      notify: notify,
      stremio: _FakeStremioSync(),
    );
    final stopwatch = Stopwatch()..start();
    controller.syncLibrary(maxAge: const Duration(minutes: 10));
    await reconciled.future;
    stopwatch.stop();
    expect(myList.pullStarted, isTrue);
    expect(myList.calls, contains('retry'));
    expect(notify.calls, contains('reconcileIfStale'));
    expect(stopwatch.elapsed, lessThan(const Duration(seconds: 15)));
  }, timeout: const Timeout(Duration(seconds: 15)));
  });

  group('onAuthChange', () {
    test('login pulls the library and loads Home', () async {
      final profiles = _FakeViewerProfileStore();
      final myList = _FakeMyListStore();
      final history = _FakeWatchHistory();
      final reading = _FakeReadHistory();
      final categories = _FakeCategoryStore();
      final notify = _FakeNotifySync();
      final home = _FakeHomeCubit();
      registerStores(
        profiles: profiles,
        myList: myList,
        history: history,
        reading: reading,
        categories: categories,
        notify: notify,
        home: home,
      );
      await controller.onAuthChange(_authed());
      expect(profiles.calls, ['loadForUser:Test user']);
      expect(notify.calls, ['adopt:user-1', 'reconcile']);
      expect(myList.calls, ['seed', 'pull', 'retry']);
      expect(history.calls, ['seed', 'pull', 'retry']);
      expect(reading.calls, ['seed', 'pull', 'retry']);
      expect(categories.calls, ['seed', 'pull']);
      expect(home.calls, ['load reset=false']);
    });

    test('login pulls series groups too (ronde 12 audit)', () async {
      // Repro for the ronde 12 audit finding: onAuthChange's login sync
      // pulled My List / history / reading / categories but never series
      // groups, so after an in-session login the groups shown were the
      // previous account's (or stale/empty) until the next resume/boot
      // pull -- boot sync and resume sync both pull them.
      final groups = _FakeSeriesGroupStore();
      registerStores(
        profiles: _FakeViewerProfileStore(),
        myList: _FakeMyListStore(),
        history: _FakeWatchHistory(),
        reading: _FakeReadHistory(),
        categories: _FakeCategoryStore(),
        groups: groups,
        notify: _FakeNotifySync(),
        home: _FakeHomeCubit(),
      );
      await controller.onAuthChange(_authed());
      expect(groups.calls, contains('pull'));
    });

    test('logout wipes the local library', () async {
      final profiles = _FakeViewerProfileStore();
      final myList = _FakeMyListStore();
      final history = _FakeWatchHistory();
      final reading = _FakeReadHistory();
      final categories = _FakeCategoryStore();
      final groups = _FakeSeriesGroupStore();
      final notify = _FakeNotifySync();
      registerStores(
        profiles: profiles,
        myList: myList,
        history: history,
        reading: reading,
        categories: categories,
        groups: groups,
        notify: notify,
      );
      await controller.onAuthChange(
        const AuthState(status: AuthStatus.unauthenticated),
      );
      expect(notify.calls, ['forget']);
      expect(profiles.calls, ['loadForUser:Home']);
      expect(myList.calls, ['clearLocal']);
      expect(history.calls, ['clearLocal']);
      expect(reading.calls, ['clearLocal']);
      // Ronde 15: the previous account's groups and categories go too.
      expect(categories.calls, ['clearLocal']);
      expect(groups.calls, ['clearLocal']);
    });

  test('login does not throw when the profile store fails', () async {
    // Ronde 12 audit: onAuthChange had no error guard at all, unlike
    // syncBootCloud -- a failing store aborted the login sync and the
    // error escaped uncaught from the BlocListener's unawaited call.
    final profiles = _FakeViewerProfileStore()..throwOnLoad = true;
    registerStores(
      profiles: profiles,
      myList: _FakeMyListStore(),
      history: _FakeWatchHistory(),
      reading: _FakeReadHistory(),
      categories: _FakeCategoryStore(),
      notify: _FakeNotifySync(),
      home: _FakeHomeCubit(),
    );
    await controller.onAuthChange(_authed());
  });

  test('a failing seed skips the steps after it (ronde 15)', () async {
    // Ronde 12 LOW-3: the F2 tests only locked "does not throw", not the
    // abort semantics the comment promises ("remaining steps are skipped").
    // Seed is the first step of the login sync; when it fails, nothing
    // after it runs -- no pulls, no retry, no Home load -- while the steps
    // before it (profile load, adopt, reconcile) already ran.
    final myList = _FakeMyListStore()..throwOnSeed = true;
    final history = _FakeWatchHistory();
    final notify = _FakeNotifySync();
    final home = _FakeHomeCubit();
    registerStores(
      profiles: _FakeViewerProfileStore(),
      myList: myList,
      history: history,
      reading: _FakeReadHistory(),
      categories: _FakeCategoryStore(),
      notify: notify,
      home: home,
    );
    await controller.onAuthChange(_authed());
    expect(notify.calls, ['adopt:user-1', 'reconcile']);
    expect(myList.calls, isEmpty);
    expect(history.calls, isEmpty);
    expect(home.calls, isEmpty);
  });

  test('login retry failure in the unawaited wait does not escape',
      () async {
    // Ronde 15: the login sync fires retryPending as an unawaited
    // Future.wait, so a throwing callee escapes as an uncaught zone error
    // even though the login sync itself completes (Home still loads). The
    // call-site guard must swallow it.
    final myList = _FakeMyListStore()..throwOnRetry = true;
    final home = _FakeHomeCubit();
    registerStores(
      profiles: _FakeViewerProfileStore(),
      myList: myList,
      history: _FakeWatchHistory(),
      reading: _FakeReadHistory(),
      categories: _FakeCategoryStore(),
      notify: _FakeNotifySync(),
      home: home,
    );
    await controller.onAuthChange(_authed());
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(home.calls, ['load reset=false']);
  });

  test('login reconcile failure does not escape', () async {
    // Ronde 15: same unawaited shape as the retry wait above, for the
    // NotifySync.reconcile() call in the login branch.
    final notify = _FakeNotifySync()..throwOnReconcile = true;
    final home = _FakeHomeCubit();
    registerStores(
      profiles: _FakeViewerProfileStore(),
      myList: _FakeMyListStore(),
      history: _FakeWatchHistory(),
      reading: _FakeReadHistory(),
      categories: _FakeCategoryStore(),
      notify: notify,
      home: home,
    );
    await controller.onAuthChange(_authed());
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(home.calls, ['load reset=false']);
  });

  test('login does not throw when a store seed fails', () async {
    final myList = _FakeMyListStore()..throwOnSeed = true;
    registerStores(
      profiles: _FakeViewerProfileStore(),
      myList: myList,
      history: _FakeWatchHistory(),
      reading: _FakeReadHistory(),
      categories: _FakeCategoryStore(),
      notify: _FakeNotifySync(),
      home: _FakeHomeCubit(),
    );
    await controller.onAuthChange(_authed());
  });

  test('login does not throw when adoptUser fails', () async {
    final notify = _FakeNotifySync()..throwOnAdopt = true;
    registerStores(
      profiles: _FakeViewerProfileStore(),
      myList: _FakeMyListStore(),
      history: _FakeWatchHistory(),
      reading: _FakeReadHistory(),
      categories: _FakeCategoryStore(),
      notify: notify,
      home: _FakeHomeCubit(),
    );
    await controller.onAuthChange(_authed());
  });

  test('logout still wipes every store when one clear fails', () async {
    // Ronde 12 audit: one failing clearLocal skipped the remaining
    // wipes, leaving the previous account's local data behind.
    final myList = _FakeMyListStore()..throwOnClearLocal = true;
    final history = _FakeWatchHistory();
    final reading = _FakeReadHistory();
    final categories = _FakeCategoryStore();
    final groups = _FakeSeriesGroupStore();
    registerStores(
      profiles: _FakeViewerProfileStore(),
      myList: myList,
      history: history,
      reading: reading,
      categories: categories,
      groups: groups,
      notify: _FakeNotifySync(),
    );
    await controller.onAuthChange(
      const AuthState(status: AuthStatus.unauthenticated),
    );
    expect(history.calls, contains('clearLocal'));
    expect(reading.calls, contains('clearLocal'));
    expect(categories.calls, contains('clearLocal'));
    expect(groups.calls, contains('clearLocal'));
  });

  test('logout still wipes the library when forgetUser fails', () async {
    final profiles = _FakeViewerProfileStore();
    final myList = _FakeMyListStore();
    final history = _FakeWatchHistory();
    final reading = _FakeReadHistory();
    final notify = _FakeNotifySync()..throwOnForget = true;
    registerStores(
      profiles: profiles,
      myList: myList,
      history: history,
      reading: reading,
      notify: notify,
    );
    await controller.onAuthChange(
      const AuthState(status: AuthStatus.unauthenticated),
    );
    expect(profiles.calls, contains('loadForUser:Home'));
    expect(myList.calls, contains('clearLocal'));
    expect(history.calls, contains('clearLocal'));
    expect(reading.calls, contains('clearLocal'));
  });

  test('unknown status does nothing', () async {
      final myList = _FakeMyListStore();
      registerStores(myList: myList);
      await controller.onAuthChange(const AuthState());
      expect(myList.calls, isEmpty);
    });
  });

  group('checkSubscriptions / collectNativeAlerts', () {
    test('collectNativeAlerts is a no-op without registrations', () async {
      await controller.collectNativeAlerts();
    });

    test('collectNativeAlerts forwards to the native log', () async {
      final log = _FakeEpisodeAlertLog();
      final subs = _FakeSubscriptionStore();
      sl.registerSingleton<EpisodeAlertLog>(log);
      sl.registerSingleton<SubscriptionStore>(subs);
      await controller.collectNativeAlerts();
      expect(log.calls, ['recordPending']);
    });

    test('checkSubscriptions runs on iPhone (ronde 74)', () async {
      final checker = _FakeSubscriptionChecker();
      final subs = _FakeSubscriptionStore();
      sl.registerSingleton<SubscriptionChecker>(checker);
      sl.registerSingleton<SubscriptionStore>(subs);
      final ios = HutatsuAppSyncController(
        platform: const PlatformInfo.ios(),
      );
      await ios.checkSubscriptions(syncCloudStream: true);
      expect(checker.calls, ['checkAll']);
    });

    test('checkSubscriptions is a no-op off Android/iOS (host test run)', () async {
      final checker = _FakeSubscriptionChecker();
      final subs = _FakeSubscriptionStore();
      sl.registerSingleton<SubscriptionChecker>(checker);
      sl.registerSingleton<SubscriptionStore>(subs);
      await controller.checkSubscriptions(syncCloudStream: true);
      expect(checker.calls, isEmpty);
      expect(subs.calls, isEmpty);
    });

    test('a failed check does not consume the cooldown (ronde 20)', () async {
      final checker = _FakeSubscriptionChecker()..throwOnCheckAll = true;
      final subs = _FakeSubscriptionStore();
      final log = _FakeEpisodeAlertLog();
      sl.registerSingleton<SubscriptionChecker>(checker);
      sl.registerSingleton<SubscriptionStore>(subs);
      sl.registerSingleton<EpisodeAlertLog>(log);
      final android = HutatsuAppSyncController(platform: const PlatformInfo.android());
      await android.checkSubscriptions();
      await android.checkSubscriptions();
      expect(checker.calls, ['checkAll', 'checkAll']);
    });
  });
}
