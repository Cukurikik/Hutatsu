import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_visualizer.dart';

void main() {
  group('pin117 echoVisualizerBarHeight non-finite phase', () {
    test('NaN/Infinity phase fail closed to frozen phase 0', () {
      for (final bar in [0, 3, 23]) {
        final frozen = echoVisualizerBarHeight(seed: 42, bar: bar, phase: 0);
        expect(
          echoVisualizerBarHeight(seed: 42, bar: bar, phase: double.nan),
          frozen,
        );
        expect(
          echoVisualizerBarHeight(
            seed: 42,
            bar: bar,
            phase: double.infinity,
          ),
          frozen,
        );
        expect(
          echoVisualizerBarHeight(
            seed: 42,
            bar: bar,
            phase: double.negativeInfinity,
          ),
          frozen,
        );
      }
    });

    test('finite phase wrapping and range unchanged', () {
      expect(
        echoVisualizerBarHeight(seed: 7, bar: 2, phase: 1.25),
        echoVisualizerBarHeight(seed: 7, bar: 2, phase: 0.25),
      );
      for (var bar = 0; bar < 24; bar++) {
        final h = echoVisualizerBarHeight(seed: 99, bar: bar, phase: 0.5);
        expect(h, inInclusiveRange(0.12, 1.0));
      }
    });
  });
}
