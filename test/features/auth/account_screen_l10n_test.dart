import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/auth/account_screen.dart';
import 'package:hutatsu/features/auth/auth_state.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  testWidgets('account status label follows the app locale (id)',
      (tester) async {
    late String label;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) {
            label = AccountScreen.statusLabel(
              context,
              const AuthState(status: AuthStatus.authenticated),
            );
            return Text(context.l10n.hutatsuAccount);
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Akun Hutatsu'), findsOneWidget);
    expect(label, 'Sudah masuk');
  });

  test('account screen keys resolve in every shipped locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      expect(l10n.hutatsuAccount, isNotEmpty);
      expect(l10n.accountSyncCollectionsSubtitle, isNotEmpty);
      expect(l10n.accountPairTvSubtitle, isNotEmpty);
      expect(l10n.accountExportSubtitle, isNotEmpty);
      expect(l10n.accountDeleteSubtitle, isNotEmpty);
      expect(l10n.signedIn, isNotEmpty);
    }
  });
}
