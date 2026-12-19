import 'dart:io';
import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/ui/adaptive_layout.dart';
import 'package:hutatsu/features/reader/reader_chrome.dart';

Future<void> _pump(WidgetTester tester, Widget widget, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(widget);
}

Widget _harness({
  required Size size,
  TextDirection direction = TextDirection.ltr,
  double textScale = 1,
  List<DisplayFeature> displayFeatures = const [],
  Widget? child,
}) {
  return MaterialApp(
    home: Directionality(
      textDirection: direction,
      child: MediaQuery(
        data: MediaQueryData(
          size: size,
          textScaler: TextScaler.linear(textScale),
          displayFeatures: displayFeatures,
        ),
        child: Scaffold(
          body: SizedBox(
            width: size.width,
            height: size.height,
            child:
                child ??
                const AdaptiveTwoPane(
                  primary: Text('PRIMARY', key: Key('primary')),
                  secondary: Text('SECONDARY', key: Key('secondary')),
                ),
          ),
        ),
      ),
    ),
  );
}

void main() {
  group('window size classes', () {
    test('boundaries are the Material 3 tokens', () {
      expect(windowSizeClassForWidth(599), WindowSizeClass.compact);
      expect(windowSizeClassForWidth(600), WindowSizeClass.medium);
      expect(windowSizeClassForWidth(839), WindowSizeClass.medium);
      expect(windowSizeClassForWidth(840), WindowSizeClass.expanded);
      expect(windowSizeClassForWidth(1199), WindowSizeClass.expanded);
      expect(windowSizeClassForWidth(1200), WindowSizeClass.large);
      expect(windowSizeClassForWidth(double.nan), WindowSizeClass.compact);
    });
  });

  group('twoPaneLayoutFor', () {
    test('phone and medium widths stay single-pane', () {
      expect(twoPaneLayoutFor(width: 400).twoPane, isFalse);
      expect(twoPaneLayoutFor(width: 700).twoPane, isFalse);
    });

    test('expanded tablet splits with both minima honoured', () {
      final l = twoPaneLayoutFor(width: 1280);
      expect(l.twoPane, isTrue);
      expect(l.primaryWidth, greaterThanOrEqualTo(kTwoPaneMinPrimaryWidth));
      expect(
        l.secondaryWidth,
        greaterThanOrEqualTo(kTwoPaneMinSecondaryWidth),
      );
      expect(l.primaryWidth + l.secondaryWidth, 1280);
      expect(l.hingeGap, 0);
    });

    test('separating hinge splits exactly at the hinge bounds', () {
      final l = twoPaneLayoutFor(
        width: 1024,
        displayFeatureBounds: const [Rect.fromLTWH(500, 0, 24, 800)],
      );
      expect(l.twoPane, isTrue);
      expect(l.primaryWidth, 500);
      expect(l.hingeGap, 24);
      expect(l.secondaryWidth, 500);
    });

    test('hinge leaving a cramped pane falls back to single', () {
      final l = twoPaneLayoutFor(
        width: 800,
        displayFeatureBounds: const [Rect.fromLTWH(200, 0, 24, 800)],
      );
      expect(l.twoPane, isFalse);
    });

    test('horizontal (tabletop) feature never splits side panes', () {
      final l = twoPaneLayoutFor(
        width: 700,
        displayFeatureBounds: const [Rect.fromLTWH(0, 400, 700, 24)],
      );
      expect(l.twoPane, isFalse);
      expect(l.hingeGap, 0);
    });

    test('font 200%: 840dp folds to single, 1280dp stays two-pane', () {
      expect(twoPaneLayoutFor(width: 840, textScale: 2).twoPane, isFalse);
      expect(twoPaneLayoutFor(width: 1280, textScale: 2).twoPane, isTrue);
      // The scaler is respected, not clamped away: 100% still splits.
      expect(twoPaneLayoutFor(width: 840).twoPane, isTrue);
    });

    test('TV and invalid geometry fail closed to single', () {
      expect(twoPaneLayoutFor(width: 1920, isTv: true).twoPane, isFalse);
      expect(twoPaneLayoutFor(width: double.nan).twoPane, isFalse);
      expect(twoPaneLayoutFor(width: 0).twoPane, isFalse);
      expect(twoPaneLayoutFor(width: -10).primaryWidth, 0);
    });
  });

  group('AdaptiveTwoPane widget', () {
    testWidgets('phone stacks primary above secondary', (tester) async {
      await _pump(tester, _harness(size: const Size(400, 800)), const Size(400, 800));
      final p = tester.getTopLeft(find.byKey(const Key('primary')));
      final s = tester.getTopLeft(find.byKey(const Key('secondary')));
      expect(s.dy, greaterThan(p.dy));
      expect(tester.takeException(), isNull);
    });

    testWidgets('tablet LTR: primary at start (left)', (tester) async {
      await _pump(tester, _harness(size: const Size(1280, 800)), const Size(1280, 800));
      final p = tester.getTopLeft(find.byKey(const Key('primary')));
      final s = tester.getTopLeft(find.byKey(const Key('secondary')));
      expect(p.dx, lessThan(s.dx));
      expect(tester.takeException(), isNull);
    });

    testWidgets('tablet RTL: primary at start (right)', (tester) async {
      await _pump(
        tester,
        _harness(size: const Size(1280, 800), direction: TextDirection.rtl),
        const Size(1280, 800),
      );
      final p = tester.getTopLeft(find.byKey(const Key('primary')));
      final s = tester.getTopLeft(find.byKey(const Key('secondary')));
      expect(p.dx, greaterThan(s.dx));
      expect(tester.takeException(), isNull);
    });

    testWidgets('hinge: primary pane ends before the hinge', (tester) async {
      await _pump(
        tester,
        _harness(
          size: const Size(1024, 800),
          displayFeatures: const [
            DisplayFeature(
              bounds: Rect.fromLTWH(500, 0, 24, 800),
              type: DisplayFeatureType.hinge,
              state: DisplayFeatureState.postureHalfOpened,
            ),
          ],
        ),
        const Size(1024, 800),
      );
      final p = tester.getRect(find.byKey(const Key('primary')));
      final s = tester.getTopLeft(find.byKey(const Key('secondary')));
      expect(p.right, lessThanOrEqualTo(500));
      expect(s.dx, greaterThanOrEqualTo(524));
      expect(tester.takeException(), isNull);
    });

    testWidgets('font 200% narrow: single column, no overflow', (
      tester,
    ) async {
      await _pump(
        tester,
        _harness(
          size: const Size(360, 640),
          textScale: 2,
          child: const AdaptiveTwoPane(
            primary: Text(
              'A very long primary heading that must wrap at 200 percent',
            ),
            secondary: Text(
              'A very long secondary paragraph that must also wrap '
              'instead of overflowing or being clipped away',
            ),
          ),
        ),
        const Size(360, 640),
      );
      expect(tester.takeException(), isNull);
      expect(find.textContaining('primary heading'), findsOneWidget);
    });
  });

  group('reader chrome a11y', () {
    testWidgets('bar button carries its label and a 48dp target', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: readerBarButton(
              Icons.skip_next_rounded,
              () => taps++,
              label: 'Next chapter',
            ),
          ),
        ),
      );
      expect(find.bySemanticsLabel('Next chapter'), findsOneWidget);
      final size = tester.getSize(find.byType(IconButton));
      expect(size.width, greaterThanOrEqualTo(kMinTouchTarget));
      expect(size.height, greaterThanOrEqualTo(kMinTouchTarget));
      await tester.tap(find.byType(IconButton));
      expect(taps, 1);
      handle.dispose();
    });

    testWidgets('disabled bar button cannot fire', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: readerBarButton(
              Icons.skip_previous_rounded,
              () => taps++,
              label: 'Previous chapter',
              enabled: false,
            ),
          ),
        ),
      );
      await tester.tap(find.byType(IconButton), warnIfMissed: false);
      expect(taps, 0);
    });
  });

  group('icon-only controls stay labelled (source gate)', () {
    String read(String path) => File(path).readAsStringSync();

    test('Echo transport labels reach phone tooltip and TV semantics', () {
      final src = read('lib/features/sources/echo_mini_bar.dart');
      expect(src, contains('required String label'));
      expect(src, contains('semanticLabel: label'));
      expect(src, contains('tooltip: label'));
      expect(src, contains('context.l10n.play'));
      expect(src, contains('context.l10n.pause'));
    });

    test('DRM player back and play/pause are labelled, bars directional', () {
      final src = read('lib/features/player/drm_player_screen.dart');
      expect(src, contains('tooltip: context.l10n.back'));
      expect(src, contains('context.l10n.pause'));
      expect(src, contains('PositionedDirectional'));
    });

    test('watch fullscreen is labelled with a 48dp target', () {
      final src = read('lib/features/player/player_watch_video.dart');
      expect(src, contains('tooltip: context.l10n.readerFullscreen'));
      expect(src, isNot(contains('width: 32,\n                                  height: 32')));
    });

    test('Echo screen is wired through AdaptiveTwoPane', () {
      final src = read('lib/features/sources/echo_sources_screen.dart');
      expect(src, contains('AdaptiveTwoPane('));
    });
  });
}
