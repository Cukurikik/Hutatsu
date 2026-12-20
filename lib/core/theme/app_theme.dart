import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_text.dart';

/// UR12: every role Material widgets actually read is pinned to a
/// tested token instead of ColorScheme.dark's stock purples/greys.
/// [locale] only adapts line heights/tracking (UR11); null keeps the
/// Latin defaults every existing caller and test already sees.
ThemeData buildAppTheme({Locale? locale}) {
  final scheme = ColorScheme.dark(
    surface: AppColors.bg,
    onSurface: AppColors.textPrimary,
    onSurfaceVariant: AppColors.textSecondaryEffective,
    surfaceContainerLowest: AppColors.bg,
    surfaceContainerLow: AppColors.surface,
    surfaceContainer: AppColors.surface,
    surfaceContainerHigh: AppColors.surface2,
    surfaceContainerHighest: AppColors.surface2,
    primary: AppColors.textPrimary, // white primary actions
    onPrimary: Colors.black,
    secondary: AppColors.accent,
    // Black on every stock accent; white was 1.79-3.76:1.
    onSecondary: AppColors.onAccent,
    tertiary: AppColors.success,
    onTertiary: Colors.black,
    error: AppColors.danger,
    onError: Colors.black,
    outline: AppColors.hairlineEffective,
    outlineVariant: AppColors.hairlineEffective,
  );
  return ThemeData(
    useMaterial3: true,
    fontFamily: AppText.fontFamily,
    fontFamilyFallback: AppText.fontFamilyFallback,
    colorScheme: scheme,
    // UR11: Material widgets (dialogs, sheets, menus, snackbars) used
    // to fall back to the default Material type scale, a second
    // hierarchy next to AppText. Map the scale onto AppText so section
    // headers, body and captions agree everywhere, with locale line
    // heights for Indonesian vs Japanese copy.
    textTheme: TextTheme(
      displayLarge: AppText.largeTitle.copyWith(
        height: AppText.titleLineHeight(locale),
        letterSpacing: AppText.isCjkLocale(locale) ? 0 : -0.5,
      ),
      headlineMedium: AppText.title.copyWith(
        height: AppText.titleLineHeight(locale),
        letterSpacing: AppText.isCjkLocale(locale) ? 0 : -0.3,
      ),
      titleLarge: AppText.sectionTitleFor(locale),
      titleMedium: AppText.headline,
      bodyLarge: AppText.bodyFor(locale).copyWith(fontSize: 16),
      bodyMedium: AppText.bodyFor(locale),
      bodySmall: AppText.captionFor(locale),
      labelLarge: AppText.button,
      labelSmall: AppText.overline,
    ),
    scaffoldBackgroundColor: AppColors.bg,
    // Material focus (keyboard/D-pad fallback) uses the same floored
    // accent ring as the TV row halo, never a translucent default.
    focusColor: AppColors.focusRingAccent.withValues(alpha: 0.24),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: AppColors.accentText,
      selectionColor: AppColors.accent.withValues(alpha: 0.32),
      selectionHandleColor: AppColors.accentText,
    ),
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: AppColors.hairlineEffective,
      thickness: 0.5,
      space: 0.5,
    ),
    // Toggles are state, not brand: ON = flat accent track + white knob,
    // OFF = surface2 track + secondary knob (UI-OWNER-DESIGNS §4.5).
    // One place so every Switch.adaptive in the app agrees — the "Ask on
    // launch" toggle, the source toggles, the reader toggles.
    switchTheme: SwitchThemeData(
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? AppColors.accent
            : AppColors.surface2,
      ),
      thumbColor: WidgetStateProperty.resolveWith(
        // UR12: the ON thumb sits on the accent track — white on the
        // stock accents is 1.79-3.76:1, onAccent (black) is 5.59:1+.
        (states) => states.contains(WidgetState.selected)
            ? AppColors.onAccent
            : AppColors.textSecondaryEffective,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
  );
}
