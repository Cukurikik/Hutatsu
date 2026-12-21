import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/l10n/l10n.dart';

void main() {
  test('settings sisa keys resolve in every shipped locale', () async {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = await AppLocalizations.delegate.load(locale);
      final values = <String>[
        l10n.settingsWatchTracking,
        l10n.settingsActivitySharing,
        l10n.settingsDiscordPresenceSubtitle,
        l10n.contentWarningsTitle,
        l10n.contentWarningsSubtitle,
        l10n.watchPartyPresenceSubtitle,
        l10n.discordLoginIncomplete,
        l10n.discordLoginFailed,
        l10n.trackerAutoSyncBlurb('AniList'),
        l10n.authGifTooLarge,
        l10n.authGifReadFailed,
        l10n.authPhotoFromGallery,
        l10n.authAnimatedGifFile,
        l10n.readerLeftToRight,
        l10n.readerRightToLeft,
        l10n.readerFitContain,
        l10n.readerFitWidth,
        l10n.readerFitHeight,
        l10n.readerFitOriginal,
        l10n.readerFitSmart,
        l10n.readerColorBlack,
        l10n.readerColorWhite,
        l10n.readerColorGray,
        l10n.readerColorSepia,
        l10n.readerColorDark,
        l10n.readerColorPaper,
        l10n.readerFilterGrayscale,
        l10n.readerFilterInvert,
        l10n.readerLandscape,
        l10n.readerFontSerif,
      ];
      expect(values, hasLength(30));
      for (final v in values) {
        expect(v, isNotEmpty, reason: '$locale');
      }
      expect(l10n.trackerAutoSyncBlurb('AniList'), contains('AniList'));
    }
  });

  test('id values are Indonesian, not the old English', () async {
    final l10n = await AppLocalizations.delegate.load(const Locale('id'));
    expect(l10n.settingsWatchTracking, 'Pelacakan tontonan');
    expect(l10n.contentWarningsTitle, 'Peringatan konten');
    expect(l10n.readerLeftToRight, 'Kiri ke kanan');
    expect(l10n.readerRightToLeft, 'Kanan ke kiri');
    expect(l10n.authGifReadFailed, 'Tidak bisa membaca file GIF itu.');
    expect(l10n.discordLoginFailed, isNot('Discord login failed'));
  });

  testWidgets('golden render id settings sisa labels', (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('id'));
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(l10n.settingsWatchTracking),
              Text(l10n.contentWarningsTitle),
              Text(l10n.readerLeftToRight),
              Text(l10n.authPhotoFromGallery),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Pelacakan tontonan'), findsOneWidget);
    expect(find.text('Peringatan konten'), findsOneWidget);
    await expectLater(
      find.byType(Column),
      matchesGoldenFile('goldens/settings_sisa_l10n_id.png'),
    );
  });
}
