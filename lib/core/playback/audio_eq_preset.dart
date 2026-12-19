/// Audio EQ presets for the mpv player (B12 haptics/EQ polish).
///
/// Pure model: a preset is a small set of `superequalizer` band gains
/// (18 bands, 65 Hz .. 20 kHz, dB). [AudioEqPreset.flat] is the default and
/// contributes NO filter, so existing users keep the exact legacy audio
/// chain (`dynaudnorm` only when normalization is on, empty otherwise).
/// Gains stay within +/-4 dB so a preset cannot clip on its own; the
/// in-app volume/boost stays the native mpv `volume` property, untouched.
///
/// Opt-in honesty: `superequalizer` is a libavfilter. If a platform ffmpeg
/// build lacks it, mpv reports the filter as unsupported and plays on
/// without it (the controller treats that error as harmless, like
/// `dynaudnorm`); it never blocks playback. Device verification of the
/// audible effect is still owed.
enum AudioEqPreset {
  flat,
  dialog,
  bass,
  detail,
  night;

  String get id => name;

  String get label => switch (this) {
        AudioEqPreset.flat => 'Flat',
        AudioEqPreset.dialog => 'Dialog',
        AudioEqPreset.bass => 'Bass',
        AudioEqPreset.detail => 'Detail',
        AudioEqPreset.night => 'Night',
      };

  /// Fail-closed parse: anything unknown/corrupt is [flat] (no filter).
  static AudioEqPreset parse(Object? value) => values.firstWhere(
        (p) => p.name == value,
        orElse: () => AudioEqPreset.flat,
      );

  AudioEqPreset get next => values[(index + 1) % values.length];

  /// Band (1..18) -> gain dB. Bands not listed stay at 0 dB.
  Map<int, int> get bandGainsDb => switch (this) {
        AudioEqPreset.flat => const {},
        // Cut rumble, lift the voice band (~1-3 kHz).
        AudioEqPreset.dialog => const {3: -2, 4: -1, 9: 2, 10: 3, 11: 3, 12: 2},
        AudioEqPreset.bass => const {1: 4, 2: 4, 3: 3, 4: 2, 5: 1},
        AudioEqPreset.detail => const {13: 2, 14: 3, 15: 3, 16: 2},
        // Neighbour-friendly: less low end, voices still clear.
        AudioEqPreset.night => const {1: -4, 2: -3, 10: 2, 11: 2},
      };

  /// Night also levels loud/quiet passages, so it forces normalization
  /// into the chain even when the standalone toggle is off.
  bool get forcesNormalize => this == AudioEqPreset.night;

  /// The mpv `af` entry for this preset, or null for [flat].
  String? get mpvFilter {
    final gains = bandGainsDb;
    if (gains.isEmpty) return null;
    final bands = gains.keys.toList()..sort();
    final params = bands.map((b) => '${b}b=${gains[b]}').join(':');
    return 'lavfi=[superequalizer=$params]';
  }
}

/// The full mpv `af` chain from prefs. Legacy-exact when [preset] is flat:
/// `'dynaudnorm'` with normalization on, `''` with it off.
String audioFilterChain({
  required AudioEqPreset preset,
  required bool normalize,
}) {
  final parts = <String>[
    if (preset.mpvFilter != null) preset.mpvFilter!,
    if (normalize || preset.forcesNormalize) 'dynaudnorm',
  ];
  return parts.join(',');
}
