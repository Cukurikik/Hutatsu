import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/auth/auth_connection_screen.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  test('auth sisa 22 keys resolve in every shipped locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      final values = <String>[
        l10n.authAlreadyHaveAccount,
        l10n.authCouldNotRestoreNames,
        l10n.authCouldNotOpenProviderSignIn('Discord'),
        l10n.authCouldNotLoadOtherSignIn,
        l10n.authOrContinueWith,
        l10n.authLibraryBackupIncomplete,
        l10n.authLibrarySyncIncomplete,
        l10n.authSessionExpiredReconnect('a@b.c'),
        l10n.authConnectionReady,
        l10n.authCheckingConnection,
        l10n.authAllSetWelcomeBack,
        l10n.authCouldntFinishConnecting,
        l10n.authGettingThingsReady,
        l10n.authSavedDataStillHere,
        l10n.authAccountListsStay,
        l10n.authTrackerConnectStartFailed,
        l10n.authTrackerConnectReadFailed,
      ];
      expect(values, hasLength(17));
      for (final v in values) {
        expect(v, isNotEmpty, reason: '$locale');
      }
      expect(l10n.authCouldNotOpenProviderSignIn('Discord'), contains('Discord'));
      expect(l10n.authSessionExpiredReconnect('a@b.c'), contains('a@b.c'));
    }
  });

  test('id values are Indonesian, not the old English', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('id'));
    expect(l10n.authAlreadyHaveAccount, 'Sudah punya akun?');
    expect(l10n.authAllSetWelcomeBack, 'Semua siap. Selamat datang kembali!');
    expect(l10n.authLibrarySyncIncomplete, isNot(contains('Library sync')));
    expect(l10n.authOrContinueWith, 'atau lanjutkan dengan');
  });

  testWidgets('golden render id auth connection ready', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: AuthConnectionScreen(
          phase: AuthConnectionPhase.ready,
          showContinue: true,
          onContinue: () {},
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Semua siap. Selamat datang kembali!'), findsOneWidget);
    expect(find.text('Lanjutkan'), findsOneWidget);
    await expectLater(
      find.byType(AuthConnectionScreen),
      matchesGoldenFile('goldens/auth_sisa_l10n22_id.png'),
    );
  });
}
