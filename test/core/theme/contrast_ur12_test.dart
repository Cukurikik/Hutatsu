import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/theme/app_theme.dart';
import 'package:hutatsu/core/theme/contrast.dart';
import 'package:hutatsu/core/theme/theme_controller.dart';

/// Deuteranopia simulation (Vienot-style matrix) so the status
/// palette is pinned by simulated distance, not by eye.
List<double> _deuter(Color c) {
  final rgb = [c.r * 255, c.g * 255, c.b * 255];
  const m = [
    [0.625, 0.375, 0.0],
    [0.7, 0.3, 0.0],
    [0.0, 0.3, 0.7],
  ];
  return [
    for (final row in m) row[0] * rgb[0] + row[1] * rgb[1] + row[2] * rgb[2],
  ];
}

double _deuterDistance(Color a, Color b) {
  final sa = _deuter(a);
  final sb = _deuter(b);
  var sum = 0.0;
  for (var i = 0; i < 3; i++) {
    sum += math.pow(sa[i] - sb[i], 2).toDouble();
  }
  return math.sqrt(sum);
}

void main() {
  final stockSurfaces = <String, Color>{
    'bg': AppColors.defaultBg,
    'surface': AppColors.defaultSurface,
    'surface2': AppColors.defaultSurface2,
    'amoledBg': ThemeController.amoledBg,
    'amoledSurface': ThemeController.amoledSurface,
    'amoledSurface2': ThemeController.amoledSurface2,
  };

  group('UR12 text tokens', () {
    test('primary/secondary/tertiary pass AA on every stock surface', () {
      for (final entry in stockSurfaces.entries) {
        for (final text in [
          AppColors.textPrimary,
          AppColors.textSecondary,
          AppColors.textTertiary,
        ]) {
          expect(
            Contrast.ratio(text, entry.value),
            greaterThanOrEqualTo(Contrast.aaText),
            reason: '$text on ${entry.key}',
          );
        }
      }
    });

    test('tertiary stays a step below secondary (hierarchy kept)', () {
      expect(
        Contrast.ratio(AppColors.textTertiary, AppColors.defaultBg),
        lessThan(Contrast.ratio(AppColors.textSecondary, AppColors.defaultBg)),
      );
    });

    test('high-contrast tokens pass AAA-ish on bg', () {
      expect(
        Contrast.ratio(
          AppColors.textTertiaryHighContrast,
          AppColors.defaultBg,
        ),
        greaterThan(7),
      );
    });
  });

  group('UR12 accent on dark', () {
    test('every preset reads as text on bg and surface untouched', () {
      for (final (name, color) in ThemeController.accentPresets) {
        expect(
          Contrast.ratio(color, AppColors.defaultBg),
          greaterThanOrEqualTo(Contrast.aaText),
          reason: name,
        );
        expect(
          Contrast.ratio(color, AppColors.defaultSurface),
          greaterThanOrEqualTo(Contrast.aaText),
          reason: name,
        );
        // The floor must not shift a stock preset's identity.
        expect(
          Contrast.ensureMinContrast(color, AppColors.defaultBg),
          color,
          reason: name,
        );
      }
    });

    test('onAccent passes AA on every preset (white did not)', () {
      for (final (name, color) in ThemeController.accentPresets) {
        expect(
          Contrast.ratio(Contrast.bestOn(color), color),
          greaterThanOrEqualTo(Contrast.aaText),
          reason: name,
        );
        expect(Contrast.bestOn(color), Colors.black, reason: name);
      }
    });

    test('a near-black custom accent is lightened, hue kept', () {
      const picked = Color(0xFF1A0508); // near-black red
      final floored = Contrast.ensureMinContrast(
        picked,
        AppColors.defaultBg,
      );
      expect(
        Contrast.ratio(floored, AppColors.defaultBg),
        greaterThanOrEqualTo(Contrast.aaText),
      );
      expect(
        HSLColor.fromColor(floored).hue,
        closeTo(HSLColor.fromColor(picked).hue, 2),
      );
    });

    test('accentText passes AA even on surface2 for the reddest preset', () {
      final previous = AppColors.accent;
      addTearDown(() => AppColors.accent = previous);
      for (final (name, color) in ThemeController.accentPresets) {
        AppColors.accent = color;
        expect(
          Contrast.ratio(AppColors.accentText, AppColors.defaultSurface2),
          greaterThanOrEqualTo(Contrast.aaText),
          reason: name,
        );
        expect(AppColors.onAccent, Colors.black, reason: name);
      }
    });
  });

  group('UR12 TV focus ring', () {
    test('neutral ring is far above the non-text floor everywhere', () {
      for (final entry in stockSurfaces.entries) {
        expect(
          Contrast.ratio(AppColors.focusRing, entry.value),
          greaterThan(10),
          reason: entry.key,
        );
      }
    });

    test('accent ring is opaque and floored for every preset', () {
      final previous = AppColors.accent;
      addTearDown(() => AppColors.accent = previous);
      for (final (name, color) in ThemeController.accentPresets) {
        AppColors.accent = color;
        final ring = AppColors.focusRingAccent;
        expect(ring.a, 1.0, reason: name);
        expect(
          Contrast.ratio(ring, AppColors.defaultSurface2),
          greaterThanOrEqualTo(3.5),
          reason: name,
        );
      }
    });
  });

  group('UR12 colourblind-safe status', () {
    test('success/warning/danger all pass AA on bg and surface2', () {
      for (final status in [
        AppColors.success,
        AppColors.warning,
        AppColors.danger,
      ]) {
        expect(
          Contrast.ratio(status, AppColors.defaultBg),
          greaterThanOrEqualTo(Contrast.aaText),
        );
        expect(
          Contrast.ratio(status, AppColors.defaultSurface2),
          greaterThanOrEqualTo(Contrast.aaText),
        );
      }
    });

    test('deuteranopia distance beats the old palette', () {
      // Old: success 0xFF35C759 vs warning 0xFFE0A33A = ~147
      // (same simulation). The success↔accent floor was >170 when
      // the default accent was mark-red; the owner-chosen Deep
      // Ocean accent is blue, so green success sits ~61 away under
      // deuteranopia and no green keeps both >200 from warning and
      // >170 from blue. The floor below still guards against the
      // two collapsing into one simulated colour; status call
      // sites never rely on colour alone.
      expect(
        _deuterDistance(AppColors.success, AppColors.warning),
        greaterThan(200),
      );
      expect(
        _deuterDistance(AppColors.success, AppColors.defaultAccent),
        greaterThan(50),
      );
      expect(
        _deuterDistance(AppColors.danger, AppColors.warning),
        greaterThan(35),
      );
    });

    test('success and warning no longer share one luminance', () {
      final gap =
          (Contrast.luminance(AppColors.warning) -
                  Contrast.luminance(AppColors.success))
              .abs();
      expect(gap, greaterThan(0.1));
    });
  });

  group('UR12 AMOLED / pure black', () {
    test('background is true black, card steps separate monotonically', () {
      expect(ThemeController.amoledBg, const Color(0xFF000000));
      expect(
        Contrast.luminance(ThemeController.amoledSurface),
        greaterThan(Contrast.luminance(ThemeController.amoledBg)),
      );
      expect(
        Contrast.luminance(ThemeController.amoledSurface2),
        greaterThan(Contrast.luminance(ThemeController.amoledSurface)),
      );
      // Each step separates better than the old 1.08:1.
      expect(
        Contrast.ratio(
          ThemeController.amoledSurface,
          ThemeController.amoledBg,
        ),
        greaterThan(1.1),
      );
      expect(
        Contrast.ratio(
          ThemeController.amoledSurface2,
          ThemeController.amoledSurface,
        ),
        greaterThan(1.1),
      );
    });
  });

  group('UR12 light palette foundation (not wired yet)', () {
    test('light text tokens pass AA on every light surface', () {
      for (final surface in [
        AppColors.lightBg,
        AppColors.lightSurface,
        AppColors.lightSurface2,
      ]) {
        for (final text in [
          AppColors.lightTextPrimary,
          AppColors.lightTextSecondary,
          AppColors.lightTextTertiary,
          AppColors.lightAccent,
        ]) {
          expect(
            Contrast.ratio(text, surface),
            greaterThanOrEqualTo(Contrast.aaText),
          );
        }
      }
      expect(
        Contrast.ratio(Colors.white, AppColors.lightAccent),
        greaterThanOrEqualTo(Contrast.aaText),
      );
    });
  });

  group('J Deep Ocean tokens (owner 2026-12-27)', () {
    test('owner palette values are pinned exactly', () {
      expect(AppColors.defaultBg, const Color(0xFF04121F));
      expect(AppColors.defaultSurface, const Color(0xFF0A2236));
      expect(AppColors.defaultSurface2, const Color(0xFF12314D));
      expect(AppColors.textPrimary, const Color(0xFFF0F9FF));
      expect(AppColors.textSecondary, const Color(0xFF9FC3DE));
      expect(AppColors.defaultAccent, const Color(0xFF0EA5E9));
      expect(AppColors.star, const Color(0xFFFFC53D));
      expect(AppColors.textTertiary, const Color(0xFF7FA8C4));
      expect(AppColors.hairline, const Color(0x1F7DD3FC));
      expect(AppColors.scrim.colors, const [
        Color(0xF204121F),
        Color(0x0004121F),
      ]);
      // accentSoft stays a derived 15% tint of the accent.
      expect(
        AppColors.accentSoft,
        AppColors.accent.withValues(alpha: 0.15),
      );
    });

    test('accent and star read on every stock surface', () {
      for (final entry in stockSurfaces.entries) {
        expect(
          Contrast.ratio(AppColors.defaultAccent, entry.value),
          greaterThanOrEqualTo(Contrast.aaText),
          reason: 'accent on ${entry.key}',
        );
        expect(
          Contrast.ratio(AppColors.star, entry.value),
          greaterThanOrEqualTo(Contrast.aaText),
          reason: 'star on ${entry.key}',
        );
      }
    });
  });

  group('UR12 theme wiring', () {
    test('scheme roles come from tokens, not Material defaults', () {
      final theme = buildAppTheme();
      final scheme = theme.colorScheme;
      expect(scheme.brightness, Brightness.dark);
      expect(scheme.secondary, AppColors.accent);
      expect(scheme.onSecondary, AppColors.onAccent);
      expect(scheme.error, AppColors.danger);
      expect(scheme.onSurface, AppColors.textPrimary);
      expect(scheme.surfaceContainerHigh, AppColors.surface2);
      expect(theme.scaffoldBackgroundColor, AppColors.bg);
    });

    test('switch ON thumb is onAccent, not white-on-accent', () {
      final theme = buildAppTheme();
      final thumb = theme.switchTheme.thumbColor!.resolve({
        WidgetState.selected,
      });
      expect(thumb, AppColors.onAccent);
      expect(
        Contrast.ratio(thumb!, AppColors.accent),
        greaterThanOrEqualTo(Contrast.aaText),
      );
    });
  });
}
