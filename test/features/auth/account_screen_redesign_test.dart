// Redesign lanjutan (UI-OWNER-DESIGNS §1.9): Hutatsu account yang belum
// masuk — avatar solid surface2 + ring hairline, subteks "Belum ada akun
// terhubung", dan baris Masuk dengan ikon aksen.

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/app_mode.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/features/auth/account_screen.dart';
import 'package:hutatsu/features/auth/auth_cubit.dart';
import 'package:hutatsu/features/auth/login_providers.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

class _SignedOutAuthCubit extends Cubit<AuthState> implements AuthCubit {
  _SignedOutAuthCubit()
      : super(const AuthState(status: AuthStatus.unauthenticated));

  // The login screen asks which providers are enabled; none are.
  @override
  Future<List<LoginProvider>> enabledLoginProviders() async => const [];

  @override
  Future<LoginProvidersResult> loginProvidersResult() async =>
      const LoginProvidersResult(providers: []);

  @override
  Future<bool> loginWithProvider(LoginProvider provider) async => false;

  // Captcha is unconfigured in this build, so no widget renders.
  @override
  bool get captchaConfigured => false;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory directory;
  late _SignedOutAuthCubit auth;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('account_redesign');
    Hive.init(directory.path);
    auth = _SignedOutAuthCubit();
    await GetIt.instance.reset();
    GetIt.instance
      ..registerSingleton<AppMode>(const AppMode(isTv: false))
      ..registerSingleton<AuthCubit>(auth);
  });

  tearDown(() async {
    await auth.close();
    await GetIt.instance.reset();
    await Hive.deleteFromDisk();
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  Future<void> pumpAccount(WidgetTester tester) async {
    // AccountScreen itself reads AuthCubit via sl (explicit `bloc:`), so
    // it renders without a provider — but the LoginScreen pushed by the
    // Masuk row uses a bare BlocBuilder<AuthCubit, AuthState>, which needs
    // a Provider<AuthCubit> above the Navigator, i.e. above MaterialApp.
    // Without it the tap throws ProviderNotFoundError (CI #17).
    await tester.pumpWidget(
      BlocProvider<AuthCubit>.value(
        value: auth,
        child: MaterialApp(onGenerateRoute: AppRoutes.onGenerateRoute,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('id'),
          home: AccountScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('signed-out account shows Belum masuk + Belum ada akun terhubung',
      (tester) async {
    await pumpAccount(tester);

    expect(find.text('Hutatsu account'), findsOneWidget);
    expect(find.text('Belum masuk'), findsOneWidget);
    expect(find.text('Belum ada akun terhubung'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);
    expect(
      find.text('Sinkronkan daftar, riwayat & melanjutkan menonton'),
      findsOneWidget,
    );
    expect(find.text('Cadangan & Pemulihan'), findsOneWidget);
  });

  testWidgets('signed-out avatar is a solid surface2 disc with a hairline ring',
      (tester) async {
    await pumpAccount(tester);

    final avatar = tester.widget<CircleAvatar>(
      find.byWidgetPredicate(
        (w) =>
            w is CircleAvatar &&
            w.child is Icon &&
            (w.child as Icon).icon == Icons.person_outline_rounded,
      ),
    );
    expect(avatar.backgroundColor, AppColors.surface2);
    expect(avatar.foregroundColor, AppColors.textSecondary);
    final ring = find.ancestor(
      of: find.byWidget(avatar),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Container &&
            w.decoration is BoxDecoration &&
            (w.decoration as BoxDecoration).shape == BoxShape.circle &&
            (w.decoration as BoxDecoration).border is Border &&
            ((w.decoration as BoxDecoration).border as Border).top.color ==
                AppColors.hairline,
      ),
    );
    expect(ring, findsOneWidget);
  });

  testWidgets('Masuk row carries the accent icon', (tester) async {
    await pumpAccount(tester);

    final icon = tester.widget<Icon>(find.byIcon(Icons.login_rounded));
    expect(icon.color, AppColors.accent);
  });

  testWidgets('tapping Masuk opens the existing login screen',
      (tester) async {
    await pumpAccount(tester);

    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    expect(find.text('Selamat datang kembali'), findsOneWidget);
  });
}
