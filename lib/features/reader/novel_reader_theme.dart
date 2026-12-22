// Novel reader page themes and dimming.
// Extracted from novel_reader_screen.dart (god-file split round 3); behaviour unchanged.
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';


class NovelReaderTheme {
  const NovelReaderTheme(this.bg, this.text);
  final Color bg;
  final Color text;
}

/// The theme's page colour blended toward black by the `novelBgOpacity` pref.
/// At 1.0 (the default) this hands back the theme colour untouched. Blending
/// rather than an alpha so the page stays opaque — a translucent Scaffold would
/// show the route underneath.
Color novelDimmedBg(NovelReaderTheme theme, double opacity) => Color.lerp(
  Colors.black,
  theme.bg,
  opacity.clamp(novelBgOpacityFloor(theme), 1.0),
)!;

/// How far down a theme may be dimmed. A light theme's text is dark, so taking
/// its page to black would leave the text unreadable — those stop at 0.75,
/// which still clears WCAG AA on sepia (~4.9:1).
double novelBgOpacityFloor(NovelReaderTheme theme) =>
    theme.bg.computeLuminance() > 0.5 ? 0.75 : 0.0;

/// WCAG contrast ratio between two colours, 1 (identical) to 21
/// (black on white). The custom theme below is only honoured at
/// AA body-text contrast (4.5) or better.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// Minimum contrast a custom page/text pair must clear (WCAG AA).
const double novelCustomThemeMinContrast = 4.5;

NovelReaderTheme novelReaderTheme(
  String theme, {
  Color? customBg,
  Color? customText,
}) {
  // User-picked colours (AY17). A pair that fails AA — including
  // one restored from a backup or written by a future build —
  // falls back to 'dark' instead of rendering unreadable text.
  if (theme == 'custom' && customBg != null && customText != null) {
    if (contrastRatio(customBg, customText) >=
        novelCustomThemeMinContrast) {
      return NovelReaderTheme(customBg, customText);
    }
    return NovelReaderTheme(AppColors.bg, AppColors.textPrimary);
  }
  switch (theme) {
    case 'black':
      return const NovelReaderTheme(Colors.black, Color(0xFFDDDDDD));
    case 'sepia':
      return const NovelReaderTheme(Color(0xFFF0E6D2), Color(0xFF4A3B2A));
    // Soft charcoal — easier on the eyes than true black at night without
    // going all the way to the app's own (near-black) 'dark' background.
    case 'gray':
      return const NovelReaderTheme(Color(0xFF2B2B2E), Color(0xFFD6D6D6));
    // Warm off-white "paper" — lighter and more neutral than 'sepia', for
    // readers who want something closer to a printed page than a screen.
    case 'paper':
      return const NovelReaderTheme(Color(0xFFFAF6EE), Color(0xFF2B2B2B));
    default: // 'dark'
      return NovelReaderTheme(AppColors.bg, AppColors.textPrimary);
  }
}
