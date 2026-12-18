import 'dart:async';

import 'package:flutter/foundation.dart';

import '../logging/crash_reports.dart';
import '../models/provider_info.dart';
import '../logging/observability.dart';
import 'analytics.dart';
import 'detail_funnel_types.dart';

export 'detail_funnel_types.dart';

/// Detail funnel dispatch, fail-closed behind BOTH Firebase gates.
///
/// An event is emitted only when every input allows it: the F2
/// Analytics gate is open *and applied* — which already requires a
/// loaded identity, a healthy signed-in account, a non-Kids profile,
/// incognito off and no Analytics opt-out — and the device-wide
/// Crashlytics opt-out is off. Guest, unknown identity, Kids,
/// incognito, or either opt-out means zero events and neither SDK is
/// touched: this class returns before calling Analytics or
/// Observability at all. The Crashlytics breadcrumb additionally
/// requires CrashReports to be live, so a debug run or a failed
/// Crashlytics init loses only the breadcrumb, never the event, and
/// never touches a disabled crash SDK.
///
/// The Crashlytics opt-out reader is wired by the injector (the same
/// place the F2/F5/F6 gates are synced). Until it is wired — or if it
/// throws — the funnel stays closed rather than guessing.
class DetailFunnel {
  DetailFunnel._();

  static bool Function()? _crashOptedOutReader;

  /// Injector-owned wiring for the device-wide Crashlytics opt-out.
  static set crashOptedOutReader(bool Function()? reader) =>
      _crashOptedOutReader = reader;

  static bool get _crashOptedOut {
    final reader = _crashOptedOutReader;
    if (reader == null) return true;
    try {
      return reader();
    } catch (_) {
      return true;
    }
  }

  /// Pure gate decision, split out so the truth table is unit-testable
  /// without Firebase. The Analytics event needs the first three
  /// inputs; the breadcrumb needs all four.
  static ({bool analytics, bool breadcrumb}) decide({
    required bool analyticsGateAllowed,
    required bool analyticsAppliedOpen,
    required bool crashOptedOut,
    required bool crashReportsEnabled,
  }) {
    final analytics =
        analyticsGateAllowed && analyticsAppliedOpen && !crashOptedOut;
    return (
      analytics: analytics,
      breadcrumb: analytics && crashReportsEnabled,
    );
  }

  /// The Crashlytics opt-out flipped. Queued funnel events recorded
  /// before the flip are invalidated, so they cannot land after it
  /// even if the switch flips back before the queue drains. Wired by
  /// the injector to the pref's change notifier.
  static void crashOptOutChanged() =>
      Analytics.invalidateQueuedDetailFunnel();

  /// Record one funnel stage. Synchronous and fire-and-forget: the
  /// Analytics side serializes with gate transitions inside
  /// [Analytics.logDetailFunnel] and re-reads the Crashlytics
  /// opt-out inside the queued operation, so an event queued before
  /// an opt-out/Kids transition is dropped or cleared by the reset,
  /// never uploaded under the next identity or after the flip.
  static void record(DetailFunnelEvent event) {
    final decision = decide(
      analyticsGateAllowed: Analytics.gate.mayCollect,
      analyticsAppliedOpen: Analytics.enabled,
      crashOptedOut: _crashOptedOut,
      crashReportsEnabled: CrashReports.enabled,
    );
    if (!decision.analytics) return;
    Analytics.logDetailFunnel(event, stillAllowed: () => !_crashOptedOut);
    if (decision.breadcrumb) Observability.detailFunnel(event);
  }

  /// Convenience for Detail call sites: the content category is
  /// derived from the title's [ProviderType] enum, never from a
  /// title/genre string.
  static void recordDetail({
    required DetailFunnelAction action,
    required DetailFunnelOutcome outcome,
    required ProviderType type,
    required DetailFunnelSurface surface,
    required DetailFunnelOrigin origin,
  }) => record(
    DetailFunnelEvent(
      action: action,
      outcome: outcome,
      category: detailFunnelCategory(type),
      surface: surface,
      origin: origin,
    ),
  );

  @visibleForTesting
  static void resetForTest() => _crashOptedOutReader = null;
}

/// One tap, one terminal outcome.
///
/// Creating an attempt records `started`; [settle] records exactly
/// one of success/failure/cancelled and ignores every later call, so
/// a launch that throws after a handoff — or a sheet that throws, or
/// the page unmounting mid-flight — can never produce a second,
/// contradictory outcome, and no `started` is left orphaned by the
/// paths that settle. `success` is only settled after the handoff
/// actually accepted the work: [run] awaits it, [track] follows an
/// unawaited enqueue future, and synchronous handoffs settle after
/// the push call returns. A throw anywhere before that settles
/// `failure` alone.
class DetailFunnelAttempt {
  DetailFunnelAttempt({
    required DetailFunnelAction action,
    required ProviderType type,
    required DetailFunnelSurface surface,
    required DetailFunnelOrigin origin,
  }) : _record = ((outcome) => DetailFunnel.recordDetail(
         action: action,
         outcome: outcome,
         type: type,
         surface: surface,
         origin: origin,
       )) {
    _record(DetailFunnelOutcome.started);
  }

  @visibleForTesting
  DetailFunnelAttempt.withRecorder(this._record) {
    _record(DetailFunnelOutcome.started);
  }

  final void Function(DetailFunnelOutcome outcome) _record;
  bool _settled = false;

  bool get isSettled => _settled;

  /// Record the one terminal outcome. Later calls are ignored.
  void settle(DetailFunnelOutcome outcome) {
    assert(outcome != DetailFunnelOutcome.started);
    if (_settled) return;
    _settled = true;
    _record(outcome);
  }

  /// Await a handoff (player/reader launch, sheet, enqueue):
  /// `success` only once it completes, `failure` alone if it throws
  /// (rethrown unchanged).
  Future<void> run(Future<void> Function() handoff) async {
    try {
      await handoff();
    } catch (_) {
      settle(DetailFunnelOutcome.failure);
      rethrow;
    }
    settle(DetailFunnelOutcome.success);
  }

  /// Follow an unawaited enqueue future: `success` only once the
  /// enqueue completes, `failure` alone if it throws. The error is
  /// rethrown into the zone exactly as the bare `unawaited(...)`
  /// call sites did before, so error reporting is unchanged.
  void track(Future<void> handoff) {
    unawaited(
      handoff.then(
        (_) => settle(DetailFunnelOutcome.success),
        onError: (Object error, StackTrace stack) {
          settle(DetailFunnelOutcome.failure);
          Error.throwWithStackTrace(error, stack);
        },
      ),
    );
  }
}
