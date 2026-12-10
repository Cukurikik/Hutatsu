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
    BootStage? retryStage;
    BootStage? continueStage;

    setUp(() {
      controller = BootProgressController();
      retryTaps = 0;
      continueTaps = 0;
      retryStage = null;
      continueStage = null;
    });

    Future<void> pumpSplash(
      WidgetTester tester, {
      bool disableAnimations = false,
      Set<BootStage> dismissed = const <BootStage>{},
    }) async {
      final splash = MaterialApp(
        home: BootSplashScreen(
          progress: controller,
          onRetry: (stage) {
            retryTaps++;
            retryStage = stage;
            controller.decideRetry(stage);
          },
          onContinue: (stage) {
            continueTaps++;
            continueStage = stage;
            controller.decideContinue(stage);
          },
          dismissed: dismissed,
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
      expect(retryStage, BootStage.supabase);

      await tester.tap(find.byKey(const Key('boot-continue-button')));
      await tester.pump();
      expect(continueTaps, 1);
      expect(continueStage, BootStage.supabase);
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
      expect(find.text('Continuing without Firebase.'), findsOneWidget);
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
        BootSplashApp(progress: controller, onRetry: (_) {}, onContinue: (_) {}),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BootSplashScreen), findsOneWidget);
      expect(find.text('0%'), findsOneWidget);
      expect(find.text('Starting…'), findsOneWidget);
    });
    testWidgets('retries exhausted for Supabase keeps the background-retry note', (
      tester,
    ) async {
      await pumpSplash(tester);
      await tester.pumpAndSettle();
      controller.markFailed(BootStage.supabase);
      controller.recordManualRetry(BootStage.supabase);
      controller.recordManualRetry(BootStage.supabase);
      controller.recordManualRetry(BootStage.supabase);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('boot-retry-button')), findsNothing);
      expect(
        find.text(
          'Continuing without Cloud sync — it will retry in the background.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('boot-continue-button')), findsOneWidget);
    });

    testWidgets('buttons are disabled while the failed stage is retrying', (
      tester,
    ) async {
      await pumpSplash(tester);
      await tester.pumpAndSettle();
      controller.markFailed(BootStage.firebase);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('boot-retry-button')), findsOneWidget);

      // The gate marks the stage running while its retry executes.
      controller.markRunning(BootStage.firebase);
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('boot-retry-button')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('boot-continue-button')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('boot-retry-button')));
      await tester.pump();
      expect(retryTaps, 0);

      // Retry finished (still failed): the buttons come back.
      controller.markFailed(BootStage.firebase);
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('boot-retry-button')))
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('boot-continue-button')),
            )
            .onPressed,
        isNotNull,
      );
    });

    testWidgets('failure icon matches the stage', (tester) async {
      await pumpSplash(tester);
      await tester.pumpAndSettle();
      controller.markFailed(BootStage.hiveSplashBox);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.storage_rounded), findsOneWidget);
      expect(find.byIcon(Icons.cloud_off_rounded), findsNothing);

      controller.markCompleted(BootStage.hiveSplashBox);
      controller.markFailed(BootStage.mediaKit);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.play_disabled_rounded), findsOneWidget);

      controller.markCompleted(BootStage.mediaKit);
      controller.markFailed(BootStage.appleTv);
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.tv_off_rounded), findsOneWidget);
    });

    testWidgets('a dismissed failed stage shows the next failed stage instead', (tester) async {
      await pumpSplash(tester, dismissed: {BootStage.firebase});
      await tester.pumpAndSettle();
      controller.markFailed(BootStage.firebase);
      controller.markFailed(BootStage.supabase);
      await tester.pumpAndSettle();
      // Firebase was Continued in gate 1: its block must not show while
      // gate 2 waits on Supabase.
      expect(find.text("Couldn't start Firebase"), findsNothing);
      expect(find.text("Couldn't start Cloud sync"), findsWidgets);
      expect(find.byKey(const Key('boot-retry-button')), findsOneWidget);
      expect(find.text('Retry (3 left)'), findsOneWidget);
    });

    testWidgets('dismissed stage stays hidden while Supabase retries', (tester) async {
      await pumpSplash(tester, dismissed: {BootStage.firebase});
      await tester.pumpAndSettle();
      controller.markFailed(BootStage.firebase);
      controller.markFailed(BootStage.supabase);
      await tester.pumpAndSettle();
      // Gate 2 marks Supabase running while its retry executes: the
      // Supabase block shows with both buttons disabled.
      controller.markRunning(BootStage.supabase);
      await tester.pump();
      expect(find.text("Couldn't start Firebase"), findsNothing);
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('boot-retry-button')))
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.byKey(const Key('boot-continue-button')),
            )
            .onPressed,
        isNull,
      );
      await tester.tap(find.byKey(const Key('boot-retry-button')));
      await tester.pump();
      expect(retryTaps, 0);
      // Retry finished (still failed): the Supabase buttons come back,
      // and tapping Retry reports Supabase, not Firebase.
      controller.markFailed(BootStage.supabase);
      await tester.pump();
      expect(
        tester
            .widget<FilledButton>(find.byKey(const Key('boot-retry-button')))
            .onPressed,
        isNotNull,
      );
      await tester.tap(find.byKey(const Key('boot-retry-button')));
      await tester.pump();
      expect(retryTaps, 1);
      expect(retryStage, BootStage.supabase);
    });

    testWidgets('dismiss + refresh() hides a visible failed block at once', (
      tester,
    ) async {
      // LOW-2 (ronde 5): no test covered BootProgressController.refresh().
      // The gate dismisses a stage by adding it to the SAME dismissed set
      // the splash was pumped with, then calls refresh() so the block
      // disappears without waiting for the next progress report.
      final dismissed = <BootStage>{};
      await pumpSplash(tester, dismissed: dismissed);
      await tester.pumpAndSettle();
      controller.markFailed(BootStage.supabase);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('boot-retry-button')), findsOneWidget);
      expect(find.text("Couldn't start Cloud sync"), findsWidgets);

      dismissed.add(BootStage.supabase);
      controller.refresh();
      // The failure block itself is gone on the next frame; the stage
      // label cross-fades (300 ms), so settle before asserting its text.
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('boot-retry-button')), findsNothing);
      expect(find.byKey(const Key('boot-continue-button')), findsNothing);
      expect(find.text("Couldn't start Cloud sync"), findsNothing);
    });

  });
}
