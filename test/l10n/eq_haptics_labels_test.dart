import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/audio_eq_preset.dart';
import 'package:hutatsu/core/ui/app_haptics.dart';
import 'package:hutatsu/features/settings/settings_search_index.dart';
import 'package:hutatsu/l10n/app_localizations.dart';
import 'package:hutatsu/l10n/app_localizations_en.dart';
import 'package:hutatsu/l10n/eq_haptics_labels.dart';

/// The EQ/haptics labels shipped hardcoded in English (B12) while the
/// l10n territory was busy elsewhere. These tests pin the localized
/// wiring so the sheet, toast, Settings tile and Settings search can
/// never silently fall back to literals again.
const _keys = [
  'audioEq',
  'audioEqPresetFlat',
  'audioEqPresetDialog',
  'audioEqPresetBass',
  'audioEqPresetDetail',
  'audioEqPresetNight',
  'audioEqToast',
  'haptics',
  'hapticIntensityLight',
  'hapticIntensityFull',
];

const _locales = [
  'ar', 'de', 'en', 'es', 'fr', 'id', 'it', 'ja', 'pt', 'tr', 'zh', 'zh_TW',
];

void main() {
  test('all 12 ARB files carry every EQ/haptics key, non-empty', () {
    for (final locale in _locales) {
      final arb = jsonDecode(
        File('lib/l10n/app_$locale.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      for (final key in _keys) {
        expect(arb[key], isA<String>(), reason: '$locale missing $key');
        expect((arb[key] as String).trim(), isNotEmpty,
            reason: '$locale empty $key');
      }
      expect(arb['audioEqToast'], contains('{preset}'),
          reason: '$locale toast lost its placeholder');
    }
  });

  test('preset and intensity labels resolve per locale', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final id = lookupAppLocalizations(const Locale('id'));
    final ja = lookupAppLocalizations(const Locale('ja'));
    expect(AudioEqPreset.night.localizedLabel(en), 'Night');
    expect(AudioEqPreset.night.localizedLabel(id), 'Malam');
    expect(AudioEqPreset.bass.localizedLabel(ja), '低音');
    expect(HapticIntensity.off.localizedLabel(en), en.off);
    expect(HapticIntensity.light.localizedLabel(id), 'Ringan');
    expect(HapticIntensity.full.localizedLabel(id), 'Penuh');
    // Every preset/intensity has a distinct label in English.
    final presetLabels =
        AudioEqPreset.values.map((p) => p.localizedLabel(en)).toSet();
    expect(presetLabels, hasLength(AudioEqPreset.values.length));
    final intensityLabels =
        HapticIntensity.values.map((i) => i.localizedLabel(en)).toSet();
    expect(intensityLabels, hasLength(HapticIntensity.values.length));
  });

  test('toast composes the localized preset name', () {
    final en = AppLocalizationsEn();
    expect(en.audioEqToast(AudioEqPreset.dialog.localizedLabel(en)),
        'Audio EQ: Dialog');
    final id = lookupAppLocalizations(const Locale('id'));
    expect(id.audioEqToast(AudioEqPreset.night.localizedLabel(id)),
        'EQ Audio: Malam');
  });

  test('no hardcoded EQ/haptics literals remain at the call sites', () {
    final sheet = File('lib/features/player/player_sheets.dart')
        .readAsStringSync();
    final settings = File('lib/features/settings/settings_playback.dart')
        .readAsStringSync();
    final controller = File('lib/features/player/player_controller.dart')
        .readAsStringSync();
    expect(sheet, isNot(contains("label: 'Audio EQ'")));
    expect(sheet, contains('context.l10n.audioEq'));
    expect(settings, isNot(contains("title: 'Haptics'")));
    expect(settings, contains('context.l10n.haptics'));
    expect(controller, isNot(contains("'Audio EQ:")));
    expect(controller, contains('audioEqToastFor(next)'));
  });

  test('Haptics tile is findable through Settings search', () {
    final en = AppLocalizationsEn();
    final leaf = settingsLeaves.where((l) => l.title(en) == en.haptics);
    expect(leaf, hasLength(1));
    expect(leaf.single.parentId, LeafParent.playback);
    expect(settingsSearchMatches('vibration', 'Haptics vibration'), isTrue);
  });
}
