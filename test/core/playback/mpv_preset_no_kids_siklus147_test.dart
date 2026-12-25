import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/playback/mpv_quality_preset.dart';

// Siklus147 pin: the Kids leg of the MPV quality preset gate is gone
// (owner deleted the age gate totally). Identity/incognito fail-closed
// legs stay. Source asserts pin the absence so the leg cannot return
// silently through a caller.
void main() {
  test('gate has no Kids leg: any preset allowed for loaded identity', () {
    for (final preset in [...MpvQualityPreset.values, null]) {
      expect(
        evaluateMpvPresetGate(
          preset: preset,
          identityLoaded: true,
          incognito: false,
        ),
        MpvPresetGate.allowed,
      );
    }
  });

  test('identity/incognito fail-closed legs stay', () {
    expect(
      evaluateMpvPresetGate(
        preset: MpvQualityPreset.maks,
        identityLoaded: false,
        incognito: false,
      ),
      MpvPresetGate.identityNotLoaded,
    );
    expect(
      evaluateMpvPresetGate(
        preset: MpvQualityPreset.anime,
        identityLoaded: true,
        incognito: true,
      ),
      MpvPresetGate.incognito,
    );
  });

  test('effective preset never downgrades on a Kids leg', () {
    expect(
      effectiveMpvPreset(
        stored: MpvQualityPreset.maks,
        identityLoaded: true,
      ),
      MpvQualityPreset.maks,
    );
    expect(
      effectiveMpvPreset(
        stored: MpvQualityPreset.anime,
        identityLoaded: true,
      ),
      MpvQualityPreset.anime,
    );
    expect(
      effectiveMpvPreset(stored: MpvQualityPreset.maks, identityLoaded: false),
      isNull,
    );
    expect(effectiveMpvPreset(stored: null, identityLoaded: true), isNull);
  });

  test('source pin: no isKids/kidsRestricted in seam or its callers', () {
    final seam = File('lib/core/playback/mpv_quality_preset.dart')
        .readAsStringSync();
    expect(seam.contains('isKids'), isFalse);
    expect(seam.contains('kidsRestricted'), isFalse);
    for (final caller in [
      'lib/features/player/player_controller_setup.dart',
      'lib/features/player/player_controller.dart',
      'lib/features/settings/settings_playback.dart',
    ]) {
      final src = File(caller).readAsStringSync();
      expect(src.contains('_mpvPresetIsKids'), isFalse, reason: caller);
      expect(src.contains('isKids:'), isFalse, reason: caller);
    }
  });
}
