import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/gesture_math.dart';

void main() {
  test('pin149 finite-extreme scrub overflow is 0, never throws', () {
    // Finite inputs can still overflow the ratio to infinity; .round()
    // on infinity throws, so the result is degenerate like siklus147.
    expect(scrubDeltaMs(1e308, 1e-308, 3600000), 0);
    expect(scrubDeltaMs(-1e308, 1e-308, 3600000), 0);
    expect(
      scrubDeltaMsScaled(1e308, 1e-308, 3600000, GestureSensitivity.high),
      0,
    );
  });

  test('pin149 finite-extreme slide overflow is 0, never infinity', () {
    expect(slideDelta(1e308, 1e-308, 1), 0);
    expect(slideDelta(-1e308, 1e-308, 1), 0);
    // Denominator underflows to zero although every input is finite.
    expect(slideDelta(1, 1e-308, 1e-308), 0);
    // Scaling a finite slide can overflow too.
    expect(
      slideDeltaScaled(1.7e308, 1, 1, GestureSensitivity.high),
      0,
    );
  });

  test('pin149 finite values preserved exactly', () {
    expect(scrubDeltaMs(100, 1000, 3600000), 12000);
    expect(scrubDeltaMs(-1000, 1000, 25 * 60 * 1000), -60000);
    expect(slideDelta(100, 1000, brightnessSlideHeights), closeTo(0.065, 1e-12));
    expect(slideDelta(800, 800, 2), 0.5);
    expect(
      slideDeltaScaled(800, 800, 2, GestureSensitivity.high),
      closeTo(0.75, 1e-12),
    );
    expect(
      scrubDeltaMsScaled(100, 1000, 3600000, GestureSensitivity.low),
      7200,
    );
  });
}
