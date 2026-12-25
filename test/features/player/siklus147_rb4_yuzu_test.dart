import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/gesture_math.dart';

void main() {
  const min = 60000;

  test('pin147 scrubDeltaMs non-finite input is 0, never throws', () {
    expect(scrubDeltaMs(double.nan, 1000, 25 * min), 0);
    expect(scrubDeltaMs(100, double.nan, 25 * min), 0);
    expect(scrubDeltaMs(double.infinity, 1000, 25 * min), 0);
    expect(scrubDeltaMs(100, double.infinity, 25 * min), 0);
    expect(
      scrubDeltaMsScaled(
        double.nan,
        1000,
        25 * min,
        GestureSensitivity.high,
      ),
      0,
    );
  });

  test('pin147 slideDelta non-finite input is 0, never NaN/inf', () {
    expect(slideDelta(double.nan, 800, brightnessSlideHeights), 0);
    expect(slideDelta(100, double.nan, brightnessSlideHeights), 0);
    expect(slideDelta(100, 800, double.nan), 0);
    expect(slideDelta(double.infinity, 800, volumeSlideHeights), 0);
    expect(slideDelta(100, double.infinity, volumeSlideHeights), 0);
    expect(
      slideDeltaScaled(
        double.nan,
        800,
        brightnessSlideHeights,
        GestureSensitivity.low,
      ),
      0,
    );
  });

  test('pin147 finite values preserved exactly', () {
    expect(scrubDeltaMs(100, 1000, 25 * min), 6000);
    expect(scrubDeltaMs(-1000, 1000, 25 * min), -60000);
    expect(slideDelta(800, 800, 2), 0.5);
    expect(slideDelta(-400, 800, 2), -0.25);
  });
}
