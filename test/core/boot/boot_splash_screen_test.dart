import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/boot/boot_progress.dart';
import 'package:hutatsu/core/boot/boot_splash_screen.dart';
import 'package:hutatsu/features/onboarding/hutatsu_splash.dart';

void main() {
  group('BootSplashScreen', () {
    late BootProgressController controller;
    var retryTaps = 0;
    var continueTaps = 0;

    setUp(() {
      controller = BootProgressController();
      retryTaps = 0;
      continueTaps = 0;
    });

    Future<void> pumpSplash(
      WidgetTester tester, {
      bool disableAnimations = false,
    }) async {
      final splash = MaterialApp(
        home: BootSplashScreen(
          progress: controller,
          onRetry: () {
            retryTaps++;
            controller.decideRetry();
          },
          onContinue: () {
            continueTaps++;
            controller.decideContinue();
          },
        ),
      );
      if (disableAnimations) {
        await tester.pumpWidget(
          MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: splash,
          ),
        );
      } else {
        await tester.pumpWidget(splash);
      }
    }

    double barValue(WidgetTester tester) => tester
        .widget<LinearProgressIndicator>(
          find.descendant(
            of: find.byKey(const Key('boot-progress-bar')),
            matching: find.byType(LinearProgressIndicator),
          ),
        )
        .value!;

    testWidgets('shows 0% and Starting before any stage finishes', (
      tester,
    ) async {
      await pumpSplash(tester);
      await tester.pumpAndSettle();
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('Starting…'), findsOneWidget);
      expect(barValue(tester), 0.0);
      expect(find.byType(HutatsuSplash), findsOneWidget);
    });

    testWidgets('progress follows real stage completions', (tester) async {
      await pumpSplash(tester);
      await tester.pumpAndSettle();
      controller.markCompleted(BootStage.firebase);
      controller.markCompleted(BootStage.appleTv);
      controller.markCompleted(BootStage.offlineProbe);
      await tester.pumpAndSettle();
      expect(find.text('50%'), findsOneWidget);
      expect(barValue(tester), closeTo(0.5, 0.01));
      // Last completed stage in stage order names the label.
      expect(find.text('Connection check'), findsOneWidget);
    });

    testWidgets('all stages done shows 100%', (tester) async {
      await pumpSplash(tester);
      await tester.pumpAndSettle();
      for (final stage in BootStage.values) {
        controller.markCompleted(stage);
      }
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);
      expect(barValue(tester), closeTo(1.0, 0.01));
    });

    testWidgets('failed stage shows error, retry and continue', (tester) async {
      await pumpSplash(tester);
      await tester.pumpAndSettle();
      controller.markFailed(BootStage.supabase);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't start Cloud sync"), findsWidgets);
      expect(find.byKey(const Key('boot-retry-button')), findsOneWidget);
      expect(find.text('Retry (3 left)'), findsOneWidget);
      expect(find.byKey(const Key('boot-continue-button')), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);

      await tester.tap(find.byKey(const Key('boot-retry-button')));
      await tester.pump();
      expect(retryTaps, 1);

      await tester.tap(find.byKey(const Key('boot-continue-button')));
      await tester.pump();
      expect(continueTaps, 1);
    });

    testWidgets('retry count drops as manual retries are spent', (
      tester,
    ) async {
      await pumpSplash(tester);
      await tester.pumpAndSettle();
      controller.markFailed(BootStage.firebase);
      controller.recordManualRetry(BootStage.firebase);
      await tester.pumpAndSettle();
      expect(find.text('Retry (2 left)'), findsOneWidget);
    });

    testWidgets('retries exhausted hides retry, keeps continue', (
      tester,
    ) async {
      await pumpSplash(tester);
      await tester.pumpAndSettle();
      controller.markFailed(BootStage.firebase);
      controller.recordManualRetry(BootStage.firebase);
      controller.recordManualRetry(BootStage.firebase);
      controller.recordManualRetry(BootStage.firebase);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('boot-retry-button')), findsNothing);
      expect(
        find.text(
          'Continuing without Firebase — it will retry in the background.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('boot-continue-button')), findsOneWidget);
    });

    testWidgets('reduced motion shows the finished artwork at once', (
      tester,
    ) async {
      await pumpSplash(tester, disableAnimations: true);
      for (final stage in BootStage.values) {
        controller.markCompleted(stage);
      }
      await tester.pump();
      expect(find.text('100%'), findsOneWidget);
      expect(barValue(tester), closeTo(1.0, 0.01));
      final opacity = tester.widget<Opacity>(
        find.descendant(
          of: find.byType(HutatsuSplash),
          matching: find.byType(Opacity),
        ),
      );
      expect(opacity.opacity, 1.0);
    });

    testWidgets('BootSplashApp mounts the splash with localizations', (
      tester,
    ) async {
      await tester.pumpWidget(
        BootSplashApp(progress: controller, onRetry: () {}, onContinue: () {}),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BootSplashScreen), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('Starting…'), findsOneWidget);
    });
  });
}
