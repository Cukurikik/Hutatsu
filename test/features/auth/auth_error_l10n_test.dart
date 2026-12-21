import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/l10n/l10n.dart';
import 'package:hutatsu/l10n/ui_strings.dart';

void main() {
  const cubitMessages = <String>[
    'Sign-in verification is not configured correctly',
    'Could not load sign-in options. '
        'Check your connection and try again.',
    'Check your email to confirm your account, then sign in.',
    'Too many reset emails. Please try again later.',
    'Could not send the reset email',
    'Please confirm your email first, then sign in.',
    'Could not sign in. If this is your first time on the new '
        'server, create your account again.',
    'An account with this email may already exist. Try signing in.',
    'Choose a stronger password.',
  ];

  test('every cubit auth message localizes (id), none stays English',
      () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('id'));
    for (final message in cubitMessages) {
      final localized = localizeAuthError(l10n, message);
      expect(localized, isNotNull);
      expect(localized, isNotEmpty);
      expect(localized, isNot(message), reason: message);
    }
    expect(
      localizeAuthError(l10n, 'Please confirm your email first, then sign in.'),
      'Konfirmasi email dulu, lalu masuk.',
    );
    expect(
      localizeAuthError(l10n, 'Could not send the reset email'),
      'Tidak bisa mengirim email reset',
    );
  });

  test('auth error keys resolve in every shipped locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      expect(l10n.authVerificationMisconfigured, isNotEmpty);
      expect(l10n.authLoadSignInOptionsFailed, isNotEmpty);
      expect(l10n.authCheckEmailConfirm, isNotEmpty);
      expect(l10n.authTooManyResetEmails, isNotEmpty);
      expect(l10n.authResetEmailFailed, isNotEmpty);
      expect(l10n.authConfirmEmailFirst, isNotEmpty);
      expect(l10n.authReconnectNewServer, isNotEmpty);
      expect(l10n.authAccountMayExist, isNotEmpty);
      expect(l10n.authChooseStrongerPassword, isNotEmpty);
    }
  });

  test('unknown server message passes through, null stays null', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('id'));
    expect(localizeAuthError(l10n, null), isNull);
    expect(localizeAuthError(l10n, 'server says no'), 'server says no');
  });

  testWidgets('localized auth error renders (id golden)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: Text(
                localizeAuthError(
                  context.l10n,
                  'Please confirm your email first, then sign in.',
                )!,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Konfirmasi email dulu, lalu masuk.'), findsOneWidget);
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/auth_error_l10n_id.png'),
    );
  });
}
