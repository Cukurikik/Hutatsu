import 'analytics.dart';
import 'detail_funnel.dart';
import 'push_funnel_types.dart';

export 'push_funnel_types.dart';

/// Push funnel dispatch, fail-closed behind BOTH Firebase
/// gates, exactly like [DetailFunnel]: an event is emitted
/// only when the F2 Analytics gate is open *and applied* and
/// the device-wide Crashlytics opt-out is off. The opt-out
/// reader is the one the injector already wires for the
/// Detail funnel, shared via [DetailFunnel.crashOptedOut] so
/// there is one wiring point and one truth. Guest, unknown
/// identity, incognito, or either opt-out means zero events
/// and the SDK is not touched. Unlike the Detail funnel there
/// is no Crashlytics breadcrumb: a push receipt is not
/// diagnostic context for a crash.
class PushFunnel {
  PushFunnel._();

  /// Record one push funnel stage. Synchronous and
  /// fire-and-forget: the Analytics side serializes with gate
  /// transitions inside [Analytics.logPushFunnel] and re-reads
  /// the Crashlytics opt-out inside the queued operation, so
  /// an event queued before an opt-out/identity transition is
  /// dropped or cleared by the reset, never uploaded under
  /// the next identity or after the flip.
  static void record(PushFunnelEvent event) {
    if (!Analytics.gate.mayCollect || !Analytics.enabled) return;
    if (DetailFunnel.crashOptedOut) return;
    Analytics.logPushFunnel(
      event,
      stillAllowed: () => !DetailFunnel.crashOptedOut,
    );
  }
}
