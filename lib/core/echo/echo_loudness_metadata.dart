// Echo loudness metadata: descriptive loudness figures an
// extension may supply per track (integrated loudness, true
// peak, loudness range). The host never invents these
// numbers and never analyzes audio to derive them: they are
// shown in the replay-gain dialog only when the extension
// supplied a plausible value, and they never change the
// playback volume (that stays the replay-gain seam's job).
// Metadata is never logged.

/// Plausible integrated-loudness range in LUFS. Anything
/// outside it is not a real track measurement; it reads as
/// absent.
const double echoIntegratedLufsMin = -70;
const double echoIntegratedLufsMax = 0;

/// Plausible true-peak range in dBTP. A small positive
/// headroom is allowed because inter-sample peaks can sit
/// slightly above 0 dBTP on hot masters.
const double echoTruePeakDbtpMin = -30;
const double echoTruePeakDbtpMax = 3;

/// Plausible loudness-range span in LU.
const double echoLoudnessRangeLuMin = 0;
const double echoLoudnessRangeLuMax = 50;

double? _sanitize(Object? raw, double min, double max) {
  if (raw is! num) return null;
  final value = raw.toDouble();
  if (!value.isFinite || value < min || value > max) return null;
  return value;
}

/// Sanitizes one extension-supplied integrated-loudness
/// value. Only a finite number inside
/// [echoIntegratedLufsMin]..[echoIntegratedLufsMax] is
/// honoured; a string, NaN, infinity, a bool, or an
/// out-of-range hostile value reads as null (no metadata).
double? echoSanitizeIntegratedLufs(Object? raw) =>
    _sanitize(raw, echoIntegratedLufsMin, echoIntegratedLufsMax);

/// Sanitizes one extension-supplied true-peak value, same
/// contract as [echoSanitizeIntegratedLufs] over
/// [echoTruePeakDbtpMin]..[echoTruePeakDbtpMax].
double? echoSanitizeTruePeakDbtp(Object? raw) =>
    _sanitize(raw, echoTruePeakDbtpMin, echoTruePeakDbtpMax);

/// Sanitizes one extension-supplied loudness-range value,
/// same contract as [echoSanitizeIntegratedLufs] over
/// [echoLoudnessRangeLuMin]..[echoLoudnessRangeLuMax].
double? echoSanitizeLoudnessRangeLu(Object? raw) =>
    _sanitize(raw, echoLoudnessRangeLuMin, echoLoudnessRangeLuMax);

/// Reads the optional integrated loudness from one extension
/// track entry: `integratedLufs` first, then `loudnessLufs`.
/// The first field that sanitizes wins; an entry with
/// neither, or only invalid values, has no figure.
double? echoIntegratedLufsFromEntry(Map<dynamic, dynamic> entry) =>
    echoSanitizeIntegratedLufs(entry['integratedLufs']) ??
    echoSanitizeIntegratedLufs(entry['loudnessLufs']);

/// Reads the optional true peak from one extension track
/// entry: `truePeakDbtp` first, then `truePeakDb`.
double? echoTruePeakDbtpFromEntry(Map<dynamic, dynamic> entry) =>
    echoSanitizeTruePeakDbtp(entry['truePeakDbtp']) ??
    echoSanitizeTruePeakDbtp(entry['truePeakDb']);

/// Reads the optional loudness range from one extension
/// track entry: `loudnessRangeLu` first, then `lraLu`.
double? echoLoudnessRangeLuFromEntry(Map<dynamic, dynamic> entry) =>
    echoSanitizeLoudnessRangeLu(entry['loudnessRangeLu']) ??
    echoSanitizeLoudnessRangeLu(entry['lraLu']);

/// One-decimal display form of a sanitized loudness figure:
/// `-14.2`, `6.0`. A value that rounds to zero never shows
/// a misleading `-0.0`.
String echoFormatLoudnessValue(double value) {
  final text = value.toStringAsFixed(1);
  return text == '-0.0' ? '0.0' : text;
}
