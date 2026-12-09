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
/// The splash buttons call [decideRetry]/[decideContinue]; the boot
/// sequence awaits [waitForDecision]. A tap that lands before the boot
/// sequence starts waiting is stashed, never lost.
class BootProgressController extends ValueNotifier<BootProgress> {
  BootProgressController() : super(const BootProgress());

  Completer<BootDecision>? _decisionCompleter;
  BootDecision? _stashedDecision;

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

  /// Waits for the user's next Retry / Continue tap. A tap that already
  /// happened is returned immediately.
  Future<BootDecision> waitForDecision() {
    final stashed = _stashedDecision;
    if (stashed != null) {
      _stashedDecision = null;
      return Future.value(stashed);
    }
    final completer = Completer<BootDecision>();
    _decisionCompleter = completer;
    return completer.future;
  }

  void decideRetry() => _decide(BootDecision.retry);

  void decideContinue() => _decide(BootDecision.continueBoot);

  void _decide(BootDecision decision) {
    final completer = _decisionCompleter;
    if (completer != null && !completer.isCompleted) {
      _decisionCompleter = null;
      completer.complete(decision);
    } else {
      _stashedDecision = decision;
    }
  }
}
