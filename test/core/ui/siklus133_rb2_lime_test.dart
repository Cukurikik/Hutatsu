import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/backdrop_focus.dart';

void main() {
  final cols = <double>[0, 0, 0, 0, 0, 0, 0, 0, 0.5, 0.5];

  test('non-finite visible fraction stays centred, never throws', () {
    expect(horizontalBias(cols, double.nan), 0);
    expect(horizontalBias(cols, double.negativeInfinity), 0);
    expect(horizontalBias(cols, double.infinity), 0);
  });

  test('non-positive visible fraction stays centred', () {
    expect(horizontalBias(cols, 0), 0);
    expect(horizontalBias(cols, -1), 0);
  });

  test('non-finite aspects stay centred, never throw', () {
    expect(BackdropFocus(cols, 16 / 9).biasFor(double.nan), 0);
    expect(BackdropFocus(cols, double.infinity).biasFor(0.73), 0);
    expect(BackdropFocus(cols, double.nan).biasFor(0.73), 0);
  });

  test('finite crop bias is unchanged', () {
    expect(horizontalBias(cols, 0.4), greaterThan(0.3));
    expect(BackdropFocus(cols, 16 / 9).biasFor(0.73), greaterThan(0.3));
    expect(BackdropFocus(cols, 16 / 9).biasFor(2.0), 0);
  });
}
