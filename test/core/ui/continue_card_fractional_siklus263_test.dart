import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/continue_card.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  group('formatContinueSubtitle fractional episodeNumber siklus263', () {
    // A fractional special (4.5) must not be truncated into the whole
    // episode before it: without a title it used to read 'Episode 4',
    // colliding with the real episode 4, and with a season it read
    // 'S2 E4.5 · Episode 4' — two different numbers in one subtitle.
    test('fractional number keeps its fraction in every shape', () {
      expect(formatContinueSubtitle(en, episodeNumber: 4.5), 'Ep 4.5');
      expect(formatContinueSubtitle(en, episodeNumber: 0.5), 'Ep 0.5');
      expect(
        formatContinueSubtitle(en, seasonNumber: 2, episodeNumber: 4.5),
        'S2 E4.5 · Ep 4.5',
      );
      expect(
        formatContinueSubtitle(
          en,
          episodeNumber: 4.5,
          episodeTitle: 'The Duel',
        ),
        'Ep 4.5 · The Duel',
      );
      expect(
        formatContinueSubtitle(
          en,
          seasonNumber: 2,
          episodeNumber: 4.5,
          episodeTitle: 'The Duel',
        ),
        'S2 E4.5 · The Duel',
      );
    });

    test('whole and non-finite numbers keep their exact subtitle', () {
      expect(formatContinueSubtitle(en, episodeNumber: 4), 'Episode 4');
      expect(
        formatContinueSubtitle(en, seasonNumber: 2, episodeNumber: 5),
        'S2 E5 · Episode 5',
      );
      expect(
        formatContinueSubtitle(en, episodeNumber: 4, episodeTitle: 'The Duel'),
        'Ep 4 · The Duel',
      );
      expect(formatContinueSubtitle(en, episodeNumber: double.nan), isNull);
      expect(
        formatContinueSubtitle(en, episodeNumber: double.infinity),
        isNull,
      );
      expect(formatContinueSubtitle(en, episodeTitle: 'The Duel'), 'The Duel');
      expect(formatContinueSubtitle(en), isNull);
    });
  });
}
