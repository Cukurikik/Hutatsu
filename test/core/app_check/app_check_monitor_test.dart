import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/app_check/app_check_monitor.dart';

class FakeAppCheckBackend implements AppCheckBackend {
  final List<String> calls = [];
  final StreamController<bool> tokens = StreamController<bool>.broadcast();
  Completer<void>? activateGate;
  bool failActivate = false;
  bool failFetch = false;
  bool tokenPresent = true;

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
  }

  @override
  Stream<bool> get tokenPresence => tokens.stream;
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
