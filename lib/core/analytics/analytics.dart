import 'dart:async';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../logging/error_reporting.dart';
import 'analytics_event.dart';

export 'analytics_event.dart';
import 'detail_funnel_types.dart';
import 'push_funnel_types.dart';

/// Firebase F2: Analytics is fail-closed.
///
/// Native configuration starts with collection disabled. Dart may open the
/// gate only for a loaded, signed-in, non-Kids profile while incognito is off
/// and the device-wide opt-out is off. Guests and unknown identity stay off:
/// a local profile without an account is not proof that the viewer is an
/// adult. The only events Hutatsu itself logs are a static route name,
/// the closed-enum Detail funnel (see detail_funnel_types.dart) and the
/// closed-enum push funnel (see push_funnel_types.dart); there is
/// deliberately no general-purpose custom-event API for titles, searches,
/// URLs, account ids, profile ids, or other user data to leak through.
enum AnalyticsGateReason {
  firebaseUnavailable,
  identityUnknown,
  guest,
  kids,
  incognito,
  optedOut,
  allowed,
}

@immutable
class AnalyticsGate {
  const AnalyticsGate({
    required this.firebaseReady,
    required this.identityLoaded,
    required this.signedIn,
    required this.isKids,
    required this.incognito,
    required this.optedOut,
    this.identityKey,
  });

  const AnalyticsGate.closed()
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

  /// Opaque in-memory identity transition key. It is never sent to Firebase;
  /// it only tells the gate when queued data belongs to a previous identity.
  final String? identityKey;

  AnalyticsGateReason get reason {
    if (!firebaseReady) return AnalyticsGateReason.firebaseUnavailable;
    if (!identityLoaded) return AnalyticsGateReason.identityUnknown;
    if (!signedIn) return AnalyticsGateReason.guest;
    if (isKids) return AnalyticsGateReason.kids;
    if (incognito) return AnalyticsGateReason.incognito;
    if (optedOut) return AnalyticsGateReason.optedOut;
    return AnalyticsGateReason.allowed;
  }

  bool get mayCollect => reason == AnalyticsGateReason.allowed;

  @override
  bool operator ==(Object other) =>
      other is AnalyticsGate &&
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

  AnalyticsGate copyWith({bool? firebaseReady}) => AnalyticsGate(
    firebaseReady: firebaseReady ?? this.firebaseReady,
    identityLoaded: identityLoaded,
    signedIn: signedIn,
    isKids: isKids,
    incognito: incognito,
    optedOut: optedOut,
    identityKey: identityKey,
  );
}

/// Narrow backend seam so gate ordering and races are unit-testable without a
/// Firebase app. Production has exactly one implementation below.
abstract interface class AnalyticsBackend {
  Future<void> setConsent({required bool analytics});
  Future<void> setCollectionEnabled(bool enabled);
  Future<void> clearUserId();
  Future<void> resetData();
  Future<void> logScreenView(String screenName);
  Future<void> logDetailFunnel(DetailFunnelEvent event);

  /// Push funnel send. Concrete no-op default for subclasses;
  /// `implements` test doubles provide their own recording
  /// version, and the production backend overrides it.
  Future<void> logPushFunnel(PushFunnelEvent event) async {}

  Future<void> logEvent(String name, Map<String, Object> parameters) async {}
}

class FirebaseAnalyticsBackend implements AnalyticsBackend {
  FirebaseAnalytics get _analytics => FirebaseAnalytics.instance;
  bool get _hasApp => Firebase.apps.isNotEmpty;

  @override
  Future<void> setConsent({required bool analytics}) {
    if (!_hasApp) return Future<void>.value();
    // Hutatsu has no ads. Ad consent is denied in both directions; opening
    // Analytics must never quietly grant ad storage/personalization/user data.
    return _analytics.setConsent(
      analyticsStorageConsentGranted: analytics,
      adStorageConsentGranted: false,
      adPersonalizationSignalsConsentGranted: false,
      adUserDataConsentGranted: false,
    );
  }

  @override
  Future<void> setCollectionEnabled(bool enabled) => _hasApp
      ? _analytics.setAnalyticsCollectionEnabled(enabled)
      : Future<void>.value();

  @override
  Future<void> clearUserId() =>
      _hasApp ? _analytics.setUserId(id: null) : Future<void>.value();

  @override
  Future<void> resetData() =>
      _hasApp ? _analytics.resetAnalyticsData() : Future<void>.value();

  @override
  Future<void> logScreenView(String screenName) => _hasApp
      ? _analytics.logScreenView(screenName: screenName)
      : Future<void>.value();

  /// The one custom event in the app: a static name plus closed-enum
  /// parameters built by [DetailFunnelEvent.parameters]. No title, id,
  /// URL, query, profile or token field exists to pass.
  @override
  Future<void> logDetailFunnel(DetailFunnelEvent event) => _hasApp
      ? _analytics.logEvent(
          name: DetailFunnelEvent.eventName,
          parameters: event.parameters,
        )
      : Future<void>.value();

  /// The second custom event: a static name plus closed-enum
  /// parameters built by [PushFunnelEvent.parameters]. No
  /// title, body, message id, route value or image URL field
  /// exists to pass.
  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) =>
      _hasApp
          ? _analytics.logEvent(name: name, parameters: parameters)
          : Future<void>.value();

  @override
  Future<void> logPushFunnel(PushFunnelEvent event) => _hasApp
      ? _analytics.logEvent(
          name: PushFunnelEvent.eventName,
          parameters: event.parameters,
        )
      : Future<void>.value();
}

class Analytics {
  Analytics._();

  static AnalyticsBackend _backend = FirebaseAnalyticsBackend();
  static AnalyticsGate _gate = const AnalyticsGate.closed();
  static bool _appliedOpen = false;
  static bool _firebaseReady = false;
  static bool _suspended = false;
  static bool _dirty = false;
  static int _generation = 0;
  // Detail-funnel-only generation: bumped when the Crashlytics
  // opt-out flips, so funnel events queued before the flip are
  // dropped even if it flips back before they land. Screen views
  // are not funnel events and keep the shared generation above.
  static int _funnelGeneration = 0;
  static Future<void> _queue = Future<void>.value();
  static String? _lastIdentityKey;
  static final AnalyticsRouteObserver _observer = AnalyticsRouteObserver();

  /// True only after the SDK has actually been opened for the current gate.
  /// A pending enable does not count, and a closing gate counts immediately.
  static bool get enabled =>
      _gate.mayCollect && _appliedOpen && !_suspended;

  static bool get firebaseReady => _firebaseReady;

  /// Injector-owned full input re-evaluation on resume, so changes
  /// that bypassed listeners are still caught.
  static void Function()? onResumeSync;

  static AnalyticsGate get gate => _gate;

  static NavigatorObserver get observer => _observer;

  static final RegExp _safeScreenName = RegExp(
    r'^/(?:[a-z0-9]+(?:-[a-z0-9]+)*)?$',
  );

  static bool isSafeScreenName(String? name) =>
      name != null && name.length <= 64 && _safeScreenName.hasMatch(name);

  /// Apply a new gate snapshot in call order.
  ///
  /// Closing is synchronous from the observer's point of view: [enabled]
  /// becomes false before this returns its future. SDK operations are
  /// serialized, and a stale enable checks the generation again after every
  /// await so an adult→Kids/opt-out transition cannot be overtaken by an
  /// older platform-channel call.
  ///
  /// [resetData] is for the first Firebase-ready sync, where a previous app
  /// version may have left queued events. Closing from an open gate and any
  /// identity transition reset automatically, in disable→consent→clear→reset
  /// order. Reset clears local queued data/app-instance id; it cannot recall
  /// events already dispatched to Google, and the UI copy says so.
  static Future<void> sync(
    AnalyticsGate next, {
    bool resetData = false,
  }) {
    if (!resetData &&
        next == _gate &&
        !_suspended &&
        !_dirty &&
        _appliedOpen == next.mayCollect) {
      return _queue;
    }
    final previous = _gate;
    final identityChanged =
        _lastIdentityKey != null && next.identityKey != _lastIdentityKey;
    final closing = previous.mayCollect && !next.mayCollect;
    final shouldReset = resetData || identityChanged || closing || _dirty;
    final generation = ++_generation;

    _gate = next;
    _firebaseReady = next.firebaseReady;
    if (!next.mayCollect || _suspended || identityChanged || shouldReset) {
      _appliedOpen = false;
    }
    if (next.identityLoaded) _lastIdentityKey = next.identityKey;

    final operation = _queue.then(
      (_) => _apply(
        next,
        generation: generation,
        resetData: shouldReset,
      ),
    );
    // Keep the chain alive after a platform failure; _apply also catches, so
    // this is only belt-and-braces for test doubles.
    _queue = operation.catchError((Object _) {});
    return operation;
  }

  static Future<void> _apply(
    AnalyticsGate gate, {
    required int generation,
    required bool resetData,
  }) async {
    if (!gate.firebaseReady) {
      // A ready→unavailable transition (or a stale snapshot) must not
      // leave a previously opened SDK collecting. Close + reset best
      // effort; the production backend no-ops with no Firebase app.
      try {
        await _close(resetData: true);
        _dirty = false;
      } catch (_) {
        _dirty = true;
      }
      if (generation == _generation) _appliedOpen = false;
      return;
    }
    try {
      _dirty = false;
      if (!gate.mayCollect || _suspended) {
        await _close(resetData: resetData);
        if (generation == _generation) _appliedOpen = false;
        return;
      }

      if (resetData) await _close(resetData: true);
      if (generation != _generation || !_gate.mayCollect || _suspended) {
        return;
      }

      await _backend.setConsent(analytics: true);
      if (generation != _generation || !_gate.mayCollect || _suspended) {
        await _backend.setCollectionEnabled(false);
        return;
      }
      await _backend.setCollectionEnabled(true);
      if (generation == _generation && _gate.mayCollect && !_suspended) {
        _appliedOpen = true;
      } else {
        // The newest sync is queued behind this one and will close/reset;
        // do not leave the observer believing this stale enable is current.
        _appliedOpen = false;
      }
    } catch (e) {
      _dirty = true;
      _appliedOpen = false;
      if (kDebugMode) {
        ErrorReporting.debug('analytics gate sync failed: $e',
            context: 'analytics');
      }
      // A failed enable must fail closed. A failed close is retried by the
      // next lifecycle/profile sync; there is no safe synchronous fallback.
      try {
        await _backend.setCollectionEnabled(false);
      } catch (_) {}
    }
  }

  static Future<void> _close({required bool resetData}) async {
    _appliedOpen = false;
    // Best effort per step: one platform failure must not skip the
    // remaining consent/clear/reset steps. The first error is
    // rethrown after all steps so the caller marks the gate dirty
    // and a later sync/resume retries.
    Object? firstError;
    Future<void> step(Future<void> Function() run) async {
      try {
        await run();
      } catch (e) {
        firstError ??= e;
      }
    }

    await step(() => _backend.setCollectionEnabled(false));
    await step(() => _backend.setConsent(analytics: false));
    await step(_backend.clearUserId);
    if (resetData) await step(_backend.resetData);
    if (firstError != null) throw firstError!;
  }

  /// Firebase finished initializing. The current gate is re-applied with a
  /// reset on every cold start: queued events from a previous session or a
  /// pre-F2 build are cleared before any new collection can open. This
  /// deliberately trades metric continuity for a clean privacy boundary.
  static Future<void> markFirebaseReady() {
    _firebaseReady = true;
    return sync(_gate.copyWith(firebaseReady: true), resetData: true);
  }

  static Future<void> markFirebaseUnavailable() async {
    _firebaseReady = false;
    await sync(_gate.copyWith(firebaseReady: false));
    // A boot timeout can leave a native Firebase app initialized even
    // though Dart gave up waiting. Try to close the SDK anyway; the
    // production backend no-ops when there really is no Firebase app.
    final operation = _queue.then((_) async {
      try {
        await _backend.setCollectionEnabled(false);
        await _backend.setConsent(analytics: false);
      } catch (_) {}
    });
    _queue = operation.catchError((Object _) {});
    return operation;
  }

  /// Close the SDK before backgrounding. `setAnalyticsCollectionEnabled`
  /// persists across sessions, so leaving it true while backgrounded would
  /// let the next launch collect before Dart can re-check Kids/incognito.
  /// Suspend does not reset: queued adult events may still upload later if
  /// the same gate reopens on resume.
  static Future<void> suspendForLifecycle() {
    _suspended = true;
    _appliedOpen = false;
    final operation = _queue.then((_) async {
      try {
        await _backend.setCollectionEnabled(false);
      } catch (_) {}
    });
    _queue = operation.catchError((Object _) {});
    return operation;
  }

  static Future<void> resumeFromLifecycle() {
    _suspended = false;
    final resync = onResumeSync;
    if (resync != null) {
      resync();
      return _queue;
    }
    return sync(_gate);
  }

  static void _logScreenView(String screenName) {
    if (!enabled || !isSafeScreenName(screenName)) return;
    final generation = _generation;
    // Serialize with gate transitions: a screen view queued before an
    // opt-out is either logged before the close/reset (and cleared by
    // it) or dropped by the generation check. It can never land after
    // reset and upload under a later identity.
    final operation = _queue.then((_) async {
      if (generation != _generation || !enabled) return;
      try {
        await _backend.logScreenView(screenName);
      } catch (e) {
        if (kDebugMode) {
          ErrorReporting.debug('screen_view failed: $e',
              context: 'analytics');
        }
      }
    });
    _queue = operation.catchError((Object _) {});
    unawaited(operation);
  }

  /// Drop every Detail funnel event still queued. Called when the
  /// Crashlytics opt-out flips: an event recorded before the flip
  /// must not land after it, even if the switch flips back first.
  static void invalidateQueuedDetailFunnel() => _funnelGeneration++;

  /// Log one Detail funnel stage. Same serialization contract as
  /// [_logScreenView]: queued with gate transitions and dropped by the
  /// generation check if the gate closed (Kids/incognito/opt-out/
  /// identity change) before it lands, so it can never upload under a
  /// later identity. [stillAllowed] is re-read inside the queued
  /// operation — not just at record time — so a Crashlytics opt-out
  /// flipped while the event waited in the queue still stops it;
  /// [invalidateQueuedDetailFunnel] covers the flip-back case.
  /// Callers go through DetailFunnel; this check is the Analytics
  /// half, repeated here so no other caller can bypass it.
  static void logDetailFunnel(
    DetailFunnelEvent event, {
    bool Function()? stillAllowed,
  }) {
    if (!enabled) return;
    if (stillAllowed != null && !stillAllowed()) return;
    final generation = _generation;
    final funnelGeneration = _funnelGeneration;
    final operation = _queue.then((_) async {
      if (generation != _generation ||
          funnelGeneration != _funnelGeneration ||
          !enabled) {
        return;
      }
      if (stillAllowed != null && !stillAllowed()) return;
      try {
        await _backend.logDetailFunnel(event);
      } catch (e) {
        if (kDebugMode) {
          ErrorReporting.debug('detail_funnel failed: $e',
              context: 'analytics');
        }
      }
    });
    _queue = operation.catchError((Object _) {});
    unawaited(operation);
  }

  /// Log one push funnel stage. Same serialization contract
  /// as [logDetailFunnel], including the shared funnel
  /// generation: a Crashlytics opt-out flip invalidates
  /// queued push events exactly like Detail events.
  static void logPushFunnel(
    PushFunnelEvent event, {
    bool Function()? stillAllowed,
  }) {
    if (!enabled) return;
    if (stillAllowed != null && !stillAllowed()) return;
    final generation = _generation;
    final funnelGeneration = _funnelGeneration;
    final operation = _queue.then((_) async {
      if (generation != _generation ||
          funnelGeneration != _funnelGeneration ||
          !enabled) {
        return;
      }
      if (stillAllowed != null && !stillAllowed()) return;
      try {
        await _backend.logPushFunnel(event);
      } catch (e) {
        if (kDebugMode) {
          ErrorReporting.debug('push_funnel failed: $e',
              context: 'analytics');
        }
      }
    });
    _queue = operation.catchError((Object _) {});
    unawaited(operation);
  }

  static void logEvent(AnalyticsEvent event) {
    if (!enabled) return;
    final name = event.name;
    final parameters = event.parameters;
    if (!isSafeAnalyticsEvent(name, parameters)) return;
    final generation = _generation;
    final operation = _queue.then((_) async {
      if (generation != _generation || !enabled) return;
      try {
        await _backend.logEvent(name, parameters);
      } catch (e) {
        if (kDebugMode) {
          ErrorReporting.debug('custom event failed: $e',
              context: 'analytics');
        }
      }
    });
    _queue = operation.catchError((Object _) {});
    unawaited(operation);
  }

  @visibleForTesting
  static void configureForTest(AnalyticsBackend backend) {
    _backend = backend;
    _gate = const AnalyticsGate.closed();
    _appliedOpen = false;
    _firebaseReady = false;
    _suspended = false;
    _dirty = false;
    _generation = 0;
    _funnelGeneration = 0;
    _queue = Future<void>.value();
    _lastIdentityKey = null;
    onResumeSync = null;
  }

  @visibleForTesting
  static void resetForTest() => configureForTest(FirebaseAnalyticsBackend());
}

/// Static-route screen views only. Non-page routes (dialogs/sheets), unnamed
/// routes, and any name outside the lowercase static-route pattern are
/// skipped, so route arguments can never become an Analytics parameter.
class AnalyticsRouteObserver extends NavigatorObserver {
  void _report(Route<dynamic>? route) {
    if (route is! PageRoute<dynamic>) return;
    final name = route.settings.name;
    if (Analytics.isSafeScreenName(name)) {
      Analytics._logScreenView(name!);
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
