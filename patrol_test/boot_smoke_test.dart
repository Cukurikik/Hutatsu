// Patrol E2E smoke tests for the boot gate.
//
// These run on a real device/emulator via `patrol test` (see
// .github/workflows/patrol-nightly.yml), NOT under `flutter test`:
// patrol_test/ is outside test/ on purpose.
//
// Safety contract: the tests pump only the production boot splash seam
// (BootSplashApp + BootProgressController). They never boot the real
// app, never touch DI, network, storage, credentials, profiles, or
// content, and never weaken the Kids/incognito/identity gates -- the
// splash carries no user data at all. Stage completions are driven
// directly on the controller, exactly like the host widget tests in
// test/core/boot/boot_splash_screen_test.dart.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/boot/boot_progress.dart';
import 'package:hutatsu/core/boot/boot_splash_screen.dart';
import 'package:patrol/patrol.dart';

void main() {
  patrolTest('boot splash shows real progress from 0% to 100%', ($) async {
    final controller = BootProgressController();
    addTearDown(controller.dispose);

    await $.pumpWidgetAndSettle(
      BootSplashApp(
        progress: controller,
        onRetry: (_) {},
        onContinue: (_) {},
      ),
    );

    expect($(const Key('boot-progress-percent')).text, '0%');
    expect(find.byKey(const Key('boot-retry-button')), findsNothing);
    expect(find.byKey(const Key('boot-continue-button')), findsNothing);

    for (final stage in BootStage.values) {
      controller.markCompleted(stage);
    }
    await $.pumpAndSettle();

    expect($(const Key('boot-progress-percent')).text, '100%');
    expect(controller.value.isComplete, isTrue);
    expect(controller.value.hasFailure, isFalse);
  });

  patrolTest(
    'failed boot stage blocks on Retry or Continue until a tap decides',
    ($) async {
      final controller = BootProgressController();
      addTearDown(controller.dispose);
      BootStage? continuedStage;

      await $.pumpWidgetAndSettle(
        BootSplashApp(
          progress: controller,
          onRetry: controller.decideRetry,
          onContinue: (stage) {
            continuedStage = stage;
            controller.decideContinue(stage);
          },
        ),
      );

      controller.markFailed(BootStage.offlineProbe);
      await $.pumpAndSettle();

      // The gate is visible and nothing auto-continues: no decision is
      // recorded until the user taps (owner rule, no auto-Continue).
      expect(find.byKey(const Key('boot-retry-button')), findsOneWidget);
      expect(find.byKey(const Key('boot-continue-button')), findsOneWidget);
      expect(continuedStage, isNull);

      final decision = controller.waitForDecision(BootStage.offlineProbe);
      await $(const Key('boot-continue-button')).tap();
      await $.pumpAndSettle();

      expect(continuedStage, BootStage.offlineProbe);
      expect(await decision, BootDecision.continueBoot);
    },
  );
}
