import 'package:flutter/material.dart';
import 'app_colors.dart';

/// Apple-like type scale, with platform CJK fallbacks so Japanese/Chinese
/// copy isn't tofu when the UI language isn't Latin.
///
/// The styles are GETTERS, not constants: [fontFamily] is chosen by the user
/// (Settings → Interface → Appearance → Font) and changes while the app runs,
/// so a style baked at compile time would keep whatever font it was built
/// with. Nothing in the app const-constructs these, so this costs nothing.
abstract final class AppText {
  /// The family every style below is drawn in. Set from [AppFontPrefs] at
  /// boot and on every change — same shape as [AppColors.accent].
  static String fontFamily = defaultFontFamily;

  /// What a fresh install uses.
  static const String defaultFontFamily = 'System';

  /// Platform CJK fonts. None of the UI families carry CJK glyphs; missing
  /// characters fall through to these (iOS Hiragino/PingFang, Android Noto).
  static const fontFamilyFallback = <String>[
    'Hiragino Sans',
    'Hiragino Kaku Gothic ProN',
    'PingFang SC',
    'PingFang TC',
    'Noto Sans CJK JP',
    'Noto Sans CJK SC',
    'Noto Sans CJK TC',
    'sans-serif',
  ];

  /// Null when the System font is picked ([AppFontPrefs.systemFamily]) —
  /// no family means the platform default. Kept as a literal (not an import)
  /// because app_font_prefs already imports this file.
  static String? get _f => fontFamily == 'System' ? null : fontFamily;
  static const _fb = fontFamilyFallback;

  static TextStyle get largeTitle => TextStyle(
    fontFamily: _f,
    fontFamilyFallback: _fb,
    fontSize: 32,
    height: 1.1,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    color: AppColors.textPrimary,
  );
  static TextStyle get title => TextStyle(
    fontFamily: _f,
    fontFamilyFallback: _fb,
    fontSize: 22,
    height: 1.15,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.3,
    color: AppColors.textPrimary,
  );
  static TextStyle get headline => TextStyle(
    fontFamily: _f,
    fontFamilyFallback: _fb,
    fontSize: 17,
    height: 1.2,
    fontWeight: FontWeight.w600,
    color: AppColors.textPrimary,
  );

  /// Home section header ("Recently released", "Baru dirilis"): one step
  /// above the content it heads — 21pt bold, slightly tight tracking.
  /// [headline] (17pt) stays as-is for the screens that already use it.
  static TextStyle get sectionTitle => TextStyle(
    fontFamily: _f,
    fontFamilyFallback: _fb,
    fontSize: 21,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.2,
    color: AppColors.textPrimary,
  );

  /// "See All" label (Home section headers, UI-UX-REF.md §2.3): 14pt
  /// semibold. No colour here — the caller sets it via the button's
  /// foreground colour: accent for the text variant, near-black for the
  /// bright pill variant (content_row.dart).
  static TextStyle get seeAll => TextStyle(
    fontFamily: _f,
    fontFamilyFallback: _fb,
    fontSize: 14,
    height: 1.3,
    fontWeight: FontWeight.w600,
  );

  /// Hero metadata line (genres · episodes): wide-tracked caps, bright
  /// white over the artwork scrim — readable at a glance, not a whisper.
  static TextStyle get heroMeta => TextStyle(
    fontFamily: _f,
    fontFamilyFallback: _fb,
    fontSize: 12.5,
    height: 1.2,
    fontWeight: FontWeight.w600,
    letterSpacing: 2.0,
    color: Colors.white.withValues(alpha: 0.9),
  );

  /// Hero primary-CTA label: dark text on the white pill. The glass
  /// "View Details" pill reuses it with a white colour override.
  static TextStyle get heroCtaLabel => TextStyle(
    fontFamily: _f,
    fontFamilyFallback: _fb,
    fontSize: 16.5,
    height: 1.2,
    fontWeight: FontWeight.w700,
    color: AppColors.bg,
  );

  /// Hero badge label (★ 9.4, 4K ULTRA HD, TRENDING #1): small bold caps
  /// over the artwork, on a dark pill.
  static TextStyle get heroBadge => TextStyle(
    fontFamily: _f,
    fontFamilyFallback: _fb,
    fontSize: 10,
    height: 1.2,
    fontWeight: FontWeight.w700,
    letterSpacing: 1.0,
    color: Colors.white,
  );

  /// Hero title-logo fallback (plain text when no logo artwork exists):
  /// display size, tight tracking. Callers override [fontSize] for smaller
  /// banners; the tracking and weight stay.
  static TextStyle get heroTitle => TextStyle(
    fontFamily: _f,
    fontFamilyFallback: _fb,
    fontSize: 36,
    height: 1.04,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.6,
    color: AppColors.textPrimary,
  );

  /// Compact app-bar title for settings-family screens — matches the settings
  /// section header so drilling deeper keeps one header size.
  static final barTitle = headline.copyWith(
    fontSize: 18,
    fontWeight: FontWeight.w700,
  );
  static TextStyle get body => TextStyle(
    fontFamily: _f,
    fontFamilyFallback: _fb,
    fontSize: 15,
    height: 1.35,
    fontWeight: FontWeight.w400,
    color: AppColors.textSecondaryEffective,
  );
  static TextStyle get caption => TextStyle(
    fontFamily: _f,
    fontFamilyFallback: _fb,
    fontSize: 13,
    height: 1.3,
    fontWeight: FontWeight.w500,
    color: AppColors.textTertiaryEffective,
  );
  static TextStyle get button => TextStyle(
    fontFamily: _f,
    fontFamilyFallback: _fb,
    fontSize: 16,
    fontWeight: FontWeight.w600,
    letterSpacing: -0.2,
  );
  static TextStyle get overline => TextStyle(
    fontFamily: _f,
    fontFamilyFallback: _fb,
    fontSize: 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.8,
    color: AppColors.textSecondary,
  );
}
