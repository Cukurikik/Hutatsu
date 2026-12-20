import 'dart:math' as math;

import 'package:flutter/material.dart';

/// WCAG contrast ratio between two opaque colours, 1.0 (identical) to
/// 21.0 (black on white).
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final lighter = math.max(la, lb);
  final darker = math.min(la, lb);
  return (lighter + 0.05) / (darker + 0.05);
}

/// Minimum contrast a poster-derived accent must keep against the app
/// background. The accent is drawn as text, icons and focus rings on that
/// background, so it is held to the WCAG AA body-text bar (4.5:1), not
/// the weaker large-text bar.
const double posterAccentMinContrast = 4.5;

/// Below this HSL saturation the artwork is effectively neutral (grey,
/// near-black, near-white). A grey "accent" reads as disabled UI, so
/// neutral artwork yields no poster accent and the chosen accent stays.
const double posterAccentMinSaturation = 0.18;

/// Derives an accent colour from a poster's [dominant] colour, or null
/// when the artwork cannot supply one safely (neutral artwork, or no
/// lightness of that hue reaches [posterAccentMinContrast] against
/// [background]). Null always means "keep the user's chosen accent" —
/// the fallback is the normal theme, never a washed-out guess.
///
/// Hue is preserved exactly; saturation is lifted into a readable band
/// and lightness is raised step by step until the contrast bar is met.
/// Dark hues (deep blue, purple) therefore come out lighter than the
/// poster, which is the point: the poster can be moody, the focus ring
/// may not.
Color? posterAccentFromDominant(
  Color dominant, {
  required Color background,
}) {
  final hsl = HSLColor.fromColor(dominant);
  if (hsl.saturation < posterAccentMinSaturation) return null;
  final saturation = hsl.saturation.clamp(0.45, 0.92);
  var lightness = hsl.lightness.clamp(0.42, 0.68);
  while (lightness <= 0.86) {
    final candidate = hsl
        .withSaturation(saturation)
        .withLightness(lightness)
        .toColor();
    if (contrastRatio(candidate, background) >= posterAccentMinContrast) {
      return candidate;
    }
    lightness += 0.02;
  }
  return null;
}

/// Whether a poster accent may be applied at all right now.
///
/// Fail-closed on every axis:
/// * [optIn] — the user explicitly turned "Poster accent" on (default
///   off; the background tint toggle does not imply this one).
/// * [isTv] — weak-TV fallback: televisions keep the chosen accent.
///   Accent churn per hero rotation costs a full theme rebuild and
///   moves the D-pad focus colour under the viewer's eyes, so TV is
///   excluded outright rather than degraded.
/// * [isKids] — Kids profiles never derive theme colours from artwork.
/// * [incognito] — incognito derives nothing from what is being viewed
///   and keeps no trace of it in the theme.
bool posterAccentAllowed({
  required bool optIn,
  required bool isTv,
  required bool isKids,
  required bool incognito,
}) =>
    optIn && !isTv && !isKids && !incognito;
