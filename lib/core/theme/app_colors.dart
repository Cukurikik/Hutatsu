import 'package:flutter/material.dart';

import 'contrast.dart';

abstract final class AppColors {
  /// J Deep Ocean palette, chosen by the owner 2026-12-27: deep
  /// navy background, two raised navy surfaces, sky-tinted text and
  /// a sky accent. Token values only — layout/logic unchanged.
  static const Color defaultBg = Color(0xFF04121F);

  static const Color defaultSurface = Color(0xFF0A2236);
  static const Color defaultSurface2 = Color(0xFF12314D);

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
  static Color get settingsCard => Color.lerp(bg, surface, 0.5) ?? bg;
  /// 17.72:1 on [defaultBg], 12.53:1 on [defaultSurface2].
  static const textPrimary = Color(0xFFF0F9FF);

  /// 10.20:1 on [defaultBg], 7.21:1 on [defaultSurface2].
  static const textSecondary = Color(0xFF9FC3DE);

  /// Deep Ocean step below [textSecondary]: 0xFF7FA8C4 is 7.47:1 on
  /// [defaultBg], 6.41:1 on [defaultSurface] and 5.28:1 on
  /// [defaultSurface2] — above WCAG AA 4.5:1 for the caption-sized
  /// text this token colours on every stock surface, still a clear
  /// step below [textSecondary] so the hierarchy survives.
  static const textTertiary = Color(0xFF7FA8C4);

  /// Sky-tinted hairline (12% #7DD3FC): composites to ~1.26:1 on
  /// [defaultBg] and ~1.33:1 on [defaultSurface2], a touch more
  /// visible than the old 8% white on the navy surfaces.
  static const hairline = Color(0x1F7DD3FC);

  /// High-contrast mode (UX18 accessibility centre). The const
  /// tokens above stay the defaults — hundreds of const call sites
  /// depend on them — so the stronger values live beside them and
  /// the central text styles ([AppText.body]/[AppText.caption]),
  /// the theme divider/switch and the preview read the effective
  /// getters below. Direct const-token call sites keep the default
  /// shade; that limit is stated in the UX18 report.
  static bool highContrast = false;
  static const textSecondaryHighContrast = Color(0xFFE0F2FE);
  static const textTertiaryHighContrast = Color(0xFFBAE6FD);
  static const hairlineHighContrast = Color(0x66BAE6FD);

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
  /// the same green. UR12 shifted it from `0xFF35C759` toward the
  /// colourblind-safe bluish green (Okabe–Ito family): under a
  /// deuteranopia simulation its distance from [warning] is 233 and
  /// it is 7.47:1 on [defaultBg]. The Deep Ocean accent is blue, so
  /// success↔accent simulated distance is only ~61 — status is
  /// never colour alone at call sites
  /// that carry a label/icon — this only widens the hue gap.
  static const Color success = Color(0xFF00B98A);

  /// A ~14% tint of [success] for status pills. Mirrors [accentSoft].
  static Color get successSoft => success.withValues(alpha: 0.14);

  /// Semantic status amber — answered but degraded (slow, empty, blocked,
  /// timed out, out-of-sync). Same rule as [success]: status only, never
  /// decoration. UR12 brightened it from `0xFFE0A33A`: success and
  /// warning used to share one luminance (0.4233 vs 0.4235), so a
  /// colourblind viewer got neither hue nor brightness separation.
  /// `0xFFF0B429` is 10.14:1 on [defaultBg] with luminance 0.5133 against
  /// success's 0.3653 — degraded now also reads brighter.
  static const Color warning = Color(0xFFF0B429);

  /// Semantic danger — failed / destructive. Pink-red on purpose: its
  /// blue channel keeps it apart from [warning] under deuteranopia
  /// (distance 46, against 21 for a vermillion orange). Brightened
  /// 0xFFFF5C7A → 0xFFFF6682 for Deep Ocean: the old value fell to
  /// 4.49:1 on the lighter navy [defaultSurface2], the new one is
  /// 6.73:1 on [defaultBg] / 4.75:1 on [defaultSurface2]. Wired as the
  /// theme's error colour; call sites still on the accent for danger
  /// can migrate to this token without a hue surprise.
  static const Color danger = Color(0xFFFF6682);

  /// The default accent — J Deep Ocean sky (#0EA5E9), chosen by the
  /// owner 2026-12-27 over the old mark-red #FF2D55. 6.82:1 on
  /// [defaultBg], 5.85:1 on [defaultSurface], 4.82:1 on
  /// [defaultSurface2], so it reads as text on every stock surface
  /// untouched. Only the fresh-install default changes; the other
  /// user accent presets keep their colours.
  static const Color defaultAccent = Color(0xFF0EA5E9);

  /// The app-wide accent. Runtime-mutable so it can be themed: set once at
  /// startup by [ThemeController] and updated when the user picks a new colour.
  /// Defaults to [defaultAccent], so an untouched install looks exactly as
  /// before. NOT `const` — the 24 former const call-sites were de-const'd.
  static Color accent = defaultAccent;

  /// A ~15% tint of [accent] for chips/highlights. Derived so it always tracks
  /// the chosen accent (was the const `0x26FF4D57`).
  static Color get accentSoft => accent.withValues(alpha: 0.15);

  /// Text/icon colour that reads on an [accent] fill. Black for every
  /// stock preset (on the Deep Ocean accent black is 7.58:1, white
  /// only 2.77:1); a dark custom accent
  /// floored by ThemeController still takes black, and only an accent
  /// darker than the floor would flip to white. Use this instead of
  /// hardcoding white on accent buttons/chips/switch thumbs.
  static Color get onAccent => Contrast.bestOn(accent);

  /// [accent] guaranteed readable as TEXT on the lightest stock
  /// surface: several presets (Blue/Violet/Crimson) fall below
  /// 4.5:1 on the navy [defaultSurface2] as-is, so accent-coloured
  /// text on a card should use this, not the raw fill colour.
  static Color get accentText =>
      Contrast.ensureMinContrast(accent, surface2);

  /// TV D-pad focus ring, neutral variant: white is 18.89:1 on
  /// [defaultBg] and 13.36:1 on [defaultSurface2] — visible at 10 feet on every
  /// surface, AMOLED included. One token so box/float/pill agree.
  static const Color focusRing = Color(0xFFFFFFFF);

  /// TV D-pad focus ring, accent variant (row halo). Opaque and
  /// floored to 3.5:1 against [surface2] so a dark custom accent
  /// can never sink under the 3:1 non-text floor on a card.
  static Color get focusRingAccent => Contrast.ensureMinContrast(
    accent,
    surface2,
    minRatio: 3.5,
  );

  /// Light-theme foundation palette (UR12), contrast-tested but NOT
  /// wired to a toggle yet: ~1,119 white/textPrimary call sites in
  /// 123 files still assume a dark background, so flipping [bg] light
  /// today would strand white text on white. These values are the
  /// tested target for that migration (text 15.58:1 or better,
  /// secondary 8.01:1+, tertiary 5.60:1+ on every surface; the light
  /// accent is darkened from the brand red, which is only 3.41:1 on
  /// the light background). No UI may claim a light mode until the
  /// call-site migration lands.
  static const Color lightBg = Color(0xFFF7F7FA);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightSurface2 = Color(0xFFECECF1);
  static const Color lightTextPrimary = Color(0xFF14141A);
  static const Color lightTextSecondary = Color(0xFF454552);
  static const Color lightTextTertiary = Color(0xFF5C5C68);
  static const Color lightAccent = Color(0xFFC21847);

  /// Bottom-up scrim for art overlays (Deep Ocean bg -> transparent).
  static const scrim = LinearGradient(
    begin: Alignment.bottomCenter,
    end: Alignment.topCenter,
    colors: [Color(0xF204121F), Color(0x0004121F)],
    stops: [0.0, 0.65],
  );
}
