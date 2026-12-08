import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart';

import '../theme/app_colors.dart';

/// Glass settings for the liquid dock (+ its hamburger menu).
///
/// [opaque] is the Reduce Transparency fallback: a solid surface instead of
/// glass, so the dock stays legible when the platform (or the user, via
/// Increase Contrast — the closest [MediaQuery] signal this Flutter version
/// exposes; there is no `reduceTransparency` flag in [MediaQueryData]) asks
/// translucency to go away. Callers pass it in; this file never reads
/// [MediaQuery] itself so the settings stay unit-testable.
LiquidGlassSettings liquidNavGlassSettings(
  double tint, {
  bool extraBlur = true,
  double glassVisibility = 0,
  bool opaque = false,
}) {
  if (opaque) {
    return LiquidGlassSettings(
      // Solid surface, no refraction: the dock reads as a normal bar.
      glassColor: AppColors.surface,
      bodyMode: GlassBodyMode.clear,
      blur: 0,
      thickness: 0,
      chromaticAberration: 0,
      lightIntensity: 0,
      refractiveIndex: 1,
      saturation: 1,
      ambientStrength: 0,
      fresnelStrength: 0,
      glowIntensity: 0,
      rimShade: 0,
      rimShadeEnds: 0,
      rimLight: 0,
      bodyShade: 0,
    );
  }
  final shade = glassVisibility.isFinite
      ? glassVisibility.clamp(0.0, 1.0)
      : 0.0;
  return LiquidGlassSettings(
    glassColor: Color.lerp(
      Color.lerp(Colors.white, Colors.black, tint)!.withValues(alpha: 0.12),
      Colors.black.withValues(alpha: 0.72),
      shade,
    )!,
    bodyMode: GlassBodyMode.clear,
    blur: extraBlur ? 3 : 0.6,
    thickness: 26,
    chromaticAberration: 0,
    lightIntensity: 0.16,
    refractiveIndex: 1.24,
    saturation: 1.15,
    ambientStrength: 0.06,
    fresnelStrength: 0.55,
    glowIntensity: 0.12,
    rimShade: 0.45,
    rimShadeEnds: 0.1,
    rimLight: 0.12,
    bodyShade: 0.12,
  );
}
