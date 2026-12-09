import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/boot/boot_gate.dart';
import 'package:hutatsu/core/boot/boot_progress.dart';

void main() {
  group('awaitBootDecisions', () {
    late BootProgressController controller;
    late Map<BootStage, int> calls;
    late Map<BootStage, List<bool>> outcomes;
    late Set<BootStage> dismissed;

    setUp(() {
      controller = BootProgressController();
      calls = {};
      outcomes = {};
      dismissed = <BootStage>{};
    });

    Map<BootStage, Future<bool> Function()> retryStage() {
      return {
        for (final stage in BootStage.values)
          stage: () async {
            calls[stage] = (calls[stage] ?? 0) + 1;
            final queue = outcomes[stage];
            if (queue != null && queue.isNotEmpty) return queue.removeAt(0);
            return false;
          },
      };
    }

    Future<void> pumpQueue([int times = 10]) async {
      for (var i = 0; i < times; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('returns immediately when nothing failed', () async {
      final done = awaitBootDecisions(
        controller,
        retryStage(),
        dismissed: dismissed,
      );
      await done.timeout(const Duration(seconds: 5));
      expect(calls, isEmpty);
      expect(dismissed, isEmpty);
    });

    test('retry-fail then retry-success completes the stage', () async {
      controller.markFailed(BootStage.firebase);
      outcomes[BootStage.firebase] = [false, true];
      final done = awaitBootDecisions(
        controller,
        retryStage(),
        dismissed: dismissed,
      );
      controller.decideRetry(BootStage.firebase);
      await pumpQueue();
      controller.decideRetry(BootStage.firebase);
      await done.timeout(const Duration(seconds: 5));
      expect(controller.value.completed, contains(BootStage.firebase));
      expect(controller.value.failed, isNot(contains(BootStage.firebase)));
      expect(calls[BootStage.firebase], 2);
      expect(controller.value.manualRetries[BootStage.firebase], 2);
    });

    test('Continue ends the gate and dismisses every failed stage', () async {
      controller.markFailed(BootStage.firebase);
      controller.markFailed(BootStage.supabase);
      final done = awaitBootDecisions(
        controller,
        retryStage(),
        dismissed: dismissed,
      );
      controller.decideContinue(BootStage.firebase);
      await done.timeout(const Duration(seconds: 5));
      expect(dismissed, containsAll([BootStage.firebase, BootStage.supabase]));
      expect(calls, isEmpty);
      expect(
        controller.value.failed,
        containsAll([BootStage.firebase, BootStage.supabase]),
      );
    });

    test('retries exhausted ends the gate without a further decision', () async {
      controller.markFailed(BootStage.firebase);
      final done = awaitBootDecisions(
        controller,
        retryStage(),
        dismissed: dismissed,
      );
      for (var i = 0; i < BootProgress.maxManualRetries; i++) {
        controller.decideRetry(BootStage.firebase);
        await pumpQueue();
      }
      await done.timeout(const Duration(seconds: 5));
      expect(calls[BootStage.firebase], BootProgress.maxManualRetries);
      expect(controller.value.retriesLeft(BootStage.firebase), 0);
      expect(dismissed, contains(BootStage.firebase));
    });

    test('P0-2: a stage Continued in gate 1 is not re-asked in gate 2', () async {
      controller.markFailed(BootStage.firebase);
      final gate1 = awaitBootDecisions(
        controller,
        retryStage(),
        dismissed: dismissed,
      );
      controller.decideContinue(BootStage.firebase);
      await gate1.timeout(const Duration(seconds: 5));
      expect(dismissed, contains(BootStage.firebase));

      // Supabase fails afterwards; gate 2 is scoped to Supabase.
      controller.markFailed(BootStage.supabase);
      outcomes[BootStage.supabase] = [false];
      final gate2 = awaitBootDecisions(
        controller,
        retryStage(),
        dismissed: dismissed,
        onlyStages: const {BootStage.supabase},
      );
      controller.decideRetry(BootStage.supabase);
      await pumpQueue();
      controller.decideContinue(BootStage.supabase);
      await gate2.timeout(const Duration(seconds: 5));
      expect(calls[BootStage.firebase], isNull);
      expect(calls[BootStage.supabase], 1);
      expect(
        dismissed,
        containsAll([BootStage.firebase, BootStage.supabase]),
      );
    });

    test('R5: a tap for a dismissed stage during gate 2 is not a Supabase decision', () async {
      controller.markFailed(BootStage.firebase);
      final gate1 = awaitBootDecisions(
        controller,
        retryStage(),
        dismissed: dismissed,
      );
      controller.decideContinue(BootStage.firebase);
      await gate1.timeout(const Duration(seconds: 5));
      expect(dismissed, contains(BootStage.firebase));

      // Supabase fails afterwards; gate 2 is scoped to Supabase.
      controller.markFailed(BootStage.supabase);
      outcomes[BootStage.supabase] = [false];
      final gate2 = awaitBootDecisions(
        controller,
        retryStage(),
        dismissed: dismissed,
        onlyStages: const {BootStage.supabase},
      );
      // Stray tap on the dismissed Firebase block while gate 2 waits: it
      // must not spend a Supabase retry or end the gate.
      controller.decideRetry(BootStage.firebase);
      var gate2Done = false;
      unawaited(gate2.then((_) => gate2Done = true));
      await pumpQueue();
      expect(gate2Done, isFalse);
      expect(calls[BootStage.supabase], isNull);
      // Continue for Supabase still ends the gate.
      controller.decideContinue(BootStage.supabase);
      await gate2.timeout(const Duration(seconds: 5));
      expect(calls[BootStage.supabase], isNull);
      expect(
        dismissed,
        containsAll([BootStage.firebase, BootStage.supabase]),
      );
    });

    test('dismissed set alone skips a Continued stage in a later wide gate', () async {
      controller.markFailed(BootStage.firebase);
      final gate1 = awaitBootDecisions(
        controller,
        retryStage(),
        dismissed: dismissed,
      );
      controller.decideContinue(BootStage.firebase);
      await gate1.timeout(const Duration(seconds: 5));

      controller.markFailed(BootStage.supabase);
      final gate2 = awaitBootDecisions(
        controller,
        retryStage(),
        dismissed: dismissed,
      );
      controller.decideContinue(BootStage.supabase);
      await gate2.timeout(const Duration(seconds: 5));
      expect(calls[BootStage.firebase], isNull);
      expect(calls[BootStage.supabase], isNull);
      expect(
        dismissed,
        containsAll([BootStage.firebase, BootStage.supabase]),
      );
    });

    test('an exhausted stage is dismissed for a later gate', () async {
      controller.markFailed(BootStage.firebase);
      final gate1 = awaitBootDecisions(
        controller,
        retryStage(),
        dismissed: dismissed,
      );
      for (var i = 0; i < BootProgress.maxManualRetries; i++) {
        controller.decideRetry(BootStage.firebase);
        await pumpQueue();
      }
      await gate1.timeout(const Duration(seconds: 5));
      expect(dismissed, contains(BootStage.firebase));

      controller.markFailed(BootStage.supabase);
      final gate2 = awaitBootDecisions(
        controller,
        retryStage(),
        dismissed: dismissed,
      );
      controller.decideContinue(BootStage.supabase);
      await gate2.timeout(const Duration(seconds: 5));
      expect(calls[BootStage.firebase], BootProgress.maxManualRetries);
      expect(calls[BootStage.supabase], isNull);
    });

    test('a stage with no retry function is dismissed, next stage is asked', () async {
      controller.markFailed(BootStage.firebase);
      controller.markFailed(BootStage.supabase);
      final stages = retryStage()..remove(BootStage.firebase);
      final done = awaitBootDecisions(
        controller,
        stages,
        dismissed: dismissed,
      );
      // Retry: Firebase has no retry function, so the gate skips it
      // without spending a retry and waits on Supabase instead. The tap
      // runs Supabase's retry once (it fails); Continue then ends the gate.
      controller.decideRetry(BootStage.supabase);
      await pumpQueue();
      controller.decideContinue(BootStage.supabase);
      await done.timeout(const Duration(seconds: 5));
      expect(calls[BootStage.firebase], isNull);
      expect(calls[BootStage.supabase], 1);
      expect(controller.value.manualRetries[BootStage.firebase], isNull);
      expect(controller.value.manualRetries[BootStage.supabase], 1);
      expect(
        dismissed,
        containsAll([BootStage.firebase, BootStage.supabase]),
      );
    });
  });
}
