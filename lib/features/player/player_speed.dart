/// Fine playback-speed control for the phone player: a slider between the
/// preset chips, quantized so the persisted default, the chip highlight and
/// the mpv rate can never disagree by float dust.
library;

/// Slider range. Preset chips above 3× stay available; the slider covers
/// the range people actually fine-tune (slow dialogue to fast recap).
const double kSpeedSliderMin = 0.25;
const double kSpeedSliderMax = 3.0;
const double kSpeedStep = 0.05;

/// Clamp to the slider range and quantize to [kSpeedStep]. Non-finite
/// input becomes 1.0 (normal speed is the safe failure).
double quantizeSpeed(double rate) {
  if (!rate.isFinite) return 1.0;
  final clamped = rate.clamp(kSpeedSliderMin, kSpeedSliderMax);
  final steps = (clamped / kSpeedStep).round();
  // Round through cents so 1.1500000000000001 never reaches prefs/mpv.
  return (steps * kSpeedStep * 100).round() / 100;
}

/// `1.25×`, `0.5×`, `2×` — trailing zeros trimmed, never exponent form.
String formatSpeed(double rate) {
  final q = quantizeSpeed(rate);
  var text = q.toStringAsFixed(2);
  if (text.endsWith('0')) text = text.substring(0, text.length - 1);
  if (text.endsWith('.0')) text = text.substring(0, text.length - 2);
  return '$text×';
}

/// True when [rate] is one of the preset chips (within float tolerance),
/// so the sheet can highlight it instead of the slider.
bool isPresetSpeed(double rate, List<double> presets) =>
    presets.any((p) => (p - rate).abs() < 0.01);
