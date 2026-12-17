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
  static bool _wasOpen = false;
  static Future<void>? _inFlight;
  static StreamSubscription<bool>? _tokenSub;

  static final ValueNotifier<AppCheckStatus> statusNotifier =
      ValueNotifier<AppCheckStatus>(AppCheckStatus.idle);

  static AppCheckStatus get status => _status;
  static AppCheckGate get gate => _gate;

  /// True while monitor attestation is running for an open gate.
  /// Informational only — features must not gate on this.
  static bool get isMonitoring =>
      _status == AppCheckStatus.active ||
      _status == AppCheckStatus.activeNoToken;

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

  /// Apply a new gate snapshot. Never throws: attestation failure is
  /// reported in [status]/log and the app carries on (fail-open).
  static Future<void> sync(AppCheckGate next) {
    _gate = next;
    final operation = _sync(next);
    _inFlight = operation;
    return operation;
  }

  static Future<void> _sync(AppCheckGate next) async {
    if (!next.mayActivate) {
      if (_wasOpen) {
        // A closed -> open transition is what retries a failed
        // activation; staying open does not spam the SDK.
        _activationFailed = false;
      }
      _wasOpen = false;
      if (_activated) {
        await _suspend();
      } else if (_status != AppCheckStatus.activating) {
        _setStatus(AppCheckStatus.gateClosed);
      }
      return;
    }
    final reopened = !_wasOpen;
    _wasOpen = true;
    if (_providerKind == AppCheckProviderKind.unsupported) {
      _setStatus(AppCheckStatus.unsupported);
      _info('monitor unsupported on this platform; staying off');
      return;
    }
    if (_activated) {
      if (reopened || _status == AppCheckStatus.suspended) {
        await _resume();
      }
      return;
    }
    if (_activationFailed && !reopened) return;
    if (_activating) return;
    await _activate();
  }

  static Future<void> _activate() async {
    _activating = true;
    _setStatus(AppCheckStatus.activating);
    final kind = _providerKind;
    try {
      await _backend.activate(kind);
    } catch (e, st) {
      _activating = false;
      _activationFailed = true;
      _setStatus(AppCheckStatus.failed);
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
    await _resume();
  }

  /// Gate open and SDK activated: auto-refresh on, listen for token
  /// presence, and fetch once so status reflects reality.
  static Future<void> _resume() async {
    try {
      await _backend.setAutoRefresh(true);
    } catch (e, st) {
      _failure(e, st, 'auto-refresh on');
    }
    _tokenSub ??= _backend.tokenPresence.listen(
      (present) {
        if (!_gate.mayActivate || !_activated) return;
        _setStatus(
          present ? AppCheckStatus.active : AppCheckStatus.activeNoToken,
        );
      },
      onError: (Object e, StackTrace st) {
        _failure(e, st, 'token stream');
      },
    );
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

  /// Gate closed after activation: the SDK stays loaded (it cannot
  /// be deactivated), but Hutatsu requests no tokens and disables
  /// auto-refresh until the gate opens again or the app restarts.
  static Future<void> _suspend() async {
    await _tokenSub?.cancel();
    _tokenSub = null;
    try {
      await _backend.setAutoRefresh(false);
    } catch (e, st) {
      _failure(e, st, 'auto-refresh off');
    }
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
    if (_gate.firebaseReady) return _inFlight ?? Future<void>.value();
    return sync(_gate.copyWith(firebaseReady: true));
  }

  static Future<void> markFirebaseUnavailable() {
    if (!_gate.firebaseReady) return _inFlight ?? Future<void>.value();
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
    _wasOpen = false;
    _inFlight = null;
    unawaited(_tokenSub?.cancel());
    _tokenSub = null;
    _setStatus(AppCheckStatus.idle);
  }

  @visibleForTesting
  static void resetForTest() {
    configureForTest(FirebaseAppCheckBackend());
    _providerOverride = null;
  }
}
