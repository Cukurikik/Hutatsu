// Detail accessibility helpers: the muted text colour and accent fill
// must keep WCAG AA contrast, and the spoken episode/chapter status
// must say what the dimming, check mark and progress bar only imply.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/features/detail/detail_a11y.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

void main() {
  group('detailContrastRatio', () {
    test('white on black is 21:1, same colour is 1:1', () {
      expect(detailContrastRatio(Colors.white, Colors.black), closeTo(21, 0.1));
      expect(detailContrastRatio(Colors.white, Colors.white), closeTo(1, 0.01));
    });

    test('detailMutedText passes AA on every Detail surface', () {
      for (final bg in [
        AppColors.defaultBg,
        AppColors.defaultSurface,
        AppColors.defaultSurface2,
      ]) {
        expect(
          detailContrastRatio(detailMutedText, bg),
          greaterThanOrEqualTo(4.5),
          reason: 'muted text on $bg',
        );
      }
      // The tertiary token it replaces did not.
      expect(
        detailContrastRatio(AppColors.textTertiary, AppColors.defaultSurface2),
        lessThan(4.5),
      );
    });
  });

  group('detailAccentFill', () {
    test('default accent is darkened until white text passes AA', () {
      final fill = detailAccentFill(AppColors.defaultAccent);
      expect(fill, isNot(AppColors.defaultAccent));
      expect(
        detailContrastRatio(Colors.white, fill),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('a light user accent is darkened too', () {
      final fill = detailAccentFill(const Color(0xFFFFD60A));
      expect(
        detailContrastRatio(Colors.white, fill),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('an already-dark accent is returned untouched', () {
      const dark = Color(0xFF1D4ED8);
      expect(detailAccentFill(dark), dark);
    });
  });

  group('detailUnitStatusLabel', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final id = lookupAppLocalizations(const Locale('id'));

    test('watched, in progress and not watched are distinct', () {
      expect(
        detailUnitStatusLabel(
          en,
          done: true,
          inProgress: false,
          fraction: 1,
        ),
        'Watched',
      );
      expect(
        detailUnitStatusLabel(
          en,
          done: false,
          inProgress: true,
          fraction: 0.45,
        ),
        '45% watched',
      );
      expect(
        detailUnitStatusLabel(
          en,
          done: false,
          inProgress: false,
          fraction: 0,
        ),
        'Not watched',
      );
    });

    test('resume, filler and bookmarked marks are spoken', () {
      expect(
        detailUnitStatusLabel(
          en,
          done: false,
          inProgress: true,
          fraction: 0.5,
          resume: true,
          filler: true,
          bookmarked: true,
        ),
        '50% watched, Continue, FILLER, Bookmarked',
      );
    });

    test('reading uses read wording, localized', () {
      expect(
        detailUnitStatusLabel(
          id,
          done: true,
          inProgress: false,
          fraction: 1,
          reading: true,
        ),
        'Sudah dibaca',
      );
      expect(
        detailUnitStatusLabel(
          id,
          done: false,
          inProgress: false,
          fraction: 0,
          reading: true,
        ),
        'Belum dibaca',
      );
    });
  });
}
