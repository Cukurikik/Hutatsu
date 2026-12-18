// Echo ambient visualizer: deterministic pattern, honest
// non-audio-reactive scope, motion only while playing and
// never under reduced motion. Fixtures only.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/echo/echo_visualizer.dart';

void main() {
  group('echoVisualizerSeed', () {
    test('is stable and identity-sensitive', () {
      expect(echoVisualizerSeed('repo@alpha|a'),
          echoVisualizerSeed('repo@alpha|a'));
      expect(echoVisualizerSeed('repo@alpha|a'),
          isNot(echoVisualizerSeed('repo@alpha|b')));
      // FNV-1a offset basis: the empty identity seeds to it.
      expect(echoVisualizerSeed(''), 0x811c9dc5);
    });
  });

  group('echoVisualizerBarHeight', () {
    test('stays in bounds and is deterministic', () {
      for (final seed in [0, 1, 123456789, 0xffffffff]) {
        for (var bar = 0; bar < 24; bar++) {
          for (final phase in [0.0, 0.25, 0.5, 0.99]) {
            final height = echoVisualizerBarHeight(
              seed: seed,
              bar: bar,
              phase: phase,
            );
            expect(height, inInclusiveRange(0.12, 1.0));
            expect(
              height,
              echoVisualizerBarHeight(
                seed: seed,
                bar: bar,
                phase: phase,
              ),
            );
          }
        }
      }
    });

    test('varies by bar, phase and seed, and wraps seamlessly', () {
      final seed = echoVisualizerSeed('repo@alpha|a');
      final bars = {
        for (var bar = 0; bar < 24; bar++)
          echoVisualizerBarHeight(seed: seed, bar: bar, phase: 0.3),
      };
      expect(bars.length, greaterThan(12));
      expect(
        echoVisualizerBarHeight(seed: seed, bar: 3, phase: 0.1),
        isNot(echoVisualizerBarHeight(seed: seed, bar: 3, phase: 0.6)),
      );
      expect(
        echoVisualizerBarHeight(seed: seed, bar: 3, phase: 0.3),
        isNot(
          echoVisualizerBarHeight(
            seed: echoVisualizerSeed('repo@alpha|b'),
            bar: 3,
            phase: 0.3,
          ),
        ),
      );
      // Whole cycles per loop: phase 1 is phase 0 again.
      expect(
        echoVisualizerBarHeight(seed: seed, bar: 3, phase: 1),
        closeTo(
          echoVisualizerBarHeight(seed: seed, bar: 3, phase: 0),
          1e-9,
        ),
      );
    });
  });

  group('EchoVisualizer widget', () {
    Future<double> pumpBars(
      WidgetTester tester, {
      required bool playing,
      bool disableAnimations = false,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: disableAnimations),
            child: Scaffold(
              body: EchoVisualizer(
                seed: 42,
                playing: playing,
                color: Colors.red,
                semanticLabel: 'Visualizer',
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      return tester
          .widget<CustomPaint>(find.byType(CustomPaint).last)
          .painter!
          .let((p) => (p as EchoVisualizerPainter).phase);
    }

    double phaseOf(WidgetTester tester) =>
        (tester.widget<CustomPaint>(find.byType(CustomPaint).last).painter!
                as EchoVisualizerPainter)
            .phase;

    testWidgets('animates only while playing, freezes on pause',
        (tester) async {
      final start = await pumpBars(tester, playing: true);
      await tester.pump(const Duration(milliseconds: 600));
      final moved = phaseOf(tester);
      expect(moved, isNot(start));

      // Rebuild paused: the pattern freezes where it is.
      await pumpBars(tester, playing: false);
      final frozen = phaseOf(tester);
      await tester.pump(const Duration(milliseconds: 600));
      expect(phaseOf(tester), frozen);
      expect(find.bySemanticsLabel('Visualizer'), findsOneWidget);
    });

    testWidgets('reduced motion stands still even while playing',
        (tester) async {
      final start = await pumpBars(
        tester,
        playing: true,
        disableAnimations: true,
      );
      await tester.pump(const Duration(milliseconds: 600));
      expect(phaseOf(tester), start);
    });
  });
}

extension<T> on T {
  R let<R>(R Function(T value) transform) => transform(this);
}
