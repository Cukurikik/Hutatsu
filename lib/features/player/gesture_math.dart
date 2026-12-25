/// How far a finger has to travel for the mpv player's swipe gestures. The
/// Android player has the same numbers in PhoneGestureMath.kt.
library;

/// Time covered by one swipe across the whole width: a minute for an episode,
/// a minute and a half from half an hour, two minutes from an hour, and never
/// more than the video itself. The seek bar is for long jumps; a swipe is for
/// fine moves.
int scrubSpanMs(int durationMs) {
  if (durationMs <= 0) return 0;
  final span = durationMs >= 3600000
      ? 120000
      : (durationMs >= 1800000 ? 90000 : 60000);
  return span > durationMs ? durationMs : span;
}

/// Milliseconds to move for a horizontal drag step of [dxPx] on a surface
/// [widthPx] wide.
int scrubDeltaMs(double dxPx, double widthPx, int durationMs) {
  // NaN slips past <= 0 and .round() throws on it; non-finite is degenerate.
  if (durationMs <= 0 || !dxPx.isFinite || !widthPx.isFinite || widthPx <= 0) {
    return 0;
  }
  final delta = dxPx / widthPx * scrubSpanMs(durationMs);
  // Finite inputs can still overflow the ratio to infinity, and .round()
  // throws on that; a non-finite result is degenerate too.
  return delta.isFinite ? delta.round() : 0;
}

/// A swipe of one full screen height moves brightness or volume by 0.65 of
/// its range, so the whole range takes about a height and a half.
const double _slideSensitivity = 0.65;

/// Heights of finger travel that cover the whole brightness range.
const double brightnessSlideHeights = 1 / _slideSensitivity;

/// Volume runs 0–200% on this player (system volume, then software boost), so
/// the same finger travel per percent needs twice the swipe.
const double volumeSlideHeights = 2 / _slideSensitivity;

/// The change in the 0..1 slide value for a drag step of [dragUpPx] (up is
/// positive) on a screen [heightPx] tall.
double slideDelta(double dragUpPx, double heightPx, double heights) {
  // Non-finite would hand NaN/inf to brightness/volume; degenerate is 0.
  if (!dragUpPx.isFinite ||
      !heightPx.isFinite ||
      !heights.isFinite ||
      heightPx <= 0 ||
      heights <= 0) {
    return 0;
  }
  final delta = dragUpPx / (heightPx * heights);
  // Finite inputs can overflow the ratio (or underflow the denominator
  // to zero) and hand infinity to brightness/volume; degenerate is 0.
  return delta.isFinite ? delta : 0;
}

/// How far a swipe has to travel, as chosen in Settings > Gestures (T1).
/// [normal] is exactly the travel the player always shipped with, so a
/// never-touched install feels identical; low asks for more travel (fewer
/// accidental jumps), high for less.
enum GestureSensitivity {
  low(0.6),
  normal(1.0),
  high(1.5);

  const GestureSensitivity(this.factor);

  /// Multiplier applied to every swipe delta.
  final double factor;

  /// Stored value -> sensitivity. Anything unknown (a value from a newer
  /// build, a hand-edited box) falls back to [normal] rather than throwing
  /// or silently picking an extreme.
  static GestureSensitivity parse(String? raw) => switch (raw) {
    'low' => GestureSensitivity.low,
    'high' => GestureSensitivity.high,
    _ => GestureSensitivity.normal,
  };
}

/// Which vertical swipe a drag at [x] is: brightness on the left half,
/// volume on the right — or the other way round when the user swapped the
/// sides. A degenerate width resolves to volume (the right-half default)
/// rather than guessing brightness.
bool dragIsBrightnessSide({
  required double x,
  required double width,
  required bool swapSides,
}) {
  // Non-finite is degenerate too: an infinite width would put every
  // finite x on the left and guess brightness.
  if (!x.isFinite || !width.isFinite || width <= 0) return swapSides;
  return (x < width / 2) != swapSides;
}

/// Whether a vertical swipe may run at all: the master switch, the switch
/// for that side, and the screen lock all have to allow it. The lock is
/// part of the policy because it used to only hide the controls while the
/// drags underneath stayed live.
bool verticalGestureAllowed({
  required bool masterEnabled,
  required bool brightnessEnabled,
  required bool volumeEnabled,
  required bool isBrightness,
  required bool locked,
}) {
  if (!masterEnabled || locked) return false;
  return isBrightness ? brightnessEnabled : volumeEnabled;
}

/// [slideDelta] at the user's chosen sensitivity.
double slideDeltaScaled(
  double dragUpPx,
  double heightPx,
  double heights,
  GestureSensitivity sensitivity,
) {
  final delta = slideDelta(dragUpPx, heightPx, heights) * sensitivity.factor;
  // Scaling a finite slide can overflow to infinity; degenerate is 0.
  return delta.isFinite ? delta : 0;
}

/// [scrubDeltaMs] at the user's chosen sensitivity.
int scrubDeltaMsScaled(
  double dxPx,
  double widthPx,
  int durationMs,
  GestureSensitivity sensitivity,
) => (scrubDeltaMs(dxPx, widthPx, durationMs) * sensitivity.factor).round();
