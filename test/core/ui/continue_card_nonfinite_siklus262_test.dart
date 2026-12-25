import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/continue_card.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  group('formatContinueSubtitle non-finite episodeNumber siklus262', () {
    test('non-finite number is unnumbered, exactly like null', () {
      for (final n in [
        double.infinity,
        double.negativeInfinity,
        double.nan,
      ]) {
        expect(formatContinueSubtitle(en, episodeNumber: n), isNull);
        expect(
          formatContinueSubtitle(en, episodeNumber: n, episodeTitle: 'The Duel'),
          'The Duel',
        );
        expect(
          formatContinueSubtitle(en, seasonNumber: 2, episodeNumber: n),
          isNull,
        );
        expect(
          formatContinueSubtitle(
            en,
            seasonNumber: 2,
            episodeNumber: n,
            episodeTitle: 'The Duel',
          ),
          'The Duel',
        );
      }
    });

    test('finite numbers keep their exact subtitle', () {
      expect(formatContinueSubtitle(en, episodeNumber: 4), 'Episode 4');
      expect(
        formatContinueSubtitle(en, episodeNumber: 4, episodeTitle: 'The Duel'),
        'Ep 4 · The Duel',
      );
      expect(
        formatContinueSubtitle(en, seasonNumber: 2, episodeNumber: 5),
        'S2 E5 · Episode 5',
      );
      expect(
        formatContinueSubtitle(en, episodeNumber: 4.5, episodeTitle: 'The Duel'),
        'Ep 4.5 · The Duel',
      );
      expect(formatContinueSubtitle(en, episodeTitle: 'The Duel'), 'The Duel');
      expect(formatContinueSubtitle(en), isNull);
    });
  });
}
