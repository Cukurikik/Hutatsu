import 'dart:math' as math;

import 'package:flutter/material.dart';

/// WCAG 2.x contrast maths for the theme layer (UR12).
///
/// Pure functions, no state: the token tests pin every stock colour
/// pair against these, and [ThemeController] floors a user-picked
/// accent through [ensureMinContrast] so a near-black custom accent
/// can never vanish into the dark background.
abstract final class Contrast {
  /// WCAG AA for normal text.
  static const double aaText = 4.5;

  /// WCAG AA for large text and non-text UI (focus rings, icons).
  static const double aaLargeOrUi = 3.0;

  /// Relative luminance (WCAG 2.x), 0 for black, 1 for white.
  /// Alpha is ignored: callers composite translucent colours first.
  static double luminance(Color color) {
    double channel(double v) =>
        v <= 0.04045 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
    return 0.2126 * channel(color.r) +
        0.7152 * channel(color.g) +
        0.0722 * channel(color.b);
  }

  /// Contrast ratio between two opaque colours, 1.0–21.0.
  static double ratio(Color a, Color b) {
    final la = luminance(a);
    final lb = luminance(b);
    final hi = math.max(la, lb);
    final lo = math.min(la, lb);
    return (hi + 0.05) / (lo + 0.05);
  }

  /// Black or white, whichever reads better on [background].
  /// Every stock accent preset takes black (white on them is
  /// 1.79–3.76:1, black is 5.59:1 or better).
  static Color bestOn(Color background) =>
      ratio(Colors.black, background) >= ratio(Colors.white, background)
      ? Colors.black
      : Colors.white;

  /// [color] adjusted until it reaches [minRatio] against
  /// [background], moving HSL lightness away from the background
  /// (lighten on dark, darken on light) so hue and saturation —
  /// the colour's identity — survive. A colour that already passes
  /// is returned untouched, so stock presets never shift.
  static Color ensureMinContrast(
    Color color,
    Color background, {
    double minRatio = aaText,
  }) {
    if (ratio(color, background) >= minRatio) return color;
    final hsl = HSLColor.fromColor(color);
    final lighten = luminance(background) < 0.5;
    // 100 steps of 1% lightness always reach pure white/black,
    // whose ratio against any background is the maximum possible.
    for (var step = 1; step <= 100; step++) {
      final lightness = lighten
          ? math.min(1.0, hsl.lightness + step * 0.01)
          : math.max(0.0, hsl.lightness - step * 0.01);
      final candidate = hsl.withLightness(lightness).toColor();
      if (ratio(candidate, background) >= minRatio) return candidate;
      if (lightness == 0.0 || lightness == 1.0) return candidate;
    }
    return lighten ? Colors.white : Colors.black;
  }
}
