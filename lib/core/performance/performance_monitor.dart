import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_performance/firebase_performance.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../analytics/analytics.dart';
import '../logging/error_reporting.dart';
import '../platform/apple_tv.dart';
import '../platform/platform_info.dart';
import 'soak_guard.dart';
import 'soak_rss.dart';

/// Firebase F6: Performance Monitoring, fail-closed behind the F2 gate.
///
/// Native configuration starts with collection disabled, and automatic
/// instrumentation is pinned off (iOS
/// `firebase_performance_instrumentation_enabled=false`; Android has no
/// Performance Gradle plugin and `firebasePerformanceInstrumentationEnabled`
/// is pinned false), so the SDK never auto-collects network-request traces
/// with URLs. Dart may open collection only for a loaded, signed-in,
/// non-Kids profile while incognito is off and the same device-wide
/// opt-out that controls Analytics is off. Guests, unknown identity,
/// Kids, incognito, and opt-out never start collection.
///
/// The only custom traces Hutatsu creates have static names from
/// [PerformanceTraceKind]. There is deliberately no API here that takes a
/// free-form trace name, attribute, URL, title, search, account id, or
/// profile id, so none of those can leak through a trace. The backend
/// seam has no attribute method at all.
///
/// `setPerformanceCollectionEnabled` persists across sessions and
/// overrides the native default, so lifecycle suspend closes it before
/// backgrounding (mirroring F2) and the first Firebase-ready sync of a
/// process issues one protective disable when the gate is closed, in
/// case a previous session was force-stopped while collection was open.
enum PerformanceGateReason {
  firebaseUnavailable,
  identityUnknown,
  guest,
  kids,
  incognito,
  optedOut,
  allowed,
}

@immutable
class PerformanceGate {
  const PerformanceGate({
    required this.firebaseReady,
    required this.identityLoaded,
    required this.signedIn,
    required this.isKids,
    required this.incognito,
    required this.optedOut,
    this.identityKey,
  });

  const PerformanceGate.closed()
    : firebaseReady = false,
      identityLoaded = false,
      signedIn = false,
      isKids = false,
      incognito = false,
      optedOut = true,
      identityKey = null;

  final bool firebaseReady;
  final bool identityLoaded;
  final bool signedIn;
  final bool isKids;
  final bool incognito;
  final bool optedOut;

  /// Opaque in-memory identity transition key. It is never sent to
  /// Firebase; it only discards traces that span an identity change.
  final String? identityKey;

  PerformanceGateReason get reason {
    if (!firebaseReady) return PerformanceGateReason.firebaseUnavailable;
    if (!identityLoaded) return PerformanceGateReason.identityUnknown;
    if (!signedIn) return PerformanceGateReason.guest;
    if (isKids) return PerformanceGateReason.kids;
    if (incognito) return PerformanceGateReason.incognito;
    if (optedOut) return PerformanceGateReason.optedOut;
    return PerformanceGateReason.allowed;
  }

  bool get mayCollect => reason == PerformanceGateReason.allowed;

  PerformanceGate copyWith({bool? firebaseReady}) => PerformanceGate(
    firebaseReady: firebaseReady ?? this.firebaseReady,
    identityLoaded: identityLoaded,
    signedIn: signedIn,
    isKids: isKids,
    incognito: incognito,
    optedOut: optedOut,
    identityKey: identityKey,
  );

  @override
  bool operator ==(Object other) =>
      other is PerformanceGate &&
      firebaseReady == other.firebaseReady &&
      identityLoaded == other.identityLoaded &&
      signedIn == other.signedIn &&
      isKids == other.isKids &&
      incognito == other.incognito &&
      optedOut == other.optedOut &&
      identityKey == other.identityKey;

  @override
  int get hashCode => Object.hash(
    firebaseReady,
    identityLoaded,
    signedIn,
    isKids,
    incognito,
    optedOut,
    identityKey,
  );
}

/// The complete set of custom traces Hutatsu may create. Names are
/// static and carry no route, title, or identity information; the
/// screen-render trace does not even record which screen it was.
enum PerformanceTraceKind {
  startup('hutatsu_startup'),
  screenRender('hutatsu_screen_render');

  const PerformanceTraceKind(this.traceName);

  final String traceName;
}

enum PerformanceStatus {
  /// Gate has never opened in this process.
  idle,

  /// Gate is closed; collection is off.
  gateClosed,

  /// Collection is open for the current gate.
  active,

  /// Opening collection failed. Fail-closed; retried on the next sync.
  failed,

  /// Closing collection failed, so the SDK may still be collecting.
  /// Honest failure state (never reported as off); the next sync or
  /// resume retries the close.
  closeFailed,

  /// Platform has no Performance plugin (tvOS, desktop, web).
  unsupported,

  /// Was active, then the app backgrounded: collection closed until
  /// resume re-evaluates the gate.
  suspended,
}

/// One started custom trace. No attribute API exists on purpose; the
/// only metric ever set is the static startup duration.
abstract interface class PerformanceTraceHandle {
  void setMetric(String name, int value);
  Future<void> stop();
}

/// Narrow backend seam so gate ordering and races are unit-testable
/// without a Firebase app. Production has exactly one implementation.
abstract interface class PerformanceBackend {
  Future<void> setCollectionEnabled(bool enabled);
  Future<PerformanceTraceHandle> startTrace(String name);
}

class _FirebaseTraceHandle implements PerformanceTraceHandle {
  _FirebaseTraceHandle(this._trace);

  final Trace _trace;

  @override
  void setMetric(String name, int value) => _trace.setMetric(name, value);

  @override
  Future<void> stop() => _trace.stop();
}

class FirebasePerformanceBackend implements PerformanceBackend {
  bool get _hasApp => Firebase.apps.isNotEmpty;

  @override
  Future<void> setCollectionEnabled(bool enabled) => _hasApp
      ? FirebasePerformance.instance.setPerformanceCollectionEnabled(enabled)
      : Future<void>.value();

  @override
  Future<PerformanceTraceHandle> startTrace(String name) async {
    if (!_hasApp) {
      throw StateError('Performance trace without a Firebase app');
    }
    final trace = FirebasePerformance.instance.newTrace(name);
    await trace.start();
    return _FirebaseTraceHandle(trace);
  }
}

class PerformanceMonitor {
  PerformanceMonitor._();

  /// A startup trace is only meaningful when the gate opens soon
  /// after process start (stored session, profile loads quickly).
  /// A gate that opens minutes later (manual sign-in) would report
  /// sign-in time as startup time, so it is skipped entirely.
  static const Duration startupTraceWindow = Duration(seconds: 60);

  static PerformanceBackend _backend = FirebasePerformanceBackend();
  static bool? _supportedOverride;
  static PerformanceGate _gate = const PerformanceGate.closed();
  static PerformanceStatus _status = PerformanceStatus.idle;
  static bool _appliedOpen = false;

  /// Whether the SDK collection flag is (believed) on. Separate from
  /// [_appliedOpen]: closing the gate flips [_appliedOpen] off
  /// synchronously for observers, but the queued close must still
  /// know the SDK needs disabling.
  static bool _collectionOpen = false;
  static bool _suspended = false;
  static bool _dirty = false;
  static bool _initialClosePending = true;
  static bool _startupTraceSent = false;
  static bool _activeLogged = false;
  static bool _traceFailureLogged = false;
  static int _generation = 0;
  static Future<void> _queue = Future<void>.value();
  static Stopwatch? _processStopwatch;

  /// Test seam for the first-frame wait; production waits for the
  /// real end of frame.
  @visibleForTesting
  static Future<void> Function()? frameWaiterOverride;
  static Duration? _startupElapsedOverride;
  static final PerformanceRouteObserver _observer =
      PerformanceRouteObserver();

  /// P5 long-session soak guard: local-only, content-free memory
  /// growth detection for hours-long player/reader/Echo sessions.
  /// It is deliberately NOT behind the Firebase gate and never
  /// leaves the device; the summary only reaches the diagnostic
  /// log a user explicitly shares. Sampling is throttled inside
  /// the guard, so navigation bursts cost one comparison.
  static final SoakGuard soakGuard = SoakGuard();
  static Stopwatch? _soakStopwatch;

  /// Records one throttled soak sample. Called on navigation;
  /// [rssBytesOverride] is the test seam.
  static void recordSoakSample({int? rssBytesOverride}) {
    _soakStopwatch ??= Stopwatch()..start();
    soakGuard.record(
      SoakSample(
        elapsed: _soakStopwatch!.elapsed,
        rssBytes: rssBytesOverride ?? currentRssBytes(),
      ),
    );
  }

  /// Content-free soak summary for the diagnostic log.
  static Map<String, Object?> soakSummary() => soakGuard.summary();

  static final ValueNotifier<PerformanceStatus> statusNotifier =
      ValueNotifier<PerformanceStatus>(PerformanceStatus.idle);

  static PerformanceStatus get status => _status;
  static PerformanceGate get gate => _gate;
  static NavigatorObserver get observer => _observer;

  /// True only after the SDK has actually been opened for the current
  /// gate. A pending enable does not count, and a closing gate counts
  /// immediately.
  static bool get enabled =>
      _gate.mayCollect && _appliedOpen && !_suspended && _supported;

  /// The plugin ships Android/iOS/web implementations only. tvOS
  /// reports as iOS in Dart but has no plugin, desktop has none, and
  /// Hutatsu has no web target (collection toggle is a no-op on web),
  /// so all three are honestly unsupported and never touch the SDK.
  static bool get _supported =>
      _supportedOverride ??
      (!kIsWeb && PlatformInfo.system().isMobile && !isAppleTv);

  // Single logging sites (the repo pins ErrorReporting call-site
  // counts): every line carries context 'performance' and never a
  // title, URL, or user data.
  static void _info(String message) =>
      ErrorReporting.info(message, context: 'performance');

  static void _failure(Object e, StackTrace st, String what) =>
      ErrorReporting.logError(e, st, context: 'performance $what');

  /// Trace failures log once per process: a broken SDK must not
  /// spam the log on every navigation.
  static void _traceFailure(Object e, StackTrace st, String what) {
    if (_traceFailureLogged) return;
    _traceFailureLogged = true;
    _failure(e, st, what);
  }

  static void _setStatus(PerformanceStatus next) {
    _status = next;
    statusNotifier.value = next;
  }

  /// Boot wiring: record process start for the startup trace. This
  /// touches no SDK; the trace is only created if and when the gate
  /// opens inside [startupTraceWindow].
  static void noteProcessStart() {
    _processStopwatch ??= Stopwatch()..start();
  }

  /// Apply a new gate snapshot in call order. Never throws.
  ///
  /// Closing is synchronous from the observer's point of view:
  /// [enabled] becomes false before this returns its future. SDK
  /// operations are serialized with a generation counter, mirroring
  /// F2: a stale enable can never overtake a Kids/opt-out close, and
  /// a trace that spans a gate/identity transition is discarded
  /// (never stopped, so never sent) instead of uploading under the
  /// next identity.
  static Future<void> sync(PerformanceGate next) {
    if (next == _gate && !_dirty && _statusMatchesGate(next)) {
      return _queue;
    }
    final generation = ++_generation;
    _gate = next;
    if (!next.mayCollect || _suspended) _appliedOpen = false;
    final operation = _queue.then((_) async {
      try {
        await _apply(next, generation: generation);
      } catch (e, st) {
        _failure(e, st, 'gate sync failed (fail-closed)');
      }
    });
    _queue = operation.catchError((Object _) {});
    return operation;
  }

  static bool _statusMatchesGate(PerformanceGate gate) {
    if (!_supported) {
      return gate.mayCollect
          ? _status == PerformanceStatus.unsupported
          : _status == PerformanceStatus.gateClosed ||
                _status == PerformanceStatus.idle;
    }
    if (gate.mayCollect && !_suspended) {
      return _status == PerformanceStatus.active && _appliedOpen;
    }
    if (_suspended && gate.mayCollect) {
      return _status == PerformanceStatus.suspended;
    }
    return _status == PerformanceStatus.gateClosed ||
        _status == PerformanceStatus.idle;
  }

  static Future<void> _apply(
    PerformanceGate gate, {
    required int generation,
  }) async {
    if (!_supported) {
      _appliedOpen = false;
      _collectionOpen = false;
      // A protective close may have raced platform detection (tvOS
      // reads as iOS until resolved) and failed on the missing
      // plugin; once unsupported is known there is nothing to retry.
      _dirty = false;
      _initialClosePending = false;
      _setStatus(
        gate.mayCollect
            ? PerformanceStatus.unsupported
            : PerformanceStatus.gateClosed,
      );
      return;
    }
    if (!gate.firebaseReady) {
      // A ready -> unavailable transition must not leave a previously
      // opened SDK collecting. The production backend no-ops with no
      // Firebase app; a late native init re-applies via
      // markFirebaseReady.
      var closed = true;
      if (_collectionOpen || _dirty) closed = await _close();
      _appliedOpen = false;
      if (generation == _generation && closed) {
        _setStatus(PerformanceStatus.gateClosed);
      }
      return;
    }
    if (!gate.mayCollect || _suspended) {
      // Protective disable: once per process (persisted state from a
      // force-stopped previous session), after any open, and whenever
      // a previous close failed. A gate that was never opened and is
      // already known closed does not touch the SDK again, so a
      // Kids/guest session issues no further calls.
      var closed = true;
      if (_collectionOpen || _dirty || _initialClosePending) {
        closed = await _close();
      }
      _appliedOpen = false;
      if (generation == _generation && closed) {
        _setStatus(
          _suspended && gate.mayCollect
              ? PerformanceStatus.suspended
              : PerformanceStatus.gateClosed,
        );
      }
      return;
    }
    try {
      await _backend.setCollectionEnabled(true);
    } catch (e, st) {
      _appliedOpen = false;
      _failure(e, st, 'collection enable failed (fail-closed)');
      // A failed enable must fail closed.
      try {
        await _backend.setCollectionEnabled(false);
        _dirty = false;
        _collectionOpen = false;
        _initialClosePending = false;
      } catch (_) {
        _dirty = true;
      }
      if (generation == _generation) {
        _setStatus(PerformanceStatus.failed);
      }
      return;
    }
    _dirty = false;
    _initialClosePending = false;
    _collectionOpen = true;
    if (generation != _generation || !_gate.mayCollect || _suspended) {
      // Superseded while enabling; the queued close behind this
      // operation disables collection again.
      _appliedOpen = false;
      return;
    }
    _appliedOpen = true;
    _setStatus(PerformanceStatus.active);
    if (!_activeLogged) {
      _activeLogged = true;
      _info('collection active (static traces only, no attributes)');
    }
    _maybeSendStartupTrace(generation: generation);
  }

  /// Disable collection, honestly. Failure keeps [_dirty] set and
  /// reports [PerformanceStatus.closeFailed] so the next sync/resume
  /// retries instead of claiming collection is off.
  static Future<bool> _close() async {
    _appliedOpen = false;
    try {
      await _backend.setCollectionEnabled(false);
      _dirty = false;
      _collectionOpen = false;
      _initialClosePending = false;
      return true;
    } catch (e, st) {
      _dirty = true;
      _setStatus(PerformanceStatus.closeFailed);
      _failure(e, st, 'collection disable failed (will retry)');
      return false;
    }
  }

  static void _maybeSendStartupTrace({required int generation}) {
    if (_startupTraceSent) return;
    final elapsed =
        _startupElapsedOverride ?? _processStopwatch?.elapsed;
    if (elapsed == null || elapsed > startupTraceWindow) return;
    _startupTraceSent = true;
    unawaited(() async {
      try {
        final handle = await _backend.startTrace(
          PerformanceTraceKind.startup.traceName,
        );
        if (generation != _generation || !enabled) return;
        handle.setMetric('startup_ms', elapsed.inMilliseconds);
        await handle.stop();
      } catch (e, st) {
        _traceFailure(e, st, 'startup trace failed');
      }
    }());
  }

  /// Screen-render trace: started on navigation, stopped after the
  /// first frame of the new screen. Only the static trace name is
  /// sent — not the route, not the title. If the gate closes or the
  /// identity changes before the frame lands, the trace is discarded
  /// (never stopped, so the SDK never sends it).
  static void _traceScreenRender() {
    recordSoakSample();
    if (!enabled) return;
    final generation = _generation;
    unawaited(() async {
      final PerformanceTraceHandle handle;
      try {
        handle = await _backend.startTrace(
          PerformanceTraceKind.screenRender.traceName,
        );
      } catch (e, st) {
        _traceFailure(e, st, 'screen render trace failed');
        return;
      }
      await (frameWaiterOverride?.call() ??
          WidgetsBinding.instance.endOfFrame);
      if (generation != _generation || !enabled) return;
      try {
        await handle.stop();
      } catch (e, st) {
        _traceFailure(e, st, 'screen render trace stop failed');
      }
    }());
  }

  /// Boot wiring: Firebase finished initializing (possibly late,
  /// after a boot timeout). Re-apply the last gate snapshot; when the
  /// gate is closed this issues the one protective disable.
  static Future<void> markFirebaseReady() {
    if (_gate.firebaseReady && !_initialClosePending && !_dirty) {
      return _queue;
    }
    return sync(_gate.copyWith(firebaseReady: true));
  }

  static Future<void> markFirebaseUnavailable() {
    if (!_gate.firebaseReady) return _queue;
    return sync(_gate.copyWith(firebaseReady: false));
  }

  /// Close collection before backgrounding. The enabled flag persists
  /// in the SDK across sessions, so leaving it true while
  /// backgrounded would let the next launch collect before Dart can
  /// re-check Kids/incognito/opt-out.
  static Future<void> suspendForLifecycle() {
    if (_suspended) return _queue;
    _suspended = true;
    _appliedOpen = false;
    // Force re-apply even for an identical gate snapshot.
    _generation++;
    final gate = _gate;
    final generation = _generation;
    final operation = _queue.then((_) async {
      try {
        await _apply(gate, generation: generation);
      } catch (e, st) {
        _failure(e, st, 'lifecycle suspend failed (fail-closed)');
      }
    });
    _queue = operation.catchError((Object _) {});
    return operation;
  }

  static Future<void> resumeFromLifecycle() {
    _suspended = false;
    return sync(_gate);
  }

  @visibleForTesting
  static void configureForTest(
    PerformanceBackend backend, {
    bool supported = true,
    Duration? startupElapsed,
  }) {
    _backend = backend;
    _supportedOverride = supported;
    _gate = const PerformanceGate.closed();
    _appliedOpen = false;
    _collectionOpen = false;
    _suspended = false;
    _dirty = false;
    _initialClosePending = true;
    _startupTraceSent = false;
    _activeLogged = false;
    _traceFailureLogged = false;
    _generation = 0;
    _queue = Future<void>.value();
    _processStopwatch = null;
    soakGuard.reset();
    _soakStopwatch = null;
    frameWaiterOverride = null;
    _startupElapsedOverride = startupElapsed;
    _setStatus(PerformanceStatus.idle);
  }

  @visibleForTesting
  static void resetForTest() {
    configureForTest(FirebasePerformanceBackend());
    _supportedOverride = null;
    _startupElapsedOverride = null;
  }
}

/// Static screen-render traces only. Non-page routes (dialogs/sheets),
/// unnamed routes, and names outside the safe static-route pattern
/// (the same one Analytics uses) are skipped, so a route argument can
/// never influence a trace — and the trace name itself is static
/// regardless of which screen rendered.
class PerformanceRouteObserver extends NavigatorObserver {
  void _report(Route<dynamic>? route) {
    if (route is! PageRoute<dynamic>) return;
    if (Analytics.isSafeScreenName(route.settings.name)) {
      PerformanceMonitor._traceScreenRender();
    }
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPush(route, previousRoute);
    _report(route);
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    _report(previousRoute);
  }

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didRemove(route, previousRoute);
    _report(previousRoute);
  }

  @override
  void didReplace({
    Route<dynamic>? newRoute,
    Route<dynamic>? oldRoute,
  }) {
    super.didReplace(newRoute: newRoute, oldRoute: oldRoute);
    _report(newRoute);
  }
}
