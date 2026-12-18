/// 10-band audio equalizer for the phone player, applied through mpv's
/// `af` chain as lavfi `equalizer` filters — the same chain that already
/// carries `dynaudnorm`, and the surface the plugin-player EQ hook
/// (10 bands, −12..+12 dB) was designed against.
///
/// Safety contract, learned from the volume-boost bug (a lavfi filter the
/// bundled ffmpeg lacks kills ALL audio): flat/disabled gains produce NO
/// filter at all, so an untouched install's chain is byte-identical to
/// before; only an explicit user change adds filters; and if mpv reports
/// an equalizer error the controller drops the EQ and re-applies the plain
/// chain (fail-closed, see PlayerCubit.onPlaybackError).
library;

/// Band centre frequencies (Hz), low to high — the classic 10-band layout.
const List<int> kEqBandFrequencies = [
  31, 62, 125, 250, 500, 1000, 2000, 4000, 8000, 16000,
];

const double kEqMinGainDb = -12;
const double kEqMaxGainDb = 12;

/// One named set of 10 gains. [id] is the stable prefs key; labels are
/// localized at the UI layer.
class EqPreset {
  const EqPreset(this.id, this.gains);
  final String id;
  final List<double> gains;
}

const List<EqPreset> kEqPresets = [
  EqPreset('flat', [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
  EqPreset('bass', [6, 5, 4, 2, 0, 0, 0, 0, 0, 0]),
  EqPreset('voice', [-2, -1, 0, 2, 4, 4, 3, 2, 0, -1]),
  EqPreset('treble', [0, 0, 0, 0, 0, 1, 2, 4, 5, 6]),
  EqPreset('night', [3, 2, 1, 0, 0, 1, 1, 0, -1, -2]),
  EqPreset('anime', [4, 3, 1, 0, 1, 2, 3, 3, 2, 1]),
];

EqPreset? eqPresetById(String id) {
  for (final p in kEqPresets) {
    if (p.id == id) return p;
  }
  return null;
}

/// Clamp + quantize one gain to 0.5 dB steps; non-finite input becomes 0
/// (a corrupt pref must never reach the filter string).
double sanitiseEqGain(double gain) {
  if (!gain.isFinite) return 0;
  final clamped = gain.clamp(kEqMinGainDb, kEqMaxGainDb);
  return (clamped * 2).round() / 2;
}

/// Exactly 10 sanitised gains from any input list (short = padded flat,
/// long = truncated).
List<double> sanitiseEqGains(List<double> gains) => [
  for (var i = 0; i < kEqBandFrequencies.length; i++)
    sanitiseEqGain(i < gains.length ? gains[i] : 0),
];

bool eqIsFlat(List<double> gains) =>
    sanitiseEqGains(gains).every((g) => g == 0);

/// The preset id these gains match exactly, or 'custom'.
String eqPresetIdFor(List<double> gains) {
  final clean = sanitiseEqGains(gains);
  for (final p in kEqPresets) {
    var same = true;
    for (var i = 0; i < clean.length; i++) {
      if (clean[i] != p.gains[i]) {
        same = false;
        break;
      }
    }
    if (same) return p.id;
  }
  return 'custom';
}

/// mpv `af` fragment for these gains, or '' when flat (no filter added).
/// Only non-zero bands emit a filter, keeping the chain minimal.
/// Format per band: `lavfi=[equalizer=f=1000:width_type=o:width=1:g=3]`
/// (one-octave width, the standard 10-band spacing). Gains are formatted
/// without a trailing `.0` and never in exponent form.
String eqFilterChain(List<double> gains) {
  final clean = sanitiseEqGains(gains);
  final parts = <String>[];
  for (var i = 0; i < clean.length; i++) {
    final g = clean[i];
    if (g == 0) continue;
    final gain = g == g.roundToDouble()
        ? g.round().toString()
        : g.toStringAsFixed(1);
    parts.add(
      'lavfi=[equalizer=f=${kEqBandFrequencies[i]}:width_type=o:width=1:g=$gain]',
    );
  }
  return parts.join(',');
}

/// Prefs encoding: comma-joined gains, e.g. `6,5,4,2,0,0,0,0,0,0`.
/// Global only — no title, URL or profile data is ever stored with it.
String encodeEqGains(List<double> gains) => sanitiseEqGains(gains)
    .map((g) => g == g.roundToDouble() ? '${g.round()}' : '$g')
    .join(',');

/// Decode a stored value; anything malformed decodes flat (fail-closed).
List<double> decodeEqGains(String? raw) {
  if (raw == null || raw.isEmpty) return sanitiseEqGains(const []);
  final parsed = <double>[];
  for (final part in raw.split(',')) {
    final v = double.tryParse(part.trim());
    if (v == null) return sanitiseEqGains(const []);
    parsed.add(v);
  }
  return sanitiseEqGains(parsed);
}
