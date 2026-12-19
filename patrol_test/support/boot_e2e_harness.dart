// Patrol E2E harness for the boot seam — the one production surface an
// on-device test may drive without touching real boot, DI, network,
// storage, credentials, profiles or content. The splash carries no
// user data, so these scenarios are safe on any device/emulator and
// in nightly CI with no secrets.
//
// What this harness pins down:
//  * Only BootSplashApp/BootSplashScreen + BootProgressController are
//    pumped. Never bootHutatsu(), never the real app: an E2E that
//    boots the real app would read real storage and could surface
//    real user data in CI artefacts.
//  * Decisions are recorded through the same callbacks production
//    wires (decideRetry/decideContinue), and asserted through the
//    same waitForDecision handshake the boot gate awaits — so a tap
//    is proven to deliver exactly the decision, for exactly the
//    stage whose failure block was showing.
//  * Boot never auto-continues: [expectBlocked] waits real time and
//    proves no decision materialises without a tap. That is an owner
//    decision (tap-to-continue, no timeout) and this harness is its
//    on-device guard.
//  * Finders are by Key, never by localized text: the same scenario
//    must pass in every locale, including RTL.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/boot/boot_progress.dart';
import 'package:hutatsu/core/boot/boot_splash_screen.dart';
import 'package:patrol/patrol.dart';

/// A pumped boot splash plus the controller driving it.
class BootE2E {
  BootE2E(this.controller);

  final BootProgressController controller;

  Finder get retryButton => find.byKey(const Key('boot-retry-button'));
  Finder get continueButton => find.byKey(const Key('boot-continue-button'));
  Finder get percent => find.byKey(const Key('boot-progress-percent'));
}

/// Pump the production boot shell with [controller], wiring the
/// buttons to the real decision handshake exactly as app_boot does.
Future<BootE2E> pumpBootSplash(
  PatrolIntegrationTester $,
  BootProgressController controller,
) async {
  await $.pumpWidget(
    BootSplashApp(
      progress: controller,
      onRetry: controller.decideRetry,
      onContinue: controller.decideContinue,
    ),
  );
  // Entrance is 700ms; pump past it so taps land on the settled tree.
  await $.pump(const Duration(milliseconds: 800));
  await $.pump();
  return BootE2E(controller);
}

/// Pump the splash body inside a locale/font-scaled shell, for the
/// RTL + 200% font on-device layout scenario. Same seam, same
/// callbacks; only the ambient MediaQuery/locale differ.
Future<BootE2E> pumpBootSplashScaled(
  PatrolIntegrationTester $,
  BootProgressController controller, {
  required Locale locale,
  required double textScale,
}) async {
  await $.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      locale: locale,
      home: Builder(
        builder: (context) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
          ),
          child: BootSplashScreen(
            progress: controller,
            onRetry: controller.decideRetry,
            onContinue: controller.decideContinue,
          ),
        ),
      ),
    ),
  );
  await $.pump(const Duration(milliseconds: 800));
  await $.pump();
  return BootE2E(controller);
}

/// Prove the gate is still blocked after [wait] of real time with no
/// tap, and return the pending decision future for the caller to
/// complete with a tap. Fails if boot ever grows an auto-continue
/// timeout: no decision may materialise without the user.
Future<Future<BootDecision>> expectBlocked(
  PatrolIntegrationTester $,
  BootE2E boot,
  BootStage stage, {
  Duration wait = const Duration(seconds: 2),
}) async {
  var decided = false;
  final pending = boot.controller.waitForDecision(stage);
  pending.then((_) => decided = true);
  await $.pump(wait);
  await $.pump();
  expect(decided, isFalse, reason: 'boot must never auto-continue');
  expect(boot.retryButton, findsOneWidget);
  expect(boot.continueButton, findsOneWidget);
  return pending;
}

/// Assert the decision a tap delivered is [expected]. Times out
/// loudly instead of hanging the nightly run.
Future<void> expectDecision(
  Future<BootDecision> pending,
  BootDecision expected,
) async {
  final decision = await pending.timeout(const Duration(seconds: 10));
  expect(decision, expected);
}
