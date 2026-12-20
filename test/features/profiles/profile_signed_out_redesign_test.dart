// Redesign lanjutan (UI-OWNER-DESIGNS §1.1): Profile yang belum masuk.
// Sebelumnya tombol Masuk adalah SecondaryButton; kini PrimaryButton putih
// (label hitam), ditemani tombol Daftar (alur sign-up yang sudah ada), dan
// "Bantuan Masuk" dihapus karena tidak punya layar tujuan (Q3).

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/ui/buttons.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/auth/login_providers.dart';
import 'package:hutatsu/features/profiles/viewer_profile_home_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory directory;
  late _TestViewerProfileStore profiles;
  late _TestAuthCubit auth;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('profile_signed_out');
    Hive.init(directory.path);
    await ViewerProfileStore.init();
    profiles = _TestViewerProfileStore();
    await profiles.loadForUser();
    auth = _TestAuthCubit();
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

  Future<void> pumpSignedOut(WidgetTester tester) async {
    await tester.pumpWidget(
      BlocProvider<AuthCubit>.value(
        value: auth,
        child: MaterialApp(onGenerateRoute: AppRoutes.onGenerateRoute,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('id'),
          home: ViewerProfileHomeScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('signed-out profile shows Belum masuk, Masuk pill and Daftar',
      (tester) async {
    await pumpSignedOut(tester);

    expect(find.text('Profil'), findsOneWidget);
    expect(find.text('Belum masuk'), findsOneWidget);
    expect(
      find.text('Sinkronkan daftar, riwayat & melanjutkan menonton'),
      findsOneWidget,
    );
    expect(find.text('Masuk'), findsOneWidget);
    expect(find.text('Daftar'), findsOneWidget);
    // "Bantuan Masuk" had no destination screen and was removed (Q3).
    expect(find.textContaining('Bantuan'), findsNothing);
    // No premium claim anywhere (Q8): the app has no premium tier.
    expect(find.textContaining('premium', findRichText: true), findsNothing);
  });

  testWidgets('Masuk is the white PrimaryButton with a black label',
      (tester) async {
    await pumpSignedOut(tester);

    final button = tester.widget<PrimaryButton>(
      find.ancestor(
        of: find.text('Masuk'),
        matching: find.byType(PrimaryButton),
      ),
    );
    expect(button.label, 'Masuk');
    final label = tester.widget<Text>(find.text('Masuk'));
    expect(label.style?.color, Colors.black);
    final fill = find.ancestor(
      of: find.text('Masuk'),
      matching: find.byWidgetPredicate(
        (w) =>
            w is DecoratedBox &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).color == Colors.white,
      ),
    );
    expect(fill, findsOneWidget);
  });

  testWidgets('tapping Masuk opens the existing login screen',
      (tester) async {
    await pumpSignedOut(tester);

    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    expect(find.text('Selamat datang kembali'), findsOneWidget);
  });

  testWidgets('tapping Daftar opens the existing sign-up screen',
      (tester) async {
    await pumpSignedOut(tester);

    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();
    // The sign-up screen carries the label twice on purpose: the 32pt
    // screen title and the 16pt submit button (auth_screens.dart).
    expect(find.text('Buat akun'), findsNWidgets(2));
  });
}

class _TestViewerProfileStore extends ViewerProfileStore {
  @override
  Future<void> switchTo(ProfileId profileId) async {
    active.value = profiles.firstWhere((profile) => profile.id == EntityId(profileId));
    revision.value++;
  }
}

class _TestAuthCubit extends Cubit<AuthState> implements AuthCubit {
  _TestAuthCubit()
      : super(const AuthState(status: AuthStatus.unauthenticated));

  // The login/signup screens ask which providers are enabled.
  @override
  Future<List<LoginProvider>> enabledLoginProviders() async => const [];

  @override
  Future<LoginProvidersResult> loginProvidersResult() async =>
      const LoginProvidersResult(providers: []);

  @override
  Future<bool> loginWithProvider(LoginProvider provider) async => false;

  @override
  bool get captchaConfigured => false;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
