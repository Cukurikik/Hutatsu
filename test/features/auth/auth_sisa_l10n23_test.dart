import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/l10n/l10n.dart';
import 'package:hutatsu/l10n/ui_strings.dart';

void main() {
  test('wired auth keys resolve in every shipped locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      final values = <String>[
        l10n.resetPasswordBody,
        l10n.libraryIsntSavedReconnect,
        l10n.trackersSynced('AniList'),
        l10n.scanToLogInWith('AniList'),
        l10n.authCompleteSignInFailed,
      ];
      for (final v in values) {
        expect(v, isNotEmpty, reason: '$locale');
      }
      expect(l10n.trackersSynced('AniList'), contains('AniList'));
      expect(l10n.scanToLogInWith('AniList'), contains('AniList'));
    }
  });

  test('id values are Indonesian, not the old hardcoded English', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('id'));
    expect(
      l10n.resetPasswordBody,
      'Masukkan email akunmu dan kami akan mengirim tautan untuk membuat kata sandi baru.',
    );
    expect(l10n.trackersSynced('AniList'), 'Pelacak tersinkron: AniList');
    expect(l10n.scanToLogInWith('AniList'), contains('Pindai untuk masuk'));
    expect(l10n.libraryIsntSavedReconnect, contains('Pustakamu belum'));
    expect(
      localizeAuthError(
        l10n,
        "Couldn't complete sign-in. Get a new code and try again.",
      ),
      'Tidak bisa menyelesaikan masuk. Ambil kode baru dan coba lagi.',
    );
    expect(localizeAuthError(l10n, 'server says no'), 'server says no');
    expect(localizeAuthError(l10n, null), isNull);
  });

  testWidgets('golden render id wired auth strings', (tester) async {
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
                  Text(context.l10n.resetPasswordBody),
                  const SizedBox(height: 12),
                  Text(context.l10n.libraryIsntSavedReconnect),
                  const SizedBox(height: 12),
                  Text(context.l10n.trackersSynced('AniList, MyAnimeList')),
                  const SizedBox(height: 12),
                  Text(context.l10n.scanToLogInWith('AniList')),
                  const SizedBox(height: 12),
                  Text(
                    localizeAuthError(
                      context.l10n,
                      "Couldn't complete sign-in. Get a new code and try again.",
                    )!,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.textContaining('Masukkan email akunmu'), findsOneWidget);
    expect(find.textContaining('Pelacak tersinkron'), findsOneWidget);
    await expectLater(
      find.byType(Scaffold),
      matchesGoldenFile('goldens/auth_sisa_l10n23_id.png'),
    );
  });
}
