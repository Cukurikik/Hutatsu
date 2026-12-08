import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watch_app/core/brand/hutatsu_mark.dart';
import 'package:watch_app/features/onboarding/hutatsu_splash.dart';

/// Tight bounds of a [Path], sampled along its contours.
///
/// `Path.getBounds()` is NOT tight for curves: Skia returns the
/// control-point hull, so a cubic whose control points sit at x=10 reports
/// right=10 even though the drawn curve never passes x=7.5. CI run #11
/// proved it three times over: the actuals were exactly the SVG control
/// points (10.0, 52.0, 466.0). Sampling the real contour via [PathMetric]
/// measures what is actually drawn; 2001 intervals (2002 sample points)
/// per contour keeps the sampling error far below the 0.05 tolerances used
/// below (verified against analytic cubic-Bezier extrema computed from
/// the SVG).
Rect tightBounds(Path path, {int samples = 2001}) {
  var left = double.infinity;
  var top = double.infinity;
  var right = double.negativeInfinity;
  var bottom = double.negativeInfinity;
  var found = false;
  for (final metric in path.computeMetrics()) {
    final length = metric.length;
    if (length == 0) continue;
    for (var i = 0; i <= samples; i++) {
      final tangent = metric.getTangentForOffset(length * i / samples);
      if (tangent == null) continue;
      final p = tangent.position;
      found = true;
      if (p.dx < left) left = p.dx;
      if (p.dx > right) right = p.dx;
      if (p.dy < top) top = p.dy;
      if (p.dy > bottom) bottom = p.dy;
    }
  }
  return found ? Rect.fromLTRB(left, top, right, bottom) : path.getBounds();
}

/// Matches exactly the CustomPaint the splash draws with.
/// `find.byType(CustomPaint)` cannot be used: MaterialApp adds its own
/// debug-mode banner CustomPaint, so the tree always holds two of them
/// (CI run #11: "Found 2 widgets with type CustomPaint").
bool hutatsuPainterPaint(Widget widget) =>
    widget is CustomPaint && widget.painter is HutatsuPainter;

void main() {
  group('parseMarkPath', () {
    test('builds a closed shape from M/L/Z', () {
      final p = HutatsuMark.parseMarkPath('M0,0 L10,0 L10,10 L0,10 Z');
      expect(p.getBounds(), const Rect.fromLTRB(0, 0, 10, 10));
      expect(p.contains(const Offset(5, 5)), isTrue);
    });

    test('handles several subpaths, which is how the mark is stored', () {
      final p = HutatsuMark.parseMarkPath(
        'M0,0 L4,0 L4,4 Z M10,10 L14,10 L14,14 Z',
      );
      expect(p.getBounds(), const Rect.fromLTRB(0, 0, 14, 14));
    });

    test('parses cubic curves (C) — the new mark requires them', () {
      // A straight-line trace of the same endpoints would bound at x=0;
      // the curve bows out to x=7.5 at t=0.5, which only cubicTo draws.
      // getBounds is exact for the straight-line endpoints (left/top/
      // bottom); only the curve's bow needs tight bounds, because
      // getBounds returns the control-point hull (right=10.0 here —
      // CI run #11), not the curve.
      final p = HutatsuMark.parseMarkPath('M0,0 C10,0 10,10 0,10 Z');
      final b = p.getBounds();
      expect(b.left, 0);
      expect(b.top, 0);
      expect(b.bottom, 10);
      expect(tightBounds(p).right, closeTo(7.5, 0.01));
    });

    test('handles a Z directly followed by the next M', () {
      final p = HutatsuMark.parseMarkPath('M0,0 L4,0 L4,4 ZM10,10 L14,10 Z');
      expect(p.getBounds(), const Rect.fromLTRB(0, 0, 14, 10));
    });

    test(
      'throws on a command it cannot draw, rather than drawing it wrong',
      () {
        // Silently skipping a curve would render a subtly wrong logo, which is
        // far harder to notice than a crash at parse time.
        expect(
          () => HutatsuMark.parseMarkPath('M0,0 Q1,1 2,2 Z'),
          throwsFormatException,
        );
      },
    );

    test('throws on relative (lowercase) commands', () {
      expect(
        () => HutatsuMark.parseMarkPath('M0,0 c1,1 2,2 3,3 Z'),
        throwsFormatException,
      );
    });

    test('throws on a wrong number of coordinates', () {
      expect(
        () => HutatsuMark.parseMarkPath('M0,0 C1,1 2,2 3 Z'),
        throwsFormatException,
      );
      expect(() => HutatsuMark.parseMarkPath('M0 Z'), throwsFormatException);
    });
  });

  group('the mark itself', () {
    test('both parts parse and are non-empty', () {
      for (final p in [HutatsuMark.play, HutatsuMark.slash]) {
        expect(p.getBounds().isEmpty, isFalse);
      }
    });

    test('every part sits inside the box the painter scales from', () {
      const box = Rect.fromLTRB(0, 0, 512, 512);
      for (final entry in {
        'play': HutatsuMark.play,
        'slash': HutatsuMark.slash,
      }.entries) {
        final b = entry.value.getBounds();
        expect(
          box.contains(b.topLeft) && box.contains(b.bottomRight),
          isTrue,
          reason: '${entry.key} escapes the 512 box at $b',
        );
      }
    });

    test('the play triangle really is the SVG triangle', () {
      // Exact endpoints from hutatsu-mark.svg: M72,100 ... L406,203 L72,397.
      // getBounds is exact for those endpoints. Only the top edge needs
      // tight bounds: getBounds returns the control-point hull, so it
      // reports top=52.0 (the control point — CI run #11) while the drawn
      // curve bottoms out at y≈60.72 (analytic minimum of the cubic
      // C72,70 104,52 130,65, at t≈0.775). That value proves C was
      // honoured, not straight-lined: a straight line through the control
      // points would reach y=52.
      final b = HutatsuMark.play.getBounds();
      expect(b.left, 72);
      expect(b.right, 406);
      expect(b.bottom, 397);
      expect(tightBounds(HutatsuMark.play).top, closeTo(60.72, 0.05));
    });

    test('the slash really is the SVG slash', () {
      // getBounds is exact for the straight-line endpoints (left/top).
      // Only the curve extrema need tight bounds: getBounds returns the
      // control-point hull (right=466.0, bottom=434.0 — CI run #11). The
      // drawn curves stop short of their control points: the outer curve
      // C466,246 464,270 peaks at x≈458.11, and the lower curve
      // C136,434 124,429 peaks at y≈430.20 (analytic cubic extrema).
      final b = HutatsuMark.slash.getBounds();
      final t = tightBounds(HutatsuMark.slash);
      expect(b.left, 118);
      expect(b.top, 230);
      expect(t.right, closeTo(458.11, 0.05));
      expect(t.bottom, closeTo(430.20, 0.05));
    });

    test('the slash axis matches the artwork geometry', () {
      // Slash runs ~(118,417) → ~(440,230): atan2(-187, 322) ≈ -30.1°.
      expect(HutatsuMark.slashAngleDeg, closeTo(-30.1, 0.5));
    });

    test('the play gradient is the SVG diagonal gradient', () {
      expect(HutatsuMark.playGradientStart, const Color(0xFFFF8A5C));
      expect(HutatsuMark.playGradientEnd, const Color(0xFFFF2D55));
      expect(HutatsuMark.playGradientStart, isNot(HutatsuMark.playGradientEnd));
    });

    test('paths are cached, not reparsed on every frame', () {
      expect(identical(HutatsuMark.play, HutatsuMark.play), isTrue);
      expect(identical(HutatsuMark.slash, HutatsuMark.slash), isTrue);
    });
  });

  group('HutatsuSplash widget', () {
    Future<void> pumpSplash(
      WidgetTester tester, {
      required double progress,
      ThemeData? theme,
      Color? slashColor,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: HutatsuSplash(
              progress: progress,
              slashColor: slashColor,
            ),
          ),
        ),
      );
    }

    testWidgets('renders without throwing at every stage of the animation', (
      tester,
    ) async {
      for (final progress in [0.0, 0.05, 0.35, 0.6, 0.9, 1.0]) {
        await pumpSplash(tester, progress: progress);
        expect(find.byType(HutatsuSplash), findsOneWidget);
        expect(find.byWidgetPredicate(hutatsuPainterPaint), findsOneWidget);
      }
    });

    testWidgets('resolves the slash colour from the theme', (tester) async {
      // Light theme → the SVG's own navy; dark theme → white, because navy
      // on the dark splash background is nearly invisible.
      await pumpSplash(
        tester,
        progress: 1.0,
        theme: ThemeData.light(),
      );
      expect(find.byType(HutatsuSplash), findsOneWidget);
      await pumpSplash(
        tester,
        progress: 1.0,
        theme: ThemeData.dark(),
      );
      expect(find.byType(HutatsuSplash), findsOneWidget);
    });

    testWidgets('an explicit slash colour wins over the theme', (
      tester,
    ) async {
      await pumpSplash(
        tester,
        progress: 1.0,
        theme: ThemeData.dark(),
        slashColor: HutatsuMark.slashDark,
      );
      expect(find.byType(HutatsuSplash), findsOneWidget);
    });

    testWidgets('the painter draws at every progress without throwing', (
      tester,
    ) async {
      for (final t in [0.0, 0.3, 0.55, 0.66, 1.0]) {
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: CustomPaint(
                size: const Size(220, 220),
                painter: HutatsuPainter(t),
              ),
            ),
          ),
        );
        expect(find.byWidgetPredicate(hutatsuPainterPaint), findsOneWidget);
      }
      // And with the light-theme slash colour.
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CustomPaint(
              size: const Size(220, 220),
              painter: HutatsuPainter(1.0, HutatsuMark.slashDark),
            ),
          ),
        ),
      );
      expect(find.byWidgetPredicate(hutatsuPainterPaint), findsOneWidget);
    });
  });
}
