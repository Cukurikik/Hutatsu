// BE7 push funnel: closed-enum custom event behind both
// Firebase gates. Guest/unknown/incognito/either opt-out must
// emit zero events; parameters carry enum names only, never
// payload data.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/analytics/analytics.dart';
import 'package:hutatsu/core/analytics/detail_funnel.dart';
import 'package:hutatsu/core/analytics/push_funnel.dart';

class _FakeBackend implements AnalyticsBackend {
  @override
  Future<void> logEvent(String name, Map<String, Object> parameters) async {}
  final List<String> calls = [];
  Completer<void>? funnelGate;

  @override
  Future<void> setConsent({required bool analytics}) async =>
      calls.add('consent:$analytics');
  @override
  Future<void> setCollectionEnabled(bool enabled) async =>
      calls.add('collection:$enabled');
  @override
  Future<void> clearUserId() async => calls.add('clearUserId');
  @override
  Future<void> resetData() async => calls.add('reset');
  @override
  Future<void> logScreenView(String screenName) async =>
      calls.add('screen:$screenName');
  @override
  Future<void> logDetailFunnel(DetailFunnelEvent event) async =>
      calls.add('detail:${event.breadcrumb}');
  @override
  Future<void> logPushFunnel(PushFunnelEvent event) async {
    final gate = funnelGate;
    if (gate != null) await gate.future;
    calls.add('push:${event.breadcrumb}');
  }

  List<String> get pushCalls =>
      calls.where((c) => c.startsWith('push:')).toList();
}

AnalyticsGate _gate({
  bool identityLoaded = true,
  bool signedIn = true,
  bool incognito = false,
  bool optedOut = false,
}) => AnalyticsGate(
  firebaseReady: true,
  identityLoaded: identityLoaded,
  signedIn: signedIn,
  isKids: false,
  incognito: incognito,
  optedOut: optedOut,
  identityKey: signedIn ? 'account-a:adult' : null,
);

const _event = PushFunnelEvent(
  stage: PushFunnelStage.foreground,
  outcome: PushFunnelOutcome.recorded,
  hasRoute: true,
);

Future<void> _settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late _FakeBackend backend;

  setUp(() {
    backend = _FakeBackend();
    Analytics.configureForTest(backend);
    DetailFunnel.resetForTest();
    DetailFunnel.crashOptedOutReader = () => false;
  });
  tearDown(() {
    Analytics.resetForTest();
    DetailFunnel.resetForTest();
  });

  test('parameters are closed-enum only', () {
    expect(PushFunnelEvent.eventName, 'push_funnel');
    expect(_event.parameters, {
      'stage': 'foreground',
      'outcome': 'recorded',
      'route_present': 'yes',
      'image_present': 'no',
    });
    const bg = PushFunnelEvent(
      stage: PushFunnelStage.background,
      outcome: PushFunnelOutcome.received,
      countBucket: PushFunnelCountBucket.few,
    );
    expect(bg.parameters['count_bucket'], 'few');
    expect(PushFunnelCountBucket.fromCount(1), PushFunnelCountBucket.one);
    expect(PushFunnelCountBucket.fromCount(5), PushFunnelCountBucket.few);
    expect(PushFunnelCountBucket.fromCount(6), PushFunnelCountBucket.many);
  });

  test('open gate records exactly one event', () async {
    await Analytics.sync(_gate());
    PushFunnel.record(_event);
    await _settle();
    expect(backend.pushCalls, ['push:push_funnel=foreground:recorded:route:noimage']);
  });

  test('guest, unknown, incognito and opt-out emit zero', () async {
    for (final gate in [
      _gate(signedIn: false),
      _gate(identityLoaded: false),
      _gate(incognito: true),
      _gate(optedOut: true),
    ]) {
      await Analytics.sync(gate);
      PushFunnel.record(_event);
    }
    await _settle();
    expect(backend.pushCalls, isEmpty);
  });

  test('crashlytics opt-out emits zero even with analytics open',
      () async {
    await Analytics.sync(_gate());
    DetailFunnel.crashOptedOutReader = () => true;
    PushFunnel.record(_event);
    await _settle();
    expect(backend.pushCalls, isEmpty);
  });

  test('unwired crash reader stays closed (fail-closed)', () async {
    await Analytics.sync(_gate());
    DetailFunnel.resetForTest();
    PushFunnel.record(_event);
    await _settle();
    expect(backend.pushCalls, isEmpty);
  });

  test('queued event dropped when gate closes before it lands',
      () async {
    await Analytics.sync(_gate());
    backend.funnelGate = Completer<void>();
    PushFunnel.record(_event); // blocks inside backend
    PushFunnel.record(_event); // queued behind it
    await _settle();
    // Not awaited: the sync queues behind the blocked send,
    // but the generation bump (which drops the queued event)
    // happens synchronously.
    unawaited(Analytics.sync(_gate(optedOut: true)));
    backend.funnelGate!.complete();
    await _settle();
    // Only the one already inside the backend may land; the
    // queued one is dropped by the generation check, and the
    // close reset clears queued SDK data.
    expect(backend.pushCalls.length, 1);
  });

  test('crash opt-out flip invalidates queued push events', () async {
    await Analytics.sync(_gate());
    backend.funnelGate = Completer<void>();
    PushFunnel.record(_event);
    PushFunnel.record(_event);
    await _settle();
    DetailFunnel.crashOptOutChanged();
    backend.funnelGate!.complete();
    await _settle();
    expect(backend.pushCalls.length, 1);
  });
}
