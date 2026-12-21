import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  test('sync collection keys resolve in every shipped locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      final values = <String>[
        l10n.myList,
        l10n.history,
        l10n.syncCollectionReadingHistory,
        l10n.settingsProfiles,
        l10n.categories,
        l10n.syncCollectionSeriesGroups,
        l10n.syncCollectionSubscriptions,
        l10n.notifications,
        l10n.syncCollectionBackup,
        l10n.libraryLabel,
      ];
      for (final v in values) {
        expect(v.trim(), isNotEmpty, reason: '$locale: $v');
      }
    }
  });

  test('id values are Indonesian, en keeps the old wording', () async {
    final id = await AppLocalizations.delegate.load(const Locale('id'));
    final en = await AppLocalizations.delegate.load(const Locale('en'));
    expect(en.syncCollectionReadingHistory, 'Reading history');
    expect(en.syncCollectionSeriesGroups, 'Series groups');
    expect(en.syncCollectionSubscriptions, 'Subscriptions');
    expect(en.syncCollectionBackup, 'Backup');
    expect(id.syncCollectionReadingHistory, 'Riwayat bacaan');
    expect(id.syncCollectionSeriesGroups, 'Grup seri');
    expect(id.syncCollectionSubscriptions, 'Langganan');
    expect(id.syncCollectionBackup, 'Cadangan');
    expect(id.history, 'Riwayat');
    expect(id.settingsProfiles, 'Profil');
    expect(id.categories, 'Kategori');
    expect(id.notifications, 'Notifikasi');
    expect(id.libraryLabel, 'Pustaka');
  });

  testWidgets('golden render id sync collection labels', (tester) async {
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
                  Text(context.l10n.syncCollectionReadingHistory),
                  const SizedBox(height: 12),
                  Text(context.l10n.syncCollectionSeriesGroups),
                  const SizedBox(height: 12),
                  Text(context.l10n.syncCollectionSubscriptions),
                  const SizedBox(height: 12),
                  Text(context.l10n.syncCollectionBackup),
                  const SizedBox(height: 12),
                  Text(context.l10n.history),
                  const SizedBox(height: 12),
                  Text(context.l10n.libraryLabel),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Riwayat bacaan'), findsOneWidget);
    expect(find.text('Grup seri'), findsOneWidget);
    expect(find.text('Langganan'), findsOneWidget);
    expect(find.text('Cadangan'), findsOneWidget);
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/sync_collection_l10n25_id.png'),
    );
  });
}
