import 'dart:async';

import 'package:flutter/foundation.dart';

/// The six pre-[runApp] boot stages, in the order they are reported.
///
/// The order is the order the splash lists them: the five parallel stages
/// first (Firebase, Apple TV detection, offline probe, media_kit, Hive
/// splash box), then Supabase, which runs after the group because it needs
/// the auth route, the probe result, and the Apple TV result.
enum BootStage {
  firebase,
  appleTv,
  offlineProbe,
  mediaKit,
  hiveSplashBox,
  supabase,
}

/// What the user chose on the boot splash when a stage failed.
enum BootDecision {
  /// Re-run only the failed stage, once.
  retry,

  /// Give up on the failed stage and boot with the existing fallback
  /// (local-only mode, background auto-retry where one exists).
  continueBoot,
}

/// Immutable snapshot of boot progress.
///
/// Progress is driven only by real stage completions: [fraction] is
/// `completed / total`, never an animation timer. A stage that failed stays
/// failed (and out of the numerator) until a manual retry completes it.
@immutable
class BootProgress {
  const BootProgress({
    this.completed = const <BootStage>{},
    this.failed = const <BootStage>{},
    this.current,
    this.manualRetries = const <BootStage, int>{},
  });

  /// Stages that finished successfully.
  final Set<BootStage> completed;

  /// Stages that finished with an error and have not succeeded since.
  final Set<BootStage> failed;

  /// Stage currently running, if any.
  final BootStage? current;

  /// Manual retry attempts spent per stage.
  final Map<BootStage, int> manualRetries;

  /// Manual retries allowed per stage before the fallback takes over.
  static const int maxManualRetries = 3;

  int get completedCount => completed.length;

  int get totalCount => BootStage.values.length;

  /// Real progress: completed stages over all stages.
  double get fraction => totalCount == 0 ? 1.0 : completedCount / totalCount;

  bool get hasFailure => failed.isNotEmpty;

  bool get isComplete => completedCount == totalCount;

  /// Manual retries left for [stage].
  int retriesLeft(BootStage stage) =>
      maxManualRetries - (manualRetries[stage] ?? 0);

  /// First failed stage in stage order, if any.
  BootStage? get firstFailedStage {
    for (final stage in BootStage.values) {
      if (failed.contains(stage)) return stage;
    }
    return null;
  }

  /// First failed stage that has not been dismissed by a gate, if any.
  /// A dismissed stage was already Continued (or ran out of retries), so
  /// the splash must not keep offering Retry / Continue for it while a
  /// later gate waits on another stage (ronde 3 residual, hardened ronde 5).
  BootStage? firstFailedStageExcluding(Set<BootStage> dismissed) {
    for (final stage in BootStage.values) {
      if (failed.contains(stage) && !dismissed.contains(stage)) return stage;
    }
    return null;
  }

  /// First failed stage that still has manual retries left, if any.
  BootStage? get firstFailedStageWithRetriesLeft {
    for (final stage in BootStage.values) {
      if (failed.contains(stage) && retriesLeft(stage) > 0) return stage;
    }
    return null;
  }

  /// Most recently completed stage in stage order, for the status label
  /// once nothing is running anymore.
  BootStage? get lastCompletedStage {
    for (final stage in BootStage.values.reversed) {
      if (completed.contains(stage)) return stage;
    }
    return null;
  }

  BootProgress copyWith({
    Set<BootStage>? completed,
    Set<BootStage>? failed,
    BootStage? current,
    Map<BootStage, int>? manualRetries,
    bool clearCurrent = false,
  }) {
    return BootProgress(
      completed: completed ?? this.completed,
      failed: failed ?? this.failed,
      current: clearCurrent ? null : (current ?? this.current),
      manualRetries: manualRetries ?? this.manualRetries,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BootProgress &&
      setEquals(completed, other.completed) &&
      setEquals(failed, other.failed) &&
      current == other.current &&
      mapEquals(manualRetries, other.manualRetries);

  @override
  int get hashCode => Object.hash(
    // Hash in stage order, not set/map iteration order: two equal sets
    // or maps can iterate differently, which would break the
    // ==/hashCode contract.
    Object.hashAll(
      BootStage.values.where(completed.contains).map((s) => s.index),
    ),
    Object.hashAll(
      BootStage.values.where(failed.contains).map((s) => s.index),
    ),
    current,
    Object.hashAll(
      BootStage.values
          .where(manualRetries.containsKey)
          .map((s) => Object.hash(s, manualRetries[s])),
    ),
  );
}

/// Owns the [BootProgress] notifier the boot splash listens to, plus the
/// one-shot decision handshake between the splash buttons and the boot
/// sequence in `app_boot.dart`.
///
/// The splash buttons call [decideRetry]/[decideContinue] with the stage
/// whose failure block was showing; the boot sequence awaits
/// [waitForDecision] for the stage it is asking about. A tap that lands
/// before the boot sequence starts waiting is stashed, tagged with its
/// stage, never lost -- and never consumed as another stage decision.
class BootProgressController extends ValueNotifier<BootProgress> {
  BootProgressController() : super(const BootProgress());

  Completer<BootDecision>? _decisionCompleter;
  /// Stage the current waiter (if any) is asking about.
  BootStage? _awaitingStage;
  /// Decisions tapped before any waiter asked for their stage, one slot
  /// per stage: a second tap for another stage must not overwrite the
  /// first (the single-slot stash of ronde 5 did exactly that).
  final Map<BootStage, BootDecision> _stashedDecisions = {};

  void markRunning(BootStage stage) {
    value = value.copyWith(current: stage);
  }

  void markCompleted(BootStage stage) {
    final completed = Set<BootStage>.of(value.completed)..add(stage);
    final failed = Set<BootStage>.of(value.failed)..remove(stage);
    value = value.copyWith(
      completed: completed,
      failed: failed,
      clearCurrent: value.current == stage,
    );
  }

  void markFailed(BootStage stage) {
    final failed = Set<BootStage>.of(value.failed)..add(stage);
    value = value.copyWith(
      failed: failed,
      clearCurrent: value.current == stage,
    );
  }

  /// Spends one manual retry for [stage]. Returns false when none are left.
  bool recordManualRetry(BootStage stage) {
    if (value.retriesLeft(stage) <= 0) return false;
    final retries = Map<BootStage, int>.of(value.manualRetries)
      ..[stage] = (value.manualRetries[stage] ?? 0) + 1;
    value = value.copyWith(manualRetries: retries);
    return true;
  }

  /// Re-notifies listeners without changing state. The gate calls this
  /// after dismissing stages so the splash hides their blocks at once
  /// instead of waiting for the next progress report.
  void refresh() {
    notifyListeners();
  }

  /// Waits for the next Retry / Continue tap for [stage]. A tap for
  /// that stage that already happened is returned immediately.
  ///
  /// A tap for a DIFFERENT stage is never returned here: the splash can
  /// still show the failure block of a dismissed stage while a later gate
  /// re-runs another stage (ronde 3 residual), and such a stray tap must
  /// not be consumed as the decision for this stage. It stays stashed,
  /// tagged with its own stage, for a later wait for that stage.
  Future<BootDecision> waitForDecision(BootStage stage) {
    final stashed = _stashedDecisions.remove(stage);
    if (stashed != null) {
      return Future.value(stashed);
    }
    final completer = Completer<BootDecision>();
    _decisionCompleter = completer;
    _awaitingStage = stage;
    return completer.future;
  }

  /// Records a Retry tap for [stage] -- the stage whose failure block the
  /// splash was showing when the tap landed.
  void decideRetry(BootStage stage) => _decide(BootDecision.retry, stage);

  /// Records a Continue tap for [stage] -- the stage whose failure block
  /// the splash was showing when the tap landed.
  void decideContinue(BootStage stage) =>
      _decide(BootDecision.continueBoot, stage);

  void _decide(BootDecision decision, BootStage stage) {
    final completer = _decisionCompleter;
    if (completer != null &&
        !completer.isCompleted &&
        _awaitingStage == stage) {
      _decisionCompleter = null;
      _awaitingStage = null;
      completer.complete(decision);
    } else {
      // Nobody is waiting for this stage (yet, or the waiter is asking
      // about another stage): stash it tagged, so only a later wait for
      // the same stage consumes it. Per-stage slots, so a tap for another
      // stage never overwrites this one.
      _stashedDecisions[stage] = decision;
    }
  }
}
