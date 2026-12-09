// Ronde 4: HutatsuApp listeners/sync extracted into controllers.
// Unit tests for HutatsuAppSyncController in isolation: fakes registered in
// the GetIt container (the repo's DI pattern), no widget needed.

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/boot/app_sync_controller.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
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

const _user = AuthUser(
  id: 'user-1',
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
  String activeId = 'profile-1';
  final calls = <String>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> loadForUser({
    String displayName = 'Home',
    bool attemptRemote = true,
  }) async {
    calls.add('loadForUser:$displayName');
  }
}

class _FakeMyListStore implements MyListStore {
  final calls = <String>[];
  void Function()? onSeed;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> seedCloudIfNeeded() async {
    calls.add('seed');
    onSeed?.call();
  }

  @override
  Future<void> pullFromCloudIfStale({
    Duration maxAge = const Duration(hours: 12),
  }) async => calls.add('pullStale:$maxAge');

  @override
  Future<void> pullFromCloud({String? forProfileId}) async => calls.add('pull');

  @override
  Future<void> retryPending() async => calls.add('retry');

  @override
  Future<void> clearLocal() async => calls.add('clearLocal');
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
  Future<void> pullFromCloud({String? forProfileId}) async => calls.add('pull');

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
  Future<void> pullFromCloud({String? forProfileId}) async => calls.add('pull');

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
  Future<void> pullFromCloudIfStale({
    Duration maxAge = const Duration(hours: 12),
  }) async => calls.add('pullStale:$maxAge');

  @override
  Future<void> pullFromCloud() async => calls.add('pull');
}

class _FakeSeriesGroupStore implements SeriesGroupStore {
  final calls = <String>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> pullFromCloudIfStale({
    Duration maxAge = const Duration(hours: 12),
  }) async => calls.add('pullStale:$maxAge');
}

class _FakeNotifySync implements NotifySync {
  final calls = <String>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> adoptUser(String uid) async => calls.add('adopt:$uid');

  @override
  Future<void> reconcileIfStale({
    Duration maxAge = const Duration(hours: 6),
  }) async => calls.add('reconcileIfStale');

  @override
  Future<void> reconcile() async => calls.add('reconcile');

  @override
  Future<void> forgetUser() async => calls.add('forget');
}

class _FakeStremioSync implements StremioSync {
  final calls = <String>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> refresh({Duration maxAge = Duration.zero}) async =>
      calls.add('refresh:$maxAge');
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
  _FakeHomeCubit() : super(const HomeState());

  final calls = <String>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> load({bool reset = false}) async =>
      calls.add('load reset=$reset');
}

class _FakeSubscriptionChecker implements SubscriptionChecker {
  final calls = <String>[];

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<void> checkAll() async => calls.add('checkAll');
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
      expect(categories.calls, [
        'pullStale:${HutatsuAppSyncController.syncFreshness}',
      ]);
      expect(groups.calls, [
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
        myList.onSeed = () => profiles.activeId = 'profile-2';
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

    test('a failing store does not throw out of syncBootCloud', () async {
      // No stores at all beyond auth: the first sl<MyListStore>() throws
      // inside the try, and the controller must swallow it like the old code.
      sl.registerSingleton<AuthCubit>(_FakeAuthCubit(_authed()));
      sl.registerSingleton<ViewerProfileStore>(_FakeViewerProfileStore());
      await controller.syncBootCloud(bootOffline: false, isAlive: () => true);
    });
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
      expect(categories.calls, ['pull']);
      expect(home.calls, ['load reset=false']);
    });

    test('logout wipes the local library', () async {
      final profiles = _FakeViewerProfileStore();
      final myList = _FakeMyListStore();
      final history = _FakeWatchHistory();
      final reading = _FakeReadHistory();
      final notify = _FakeNotifySync();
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
      expect(notify.calls, ['forget']);
      expect(profiles.calls, ['loadForUser:Home']);
      expect(myList.calls, ['clearLocal']);
      expect(history.calls, ['clearLocal']);
      expect(reading.calls, ['clearLocal']);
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

    test('checkSubscriptions is a no-op off Android (host test run)', () async {
      final checker = _FakeSubscriptionChecker();
      final subs = _FakeSubscriptionStore();
      sl.registerSingleton<SubscriptionChecker>(checker);
      sl.registerSingleton<SubscriptionStore>(subs);
      await controller.checkSubscriptions(syncCloudStream: true);
      expect(checker.calls, isEmpty);
      expect(subs.calls, isEmpty);
    });
  });
}
