import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/boot/boot_progress.dart';

void main() {
  group('BootProgress stage -> progress mapping', () {
    test('starts at 0 of 6', () {
      const progress = BootProgress();
      expect(progress.completedCount, 0);
      expect(progress.totalCount, 6);
      expect(progress.fraction, 0.0);
      expect(progress.hasFailure, isFalse);
      expect(progress.isComplete, isFalse);
    });

    test('fraction is completed over total', () {
      final controller = BootProgressController();
      controller.markCompleted(BootStage.firebase);
      controller.markCompleted(BootStage.appleTv);
      controller.markCompleted(BootStage.offlineProbe);
      expect(controller.value.completedCount, 3);
      expect(controller.value.fraction, 0.5);
    });

    test('all six stages complete is 1.0', () {
      final controller = BootProgressController();
      for (final stage in BootStage.values) {
        controller.markCompleted(stage);
      }
      expect(controller.value.fraction, 1.0);
      expect(controller.value.isComplete, isTrue);
    });

    test('a failed stage does not count toward progress', () {
      final controller = BootProgressController();
      controller.markCompleted(BootStage.firebase);
      controller.markFailed(BootStage.supabase);
      expect(controller.value.fraction, closeTo(1 / 6, 0.001));
      expect(controller.value.hasFailure, isTrue);
      expect(controller.value.firstFailedStage, BootStage.supabase);
    });

    test('a retried stage counts once it succeeds', () {
      final controller = BootProgressController();
      controller.markFailed(BootStage.mediaKit);
      expect(controller.value.fraction, 0.0);
      controller.markCompleted(BootStage.mediaKit);
      expect(controller.value.fraction, closeTo(1 / 6, 0.001));
      expect(controller.value.hasFailure, isFalse);
      expect(controller.value.firstFailedStage, isNull);
    });

    test('first failed stage follows stage order', () {
      final controller = BootProgressController();
      controller.markFailed(BootStage.supabase);
      controller.markFailed(BootStage.firebase);
      expect(controller.value.firstFailedStage, BootStage.firebase);
    });

    test('dismissed failed stages are excluded from the visible failure', () {
      final controller = BootProgressController();
      controller.markFailed(BootStage.firebase);
      controller.markFailed(BootStage.supabase);
      expect(
        controller.value.firstFailedStageExcluding({BootStage.firebase}),
        BootStage.supabase,
      );
      expect(
        controller.value.firstFailedStageExcluding({
          BootStage.firebase,
          BootStage.supabase,
        }),
        isNull,
      );
      // The underlying failed set is untouched: only the view excludes.
      expect(controller.value.firstFailedStage, BootStage.firebase);
    });

    test('label falls back to the last completed stage', () {
      final controller = BootProgressController();
      controller.markCompleted(BootStage.firebase);
      controller.markCompleted(BootStage.hiveSplashBox);
      expect(controller.value.lastCompletedStage, BootStage.hiveSplashBox);
    });
  });

  group('BootProgress manual retries', () {
    test('three retries per stage, then none', () {
      final controller = BootProgressController();
      expect(controller.value.retriesLeft(BootStage.firebase), 3);
      expect(controller.recordManualRetry(BootStage.firebase), isTrue);
      expect(controller.recordManualRetry(BootStage.firebase), isTrue);
      expect(controller.recordManualRetry(BootStage.firebase), isTrue);
      expect(controller.value.retriesLeft(BootStage.firebase), 0);
      expect(controller.recordManualRetry(BootStage.firebase), isFalse);
      expect(controller.value.firstFailedStageWithRetriesLeft, isNull);
    });

    test('retries are tracked per stage, not shared', () {
      final controller = BootProgressController();
      controller.markFailed(BootStage.firebase);
      controller.markFailed(BootStage.supabase);
      controller.recordManualRetry(BootStage.firebase);
      controller.recordManualRetry(BootStage.firebase);
      controller.recordManualRetry(BootStage.firebase);
      expect(controller.value.retriesLeft(BootStage.firebase), 0);
      expect(controller.value.retriesLeft(BootStage.supabase), 3);
      expect(
        controller.value.firstFailedStageWithRetriesLeft,
        BootStage.supabase,
      );
    });
  });

  group('BootProgressController decisions', () {
    test('continue tapped before boot waits is not lost', () async {
      final controller = BootProgressController();
      controller.decideContinue(BootStage.firebase);
      expect(
        await controller.waitForDecision(BootStage.firebase),
        BootDecision.continueBoot,
      );
    });

    test('retry tapped while boot waits completes the wait', () async {
      final controller = BootProgressController();
      final waiting = controller.waitForDecision(BootStage.firebase);
      controller.decideRetry(BootStage.firebase);
      expect(await waiting, BootDecision.retry);
    });

    test('a stashed decision is consumed once', () async {
      final controller = BootProgressController();
      controller.decideRetry(BootStage.firebase);
      expect(
        await controller.waitForDecision(BootStage.firebase),
        BootDecision.retry,
      );
      // Second wait blocks until a fresh tap: complete it with Continue.
      final second = controller.waitForDecision(BootStage.firebase);
      controller.decideContinue(BootStage.firebase);
      expect(await second, BootDecision.continueBoot);
    });

    test('two taps for different stages before any wait are both kept',
        () async {
      final controller = BootProgressController();
      // A Retry tap for Firebase, then a Continue tap for Supabase, both
      // before the gate waits for either: the second must not overwrite
      // the first (single-slot stash, ronde 5 LOW-1).
      controller.decideRetry(BootStage.firebase);
      controller.decideContinue(BootStage.supabase);
      expect(
        await controller.waitForDecision(BootStage.firebase),
        BootDecision.retry,
      );
      expect(
        await controller.waitForDecision(BootStage.supabase),
        BootDecision.continueBoot,
      );
      // Both were consumed once: a fresh wait blocks until a new tap.
      final again = controller.waitForDecision(BootStage.firebase);
      var answered = false;
      unawaited(again.then((_) => answered = true));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(answered, isFalse);
      controller.decideRetry(BootStage.firebase);
      expect(await again, BootDecision.retry);
    });

    test('a decision for another stage is not consumed by this wait', () async {
      final controller = BootProgressController();
      // Stray tap for Firebase while the gate waits on Supabase.
      controller.decideRetry(BootStage.firebase);
      final waiting = controller.waitForDecision(BootStage.supabase);
      var answered = false;
      unawaited(waiting.then((_) => answered = true));
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(answered, isFalse);
      // The matching tap answers it.
      controller.decideContinue(BootStage.supabase);
      expect(await waiting, BootDecision.continueBoot);
      // The stray Firebase tap is still stashed for its own stage.
      expect(
        await controller.waitForDecision(BootStage.firebase),
        BootDecision.retry,
      );
    });
  });

  group('BootProgress state', () {
    test('markRunning then markCompleted clears current', () {
      final controller = BootProgressController();
      controller.markRunning(BootStage.supabase);
      expect(controller.value.current, BootStage.supabase);
      controller.markCompleted(BootStage.supabase);
      expect(controller.value.current, isNull);
    });

    test('markFailed clears current for that stage', () {
      final controller = BootProgressController();
      controller.markRunning(BootStage.firebase);
      controller.markFailed(BootStage.firebase);
      expect(controller.value.current, isNull);
      expect(controller.value.failed, contains(BootStage.firebase));
    });
  group('BootProgress equality and hashCode', () {
    test('equal progress built in different insertion order shares hashCode', () {
      // Sets iterate in insertion order, so two equal sets can iterate
      // differently; hashCode must not depend on that order.
      final a = BootProgress(
        completed: {BootStage.supabase, BootStage.firebase},
        failed: {BootStage.mediaKit, BootStage.appleTv},
        manualRetries: {BootStage.firebase: 2, BootStage.supabase: 1},
      );
      final b = BootProgress(
        completed: {BootStage.firebase, BootStage.supabase},
        failed: {BootStage.appleTv, BootStage.mediaKit},
        manualRetries: {BootStage.supabase: 1, BootStage.firebase: 2},
      );
      expect(a, b);
      expect(a.hashCode, b.hashCode);
    });
  });

  });
}
