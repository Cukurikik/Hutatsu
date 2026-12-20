// ignore_for_file: close_sinks, cancel_subscriptions -- baseline F1: sink closed by owner/dispose path analyzer cannot see
import 'dart:async';

import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';

import '../logging/error_reporting.dart';
import '../platform/apple_tv.dart';
import '../platform/platform_info.dart';

/// Firebase F5: App Check in monitor mode only.
///
/// Attestation is activated so Firebase can report how much traffic
/// would pass App Check, but nothing in Hutatsu is gated on it: there
/// is deliberately no API here that returns a token or lets a feature
/// ask "may I run?", and every failure is fail-open for the app while
/// staying honest in [AppCheckMonitor.status] and the log.
///
/// Privacy follows the F2 Analytics gate: activation only ever starts
/// for a loaded, signed-in, non-Kids profile while incognito is off.
/// Guests, Kids, incognito, and unknown identity never start it, and
/// no profile/account/title/search data is ever handed to the SDK —
/// the provider choice depends only on platform and build mode.
///
/// The SDK cannot be deactivated once started in a process. If the
/// gate closes after activation (adult -> Kids/incognito/sign-out),
/// Hutatsu stops requesting tokens and turns auto-refresh off until
/// the gate opens again or the app restarts; the Privacy disclosure
/// says exactly that.
enum AppCheckGateReason {
  firebaseUnavailable,
  identityUnknown,
  guest,
  kids,
  incognito,
  allowed,
}

@immutable
class AppCheckGate {
  const AppCheckGate({
    required this.firebaseReady,
    required this.identityLoaded,
    required this.signedIn,
    required this.isKids,
    required this.incognito,
  });

  const AppCheckGate.closed()
    : firebaseReady = false,
      identityLoaded = false,
      signedIn = false,
      isKids = false,
      incognito = false;

  final bool firebaseReady;
  final bool identityLoaded;
  final bool signedIn;
  final bool isKids;
  final bool incognito;

  AppCheckGateReason get reason {
    if (!firebaseReady) return AppCheckGateReason.firebaseUnavailable;
    if (!identityLoaded) return AppCheckGateReason.identityUnknown;
    if (!signedIn) return AppCheckGateReason.guest;
    if (isKids) return AppCheckGateReason.kids;
    if (incognito) return AppCheckGateReason.incognito;
    return AppCheckGateReason.allowed;
  }

  bool get mayActivate => reason == AppCheckGateReason.allowed;

  AppCheckGate copyWith({bool? firebaseReady}) => AppCheckGate(
    firebaseReady: firebaseReady ?? this.firebaseReady,
    identityLoaded: identityLoaded,
    signedIn: signedIn,
    isKids: isKids,
    incognito: incognito,
  );

  @override
  bool operator ==(Object other) =>
      other is AppCheckGate &&
      firebaseReady == other.firebaseReady &&
      identityLoaded == other.identityLoaded &&
      signedIn == other.signedIn &&
      isKids == other.isKids &&
      incognito == other.incognito;

  @override
  int get hashCode =>
      Object.hash(firebaseReady, identityLoaded, signedIn, isKids, incognito);
}

/// Which attestation provider a platform/build combination uses.
/// Debug providers exist only for debug builds; a release build can
/// never select one. Web needs a reCAPTCHA site key from the Firebase
/// Console — without one it is honestly [unsupported], never a
/// made-up key. tvOS has no App Check plugin implementation and is
/// [unsupported] even though Dart reports it as iOS.
enum AppCheckProviderKind {
  playIntegrity,
  androidDebug,
  appAttestWithDeviceCheckFallback,
  appleDebug,
  webRecaptcha,
  unsupported,
}

AppCheckProviderKind selectAppCheckProvider({
  required bool isWeb,
  required bool isAndroid,
  required bool isIOS,
  required bool isTvOS,
  required bool debugMode,
  required bool hasWebSiteKey,
}) {
  if (isTvOS) return AppCheckProviderKind.unsupported;
  if (isWeb) {
    return hasWebSiteKey
        ? AppCheckProviderKind.webRecaptcha
        : AppCheckProviderKind.unsupported;
  }
  if (isAndroid) {
    return debugMode
        ? AppCheckProviderKind.androidDebug
        : AppCheckProviderKind.playIntegrity;
  }
  if (isIOS) {
    return debugMode
        ? AppCheckProviderKind.appleDebug
        : AppCheckProviderKind.appAttestWithDeviceCheckFallback;
  }
  return AppCheckProviderKind.unsupported;
}

enum AppCheckStatus {
  /// Gate has never opened in this process.
  idle,

  /// Gate is closed and attestation was never started.
  gateClosed,

  activating,

  /// Activated and a token was obtained. Monitor only.
  active,

  /// Activated, but no token (yet / attestation failed). The app is
  /// unaffected; this is the honest monitor signal.
  activeNoToken,

  /// Activation itself failed. Fail-open; retried on the next
  /// closed -> open gate transition.
  failed,

  /// Platform cannot attest (tvOS, web without a site key, other).
  unsupported,

  /// Was activated, then the gate closed: no token requests and
  /// auto-refresh off until the gate opens again or app restart.
  suspended,

  /// Gate closed after activation, but turning auto-refresh off
  /// failed, so the SDK may still refresh tokens in the background.
  /// Honest failure state (never reported as [suspended]); the next
  /// sync retries the suspend. Fail-open for the app either way.
  suspendFailed,
}

/// Narrow backend seam so gate/monitor behaviour is unit-testable
/// without a Firebase app. Token values never cross this seam — only
/// whether one exists — so nothing can log or gate on a token.
abstract interface class AppCheckBackend {
  Future<void> activate(AppCheckProviderKind kind);
  Future<bool> fetchTokenPresent();
  Future<void> setAutoRefresh(bool enabled);
  Stream<bool> get tokenPresence;
}

class FirebaseAppCheckBackend implements AppCheckBackend {
  /// reCAPTCHA site key for web, supplied at build time by the owner
  /// from the Firebase Console. Empty (the default) means web stays
  /// unsupported; a key is never invented in code.
  static const String webSiteKey = String.fromEnvironment(
    'HUTATSU_RECAPTCHA_SITE_KEY',
  );

  bool get _hasApp => Firebase.apps.isNotEmpty;

  @override
  Future<void> activate(AppCheckProviderKind kind) {
    if (!_hasApp) {
      return Future<void>.error(
        StateError('App Check activate without a Firebase app'),
      );
    }
    final check = FirebaseAppCheck.instance;
    return switch (kind) {
      AppCheckProviderKind.playIntegrity => check.activate(
        providerAndroid: const AndroidPlayIntegrityProvider(),
      ),
      AppCheckProviderKind.androidDebug => check.activate(
        providerAndroid: const AndroidDebugProvider(),
      ),
      AppCheckProviderKind.appAttestWithDeviceCheckFallback => check.activate(
        providerApple:
            const AppleAppAttestWithDeviceCheckFallbackProvider(),
      ),
      AppCheckProviderKind.appleDebug => check.activate(
        providerApple: const AppleDebugProvider(),
      ),
      AppCheckProviderKind.webRecaptcha => check.activate(
        providerWeb: ReCaptchaV3Provider(webSiteKey),
      ),
      AppCheckProviderKind.unsupported => Future<void>.error(
        StateError('App Check activate on an unsupported platform'),
      ),
    };
  }

  @override
  Future<bool> fetchTokenPresent() async {
    if (!_hasApp) return false;
    final token = await FirebaseAppCheck.instance.getToken();
    return token != null && token.isNotEmpty;
  }

  @override
  Future<void> setAutoRefresh(bool enabled) => _hasApp
      ? FirebaseAppCheck.instance.setTokenAutoRefreshEnabled(enabled)
      : Future<void>.value();

  @override
  Stream<bool> get tokenPresence => _hasApp
      ? FirebaseAppCheck.instance.onTokenChange.map(
          (token) => token != null && token.isNotEmpty,
        )
      : const Stream<bool>.empty();
}

class AppCheckMonitor {
  AppCheckMonitor._();

  static AppCheckBackend _backend = FirebaseAppCheckBackend();
  static AppCheckProviderKind? _providerOverride;
  static AppCheckGate _gate = const AppCheckGate.closed();
  static AppCheckStatus _status = AppCheckStatus.idle;
  static bool _activated = false;
  static bool _activating = false;
  static bool _activationFailed = false;
  static bool _suspendFailed = false;
  static bool _wasOpen = false;
  static int _generation = 0;
  static Future<void> _queue = Future<void>.value();
  static StreamSubscription<bool>? _tokenSub;
  static int? _tokenGeneration;

  /// Subscriptions whose cancel threw during a resume. Their
  /// references are retained so a later resume/suspend retries the
  /// cancel instead of leaking them; their listeners stay
  /// generation/gate-guarded in the meantime.
  static final List<StreamSubscription<bool>> _orphanedTokenSubs = [];

  static final ValueNotifier<AppCheckStatus> statusNotifier =
      ValueNotifier<AppCheckStatus>(AppCheckStatus.idle);

  static AppCheckStatus get status => _status;

  /// Provider this platform/build attests with (C7 seam reads this;
  /// informational only, never a verdict).
  static AppCheckProviderKind get providerKind => _providerKind;
  static AppCheckGate get gate => _gate;

  /// True while monitor attestation is running for an open gate.
  /// Informational only — features must not gate on this. Closing
  /// the gate flips this synchronously, before the queued suspend
  /// lands, mirroring the F2 Analytics `enabled` contract.
  static bool get isMonitoring =>
      _gate.mayActivate &&
      (_status == AppCheckStatus.active ||
          _status == AppCheckStatus.activeNoToken);

  static AppCheckProviderKind get _providerKind =>
      _providerOverride ??
      selectAppCheckProvider(
        isWeb: kIsWeb,
        isAndroid: !kIsWeb && PlatformInfo.system().isAndroid,
        isIOS: !kIsWeb && PlatformInfo.system().isIos,
        isTvOS: !kIsWeb && isAppleTv,
        debugMode: kDebugMode,
        hasWebSiteKey: FirebaseAppCheckBackend.webSiteKey.isNotEmpty,
      );

  // Single logging sites (the repo pins ErrorReporting call-site
  // counts): every monitor line carries context 'app-check' and
  // never a token or user data.
  static void _info(String message) =>
      ErrorReporting.info(message, context: 'app-check');

  static void _failure(Object e, StackTrace st, String what) =>
      ErrorReporting.logError(e, st, context: 'app-check $what');

  static void _setStatus(AppCheckStatus next) {
    _status = next;
    statusNotifier.value = next;
  }

  /// Apply a new gate snapshot in call order. Never throws:
  /// attestation failure is reported in [status]/log and the app
  /// carries on (fail-open).
  ///
  /// SDK operations are serialized on [_queue] with a generation
  /// counter, mirroring the F2 Analytics gate: a rapid close -> open
  /// (adult -> Kids -> adult) can never let a stale suspend land
  /// after the resume and kill auto-refresh under an open gate, and
  /// token-stream events from a superseded generation are dropped.
  /// Re-syncing an identical gate whose status already matches it
  /// is a no-op (no SDK spam, no repeated unsupported log), except
  /// that a failed suspend or a stale token listener always
  /// retries on the next sync.
  static Future<void> sync(AppCheckGate next) {
    if (next == _gate &&
        !_suspendFailed &&
        _statusMatchesGate(next) &&
        !_listenerStale(next)) {
      return _queue;
    }
    final generation = ++_generation;
    _gate = next;
    final operation = _queue.then((_) async {
      try {
        await _apply(next, generation: generation);
      } catch (e, st) {
        // Last-resort guard for the "never throws" contract: every
        // backend call below already catches, so this only fires
        // for a misbehaving backend/test double.
        _failure(e, st, 'gate sync failed (fail-open)');
      }
    });
    // Keep the chain alive whatever happens above.
    _queue = operation.catchError((Object _) {});
    return operation;
  }

  /// Whether [status] already honestly reflects [gate], so an
  /// identical re-sync needs no work. A failed suspend never
  /// matches: it must retry. Activation failure matches an open
  /// gate (retry only on closed -> open, never by staying open).
  static bool _statusMatchesGate(AppCheckGate gate) {
    if (gate.mayActivate) {
      return _status == AppCheckStatus.active ||
          _status == AppCheckStatus.activeNoToken ||
          _status == AppCheckStatus.activating ||
          _status == AppCheckStatus.failed ||
          _status == AppCheckStatus.unsupported;
    }
    return _status == AppCheckStatus.gateClosed ||
        _status == AppCheckStatus.suspended;
  }

  /// Whether the token listener no longer carries the current
  /// generation while the gate is open and monitoring, so its
  /// events would all be dropped as stale and the status would
  /// freeze. An identical re-sync must then resume (resubscribe)
  /// instead of deduping. This also covers a subscribe that threw
  /// during the last resume, leaving no listener at all.
  static bool _listenerStale(AppCheckGate gate) =>
      gate.mayActivate &&
      _activated &&
      (_status == AppCheckStatus.active ||
          _status == AppCheckStatus.activeNoToken) &&
      _tokenGeneration != _generation;

  static Future<void> _apply(
    AppCheckGate next, {
    required int generation,
  }) async {
    if (!next.mayActivate) {
      if (_wasOpen) {
        // A closed -> open transition is what retries a failed
        // activation; staying open does not spam the SDK.
        _activationFailed = false;
      }
      _wasOpen = false;
      if (_activated) {
        if (_status != AppCheckStatus.suspended || _suspendFailed) {
          await _suspend();
        }
      } else if (_status != AppCheckStatus.activating) {
        _setStatus(AppCheckStatus.gateClosed);
      }
      return;
    }
    final reopened = !_wasOpen;
    _wasOpen = true;
    // Opening the gate supersedes a failed suspend: auto-refresh
    // on is the desired state again, so the retry flag must not
    // survive the resume. Left set, it would defeat the identical
    // re-sync dedupe, bump the generation, and freeze the status
    // by making the resumed listener look stale. If the gate
    // closes again, the queued suspend re-arms the flag when
    // turning auto-refresh off fails there.
    _suspendFailed = false;
    if (_providerKind == AppCheckProviderKind.unsupported) {
      // Log once per transition into unsupported, not per sync.
      if (_status != AppCheckStatus.unsupported) {
        _setStatus(AppCheckStatus.unsupported);
        _info('monitor unsupported on this platform; staying off');
      }
      return;
    }
    if (_activated) {
      // _tokenGeneration != generation: an identical sync issued
      // while a resume was still in flight bumped the generation
      // past that resume's listener; resume again so the listener
      // carries the latest generation instead of dropping every
      // token event as stale.
      if (reopened ||
          _status == AppCheckStatus.suspended ||
          _status == AppCheckStatus.suspendFailed ||
          _tokenGeneration != generation) {
        await _resume(generation: generation);
      }
      return;
    }
    if (_activationFailed && !reopened) return;
    if (_activating) return;
    await _activate(generation: generation);
  }

  static Future<void> _activate({required int generation}) async {
    _activating = true;
    _setStatus(AppCheckStatus.activating);
    final kind = _providerKind;
    try {
      await _backend.activate(kind);
    } catch (e, st) {
      _activating = false;
      _activationFailed = true;
      // If the gate already closed while activation was in flight
      // (adult -> Kids), the honest end state is the closed gate,
      // not a failure badge in a Kids session; the queued close
      // clears the retry flag so the next open retries.
      _setStatus(
        _gate.mayActivate
            ? AppCheckStatus.failed
            : AppCheckStatus.gateClosed,
      );
      _failure(e, st, 'monitor activation failed (fail-open)');
      return;
    }
    _activating = false;
    _activated = true;
    _activationFailed = false;
    _info(
      'monitor mode active provider=${kind.name} '
      '(no enforcement, nothing gated)',
    );
    // The gate may have closed while activation was in flight
    // (adult -> Kids/incognito). Honour the latest gate, not the
    // one that started activation.
    if (!_gate.mayActivate) {
      await _suspend();
      return;
    }
    await _resume(generation: generation);
  }

  /// Gate open and SDK activated: auto-refresh on, listen for token
  /// presence, and fetch once so status reflects reality.
  static Future<void> _resume({required int generation}) async {
    try {
      await _backend.setAutoRefresh(true);
      // Auto-refresh is on for an open gate; a suspend that
      // failed before the gate reopened is fully superseded.
      _suspendFailed = false;
    } catch (e, st) {
      _failure(e, st, 'auto-refresh on');
    }
    await _retryOrphanedTokenSubs();
    // Always resubscribe so the listener carries this resume's
    // generation; a subscription kept after a failed cancel in
    // _suspend would otherwise drop every event as stale. If
    // cancelling it throws here too, retain it as an orphan so a
    // later resume/suspend retries instead of leaking it.
    final staleSub = _tokenSub;
    _tokenSub = null;
    _tokenGeneration = null;
    if (staleSub != null) {
      try {
        await staleSub.cancel();
      } catch (e, st) {
        _orphanedTokenSubs.add(staleSub);
        _failure(e, st, 'token stream cancel');
      }
    }
    try {
      _tokenSub = _backend.tokenPresence.listen(
        (present) {
          // Drop events from a superseded gate generation (e.g.
          // arriving after a close was queued but before the
          // suspend cancelled this subscription).
          if (generation != _generation) return;
          if (!_gate.mayActivate || !_activated) return;
          _setStatus(
            present ? AppCheckStatus.active : AppCheckStatus.activeNoToken,
          );
        },
        onError: (Object e, StackTrace st) {
          // Same guard as onData: a superseded or gate-closed
          // (e.g. Kids) subscription must not spam the log.
          if (generation != _generation) return;
          if (!_gate.mayActivate || !_activated) return;
          _failure(e, st, 'token stream');
        },
      );
      _tokenGeneration = generation;
    } catch (e, st) {
      _tokenSub = null;
      _tokenGeneration = null;
      _failure(e, st, 'token stream subscribe');
    }
    if (!_gate.mayActivate) {
      await _suspend();
      return;
    }
    try {
      final present = await _backend.fetchTokenPresent();
      if (!_gate.mayActivate) {
        await _suspend();
        return;
      }
      _setStatus(
        present ? AppCheckStatus.active : AppCheckStatus.activeNoToken,
      );
      if (!present) {
        _info('monitor active but no token yet (fail-open)');
      }
    } catch (e, st) {
      if (!_gate.mayActivate) {
        await _suspend();
        return;
      }
      _setStatus(AppCheckStatus.activeNoToken);
      _failure(e, st, 'token fetch failed (fail-open)');
    }
  }

  /// Retry cancelling subscriptions orphaned by a throwing
  /// cancel in [_resume]. Ones that still throw stay retained
  /// for the next resume/suspend; never throws.
  static Future<void> _retryOrphanedTokenSubs() async {
    if (_orphanedTokenSubs.isEmpty) return;
    for (final sub in List.of(_orphanedTokenSubs)) {
      try {
        await sub.cancel();
        _orphanedTokenSubs.remove(sub);
      } catch (e, st) {
        _failure(e, st, 'token stream cancel');
      }
    }
  }

  /// Gate closed after activation: the SDK stays loaded (it cannot
  /// be deactivated), but Hutatsu requests no tokens and disables
  /// auto-refresh until the gate opens again or the app restarts.
  /// Never throws: a failing subscription cancel must not skip
  /// turning auto-refresh off, and if auto-refresh-off itself
  /// fails the status says so ([AppCheckStatus.suspendFailed])
  /// instead of claiming suspended; the next sync retries.
  static Future<void> _suspend() async {
    final sub = _tokenSub;
    if (sub != null) {
      try {
        await sub.cancel();
        _tokenSub = null;
        _tokenGeneration = null;
      } catch (e, st) {
        // Keep the reference so a later resume retries cancelling
        // this subscription (orphaning it if that also throws)
        // instead of leaking it; its listener is
        // generation/gate-guarded while closed.
        _failure(e, st, 'token stream cancel');
      }
    }
    await _retryOrphanedTokenSubs();
    try {
      await _backend.setAutoRefresh(false);
    } catch (e, st) {
      _suspendFailed = true;
      _setStatus(AppCheckStatus.suspendFailed);
      _failure(e, st, 'auto-refresh off (suspend will retry)');
      return;
    }
    _suspendFailed = false;
    _setStatus(AppCheckStatus.suspended);
    _info(
      'monitor suspended (gate closed: ${_gate.reason.name}); '
      'no token requests',
    );
  }

  /// Boot wiring: Firebase finished initializing (possibly late,
  /// after a boot timeout). Re-apply the last gate snapshot with the
  /// new readiness so activation is not stuck waiting for an
  /// unrelated auth/profile change.
  static Future<void> markFirebaseReady() {
    if (_gate.firebaseReady) return _queue;
    return sync(_gate.copyWith(firebaseReady: true));
  }

  static Future<void> markFirebaseUnavailable() {
    if (!_gate.firebaseReady) return _queue;
    return sync(_gate.copyWith(firebaseReady: false));
  }

  @visibleForTesting
  static void configureForTest(
    AppCheckBackend backend, {
    AppCheckProviderKind providerKind = AppCheckProviderKind.playIntegrity,
  }) {
    _backend = backend;
    _providerOverride = providerKind;
    _gate = const AppCheckGate.closed();
    _activated = false;
    _activating = false;
    _activationFailed = false;
    _suspendFailed = false;
    _wasOpen = false;
    _generation = 0;
    _queue = Future<void>.value();
    final subs = <StreamSubscription<bool>>[
      ?_tokenSub,
      ..._orphanedTokenSubs,
    ];
    _tokenSub = null;
    _tokenGeneration = null;
    _orphanedTokenSubs.clear();
    for (final sub in subs) {
      unawaited(() async {
        try {
          await sub.cancel();
        } catch (_) {}
      }());
    }
    _setStatus(AppCheckStatus.idle);
  }

  @visibleForTesting
  static void resetForTest() {
    configureForTest(FirebaseAppCheckBackend());
    _providerOverride = null;
  }
}
