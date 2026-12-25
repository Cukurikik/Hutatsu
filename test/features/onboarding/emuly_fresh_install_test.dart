// Emuly 21 Dec 2026 fresh-install FAIL regression tests:
// 1. Fresh install stopped at a login wall, then onboarding; Home
//    never appeared. Zero input must hand off straight to the app.
// 2. Configured Supabase providers were invisible on that first
//    screen because OnbAccountPage never rendered
//    LoginProviderSection (only the standalone login screen did).
// 3. Skip for now awaited Hive writes with no timeout; with local
//    storage broken it hung forever. Leaving is now bounded.
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/personal/personal_setup.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/supabase/auth_user.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/auth/login_providers.dart';
import 'package:hutatsu/features/onboarding/onboarding_pages.dart';
import 'package:hutatsu/features/onboarding/onboarding_screen.dart';
import 'package:hutatsu/features/onboarding/personal_setup_page.dart';
import 'package:hutatsu/l10n/l10n.dart';

class _FakeCubit extends AuthCubit {
  _FakeCubit(this.enabled) : super(SupabaseService());
  final List<LoginProvider> enabled;
  @override
  Future<List<LoginProvider>> enabledLoginProviders() async => enabled;
  void signInForTest() => emit(
    AuthState(
      status: AuthStatus.authenticated,
      user: AuthUser(
        id: EntityId('user-1'),
        name: 'Tester',
        email: 't@example.com',
      ),
    ),
  );
}

/// A store whose writes never complete: the Emuly broken-storage shape.
class _HangingStore extends PersonalSetupStore {
  _HangingStore(super.context);
  @override
  Future<bool> markSkipped() => Completer<bool>().future;
  @override
  Future<bool> saveGenres(List<String> picks) => Completer<bool>().future;
}

PersonalSetupContext _context() => PersonalSetupContext(
  identityOf: () =>
      PersonalIdentity(ownerKey: 'guest', profileId: kDefaultProfileId),
  identityLoaded: () => true,
  incognitoOn: () => false,
  signedIn: () => false,
);

Widget _app(Widget home, _FakeCubit cubit) => BlocProvider<AuthCubit>.value(
  value: cubit,
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  ),
);

void main() {
  late Directory tmp;
  late _FakeCubit cubit;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('emuly_fresh');
    Hive.init(tmp.path);
    await Hive.openBox(ActiveSourceCubit.boxName);
    cubit = _FakeCubit(const [LoginProvider.discord, LoginProvider.x]);
    sl.registerSingleton<AppMode>(const AppMode(isTv: false));
    sl.registerSingleton<AuthCubit>(cubit);
  });

  tearDown(() async {
    await sl.reset();
    await cubit.close();
    await Hive.close();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  testWidgets('fresh install hands off with zero input, no login wall', (
    tester,
  ) async {
    var done = false;
    // No taps, no typing: the hand-off happens by itself. Pump in
    // the real zone so the flag write (real Hive IO) can land.
    await tester.runAsync(() async {
      await tester.pumpWidget(
        _app(OnboardingScreen(onDone: () => done = true), cubit),
      );
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pump();
    expect(done, isTrue);
    await expectLater(
      find.byType(OnboardingScreen),
      matchesGoldenFile('goldens/emuly_fresh_install.png'),
    );
    expect(find.byType(TextField), findsNothing);
    expect(find.textContaining('Continue without'), findsNothing);
    expect(find.textContaining('Continue with'), findsNothing);
    // The done flag persisted, so the next launch goes straight in.
    expect(isOnboarded(), isTrue);
  });

  testWidgets('replay account page shows only configured providers', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    var next = false;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: OnbAccountPage(active: true, onNext: () => next = true),
        ),
        cubit,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 700));
    // The logo row's asset images decode asynchronously; without
    // precaching, the golden capture races the wordmark decode
    // and intermittently captures it missing (0.44% diff).
    await tester.runAsync(() async {
      final ctx = tester.element(find.byType(OnbAccountPage));
      await precacheImage(const AssetImage('assets/icon/logo_mark.png'), ctx);
      await precacheImage(const AssetImage('assets/icon/wordmark.png'), ctx);
    });
    await tester.pump();
    expect(find.text('Continue with Discord'), findsOneWidget);
    expect(find.text('Continue with X'), findsOneWidget);
    expect(find.textContaining('Continue without'), findsOneWidget);
    await expectLater(
      find.byType(OnbAccountPage),
      matchesGoldenFile('goldens/emuly_login_providers.png'),
    );
    // Provider sign-in landing advances onboarding instead of popping
    // the shell route (popOnSignIn: false).
    cubit.signInForTest();
    await tester.pump();
    expect(next, isTrue);
    expect(find.byType(OnbAccountPage), findsOneWidget);
  });

  testWidgets('skip never hangs on a stuck storage write', (tester) async {
    tester.view.physicalSize = const Size(1440, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    var done = false;
    await tester.pumpWidget(
      _app(
        Scaffold(
          body: PersonalSetupPage(
            active: true,
            onNext: () => done = true,
            context: _context(),
            store: _HangingStore(_context()),
            trackers: const [],
            genres: const ['Action', 'Comedy'],
          ),
        ),
        cubit,
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await expectLater(
      find.byType(PersonalSetupPage),
      matchesGoldenFile('goldens/emuly_onboarding_skip.png'),
    );
    await tester.ensureVisible(find.text('Skip for now'));
    await tester.tap(find.text('Skip for now'));
    await tester.pump();
    // Leaves at once; the stuck write continues in the background.
    expect(done, isTrue);
    // Let the bounded background write time out before teardown.
    await tester.pump(const Duration(seconds: 3));
  });
}
