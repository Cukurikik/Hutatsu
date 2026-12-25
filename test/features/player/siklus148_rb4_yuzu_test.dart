import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/player/gesture_math.dart';

void main() {
  test('pin148 non-finite width resolves to right-half default', () {
    // Degenerate width must not guess brightness: right half by default.
    expect(
      dragIsBrightnessSide(x: 100, width: double.infinity, swapSides: false),
      isFalse,
    );
    expect(
      dragIsBrightnessSide(x: 100, width: double.infinity, swapSides: true),
      isTrue,
    );
    expect(
      dragIsBrightnessSide(x: 100, width: double.nan, swapSides: false),
      isFalse,
    );
    expect(
      dragIsBrightnessSide(x: 100, width: double.nan, swapSides: true),
      isTrue,
    );
  });

  test('pin148 non-finite x resolves to right-half default', () {
    expect(
      dragIsBrightnessSide(
        x: double.negativeInfinity,
        width: 1000,
        swapSides: false,
      ),
      isFalse,
    );
    expect(
      dragIsBrightnessSide(
        x: double.negativeInfinity,
        width: 1000,
        swapSides: true,
      ),
      isTrue,
    );
    expect(
      dragIsBrightnessSide(x: double.infinity, width: 1000, swapSides: false),
      isFalse,
    );
    expect(
      dragIsBrightnessSide(x: double.nan, width: 1000, swapSides: false),
      isFalse,
    );
    expect(
      dragIsBrightnessSide(x: double.nan, width: 1000, swapSides: true),
      isTrue,
    );
  });

  test('pin148 finite sides preserved exactly', () {
    expect(dragIsBrightnessSide(x: 100, width: 1000, swapSides: false), isTrue);
    expect(
      dragIsBrightnessSide(x: 900, width: 1000, swapSides: false),
      isFalse,
    );
    expect(
      dragIsBrightnessSide(x: 100, width: 1000, swapSides: true),
      isFalse,
    );
    expect(dragIsBrightnessSide(x: 900, width: 1000, swapSides: true), isTrue);
    // Centre line belongs to the right half, as before.
    expect(
      dragIsBrightnessSide(x: 500, width: 1000, swapSides: false),
      isFalse,
    );
    expect(dragIsBrightnessSide(x: 0, width: 0, swapSides: false), isFalse);
    expect(dragIsBrightnessSide(x: 0, width: -10, swapSides: true), isTrue);
  });
}
