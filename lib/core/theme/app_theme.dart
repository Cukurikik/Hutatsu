import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_text.dart';

/// [locale] only adapts line heights/tracking (UR11); null keeps the
/// Latin defaults every existing caller and test already sees.
ThemeData buildAppTheme({Locale? locale}) {
  final scheme = ColorScheme.dark(
    surface: AppColors.bg,
    primary: AppColors.textPrimary, // white primary actions
    secondary: AppColors.accent,
    onPrimary: Colors.black,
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
    dividerTheme: const DividerThemeData(
      color: AppColors.hairline,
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
        (states) => states.contains(WidgetState.selected)
            ? Colors.white
            : AppColors.textSecondary,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
  );
}
