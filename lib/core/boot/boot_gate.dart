import 'dart:async';

import 'package:hutatsu/core/boot/boot_progress.dart';

/// Waits out the boot splash's Retry / Continue gate for the failed stages
/// in scope.
///
/// Each Retry re-runs ONLY that stage, once per tap (max
/// [BootProgress.maxManualRetries] per stage), and reports the real outcome
/// back into [progress]. Continue ends the gate for the stages in scope and
/// boot proceeds with the existing fallback for them; a failed stage never
/// fails boot. Returns when no failed stage in scope with retries left
/// remains.
///
/// [dismissed] is shared across gates: stages the user Continued, stages
/// whose retries ran out, and stages with no retry function are recorded
/// here so a later gate never asks about them again. The caller owns the
/// set and passes the same instance to every gate in the boot sequence.
/// Decisions are stage-tagged (see [BootProgressController]): a tap for a
/// dismissed stage is never consumed as the decision for the stage this
/// gate is asking about.
///
/// [onlyStages] narrows the gate to one subset (gate 2 passes only
/// [BootStage.supabase]); null means every not-dismissed stage.
Future<void> awaitBootDecisions(
  BootProgressController progress,
  Map<BootStage, Future<bool> Function()> retryStage, {
  required Set<BootStage> dismissed,
  Set<BootStage>? onlyStages,
}) async {
  bool inScope(BootStage stage) =>
      !dismissed.contains(stage) &&
      (onlyStages == null || onlyStages.contains(stage));

  /// First failed stage in scope that still has manual retries left.
  BootStage? nextFailed() {
    for (final stage in BootStage.values) {
      final value = progress.value;
      if (inScope(stage) &&
          value.failed.contains(stage) &&
          value.retriesLeft(stage) > 0) {
        return stage;
      }
    }
    return null;
  }

  /// Records every failed stage in scope as dismissed, so a later gate
  /// never asks about it again.
  void dismissFailedInScope() {
    for (final stage in BootStage.values) {
      if (inScope(stage) && progress.value.failed.contains(stage)) {
        dismissed.add(stage);
      }
    }
    // The splash hides dismissed stages, so tell it now instead of
    // waiting for the next progress report.
    progress.refresh();
  }

  while (true) {
    final failed = nextFailed();
    if (failed == null) {
      // Nothing left to ask about in scope. Failed stages that remain
      // are out of retries -- dismiss them too, so a later gate with a
      // wider scope does not re-ask them either.
      dismissFailedInScope();
      return;
    }
    final run = retryStage[failed];
    if (run == null) {
      // No way to retry this stage: dismiss it without spending a
      // manual retry, and move on to the next failed stage.
      dismissed.add(failed);
      progress.refresh();
      continue;
    }
    final decision = await progress.waitForDecision(failed);
    if (decision == BootDecision.continueBoot) {
      // Continue dismisses every failed stage in scope, not just the one
      // shown: a stage already Continued must not be asked about again
      // by the next gate.
      dismissFailedInScope();
      return;
    }
    if (!progress.recordManualRetry(failed)) {
      // Defensive: nextFailed() only picks stages with retries left, so
      // this should not happen. Dismiss and move on rather than ending
      // the whole gate for the remaining stages.
      dismissed.add(failed);
      progress.refresh();
      continue;
    }
    progress.markRunning(failed);
    final ok = await run();
    if (ok) {
      progress.markCompleted(failed);
    } else {
      progress.markFailed(failed);
    }
  }
}
