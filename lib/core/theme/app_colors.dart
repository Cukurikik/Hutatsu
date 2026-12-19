import 'package:flutter/material.dart';

abstract final class AppColors {
  /// The default near-black background.
  static const Color defaultBg = Color(0xFF0B0B0F);

  static const Color defaultSurface = Color(0xFF16161C);
  static const Color defaultSurface2 = Color(0xFF20212A);

  /// Background + card surfaces. Runtime-mutable for the AMOLED (pure-black)
  /// toggle: set by [ThemeController] at startup. Default to the original
  /// values, so an untouched install looks exactly as before. AMOLED darkens
  /// all three so the whole app reads near-black on OLED.
  static Color bg = defaultBg;
  static Color surface = defaultSurface;
  static Color surface2 = defaultSurface2;

  /// Settings card fill — a dark step just above [bg] (darker than [surface]),
  /// so the card reads as a subtle dark container. Tune the 0.35 toward 0 for
  /// even darker (closer to the background) or toward 1 for lighter.
  static Color get settingsCard => Color.lerp(bg, surface, 0.5)!;
  static const textPrimary = Color(0xFFFFFFFF);
  static const textSecondary = Color(0xFFA7A7B2);
  static const textTertiary = Color(0xFF6E6E78);
  static const hairline = Color(0x14FFFFFF);

  /// High-contrast mode (UX18 accessibility centre). The const
  /// tokens above stay the defaults — hundreds of const call sites
  /// depend on them — so the stronger values live beside them and
  /// the central text styles ([AppText.body]/[AppText.caption]),
  /// the theme divider/switch and the preview read the effective
  /// getters below. Direct const-token call sites keep the default
  /// shade; that limit is stated in the UX18 report.
  static bool highContrast = false;
  static const textSecondaryHighContrast = Color(0xFFE8E8EE);
  static const textTertiaryHighContrast = Color(0xFFC9C9D4);
  static const hairlineHighContrast = Color(0x59FFFFFF);

  static Color get textSecondaryEffective =>
      highContrast ? textSecondaryHighContrast : textSecondary;
  static Color get textTertiaryEffective =>
      highContrast ? textTertiaryHighContrast : textTertiary;
  static Color get hairlineEffective =>
      highContrast ? hairlineHighContrast : hairline;

  /// Gold star for rating badges (poster + hero). One token so the badge
  /// star is the same gold everywhere.
  static const Color star = Color(0xFFFFC53D);

  /// Semantic status green — online / working / success. Separate from the
  /// accent on purpose: the accent is the brand red, this is only ever a
  /// status dot, pill, or status line (source health, "current profile",
  /// connected dot, "live" badge). Never a decorative fill, never a button,
  /// never a chip. One token so every "on/live/synced" green in the app is
  /// the same green. Value is the green the Source Health screen already
  /// used (`0xFF35C759`), so existing status rows don't change colour.
  static const Color success = Color(0xFF35C759);

  /// A ~14% tint of [success] for status pills. Mirrors [accentSoft].
  static Color get successSoft => success.withValues(alpha: 0.14);

  /// Semantic status amber — answered but degraded (slow, empty, blocked,
  /// timed out, out-of-sync). Same rule as [success]: status only, never
  /// decoration. Value is the amber the Source Health / Source Priority
  /// screens already used (`0xFFE0A33A`), so existing rows don't change.
  static const Color warning = Color(0xFFE0A33A);

  /// The default accent — the mark's red end (#FF2D55), not the old coral
  /// #FF4D57: the accent now comes from the same red as the Hutatsu mark
  /// gradient (#FF8A5C → #FF2D55), so brand and UI speak one red. Only the
  /// fresh-install default changes; the 8 user accent presets are untouched.
  static const Color defaultAccent = Color(0xFFFF2D55);

  /// The app-wide accent. Runtime-mutable so it can be themed: set once at
  /// startup by [ThemeController] and updated when the user picks a new colour.
  /// Defaults to [defaultAccent], so an untouched install looks exactly as
  /// before. NOT `const` — the 24 former const call-sites were de-const'd.
  static Color accent = defaultAccent;

  /// A ~15% tint of [accent] for chips/highlights. Derived so it always tracks
  /// the chosen accent (was the const `0x26FF4D57`).
  static Color get accentSoft => accent.withValues(alpha: 0.15);

  /// Bottom-up scrim for art overlays (near-black -> transparent).
  static const scrim = LinearGradient(
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
    colors: [Color(0xF20B0B0F), Color(0x000B0B0F)],
    stops: [0.0, 0.65],
  );
}
