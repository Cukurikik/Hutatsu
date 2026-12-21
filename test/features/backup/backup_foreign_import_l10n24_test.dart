import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  test('foreign import keys resolve in every shipped locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      final values = <String>[
        l10n.foreignImportUnavailableNoProfile,
        l10n.foreignImportUnavailableIncognito,
        l10n.foreignImportSubtitleKidsBlocked,
        l10n.foreignImportSubtitleToggleOff,
        l10n.foreignImportSubtitleToggleOn,
        l10n.backupFileTooLargeToImport,
        l10n.backupCouldNotReadThatFile,
        l10n.importFromAnotherAppQuestion,
        l10n.importFromAnotherApp,
        l10n.addEntriesLabel,
        l10n.foreignImportPreviewCounts(3, 1, 2, 4, 5, 15),
        l10n.backupProfileChangedPreviewAgain,
        l10n.importWasNotApplied,
        l10n.foreignImportAddedReport(3, 1, 5),
      ];
      for (final v in values) {
        expect(v.trim(), isNotEmpty, reason: '$locale: $v');
      }
      final counts = l10n.foreignImportPreviewCounts(3, 1, 2, 4, 5, 15);
      for (final n in ['3', '1', '2', '4', '5', '15']) {
        expect(counts, contains(n), reason: '$locale counts');
      }
      expect(l10n.foreignImportAddedReport(3, 1, 5), contains('3'));
    }
  });

  test('id values are Indonesian, en keeps the old wording', () async {
    final id = await AppLocalizations.delegate.load(const Locale('id'));
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    expect(en.importFromAnotherApp, 'Import from another app');
    expect(en.backupFileTooLargeToImport, 'That file is too large to import.');
    expect(id.importFromAnotherApp, 'Impor dari aplikasi lain');
    expect(id.addEntriesLabel, 'Tambahkan entri');
    expect(id.foreignImportPreviewCounts(3, 1, 2, 4, 5, 15),
        contains('3 entri siap ditambahkan'));
    expect(id.foreignImportAddedReport(3, 1, 5),
        'Ditambahkan 3, sudah ada 1, diblokir 5.');
    expect(id.importFromAnotherApp, isNot(en.importFromAnotherApp));
  });

  testWidgets('golden render id foreign import strings', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('id'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(context.l10n.importFromAnotherApp),
                  const SizedBox(height: 12),
                  Text(context.l10n.foreignImportSubtitleToggleOff),
                  const SizedBox(height: 12),
                  Text(context.l10n.foreignImportPreviewCounts(3, 1, 2, 4, 5, 15)),
                  const SizedBox(height: 12),
                  Text(context.l10n.foreignImportAddedReport(3, 1, 5)),
                  const SizedBox(height: 12),
                  Text(context.l10n.addEntriesLabel),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Impor dari aplikasi lain'), findsOneWidget);
    expect(find.textContaining('Ditambahkan 3'), findsOneWidget);
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/backup_foreign_import_l10n24_id.png'),
    );
  });
}
