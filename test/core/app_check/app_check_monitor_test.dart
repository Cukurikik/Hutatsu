// ignore_for_file: close_sinks -- baseline F1: sink closed by owner/dispose path analyzer cannot see
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_check/app_check_monitor.dart';

class FakeAppCheckBackend implements AppCheckBackend {
  final List<String> calls = [];
  final StreamController<bool> tokens = StreamController<bool>.broadcast();
  Completer<void>? activateGate;
  Completer<void>? autoRefreshOffGate;
  bool failActivate = false;
  bool failFetch = false;
  bool failTokenCancel = false;
  int failAutoRefreshOffTimes = 0;
  bool tokenPresent = true;
  int activeTokenSubscriptions = 0;

  @override
  Future<void> activate(AppCheckProviderKind kind) async {
    calls.add('activate:${kind.name}');
    await activateGate?.future;
    if (failActivate) throw StateError('activate failed');
  }

  @override
  Future<bool> fetchTokenPresent() async {
    calls.add('fetchToken');
    if (failFetch) throw StateError('fetch failed');
    return tokenPresent;
  }

  @override
  Future<void> setAutoRefresh(bool enabled) async {
    calls.add('autoRefresh:$enabled');
    if (!enabled) {
      await autoRefreshOffGate?.future;
      if (failAutoRefreshOffTimes > 0) {
        failAutoRefreshOffTimes--;
        throw StateError('auto-refresh off failed');
      }
    }
  }

  @override
  Stream<bool> get tokenPresence => _GuardedStream(
    tokens.stream,
    () => failTokenCancel,
    () => activeTokenSubscriptions++,
    () => activeTokenSubscriptions--,
  );
}

/// Stream whose subscription cancel throws while [failCancel] holds,
/// to prove a failing cancel cannot skip the rest of a suspend.
class _GuardedStream extends Stream<bool> {
  _GuardedStream(
    this._inner,
    this._failCancel,
    this._onListen,
    this._onCancel,
  );

  final Stream<bool> _inner;
  final bool Function() _failCancel;
  final void Function() _onListen;
  final void Function() _onCancel;

  @override
  StreamSubscription<bool> listen(
    void Function(bool event)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) {
    _onListen();
    return _GuardedSubscription(
      _inner.listen(
        onData,
        onError: onError,
        onDone: onDone,
        cancelOnError: cancelOnError,
      ),
      _failCancel,
      _onCancel,
    );
  }
}

class _GuardedSubscription implements StreamSubscription<bool> {
  _GuardedSubscription(this._inner, this._failCancel, this._onCancel);

  final StreamSubscription<bool> _inner;
  final bool Function() _failCancel;
  final void Function() _onCancel;

  @override
  Future<void> cancel() async {
    if (_failCancel()) throw StateError('token cancel failed');
    await _inner.cancel();
    _onCancel();
  }

  @override
  void onData(void Function(bool data)? handleData) =>
      _inner.onData(handleData);

  @override
  void onError(Function? handleError) => _inner.onError(handleError);

  @override
  void onDone(void Function()? handleDone) => _inner.onDone(handleDone);

  @override
  void pause([Future<void>? resumeSignal]) => _inner.pause(resumeSignal);

  @override
  void resume() => _inner.resume();

  @override
  bool get isPaused => _inner.isPaused;

  @override
  Future<E> asFuture<E>([E? futureValue]) => _inner.asFuture<E>(futureValue);
}

AppCheckGate gate({
  bool firebaseReady = true,
  bool identityLoaded = true,
  bool signedIn = true,
  bool isKids = false,
  bool incognito = false,
}) => AppCheckGate(
  firebaseReady: firebaseReady,
  identityLoaded: identityLoaded,
  signedIn: signedIn,
  isKids: isKids,
  incognito: incognito,
);

void main() {
  late FakeAppCheckBackend backend;

  setUp(() {
    backend = FakeAppCheckBackend();
    AppCheckMonitor.configureForTest(backend);
  });

  tearDown(() async {
    AppCheckMonitor.resetForTest();
    await backend.tokens.close();
  });

  test('gate truth table: only loaded signed-in adult may activate', () {
    expect(gate().reason, AppCheckGateReason.allowed);
    expect(gate().mayActivate, isTrue);
    expect(
      gate(firebaseReady: false).reason,
      AppCheckGateReason.firebaseUnavailable,
    );
    expect(
      gate(identityLoaded: false).reason,
      AppCheckGateReason.identityUnknown,
    );
    expect(gate(signedIn: false).reason, AppCheckGateReason.guest);
    expect(gate(isKids: true).reason, AppCheckGateReason.kids);
    expect(gate(incognito: true).reason, AppCheckGateReason.incognito);
    for (final closed in [
      gate(firebaseReady: false),
      gate(identityLoaded: false),
      gate(signedIn: false),
      gate(isKids: true),
      gate(incognito: true),
      const AppCheckGate.closed(),
    ]) {
      expect(closed.mayActivate, isFalse, reason: '${closed.reason}');
    }
  });

  test('provider selection: debug only in debug, tvOS/web honest', () {
    AppCheckProviderKind pick({
      bool isWeb = false,
      bool isAndroid = false,
      bool isIOS = false,
      bool isTvOS = false,
      bool debugMode = false,
      bool hasWebSiteKey = false,
    }) => selectAppCheckProvider(
      isWeb: isWeb,
      isAndroid: isAndroid,
      isIOS: isIOS,
      isTvOS: isTvOS,
      debugMode: debugMode,
      hasWebSiteKey: hasWebSiteKey,
    );

    expect(pick(isAndroid: true), AppCheckProviderKind.playIntegrity);
    expect(
      pick(isAndroid: true, debugMode: true),
      AppCheckProviderKind.androidDebug,
    );
    expect(
      pick(isIOS: true),
      AppCheckProviderKind.appAttestWithDeviceCheckFallback,
    );
    expect(pick(isIOS: true, debugMode: true), AppCheckProviderKind.appleDebug);
    // tvOS reports as iOS in Dart; it must still degrade honestly.
    expect(pick(isIOS: true, isTvOS: true), AppCheckProviderKind.unsupported);
    expect(
      pick(isIOS: true, isTvOS: true, debugMode: true),
      AppCheckProviderKind.unsupported,
    );
    // Web without a Console site key never invents one.
    expect(pick(isWeb: true), AppCheckProviderKind.unsupported);
    expect(
      pick(isWeb: true, hasWebSiteKey: true),
      AppCheckProviderKind.webRecaptcha,
    );
    expect(pick(), AppCheckProviderKind.unsupported);
  });

  test('closed gates never touch the SDK', () async {
    for (final closed in [
      gate(firebaseReady: false),
      gate(identityLoaded: false),
      gate(signedIn: false),
      gate(isKids: true),
      gate(incognito: true),
    ]) {
      await AppCheckMonitor.sync(closed);
      expect(AppCheckMonitor.status, AppCheckStatus.gateClosed);
      expect(AppCheckMonitor.isMonitoring, isFalse);
    }
    expect(backend.calls, isEmpty);
  });

  test('open gate activates monitor mode once and reports active', () async {
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);
    expect(AppCheckMonitor.isMonitoring, isTrue);
    expect(backend.calls, [
      'activate:playIntegrity',
      'autoRefresh:true',
      'fetchToken',
    ]);

    // Re-syncing the same open gate does not re-activate or re-fetch.
    await AppCheckMonitor.sync(gate());
    expect(backend.calls, hasLength(3));
  });

  test('no token is honest activeNoToken, still fail-open', () async {
    backend.tokenPresent = false;
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.activeNoToken);
    expect(AppCheckMonitor.isMonitoring, isTrue);

    // A later token arrival updates status without any feature gate.
    backend.tokens.add(true);
    await pumpEventQueue();
    expect(AppCheckMonitor.status, AppCheckStatus.active);
    backend.tokens.add(false);
    await pumpEventQueue();
    expect(AppCheckMonitor.status, AppCheckStatus.activeNoToken);
  });

  test('token fetch failure is fail-open activeNoToken', () async {
    backend.failFetch = true;
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.activeNoToken);
  });

  test('activation failure is fail-open and retries on reopen only',
      () async {
    backend.failActivate = true;
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.failed);
    expect(AppCheckMonitor.isMonitoring, isFalse);

    // Staying open does not spam the SDK.
    await AppCheckMonitor.sync(gate());
    expect(backend.calls.where((c) => c.startsWith('activate')), hasLength(1));

    // Closed -> open retries; now it succeeds.
    await AppCheckMonitor.sync(gate(isKids: true));
    backend.failActivate = false;
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);
    expect(backend.calls.where((c) => c.startsWith('activate')), hasLength(2));
  });

  test('gate closing after activation suspends token requests', () async {
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);

    await AppCheckMonitor.sync(gate(isKids: true));
    expect(AppCheckMonitor.status, AppCheckStatus.suspended);
    expect(AppCheckMonitor.isMonitoring, isFalse);
    expect(backend.calls.last, 'autoRefresh:false');

    // Token events while suspended are ignored (subscription gone).
    backend.tokens.add(true);
    await pumpEventQueue();
    expect(AppCheckMonitor.status, AppCheckStatus.suspended);

    // Reopening resumes without re-activating the SDK.
    final before = backend.calls.length;
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);
    expect(
      backend.calls.sublist(before),
      ['autoRefresh:true', 'fetchToken'],
    );
  });

  test('incognito and sign-out also suspend after activation', () async {
    await AppCheckMonitor.sync(gate());
    await AppCheckMonitor.sync(gate(incognito: true));
    expect(AppCheckMonitor.status, AppCheckStatus.suspended);
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);
    await AppCheckMonitor.sync(gate(signedIn: false));
    expect(AppCheckMonitor.status, AppCheckStatus.suspended);
  });

  test('gate closing mid-activation suspends instead of going active',
      () async {
    backend.activateGate = Completer<void>();
    final activating = AppCheckMonitor.sync(gate());
    await pumpEventQueue();
    expect(AppCheckMonitor.status, AppCheckStatus.activating);

    final closing = AppCheckMonitor.sync(gate(isKids: true));
    backend.activateGate!.complete();
    await Future.wait([activating, closing]);

    expect(AppCheckMonitor.status, AppCheckStatus.suspended);
    expect(backend.calls, contains('autoRefresh:false'));
    expect(backend.calls, isNot(contains('fetchToken')));
  });

  test('unsupported platform never calls the SDK', () async {
    AppCheckMonitor.configureForTest(
      backend,
      providerKind: AppCheckProviderKind.unsupported,
    );
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.unsupported);
    expect(AppCheckMonitor.isMonitoring, isFalse);
    expect(backend.calls, isEmpty);
  });

  test('late Firebase readiness activates an already-open gate', () async {
    await AppCheckMonitor.sync(gate(firebaseReady: false));
    expect(AppCheckMonitor.status, AppCheckStatus.gateClosed);
    expect(backend.calls, isEmpty);

    await AppCheckMonitor.markFirebaseReady();
    expect(AppCheckMonitor.status, AppCheckStatus.active);
    expect(backend.calls.first, 'activate:playIntegrity');

    await AppCheckMonitor.markFirebaseUnavailable();
    expect(AppCheckMonitor.status, AppCheckStatus.suspended);
  });

  test('rapid close -> open cannot be overtaken by a stale suspend',
      () async {
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);

    // The suspend's auto-refresh-off hangs; the reopen is issued
    // before it lands. Serialization must apply close then open in
    // call order, ending active with auto-refresh back on.
    backend.autoRefreshOffGate = Completer<void>();
    final closing = AppCheckMonitor.sync(gate(isKids: true));
    // Closing flips isMonitoring synchronously, queue or not.
    expect(AppCheckMonitor.isMonitoring, isFalse);
    final reopening = AppCheckMonitor.sync(gate());
    await pumpEventQueue();
    backend.autoRefreshOffGate!.complete();
    await Future.wait([closing, reopening]);

    expect(AppCheckMonitor.status, AppCheckStatus.active);
    expect(AppCheckMonitor.isMonitoring, isTrue);
    final offAt = backend.calls.indexOf('autoRefresh:false');
    final onAt = backend.calls.lastIndexOf('autoRefresh:true');
    expect(offAt, greaterThanOrEqualTo(0));
    expect(onAt, greaterThan(offAt));
    expect(backend.calls.last, 'fetchToken');
  });

  test('failed suspend is honest suspendFailed and retries on next sync',
      () async {
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);

    backend.failAutoRefreshOffTimes = 1;
    // Never throws, and never claims suspended while auto-refresh
    // may still be on.
    await AppCheckMonitor.sync(gate(isKids: true));
    expect(AppCheckMonitor.status, AppCheckStatus.suspendFailed);
    expect(AppCheckMonitor.isMonitoring, isFalse);

    // Re-syncing the identical closed gate retries the suspend.
    await AppCheckMonitor.sync(gate(isKids: true));
    expect(AppCheckMonitor.status, AppCheckStatus.suspended);
    expect(
      backend.calls.where((c) => c == 'autoRefresh:false'),
      hasLength(2),
    );

    // And the gate can still reopen afterwards.
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);
  });

  test('reopening directly after a failed suspend clears the retry flag',
      () async {
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);

    backend.failAutoRefreshOffTimes = 1;
    await AppCheckMonitor.sync(gate(isKids: true));
    expect(AppCheckMonitor.status, AppCheckStatus.suspendFailed);

    // Reopen directly, without retrying the suspend first. The
    // resume supersedes the failed suspend, so its retry flag
    // must not survive into the open gate.
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);
    expect(AppCheckMonitor.isMonitoring, isTrue);

    // An identical re-sync is deduped: no SDK calls, and it must
    // not bump the generation past the resumed token listener.
    final callsAfterResume = backend.calls.length;
    await AppCheckMonitor.sync(gate());
    expect(backend.calls, hasLength(callsAfterResume));
    expect(AppCheckMonitor.status, AppCheckStatus.active);

    // The listener is still current: token loss updates status
    // instead of being dropped as stale (frozen status).
    backend.tokens.add(false);
    await pumpEventQueue();
    expect(AppCheckMonitor.status, AppCheckStatus.activeNoToken);
    backend.tokens.add(true);
    await pumpEventQueue();
    expect(AppCheckMonitor.status, AppCheckStatus.active);
  });

  test('identical sync during reopen does not stale the token listener',
      () async {
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);

    backend.failAutoRefreshOffTimes = 1;
    await AppCheckMonitor.sync(gate(isKids: true));
    expect(AppCheckMonitor.status, AppCheckStatus.suspendFailed);

    // Reopen and immediately re-sync the identical open gate
    // before the resume lands. The second sync bumps the
    // generation; the listener must still end up current.
    final reopening = AppCheckMonitor.sync(gate());
    final identical = AppCheckMonitor.sync(gate());
    await Future.wait([reopening, identical]);
    expect(AppCheckMonitor.status, AppCheckStatus.active);

    backend.tokens.add(false);
    await pumpEventQueue();
    expect(AppCheckMonitor.status, AppCheckStatus.activeNoToken);
  });

  test('throwing token cancel does not skip auto-refresh off', () async {
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);

    backend.failTokenCancel = true;
    await AppCheckMonitor.sync(gate(isKids: true));
    expect(AppCheckMonitor.status, AppCheckStatus.suspended);
    expect(backend.calls.last, 'autoRefresh:false');

    // Reopening resubscribes cleanly; token events flow again.
    backend.failTokenCancel = false;
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);
    backend.tokens.add(false);
    await pumpEventQueue();
    expect(AppCheckMonitor.status, AppCheckStatus.activeNoToken);
  });

  test('failed stale cancel is retained and retried, not leaked', () async {
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);
    expect(backend.activeTokenSubscriptions, 1);

    // Suspend: cancel throws, subscription is kept, auto-refresh
    // still turns off.
    backend.failTokenCancel = true;
    await AppCheckMonitor.sync(gate(isKids: true));
    expect(AppCheckMonitor.status, AppCheckStatus.suspended);
    expect(backend.activeTokenSubscriptions, 1);

    // Reopen while cancel still throws: the stale subscription
    // is orphaned (retained for retry), a fresh one listens, and
    // token events flow through the fresh one only.
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);
    expect(backend.activeTokenSubscriptions, 2);
    backend.tokens.add(false);
    await pumpEventQueue();
    expect(AppCheckMonitor.status, AppCheckStatus.activeNoToken);

    // Close again once cancel works: both the current and the
    // orphaned subscription are cancelled, nothing leaks.
    backend.failTokenCancel = false;
    await AppCheckMonitor.sync(gate(isKids: true));
    expect(AppCheckMonitor.status, AppCheckStatus.suspended);
    expect(backend.activeTokenSubscriptions, 0);
    backend.tokens.add(true);
    await pumpEventQueue();
    expect(AppCheckMonitor.status, AppCheckStatus.suspended);
  });

  test('activation failing after gate closed ends gateClosed, not failed',
      () async {
    backend.failActivate = true;
    backend.activateGate = Completer<void>();
    final activating = AppCheckMonitor.sync(gate());
    await pumpEventQueue();
    expect(AppCheckMonitor.status, AppCheckStatus.activating);

    final closing = AppCheckMonitor.sync(gate(isKids: true));
    backend.activateGate!.complete();
    await Future.wait([activating, closing]);

    // No failure badge in the Kids session, and reopening retries.
    expect(AppCheckMonitor.status, AppCheckStatus.gateClosed);
    backend.failActivate = false;
    backend.activateGate = null;
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.active);
  });

  test('unsupported re-syncs are deduped (no repeated status/log)',
      () async {
    AppCheckMonitor.configureForTest(
      backend,
      providerKind: AppCheckProviderKind.unsupported,
    );
    var notifications = 0;
    void listener() => notifications++;
    AppCheckMonitor.statusNotifier.addListener(listener);
    addTearDown(
      () => AppCheckMonitor.statusNotifier.removeListener(listener),
    );

    await AppCheckMonitor.sync(gate());
    await AppCheckMonitor.sync(gate());
    await AppCheckMonitor.sync(gate());
    expect(AppCheckMonitor.status, AppCheckStatus.unsupported);
    expect(backend.calls, isEmpty);
    // One transition into unsupported; identical re-syncs are no-ops.
    expect(notifications, 1);
  });

  test('monitor exposes no token and gates no feature (structural)', () {
    final source = File(
      'lib/core/app_check/app_check_monitor.dart',
    ).readAsStringSync();
    // The only token-shaped SDK calls stay inside the backend, and
    // only presence crosses the seam.
    expect(source, contains('fetchTokenPresent'));
    expect(source, isNot(contains('getLimitedUseToken')));
    expect(source, isNot(contains('Future<String')));
    expect(source, isNot(contains('Stream<String')));
    // Debug providers are selected only via the debugMode branch.
    expect(source, contains('debugMode: kDebugMode'));
    // No user data is handed to the SDK.
    for (final banned in [
      'profileId',
      'accountId',
      'userId',
      'setUserId',
      'logEvent',
    ]) {
      expect(source, isNot(contains(banned)), reason: banned);
    }
  });
}
