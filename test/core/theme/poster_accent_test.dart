import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/poster_accent.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';

void main() {
  group('posterAccentFromDominant', () {
    test('every hue reaches AA contrast against the app background', () {
      for (var hue = 0.0; hue < 360; hue += 10) {
        for (final lightness in [0.15, 0.35, 0.55, 0.8]) {
          final dominant = HSLColor.fromAHSL(1, hue, 0.85, lightness).toColor();
          final accent = posterAccentFromDominant(
            dominant,
            background: AppColors.defaultBg,
          );
          expect(accent, isNotNull, reason: 'hue $hue L $lightness');
          expect(
            contrastRatio(accent!, AppColors.defaultBg),
            greaterThanOrEqualTo(posterAccentMinContrast),
            reason: 'hue $hue L $lightness',
          );
          // Hue is the poster's identity; derivation must not move it.
          expect(
            HSLColor.fromColor(accent).hue,
            closeTo(hue, 2),
            reason: 'hue $hue L $lightness',
          );
        }
      }
    });

    test('dark blue artwork is lifted, not copied raw', () {
      const dominant = Color(0xFF101060);
      final accent = posterAccentFromDominant(
        dominant,
        background: AppColors.defaultBg,
      );
      expect(accent, isNotNull);
      expect(accent, isNot(dominant));
      expect(
        contrastRatio(accent!, AppColors.defaultBg),
        greaterThanOrEqualTo(4.5),
      );
    });

    test('neutral artwork falls back (null), never a grey accent', () {
      for (final dominant in [
        Colors.black,
        Colors.white,
        const Color(0xFF808080),
        const Color(0xFF2A2A2E),
        const Color(0xFFD8D8D8),
      ]) {
        expect(
          posterAccentFromDominant(dominant, background: AppColors.defaultBg),
          isNull,
          reason: '$dominant',
        );
      }
    });

    test('contrastRatio is symmetric and bounded', () {
      expect(contrastRatio(Colors.black, Colors.white), closeTo(21, 0.1));
      expect(contrastRatio(Colors.red, Colors.red), closeTo(1, 0.001));
      expect(
        contrastRatio(Colors.red, Colors.black),
        contrastRatio(Colors.black, Colors.red),
      );
    });
  });

  group('posterAccentAllowed gate', () {
    test('only opt-in adult non-TV non-incognito passes', () {
      expect(
        posterAccentAllowed(
          optIn: true,
          isTv: false,
          isKids: false,
          incognito: false,
        ),
        isTrue,
      );
      for (final blocked in [
        (optIn: false, isTv: false, isKids: false, incognito: false),
        (optIn: true, isTv: true, isKids: false, incognito: false),
        (optIn: true, isTv: false, isKids: true, incognito: false),
        (optIn: true, isTv: false, isKids: false, incognito: true),
      ]) {
        expect(
          posterAccentAllowed(
            optIn: blocked.optIn,
            isTv: blocked.isTv,
            isKids: blocked.isKids,
            incognito: blocked.incognito,
          ),
          isFalse,
          reason: '$blocked',
        );
      }
    });
  });

  group('ThemeController poster accent', () {
    late Directory dir;
    final savedAccent = AppColors.accent;
    final savedBg = AppColors.bg;

    setUpAll(() async {
      dir = await Directory.systemTemp.createTemp('poster_accent_test');
      Hive.init(dir.path);
      await ThemeController.init();
    });

    setUp(() async {
      IncognitoMode.notifier.value = false;
      await ThemeController.setPosterAccent(false);
      await ThemeController.applyProfileTheme(
        accentColor: null,
        materialYou: false,
        amoled: false,
        isKids: false,
      );
      AppColors.bg = AppColors.defaultBg;
    });

    tearDownAll(() async {
      IncognitoMode.notifier.value = false;
      await ThemeController.setPosterAccent(false);
      AppColors.accent = savedAccent;
      AppColors.bg = savedBg;
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('off by default: artwork changes nothing', () {
      expect(ThemeController.posterAccent, isFalse);
      ThemeController.applyPosterArtwork(
        const Color(0xFF2040C0),
        isTv: false,
      );
      expect(ThemeController.activePosterAccent, isNull);
    });

    test('opt-in adult phone: accent follows artwork, neutral restores',
        () async {
      await ThemeController.setPosterAccent(true);
      ThemeController.applyPosterArtwork(
        const Color(0xFF2040C0),
        isTv: false,
      );
      final active = ThemeController.activePosterAccent;
      expect(active, isNotNull);
      expect(AppColors.accent, active);
      expect(
        contrastRatio(active!, AppColors.bg),
        greaterThanOrEqualTo(4.5),
      );
      expect(ThemeController.accentLabel, 'Poster');
      // Similar artwork (hue within hysteresis) keeps the same accent
      // instead of rebuilding the app for an invisible move.
      ThemeController.applyPosterArtwork(
        const Color(0xFF2444C8),
        isTv: false,
      );
      expect(ThemeController.activePosterAccent, active);
      // Neutral poster: fall back to the chosen accent.
      ThemeController.applyPosterArtwork(
        const Color(0xFF808080),
        isTv: false,
      );
      expect(ThemeController.activePosterAccent, isNull);
    });

    test('TV fallback: chosen accent always wins on television', () async {
      await ThemeController.setPosterAccent(true);
      ThemeController.applyPosterArtwork(
        const Color(0xFFC02040),
        isTv: true,
      );
      expect(ThemeController.activePosterAccent, isNull);
    });

    test('Kids profile refuses and clears a previous accent', () async {
      await ThemeController.setPosterAccent(true);
      ThemeController.applyPosterArtwork(
        const Color(0xFFC02040),
        isTv: false,
      );
      expect(ThemeController.activePosterAccent, isNotNull);
      await ThemeController.applyProfileTheme(
        accentColor: null,
        materialYou: false,
        amoled: false,
        isKids: true,
      );
      expect(ThemeController.activePosterAccent, isNull);
      ThemeController.applyPosterArtwork(
        const Color(0xFFC02040),
        isTv: false,
      );
      expect(ThemeController.activePosterAccent, isNull);
    });

    test('incognito refuses, and turning it on clears at once', () async {
      await ThemeController.setPosterAccent(true);
      ThemeController.applyPosterArtwork(
        const Color(0xFF20C060),
        isTv: false,
      );
      expect(ThemeController.activePosterAccent, isNotNull);
      IncognitoMode.notifier.value = true;
      expect(ThemeController.activePosterAccent, isNull);
      ThemeController.applyPosterArtwork(
        const Color(0xFF20C060),
        isTv: false,
      );
      expect(ThemeController.activePosterAccent, isNull);
    });

    test('opt-out and manual accent pick restore chosen accent', () async {
      await ThemeController.setPosterAccent(true);
      ThemeController.applyPosterArtwork(
        const Color(0xFFC06020),
        isTv: false,
      );
      expect(ThemeController.activePosterAccent, isNotNull);
      await ThemeController.setPosterAccent(false);
      expect(ThemeController.activePosterAccent, isNull);

      await ThemeController.setPosterAccent(true);
      ThemeController.applyPosterArtwork(
        const Color(0xFFC06020),
        isTv: false,
      );
      expect(ThemeController.activePosterAccent, isNotNull);
      await ThemeController.setAccent(const Color(0xFF4D8DFF));
      expect(ThemeController.activePosterAccent, isNull);
      expect(AppColors.accent, const Color(0xFF4D8DFF));
    });
  });
}
