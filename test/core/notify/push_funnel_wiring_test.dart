// ignore_for_file: close_sinks -- baseline F1: sink closed by owner/dispose path analyzer cannot see
// BE7 wiring: PushService drains background receipt markers
// only under a proven-open gate, discards them silently under
// a definitively closed gate, keeps them while identity is
// loading, and records closed-enum funnel stages for
// foreground/opened deliveries.
import 'dart:async';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/analytics/push_funnel_types.dart';
import 'package:hutatsu/core/notify/push_background_inbox.dart';
import 'package:hutatsu/core/notify/push_service.dart';

class _FakeBackend implements PushBackend {
  final messageController = StreamController<RemoteMessage>.broadcast();
  final openedController = StreamController<RemoteMessage>.broadcast();

  @override
  Future<bool> requestPermission() async => true;
  @override
  Future<bool> hasPermission() async => true;
  @override
  Future<void> setAutoInitEnabled(bool enabled) async {}
  @override
  Future<void> setForegroundPresentation(bool enabled) async {}
  @override
  Future<void> subscribeToTopic(String topic) async {}
  @override
  Future<void> unsubscribeFromTopic(String topic) async {}
  @override
  Future<void> deleteToken() async {}
  @override
  void registerBackgroundHandler() {}
  @override
  Stream<RemoteMessage> get onMessage => messageController.stream;
  @override
  Stream<RemoteMessage> get onMessageOpenedApp => openedController.stream;
  @override
  Future<RemoteMessage?> getInitialMessage() async => null;
}

PushGate _gate({
  bool identityLoaded = true,
  bool signedInHealthy = true,
  bool optedOut = false,
}) => PushGate(
  supported: true,
  firebaseReady: true,
  identityLoaded: identityLoaded,
  signedInHealthy: signedInHealthy,
  isKids: false,
  incognito: false,
  optedOut: optedOut,
);

RemoteMessage _message({bool valid = true}) => RemoteMessage(
  messageId: 'msg-1',
  data: const {'route': '/history'},
  notification: valid
      ? const RemoteNotification(title: 'News', body: 'Body')
      : null,
);

Future<void> _settle() async {
  for (var i = 0; i < 30; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  late Directory dir;
  late PushBackgroundInbox inbox;
  late _FakeBackend backend;
  late List<PushFunnelEvent> funnel;
  var gate = _gate();

  PushService service() => PushService(
    gate: () => gate,
    backend: backend,
    recorder: (m, _) {},
    foregroundShower: (m, _) {},
    routeOpener: (_) {},
    backgroundInboxResolver: () async => inbox,
    pushFunnelRecorder: funnel.add,
  );

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('push_wiring_test');
    inbox = PushBackgroundInbox(Directory('${dir.path}/inbox'));
    backend = _FakeBackend();
    funnel = [];
    gate = _gate();
  });
  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('gate-open sync drains markers as one bucketed event',
      () async {
    await inbox.mark('aaa111');
    await inbox.mark('bbb222');
    await inbox.mark('ccc333');
    final s = service();
    await s.sync();
    await _settle();
    expect(s.status.value, PushStatus.active);
    expect(funnel.length, 1);
    expect(funnel.single.stage, PushFunnelStage.background);
    expect(funnel.single.outcome, PushFunnelOutcome.received);
    expect(funnel.single.countBucket, PushFunnelCountBucket.few);
    expect(await inbox.drain(), 0);
  });

  test('definitively closed gate discards markers silently',
      () async {
    await inbox.mark('aaa111');
    gate = _gate(optedOut: true);
    final s = service();
    await s.sync();
    await _settle();
    expect(funnel, isEmpty);
    expect(await inbox.drain(), 0);
  });

  test('identity still loading keeps markers for later proof',
      () async {
    await inbox.mark('aaa111');
    gate = _gate(identityLoaded: false, signedInHealthy: false);
    final s = service();
    await s.sync();
    await _settle();
    expect(funnel, isEmpty);
    expect(await inbox.drain(), 1);
  });

  test('foreground valid and invalid record funnel stages',
      () async {
    final s = service();
    await s.sync();
    await _settle();
    backend.messageController.add(_message());
    await _settle();
    backend.messageController.add(_message(valid: false));
    await _settle();
    expect(funnel.map((e) => e.breadcrumb), [
      'push_funnel=foreground:recorded:route:noimage',
      'push_funnel=foreground:invalid:noroute:noimage',
    ]);
  });

  test('opened tap records funnel stage', () async {
    final s = service();
    await s.sync();
    await _settle();
    backend.openedController.add(_message());
    await _settle();
    expect(funnel.map((e) => e.breadcrumb), [
      'push_funnel=opened:recorded:route:noimage',
    ]);
  });

  test('closed gate foreground delivery records nothing', () async {
    final s = service();
    await s.sync();
    await _settle();
    gate = _gate(optedOut: true);
    backend.messageController.add(_message());
    await _settle();
    expect(funnel, isEmpty);
  });
}
