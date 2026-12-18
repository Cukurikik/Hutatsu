import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/supabase/auth_user.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/profiles/viewer_profile_home_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  late Directory directory;
  late _TestViewerProfileStore profiles;
  late _TestAuthCubit auth;
  late List<RouteSettings> pushed;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('profile_v2');
    Hive.init(directory.path);
    await ViewerProfileStore.init();
    profiles = _TestViewerProfileStore();
    await profiles.loadForUser();
    auth = _TestAuthCubit();
    pushed = [];
    await GetIt.instance.reset();
    GetIt.instance
      ..registerSingleton<AppMode>(const AppMode(isTv: false))
      ..registerSingleton<ViewerProfileStore>(profiles)
      ..registerSingleton<AuthCubit>(auth);
  });

  tearDown(() async {
    await auth.close();
    await GetIt.instance.reset();
    await Hive.deleteFromDisk();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  Widget app({Locale? locale}) => BlocProvider<AuthCubit>.value(
    value: auth,
    child: MaterialApp(
      locale: locale,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      onGenerateRoute: (settings) {
        if (settings.name == AppRoutes.myList ||
            settings.name == AppRoutes.history) {
          pushed.add(settings);
          return MaterialPageRoute<void>(
            settings: settings,
            builder: (_) => const Scaffold(body: Text('captured-route')),
          );
        }
        return AppRoutes.onGenerateRoute(settings);
      },
      home: const ViewerProfileHomeScreen(),
    ),
  );

  Future<void> tapKey(WidgetTester tester, String key) async {
    final finder = find.byKey(ValueKey(key));
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> popCaptured(WidgetTester tester) async {
    Navigator.of(tester.element(find.text('captured-route'))).pop();
    await tester.pumpAndSettle();
  }

  testWidgets('stats are tappable and open My List with the right status', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tapKey(tester, 'profile-stat-saved');
    expect(pushed, hasLength(1));
    expect(pushed.single.name, AppRoutes.myList);
    expect(
      (pushed.single.arguments! as MyListRouteArgs).initialStatus,
      isNull,
    );
    await popCaptured(tester);

    await tapKey(tester, 'profile-stat-in-progress');
    expect(pushed, hasLength(2));
    expect(
      (pushed.last.arguments! as MyListRouteArgs).initialStatus,
      WatchStatus.watching,
    );
    await popCaptured(tester);

    await tapKey(tester, 'profile-stat-completed');
    expect(pushed, hasLength(3));
    expect(
      (pushed.last.arguments! as MyListRouteArgs).initialStatus,
      WatchStatus.completed,
    );
    await popCaptured(tester);
  });

  testWidgets('stats expose button semantics with label and value', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(
      tester.getSemantics(find.byKey(const ValueKey('profile-stat-saved'))),
      isSemantics(
        label: 'My List: 0',
        isButton: true,
        hasTapAction: true,
      ),
    );
    expect(
      tester.getSemantics(
        find.byKey(const ValueKey('profile-stat-in-progress')),
      ),
      isSemantics(
        label: 'In progress: 0',
        isButton: true,
        hasTapAction: true,
      ),
    );
    // Tap targets are at least 48dp tall.
    for (final key in [
      'profile-stat-saved',
      'profile-stat-in-progress',
      'profile-stat-completed',
      'profile-bio-entry',
    ]) {
      expect(
        tester.getSize(find.byKey(ValueKey(key))).height,
        greaterThanOrEqualTo(48),
        reason: key,
      );
    }
    handle.dispose();
  });

  testWidgets('My List and History tiles open their routes', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('profile-mylist-entry')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('profile-history-entry')),
      findsOneWidget,
    );
    // Downloads is device-global (not profile-scoped), so no tile here.
    expect(
      find.byKey(const ValueKey('profile-downloads-entry')),
      findsNothing,
    );

    await tapKey(tester, 'profile-mylist-entry');
    expect(pushed.single.name, AppRoutes.myList);
    expect(pushed.single.arguments, isA<MyListRouteArgs>());
    await popCaptured(tester);

    await tapKey(tester, 'profile-history-entry');
    expect(pushed, hasLength(2));
    expect(pushed.last.name, AppRoutes.history);
    await popCaptured(tester);
  });

  testWidgets('Indonesian locale shows Indonesian profile labels', (
    tester,
  ) async {
    await tester.pumpWidget(app(locale: const Locale('id')));
    await tester.pumpAndSettle();

    expect(find.text('Tambahkan bio'), findsOneWidget);
    expect(find.text('Add a bio'), findsNothing);
    expect(find.text('Sedang berlangsung'), findsOneWidget);
    expect(find.text('In progress'), findsNothing);
    expect(find.text('Riwayat'), findsOneWidget);
    expect(find.byTooltip('Edit profil'), findsOneWidget);
    expect(find.byTooltip('Pengaturan'), findsOneWidget);
  });

  testWidgets('Arabic RTL locale renders without overflow', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(app(locale: const Locale('ar')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('profile-history-entry')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('الريموت'), findsOneWidget);
  });

  testWidgets('large text scale renders stats and tiles without overflow', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData.fromView(
          tester.view,
        ).copyWith(textScaler: const TextScaler.linear(2)),
        child: app(locale: const Locale('de')),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(const ValueKey('profile-history-entry')),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

class _TestViewerProfileStore extends ViewerProfileStore {
  @override
  Future<void> switchTo(ProfileId profileId) async {
    active.value = profiles.firstWhere(
      (profile) => profile.id == EntityId(profileId),
    );
    revision.value++;
  }
}

class _TestAuthCubit extends Cubit<AuthState> implements AuthCubit {
  _TestAuthCubit()
    : super(
        const AuthState(
          status: AuthStatus.authenticated,
          user: AuthUser(
            id: EntityId('user-1'),
            name: 'Test user',
            email: 'test@example.com',
          ),
        ),
      );

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}