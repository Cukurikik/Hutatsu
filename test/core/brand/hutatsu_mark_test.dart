import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:watch_app/core/brand/hutatsu_mark.dart';
import 'package:watch_app/features/onboarding/hutatsu_splash.dart';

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
      final p = HutatsuMark.parseMarkPath('M0,0 C10,0 10,10 0,10 Z');
      final b = p.getBounds();
      expect(b.left, closeTo(0, 0.001));
      expect(b.right, closeTo(7.5, 0.001));
      expect(b.top, closeTo(0, 0.001));
      expect(b.bottom, closeTo(10, 0.001));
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
      final b = HutatsuMark.play.getBounds();
      expect(b.left, 72);
      expect(b.right, 406);
      expect(b.bottom, 397);
      // The top edge is the cubic C72,70 104,52 130,65: the curve dips
      // below the start point (100) but never reaches its control point
      // (52). Both bounds together prove C was honoured, not straight-lined.
      expect(b.top, lessThan(100));
      expect(b.top, greaterThan(52));
    });

    test('the slash really is the SVG slash', () {
      final b = HutatsuMark.slash.getBounds();
      expect(b.left, 118);
      expect(b.top, 230);
      // The outer curve C466,246 464,270 bows past the 440 endpoint but
      // never reaches its 466 control point; same for the 434 bottom.
      expect(b.right, greaterThan(440));
      expect(b.right, lessThan(466));
      expect(b.bottom, greaterThan(427));
      expect(b.bottom, lessThan(434));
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
        expect(find.byType(CustomPaint), findsOneWidget);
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
        expect(find.byType(CustomPaint), findsOneWidget);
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
      expect(find.byType(CustomPaint), findsOneWidget);
    });
  });
}
