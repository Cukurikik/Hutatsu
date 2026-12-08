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
///
/// The crescent artwork itself uses only straight lines, so its bounds are
/// exact from `getBounds()`; this helper survives for the cubic parser test
/// below.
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

    test('parses cubic curves (C) — the parser still supports them', () {
      // A straight-line trace of the same endpoints would bound at x=0;
      // the curve bows out to x=7.5 at t=0.5, which only cubicTo draws.
      // getBounds is exact for the straight-line endpoints (left/top/
      // bottom); only the curve's bow needs tight bounds, because
      // getBounds returns the control-point hull (right=10.0 here —
      // CI run #11), not the curve. The current artwork uses only M/L/Z,
      // but a future curve must not silently straight-line.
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
    test('all three parts parse and are non-empty', () {
      for (final p in [
        HutatsuMark.crescent,
        HutatsuMark.blade,
        HutatsuMark.slash,
      ]) {
        expect(p.getBounds().isEmpty, isFalse);
      }
    });

    test('every part sits inside the box the painter scales from', () {
      const box = Rect.fromLTRB(0, 0, 512, 512);
      for (final entry in {
        'crescent': HutatsuMark.crescent,
        'blade': HutatsuMark.blade,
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

    test('the crescent really is the SVG crescent', () {
      // Exact extrema of the traced crescent (M/L/Z only, so getBounds is
      // exact — no control-point hull involved): leftmost L49.8,258.9,
      // topmost L243.8,62.5, rightmost L432.7,262.7, bottommost L259.1,449.4.
      // Computed from the traced master, not from the drawn pixels.
      // Components are closeTo, not ==: Skia stores points as float32, so
      // a non-integer coordinate such as 49.8 comes back a hair off the
      // double literal (the printed Rects look identical — the difference
      // is below print precision).
      final b = HutatsuMark.crescent.getBounds();
      expect(b.left, closeTo(49.8, 0.01));
      expect(b.top, closeTo(62.5, 0.01));
      expect(b.right, closeTo(432.7, 0.01));
      expect(b.bottom, closeTo(449.4, 0.01));
    });

    test('the blade really is the SVG blade', () {
      // L25.5,435.3 (left/bottom) … L404.0,171.6 (right/top).
      final b = HutatsuMark.blade.getBounds();
      expect(b.left, closeTo(25.5, 0.01));
      expect(b.top, closeTo(171.6, 0.01));
      expect(b.right, closeTo(404.0, 0.01));
      expect(b.bottom, closeTo(435.5, 0.01));
    });

    test('the slash really is the SVG slash', () {
      // L220.3,268.6 … L486.4,87.7.
      final b = HutatsuMark.slash.getBounds();
      expect(b.left, closeTo(220.3, 0.01));
      expect(b.top, closeTo(87.7, 0.01));
      expect(b.right, closeTo(486.4, 0.01));
      expect(b.bottom, closeTo(268.6, 0.01));
    });

    test('the blade axis matches the artwork geometry', () {
      // Blade runs ~(26.6,435.5) → ~(404.0,171.6): the traced master
      // measures its axis at -35.1° off horizontal.
      expect(HutatsuMark.bladeAngleDeg, closeTo(-35.1, 0.5));
    });

    test('paths are cached, not reparsed on every frame', () {
      expect(identical(HutatsuMark.crescent, HutatsuMark.crescent), isTrue);
      expect(identical(HutatsuMark.blade, HutatsuMark.blade), isTrue);
      expect(identical(HutatsuMark.slash, HutatsuMark.slash), isTrue);
    });
  });

  group('HutatsuSplash widget', () {
    Future<void> pumpSplash(
      WidgetTester tester, {
      required double progress,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HutatsuSplash(progress: progress),
          ),
        ),
      );
    }

    testWidgets('renders without throwing at every stage of the animation', (
      tester,
    ) async {
      // 0.35 is mid blade-throw (t < 0.60 draws the ghosts); 0.6 is the
      // throw's end; 1.0 is the finished mark.
      for (final progress in [0.0, 0.05, 0.35, 0.6, 0.9, 1.0]) {
        await pumpSplash(tester, progress: progress);
        expect(find.byType(HutatsuSplash), findsOneWidget);
        expect(find.byWidgetPredicate(hutatsuPainterPaint), findsOneWidget);
      }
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
    });
  });
}
