/// Localized labels for the audio EQ presets and haptic intensity.
///
/// The enums in `core/playback/audio_eq_preset.dart` and
/// `core/ui/app_haptics.dart` stay pure models with stable English-free
/// ids; every user-visible name resolves through [AppLocalizations]
/// here, so the player sheet, the cycle toast and the Settings tile
/// can never drift into hardcoded English again.
library;

import 'package:flutter/widgets.dart';

import '../core/locale/locale_controller.dart';
import '../core/playback/audio_eq_preset.dart';
import '../core/ui/app_haptics.dart';
import 'app_localizations.dart';
import 'app_localizations_en.dart';

extension AudioEqPresetL10n on AudioEqPreset {
  String localizedLabel(AppLocalizations l10n) => switch (this) {
        AudioEqPreset.flat => l10n.audioEqPresetFlat,
        AudioEqPreset.dialog => l10n.audioEqPresetDialog,
        AudioEqPreset.bass => l10n.audioEqPresetBass,
        AudioEqPreset.detail => l10n.audioEqPresetDetail,
        AudioEqPreset.night => l10n.audioEqPresetNight,
      };
}

extension HapticIntensityL10n on HapticIntensity {
  String localizedLabel(AppLocalizations l10n) => switch (this) {
        HapticIntensity.off => l10n.off,
        HapticIntensity.light => l10n.hapticIntensityLight,
        HapticIntensity.full => l10n.hapticIntensityFull,
      };
}

/// Toast text for cycling the EQ preset. The player controller has no
/// [BuildContext], so this follows the app's chosen locale (else the
/// device's), the same pattern as share/next-up labels; any failure
/// falls back to English rather than breaking playback.
String audioEqToastFor(AudioEqPreset preset) {
  try {
    final locale = LocaleController.locale ??
        WidgetsBinding.instance.platformDispatcher.locale;
    final l10n = lookupAppLocalizations(locale);
    return l10n.audioEqToast(preset.localizedLabel(l10n));
  } catch (_) {
    final en = AppLocalizationsEn();
    return en.audioEqToast(preset.localizedLabel(en));
  }
}
