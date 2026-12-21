import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/auth/account_data_actions.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  testWidgets('export dialog follows the app locale (id)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => runAccountExport(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Ekspor data saya'), findsOneWidget);
    expect(find.textContaining('Membuat file JSON'), findsOneWidget);
    expect(find.text('Export my data'), findsNothing);
    // Cancel: no export service is invoked.
    await tester.tap(find.text('Batal'));
    await tester.pumpAndSettle();
    expect(find.text('Ekspor data saya'), findsNothing);
  });

  test('delete body carries the email in every shipped locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      expect(l10n.accountDeleteBody('a@b.c'), contains('a@b.c'));
      expect(l10n.accountExportTitle, isNotEmpty);
      expect(l10n.accountDeleteMyAccount, isNotEmpty);
    }
  });
}
