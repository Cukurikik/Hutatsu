import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/onboarding/hutatsu_splash.dart';

/// The vector mark is gone: HutatsuMark (geometry + parser) was deleted when
/// the crescent + katana master mark became the one logo (R-B1), and the geometry tests
/// went away with the code they tested - not to reach green. Production
/// changed first (the splash shows the master mark image); the tests follow it.
/// This file now covers the master-mark splash that replaced the vector mark.
void main() {
  group('HutatsuSplash widget', () {
    Future<void> pumpSplash(
      WidgetTester tester, {
      required double progress,
      double? size,
    }) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HutatsuSplash(progress: progress, size: size ?? 220),
          ),
        ),
      );
    }

    Finder splashDescendant(WidgetTester tester, Type type) =>
        find.descendant(
          of: find.byType(HutatsuSplash),
          matching: find.byType(type),
        );

    Image splashImage(WidgetTester tester) =>
        tester.widget<Image>(splashDescendant(tester, Image));

    Opacity splashOpacity(WidgetTester tester) =>
        tester.widget<Opacity>(splashDescendant(tester, Opacity));

    Transform splashScale(WidgetTester tester) =>
        tester.widget<Transform>(splashDescendant(tester, Transform));

    testWidgets('shows the master mark image at every stage', (
      tester,
    ) async {
      for (final progress in [0.0, 0.05, 0.35, 0.6, 0.9, 1.0]) {
        await pumpSplash(tester, progress: progress);
        expect(find.byType(HutatsuSplash), findsOneWidget);
        final image = splashImage(tester);
        expect(image.image, isA<AssetImage>());
        expect(
          (image.image as AssetImage).assetName,
          HutatsuSplash.artworkAsset,
        );
      }
    });

    testWidgets('progress 0 hides the mark completely', (tester) async {
      await pumpSplash(tester, progress: 0.0);
      expect(splashOpacity(tester).opacity, 0.0);
    });

    testWidgets('progress drives the fade in', (tester) async {
      await pumpSplash(tester, progress: 0.3);
      final mid = splashOpacity(tester).opacity;
      expect(mid, greaterThan(0.0));
      expect(mid, lessThan(1.0));
      await pumpSplash(tester, progress: 1.0);
      expect(splashOpacity(tester).opacity, 1.0);
    });

    testWidgets('progress drives the settle scale', (tester) async {
      await pumpSplash(tester, progress: 0.0);
      expect(
        splashScale(tester).transform.entry(0, 0),
        closeTo(0.96, 0.01),
      );
      await pumpSplash(tester, progress: 1.0);
      expect(
        splashScale(tester).transform.entry(0, 0),
        closeTo(1.0, 0.01),
      );
    });

    testWidgets(
      'reduced motion: progress 1.0 shows the finished mark at once',
      (tester) async {
        // No animation controller lives in this widget: one pump with the
        // finished progress is the whole appearance. Callers pass 1.0 when
        // animations are disabled, so nothing ever animates in that mode.
        await pumpSplash(tester, progress: 1.0);
        expect(splashOpacity(tester).opacity, 1.0);
        expect(
          splashScale(tester).transform.entry(0, 0),
          closeTo(1.0, 0.01),
        );
        expect(
          (splashImage(tester).image as AssetImage).assetName,
          HutatsuSplash.artworkAsset,
        );
      },
    );

    testWidgets('respects the requested size', (tester) async {
      await pumpSplash(tester, progress: 1.0);
      expect(tester.getSize(find.byType(HutatsuSplash)), const Size(220, 220));
      await pumpSplash(tester, progress: 1.0, size: 72);
      expect(tester.getSize(find.byType(HutatsuSplash)), const Size(72, 72));
    });
  });
}
