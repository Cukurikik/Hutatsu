// Patrol E2E: boot failure decisions on a real device/emulator.
//
// Companion to the boot smoke scenarios: those prove progress and
// blocking; these prove the tap itself — Retry delivers retry for
// exactly the failed stage, Continue delivers continueBoot, a stage
// that is already re-running cannot be decided twice, and the
// failure block stays tappable in RTL at 200% font. Only the boot
// seam is pumped (see support/boot_e2e_harness.dart): no real boot,
// DI, network, storage, credentials or user data.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/boot/boot_progress.dart';
import 'package:patrol/patrol.dart';

import 'support/boot_e2e_harness.dart';

void main() {
  patrolTest('retry tap delivers retry for the failed stage only',
      ($) async {
    final controller = BootProgressController()
      ..markCompleted(BootStage.firebase)
      ..markFailed(BootStage.supabase);
    final boot = await pumpBootSplash($, controller);

    final pending = await expectBlocked($, boot, BootStage.supabase);
    await $(boot.retryButton).tap();
    await expectDecision(pending, BootDecision.retry);
  });

  patrolTest('continue tap delivers continueBoot, never before the tap',
      ($) async {
    final controller = BootProgressController()
      ..markFailed(BootStage.offlineProbe);
    final boot = await pumpBootSplash($, controller);

    final pending = await expectBlocked($, boot, BootStage.offlineProbe);
    await $(boot.continueButton).tap();
    await expectDecision(pending, BootDecision.continueBoot);
  });

  patrolTest('buttons disable while the stage re-runs: no double decision',
      ($) async {
    final controller = BootProgressController()
      ..markFailed(BootStage.mediaKit);
    final boot = await pumpBootSplash($, controller);

    // The gate marks the stage running while it re-runs it; both
    // buttons must disable so a second tap cannot spend another
    // retry or stash a decision for a later gate.
    controller.markRunning(BootStage.mediaKit);
    await $.pump();
    final retry = $.tester.widget<FilledButton>(boot.retryButton);
    final cont = $.tester.widget<OutlinedButton>(boot.continueButton);
    expect(retry.onPressed, isNull);
    expect(cont.onPressed, isNull);
  });

  patrolTest('failure block stays tappable in RTL at 200% font', ($) async {
    final controller = BootProgressController()
      ..markCompleted(BootStage.firebase)
      ..markFailed(BootStage.supabase);
    final boot = await pumpBootSplashScaled(
      $,
      controller,
      locale: const Locale('ar'),
      textScale: 2.0,
    );

    expect(
      Directionality.of($.tester.element(boot.retryButton)),
      TextDirection.rtl,
    );
    final pending = boot.controller.waitForDecision(BootStage.supabase);
    await $(boot.continueButton).tap();
    await expectDecision(pending, BootDecision.continueBoot);
  });
}
