// ignore_for_file: close_sinks -- baseline F1: sink closed by owner/dispose path analyzer cannot see
// Firebase F4: Cloud Messaging gate fail-closed, opt-out,
// protective unsubscribe/delete, payload handling.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/notify/push_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeBackend implements PushBackend {
  final List<String> calls = [];
  final StreamController<RemoteMessage> messageController =
      StreamController<RemoteMessage>.broadcast();
  final StreamController<RemoteMessage> openedController =
      StreamController<RemoteMessage>.broadcast();

  bool permissionGranted = true;
  bool hasPermissionGranted = true;
  Object? subscribeError;
  Completer<void>? subscribeGate;
  Completer<bool>? permissionGate;
  Completer<void>? autoInitGate;
  Completer<void>? foregroundGate;
  Completer<RemoteMessage?>? initialGate;
  int unsubscribeFailures = 0;
  int initialFailures = 0;
  RemoteMessage? initialMessage;

  int count(String call) => calls.where((c) => c == call).length;

  @override
  Future<bool> requestPermission() async {
    calls.add('requestPermission');
    if (permissionGate != null) return permissionGate!.future;
    return permissionGranted;
  }

  @override
  Future<bool> hasPermission() async {
    calls.add('hasPermission');
    return hasPermissionGranted;
  }

  @override
  Future<void> setAutoInitEnabled(bool enabled) async {
    calls.add('autoInit:$enabled');
    if (enabled && autoInitGate != null) await autoInitGate!.future;
  }

  @override
  Future<void> setForegroundPresentation(bool enabled) async {
    calls.add('foreground:$enabled');
    if (enabled && foregroundGate != null) {
      await foregroundGate!.future;
    }
  }

  @override
  Future<void> subscribeToTopic(String topic) async {
    calls.add('subscribe:$topic');
    if (subscribeGate != null) await subscribeGate!.future;
    if (subscribeError != null) throw subscribeError!;
  }

  @override
  Future<void> unsubscribeFromTopic(String topic) async {
    calls.add('unsubscribe:$topic');
    if (unsubscribeFailures > 0) {
      unsubscribeFailures--;
      throw StateError('unsubscribe failed');
    }
  }

  @override
  Future<void> deleteToken() async {
    calls.add('deleteToken');
  }

  @override
  void registerBackgroundHandler() {
    calls.add('registerBackgroundHandler');
  }

  @override
  Stream<RemoteMessage> get onMessage => messageController.stream;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp => openedController.stream;

  @override
  Future<RemoteMessage?> getInitialMessage() async {
    calls.add('getInitialMessage');
    if (initialGate != null) return initialGate!.future;
    if (initialFailures > 0) {
      initialFailures--;
      throw StateError('initial read failed');
    }
    final message = initialMessage;
    initialMessage = null;
    return message;
  }
}

/// A value only an old build could read (typeId 116), used to
/// make the privacy box unreadable exactly as on a real
/// corrupt device.
class _Legacy {}

class _LegacyAdapter extends TypeAdapter<_Legacy> {
  @override
  final EntityNumericId typeId = EntityNumericId(116);
  @override
  _Legacy read(BinaryReader reader) => _Legacy();
  @override
  void write(BinaryWriter writer, _Legacy obj) {}
}

PushGate _gate({
  bool supported = true,
  bool firebaseReady = true,
  bool identityLoaded = true,
  bool signedInHealthy = true,
  bool isKids = false,
  bool incognito = false,
  bool optedOut = false,
}) => PushGate(
  supported: supported,
  firebaseReady: firebaseReady,
  identityLoaded: identityLoaded,
  signedInHealthy: signedInHealthy,
  isKids: isKids,
  incognito: incognito,
  optedOut: optedOut,
);

RemoteMessage _message({
  String messageId = 'msg-1',
  Map<String, dynamic> data = const {},
}) {
  return RemoteMessage(
    messageId: messageId,
    data: data,
    notification: const RemoteNotification(title: 'News', body: 'Body'),
  );
}

void main() {
  group('PushGate', () {
    test('opens only for loaded signed-in healthy non-Kids', () {
      expect(_gate().open, isTrue);
      expect(_gate(supported: false).open, isFalse);
      expect(_gate(firebaseReady: false).open, isFalse);
      expect(_gate(identityLoaded: false).open, isFalse);
      expect(_gate(signedInHealthy: false).open, isFalse);
      expect(_gate(isKids: true).open, isFalse);
      expect(_gate(incognito: true).open, isFalse);
      expect(_gate(optedOut: true).open, isFalse);
    });

    test('only a loaded adult signed-in profile can undo opt-out', () {
      expect(_gate(optedOut: true).canUndoOptOut, isTrue);
      expect(_gate(optedOut: true, isKids: true).canUndoOptOut, isFalse);
      expect(
        _gate(optedOut: true, signedInHealthy: false).canUndoOptOut,
        isFalse,
      );
      expect(
        _gate(optedOut: true, identityLoaded: false).canUndoOptOut,
        isFalse,
      );
      expect(_gate(optedOut: true, incognito: true).canUndoOptOut, isTrue);
    });
  });

  group('PushService gate-open', () {
    test('asks permission, subscribes to all, records initial tap',
        () async {
      final backend = _FakeBackend()
        ..initialMessage = _message(data: {'route': '/history'});
      final recorded = <ValidatedPushMessage>[];
      final opened = <String>[];
      final service = PushService(
        gate: _gate,
        backend: backend,
        recorder: (m, _) => recorded.add(m),
        foregroundShower: (_, _) {},
        routeOpener: opened.add,
      );
      await service.sync();
      expect(service.status.value, PushStatus.active);
      expect(service.subscribed, isTrue);
      expect(backend.calls, [
        'autoInit:true',
        'requestPermission',
        'registerBackgroundHandler',
        'foreground:true',
        'subscribe:all',
        'getInitialMessage',
      ]);
      expect(recorded.single.id, 'msg-1');
      expect(opened, ['/history']);

      // Idempotent: a second sync neither re-asks nor
      // re-subscribes nor re-registers the background handler.
      await service.sync();
      expect(backend.count('requestPermission'), 1);
      expect(backend.count('subscribe:all'), 1);
      expect(backend.count('registerBackgroundHandler'), 1);
    });

    test('foreground shows+records, opened records+opens route', () async {
      final backend = _FakeBackend();
      final recorded = <ValidatedPushMessage>[];
      final shown = <ValidatedPushMessage>[];
      final opened = <String>[];
      final service = PushService(
        gate: _gate,
        backend: backend,
        recorder: (m, _) => recorded.add(m),
        foregroundShower: (m, _) => shown.add(m),
        routeOpener: opened.add,
      );
      await service.sync();
      backend.messageController.add(
        _message(messageId: 'fg', data: {'route': '/search'}),
      );
      backend.openedController.add(
        _message(messageId: 'tap', data: {'route': '/downloads'}),
      );
      await Future<void>.delayed(Duration.zero);
      expect(shown.single.id, 'fg');
      expect(recorded.map((m) => m.id), ['fg', 'tap']);
      // Route is acted on only for the tap, not the foreground
      // arrival.
      expect(opened, ['/downloads']);
    });
  });

  group('PushService gate-closed', () {
    test('definitively closed states unsubscribe+delete, never ask/subscribe',
        () async {
      final closedGates = <String, PushGate>{
        'guest': _gate(signedInHealthy: false),
        'kids': _gate(isKids: true),
        'incognito': _gate(incognito: true),
        'optedOut': _gate(optedOut: true),
        // Device-wide facts are definitive even before identity
        // loads.
        'incognito-unknown': _gate(identityLoaded: false, incognito: true),
        'optedOut-unknown': _gate(identityLoaded: false, optedOut: true),
      };
      for (final entry in closedGates.entries) {
        final backend = _FakeBackend()
          ..initialMessage = _message(messageId: 'stale');
        final service = PushService(
          gate: () => entry.value,
          backend: backend,
          recorder: (_, _) => fail('closed gate must not record'),
          foregroundShower: (_, _) => fail('closed gate must not show'),
          routeOpener: (_) => fail('closed gate must not open'),
        );
        await service.sync();
        expect(service.status.value, PushStatus.closed, reason: entry.key);
        expect(backend.count('requestPermission'), 0, reason: entry.key);
        expect(backend.count('subscribe:all'), 0, reason: entry.key);
        expect(backend.calls, [
          'unsubscribe:all',
          'foreground:false',
          'autoInit:false',
          'deleteToken',
          // Tap-to-launch message consumed and dropped.
          'getInitialMessage',
        ], reason: entry.key);
        expect(backend.initialMessage, isNull, reason: entry.key);

        // Repeated closed syncs do not keep touching the SDK.
        await service.sync();
        expect(backend.calls, hasLength(5), reason: entry.key);
      }
    });

    test('Firebase-not-ready never touches the SDK', () async {
      for (final gate in [
        _gate(firebaseReady: false),
        _gate(supported: false, firebaseReady: false),
      ]) {
        final backend = _FakeBackend();
        final service = PushService(gate: () => gate, backend: backend);
        await service.sync();
        expect(backend.calls, isEmpty);
        expect(
          service.status.value,
          gate.supported ? PushStatus.closed : PushStatus.unsupported,
        );
      }
    });

    test(
      'unsupported with Firebase ready closes protectively once (L4)',
      () async {
        // tvOS: no push surface, but a config + registrant may
        // hold a leftover subscription/token. One definitive
        // protective close per unsupported stretch, never a
        // permission ask or a subscribe, and repeated syncs do
        // not keep touching the SDK.
        final backend = _FakeBackend()
          ..initialMessage = _message(messageId: 'stale');
        final service = PushService(
          gate: () => _gate(supported: false),
          backend: backend,
          recorder: (_, _) => fail('unsupported must not record'),
          foregroundShower: (_, _) => fail('unsupported must not show'),
          routeOpener: (_) => fail('unsupported must not open'),
        );
        await service.sync();
        expect(service.status.value, PushStatus.unsupported);
        expect(backend.calls, [
          'unsubscribe:all',
          'foreground:false',
          'autoInit:false',
          'deleteToken',
          'getInitialMessage',
        ]);
        expect(backend.initialMessage, isNull);
        await service.sync();
        expect(backend.calls, hasLength(5));
      },
    );

    test('unknown identity unsubscribes only, then adult subscribes',
        () async {
      var gate = _gate(identityLoaded: false);
      final backend = _FakeBackend()
        ..initialMessage = _message(messageId: 'tap-launch');
      final recorded = <ValidatedPushMessage>[];
      final service = PushService(
        gate: () => gate,
        backend: backend,
        recorder: (m, _) => recorded.add(m),
        foregroundShower: (_, _) {},
        routeOpener: (_) {},
      );
      await service.sync();
      expect(service.status.value, PushStatus.closed);
      expect(backend.calls, [
        'unsubscribe:all',
        'foreground:false',
        'autoInit:false',
      ]);
      // Token and tap-to-launch message survive the unknown
      // state; nothing recorded yet.
      expect(backend.initialMessage, isNotNull);
      expect(recorded, isEmpty);

      gate = _gate();
      await service.sync();
      expect(service.status.value, PushStatus.active);
      expect(recorded.single.id, 'tap-launch');
    });

    test('unknown resolving to Kids deletes token and drops initial',
        () async {
      var gate = _gate(identityLoaded: false);
      final backend = _FakeBackend()
        ..initialMessage = _message(messageId: 'tap-launch');
      final service = PushService(
        gate: () => gate,
        backend: backend,
        recorder: (_, _) => fail('Kids must not record'),
        foregroundShower: (_, _) => fail('Kids must not show'),
        routeOpener: (_) => fail('Kids must not open'),
      );
      await service.sync();
      gate = _gate(isKids: true);
      await service.sync();
      expect(backend.count('deleteToken'), 1);
      expect(backend.initialMessage, isNull);
      expect(service.status.value, PushStatus.closed);
    });

    test('open then Kids: unsubscribe+delete, handlers drop everything',
        () async {
      var gate = _gate();
      final backend = _FakeBackend();
      final recorded = <ValidatedPushMessage>[];
      final shown = <ValidatedPushMessage>[];
      final service = PushService(
        gate: () => gate,
        backend: backend,
        recorder: (m, _) => recorded.add(m),
        foregroundShower: (m, _) => shown.add(m),
        routeOpener: (_) => fail('closed gate must not open'),
      );
      await service.sync();
      expect(service.status.value, PushStatus.active);

      gate = _gate(isKids: true);
      // Even before the queued close runs, the live gate stops
      // recording/display.
      backend.messageController.add(_message(messageId: 'during-close'));
      await Future<void>.delayed(Duration.zero);
      expect(recorded, isEmpty);
      expect(shown, isEmpty);

      await service.sync();
      expect(service.status.value, PushStatus.closed);
      expect(service.subscribed, isFalse);
      expect(backend.count('unsubscribe:all'), 1);
      expect(backend.count('deleteToken'), 1);
      expect(backend.calls, contains('foreground:false'));
      expect(backend.calls, contains('autoInit:false'));

      backend.messageController.add(_message(messageId: 'after-close'));
      backend.openedController.add(_message(messageId: 'tap-after-close'));
      await Future<void>.delayed(Duration.zero);
      expect(recorded, isEmpty);
      expect(shown, isEmpty);
    });

    test('stale subscribe cannot outlive a Kids switch (race)', () async {
      var gate = _gate();
      final backend = _FakeBackend()..subscribeGate = Completer<void>();
      final service = PushService(
        gate: () => gate,
        backend: backend,
        recorder: (_, _) {},
        foregroundShower: (_, _) {},
        routeOpener: (_) {},
      );
      final opening = service.sync();
      // Let the open transition reach the gated subscribe.
      await Future<void>.delayed(Duration.zero);
      gate = _gate(isKids: true);
      final closing = service.sync();
      backend.subscribeGate!.complete();
      await Future.wait([opening, closing]);
      expect(service.status.value, PushStatus.closed);
      expect(service.subscribed, isFalse);
      final subscribeAt = backend.calls.indexOf('subscribe:all');
      final unsubscribeAt = backend.calls.indexOf('unsubscribe:all');
      expect(subscribeAt, isNonNegative);
      expect(unsubscribeAt, greaterThan(subscribeAt));
      expect(backend.count('deleteToken'), 1);
    });

    test('identity context change closes definitively then reopens',
        () async {
      final backend = _FakeBackend();
      final service = PushService(
        gate: _gate,
        backend: backend,
        recorder: (_, _) {},
        foregroundShower: (_, _) {},
        routeOpener: (_) {},
      );
      await service.sync();
      expect(backend.count('subscribe:all'), 1);
      await service.identityContextChanged();
      expect(service.status.value, PushStatus.active);
      expect(backend.count('unsubscribe:all'), 1);
      expect(backend.count('deleteToken'), 1);
      expect(backend.count('subscribe:all'), 2);
    });

    test('failed definitive close retries on its own', () async {
      final backend = _FakeBackend()..unsubscribeFailures = 1;
      final service = PushService(
        gate: () => _gate(isKids: true),
        backend: backend,
        closeRetryDelay: const Duration(milliseconds: 10),
      );
      await service.sync();
      expect(backend.count('unsubscribe:all'), 1);
      expect(backend.count('deleteToken'), 1);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      // The scheduled retry re-ran the whole protective close.
      expect(backend.count('unsubscribe:all'), 2);
      expect(backend.count('deleteToken'), 2);
    });

    test(
      'throwing gate closure closes fully protectively (M5)',
      () async {
        final backend = _FakeBackend()
          ..initialMessage = _message(messageId: 'stale');
        final service = PushService(
          gate: () => throw StateError('gate exploded'),
          backend: backend,
          supportedProbe: () => true,
          firebaseReadyProbe: () => true,
        );
        await service.sync();
        expect(service.status.value, PushStatus.closed);
        // The full definitive close, not unsubscribe-only:
        // foreground off, auto-init off, token deleted, and
        // the tap-to-launch message consumed and dropped.
        expect(backend.calls, [
          'unsubscribe:all',
          'foreground:false',
          'autoInit:false',
          'deleteToken',
          'getInitialMessage',
        ]);
        expect(backend.initialMessage, isNull);
        expect(service.lastError, isA<StateError>());
      },
    );

    test(
      'throwing gate with SDK unusable touches nothing (M5 guard)',
      () async {
        for (final probes in [
          (supported: true, ready: false),
          (supported: false, ready: false),
        ]) {
          final backend = _FakeBackend();
          final service = PushService(
            gate: () => throw StateError('gate exploded'),
            backend: backend,
            supportedProbe: () => probes.supported,
            firebaseReadyProbe: () => probes.ready,
          );
          await service.sync();
          expect(service.status.value, PushStatus.closed);
          expect(backend.calls, isEmpty, reason: '$probes');
        }
      },
    );
  });

  group('PushService permission + failure', () {
    test('denied: no subscribe, no re-prompt, resume re-checks', () async {
      final backend = _FakeBackend()
        ..permissionGranted = false
        ..hasPermissionGranted = false;
      final service = PushService(
        gate: _gate,
        backend: backend,
        recorder: (_, _) {},
        foregroundShower: (_, _) {},
        routeOpener: (_) {},
      );
      await service.sync();
      expect(service.status.value, PushStatus.permissionDenied);
      expect(backend.count('subscribe:all'), 0);
      // Leftover subscription from a previous session is
      // closed definitively.
      expect(backend.count('unsubscribe:all'), 1);
      expect(backend.count('deleteToken'), 1);

      await service.sync();
      expect(backend.count('requestPermission'), 1);
      expect(backend.count('hasPermission'), 0);

      // Resume while still denied: re-check only, no prompt.
      await service.resume();
      expect(backend.count('requestPermission'), 1);
      expect(backend.count('hasPermission'), 1);
      expect(service.status.value, PushStatus.permissionDenied);

      // Granted in system settings, then resume subscribes.
      backend.hasPermissionGranted = true;
      await service.resume();
      expect(service.status.value, PushStatus.active);
      expect(backend.count('subscribe:all'), 1);
      expect(backend.count('requestPermission'), 1);
    });

    test('permission revoked while subscribed closes on resume', () async {
      final backend = _FakeBackend();
      final service = PushService(
        gate: _gate,
        backend: backend,
        recorder: (_, _) {},
        foregroundShower: (_, _) {},
        routeOpener: (_) {},
      );
      await service.sync();
      expect(service.status.value, PushStatus.active);
      backend.hasPermissionGranted = false;
      await service.resume();
      expect(service.status.value, PushStatus.permissionDenied);
      expect(service.subscribed, isFalse);
      expect(backend.count('unsubscribe:all'), 1);
      expect(backend.count('deleteToken'), 1);
    });

    test('subscribe failure is recorded, backs off, resume retries',
        () async {
      var now = DateTime(2026, 12, 18, 12);
      final backend = _FakeBackend()
        ..subscribeError = StateError('APNs not configured');
      final service = PushService(
        gate: _gate,
        backend: backend,
        recorder: (_, _) {},
        foregroundShower: (_, _) {},
        routeOpener: (_) {},
        now: () => now,
      );
      await service.sync();
      expect(service.status.value, PushStatus.failed);
      expect(service.lastError, isA<StateError>());
      expect(backend.count('subscribe:all'), 1);
      // M6: the failed open closed protectively before claiming
      // failed/not-subscribed — unsubscribe, foreground off,
      // auto-init off — but kept the token and initial message
      // for the legitimate adult retry.
      expect(backend.calls.sublist(backend.calls.indexOf('subscribe:all')), [
        'subscribe:all',
        'unsubscribe:all',
        'foreground:false',
        'autoInit:false',
      ]);
      expect(backend.count('deleteToken'), 0);
      expect(backend.count('getInitialMessage'), 0);

      // Plain sync inside the backoff does not hammer the SDK.
      final callsBeforeBackoffSync = backend.calls.length;
      await service.sync();
      expect(backend.count('subscribe:all'), 1);
      expect(backend.calls, hasLength(callsBeforeBackoffSync));
      expect(service.status.value, PushStatus.failed);

      // After the backoff a plain sync retries.
      now = now.add(PushService.failureRetryInterval);
      backend.subscribeError = null;
      await service.sync();
      expect(service.status.value, PushStatus.active);
      expect(backend.count('subscribe:all'), 2);
      expect(service.lastError, isNull);
    });

    test('resume retries a failed start without waiting out backoff',
        () async {
      final backend = _FakeBackend()
        ..subscribeError = StateError('offline');
      final service = PushService(
        gate: _gate,
        backend: backend,
        recorder: (_, _) {},
        foregroundShower: (_, _) {},
        routeOpener: (_) {},
      );
      await service.sync();
      expect(service.status.value, PushStatus.failed);
      backend.subscribeError = null;
      await service.resume();
      expect(service.status.value, PushStatus.active);
    });
  });

  group('PushService review-fix regressions', () {
    test('unknown close failure retries on its own (M4)', () async {
      final backend = _FakeBackend()
        ..unsubscribeFailures = 1
        ..initialMessage = _message(messageId: 'tap-launch');
      final service = PushService(
        gate: () => _gate(identityLoaded: false),
        backend: backend,
        closeRetryDelay: const Duration(milliseconds: 10),
      );
      await service.sync();
      expect(service.status.value, PushStatus.closed);
      expect(backend.count('unsubscribe:all'), 1);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      // The bounded retry re-ran the unknown close — still
      // unsubscribe-only: token and initial message survive
      // until identity resolves.
      expect(backend.count('unsubscribe:all'), 2);
      expect(backend.count('deleteToken'), 0);
      expect(backend.initialMessage, isNotNull);
    });

    test('gate closing during record drops show and route (M3)',
        () async {
      var gate = _gate();
      final backend = _FakeBackend();
      final shown = <ValidatedPushMessage>[];
      final opened = <String>[];
      bool Function()? capturedMayHandle;
      var recordGate = Completer<void>();
      final recordStarted = Completer<void>();
      final service = PushService(
        gate: () => gate,
        backend: backend,
        recorder: (m, mayHandle) async {
          capturedMayHandle = mayHandle;
          if (!recordStarted.isCompleted) recordStarted.complete();
          await recordGate.future;
        },
        foregroundShower: (m, _) => shown.add(m),
        routeOpener: opened.add,
      );
      await service.sync();
      backend.messageController.add(_message(messageId: 'fg'));
      await recordStarted.future;
      // Kids switch lands while the record write is in flight.
      gate = _gate(isKids: true);
      expect(capturedMayHandle!(), isFalse);
      recordGate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(shown, isEmpty);

      // Same for a tap: record completes after the switch, the
      // route must not open under Kids.
      gate = _gate();
      await service.sync();
      expect(service.status.value, PushStatus.active);
      recordGate = Completer<void>();
      backend.openedController.add(
        _message(messageId: 'tap', data: {'route': '/history'}),
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));
      gate = _gate(isKids: true);
      recordGate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(opened, isEmpty);
    });

    test(
      'subscribe timeout fails protectively, late landing re-closes (M7)',
      () async {
        var gate = _gate();
        final backend = _FakeBackend()..subscribeGate = Completer<void>();
        final service = PushService(
          gate: () => gate,
          backend: backend,
          recorder: (_, _) {},
          foregroundShower: (_, _) {},
          routeOpener: (_) {},
          sdkStepTimeout: const Duration(milliseconds: 20),
          closeRetryDelay: const Duration(milliseconds: 10),
        );
        // The hung subscribe must not queue the close behind it
        // without limit: sync returns failed + protective.
        await service.sync();
        expect(service.status.value, PushStatus.failed);
        expect(service.subscribed, isFalse);
        expect(backend.count('unsubscribe:all'), 1);
        expect(backend.calls, contains('autoInit:false'));
        expect(backend.count('deleteToken'), 0);

        gate = _gate(isKids: true);
        await service.sync();
        expect(service.status.value, PushStatus.closed);
        expect(backend.count('deleteToken'), 1);
        final unsubscribesBeforeLate = backend.count('unsubscribe:all');

        // The subscribe finally lands under Kids: it is
        // re-closed definitively instead of resurrecting
        // delivery.
        backend.subscribeGate!.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(
          backend.count('unsubscribe:all'),
          greaterThan(unsubscribesBeforeLate),
        );
        expect(service.subscribed, isFalse);
        expect(service.status.value, PushStatus.closed);
      },
    );

    test('auto-init and foreground timeouts fail protectively (M7)',
        () async {
      for (final hang in ['autoInit', 'foreground']) {
        final backend = _FakeBackend();
        if (hang == 'autoInit') {
          backend.autoInitGate = Completer<void>();
        } else {
          backend.foregroundGate = Completer<void>();
        }
        final service = PushService(
          gate: _gate,
          backend: backend,
          recorder: (_, _) {},
          foregroundShower: (_, _) {},
          routeOpener: (_) {},
          sdkStepTimeout: const Duration(milliseconds: 20),
          closeRetryDelay: const Duration(milliseconds: 10),
        );
        await service.sync();
        expect(service.status.value, PushStatus.failed, reason: hang);
        expect(backend.count('subscribe:all'), 0, reason: hang);
        expect(backend.count('unsubscribe:all'), 1, reason: hang);
        expect(backend.calls, contains('foreground:false'), reason: hang);
        expect(backend.calls, contains('autoInit:false'), reason: hang);
        // Late landing while still failed: re-closed again.
        backend.autoInitGate?.complete();
        backend.foregroundGate?.complete();
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(backend.count('unsubscribe:all'), 2, reason: hang);
        expect(service.status.value, PushStatus.failed, reason: hang);
      }
    });

    test(
      'permission timeout does not cancel prompt, late grant opens (M7)',
      () async {
        final backend = _FakeBackend()
          ..permissionGate = Completer<bool>();
        final service = PushService(
          gate: _gate,
          backend: backend,
          recorder: (_, _) {},
          foregroundShower: (_, _) {},
          routeOpener: (_) {},
          permissionTimeout: const Duration(milliseconds: 20),
          closeRetryDelay: const Duration(milliseconds: 10),
        );
        await service.sync();
        // Wait bound hit: failed + protective, nothing
        // subscribed, and the (fake) prompt is still pending —
        // a Dart timeout cannot cancel the system prompt.
        expect(service.status.value, PushStatus.failed);
        expect(backend.count('subscribe:all'), 0);
        expect(backend.count('unsubscribe:all'), 1);

        // The human finally grants: the late answer re-syncs
        // past the failure backoff and subscribes.
        backend.permissionGate!.complete(true);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(service.status.value, PushStatus.active);
        expect(backend.count('subscribe:all'), 1);
      },
    );

    test('late permission grant under Kids closes, never subscribes (M7)',
        () async {
      var gate = _gate();
      final backend = _FakeBackend()..permissionGate = Completer<bool>();
      final service = PushService(
        gate: () => gate,
        backend: backend,
        recorder: (_, _) {},
        foregroundShower: (_, _) {},
        routeOpener: (_) {},
        permissionTimeout: const Duration(milliseconds: 20),
        closeRetryDelay: const Duration(milliseconds: 10),
      );
      await service.sync();
      expect(service.status.value, PushStatus.failed);
      gate = _gate(isKids: true);
      await service.sync();
      expect(service.status.value, PushStatus.closed);
      backend.permissionGate!.complete(true);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(backend.count('subscribe:all'), 0);
      expect(service.status.value, PushStatus.closed);
      expect(backend.count('deleteToken'), greaterThanOrEqualTo(1));
    });

    test('initial read timeout keeps active, late message records (M7)',
        () async {
      final backend = _FakeBackend()
        ..initialGate = Completer<RemoteMessage?>();
      final recorded = <ValidatedPushMessage>[];
      final service = PushService(
        gate: _gate,
        backend: backend,
        recorder: (m, _) => recorded.add(m),
        foregroundShower: (_, _) {},
        routeOpener: (_) {},
        sdkStepTimeout: const Duration(milliseconds: 20),
        closeRetryDelay: const Duration(milliseconds: 10),
      );
      await service.sync();
      expect(service.status.value, PushStatus.active);
      expect(recorded, isEmpty);
      backend.initialGate!.complete(_message(messageId: 'late-tap'));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(recorded.single.id, 'late-tap');
    });

    test(
      'stale initial across context change before Firebase ready (L1)',
      () async {
        var gate = _gate(firebaseReady: false);
        final backend = _FakeBackend()
          ..initialMessage = _message(messageId: 'previous-context');
        final recorded = <ValidatedPushMessage>[];
        final service = PushService(
          gate: () => gate,
          backend: backend,
          recorder: (m, _) => recorded.add(m),
          foregroundShower: (_, _) {},
          routeOpener: (_) => fail('stale tap must not open a route'),
        );
        await service.sync();
        await service.identityContextChanged();
        expect(backend.calls, isEmpty);
        // Firebase becomes ready under the new adult context:
        // the previous context's tap is consume-dropped before
        // the open, never recorded.
        gate = _gate();
        await service.sync();
        expect(service.status.value, PushStatus.active);
        expect(recorded, isEmpty);
        expect(backend.initialMessage, isNull);
        expect(backend.count('subscribe:all'), 1);
      },
    );

    test(
      'stale initial dropped when definitive close could not consume (L1)',
      () async {
        final backend = _FakeBackend()
          ..initialMessage = _message(messageId: 'previous-context')
          ..initialFailures = 1;
        final recorded = <ValidatedPushMessage>[];
        final service = PushService(
          gate: _gate,
          backend: backend,
          recorder: (m, _) => recorded.add(m),
          foregroundShower: (_, _) {},
          routeOpener: (_) => fail('stale tap must not open a route'),
          closeRetryDelay: const Duration(milliseconds: 10),
        );
        await service.identityContextChanged();
        await Future<void>.delayed(const Duration(milliseconds: 30));
        expect(service.status.value, PushStatus.active);
        expect(recorded, isEmpty);
        expect(backend.initialMessage, isNull);
        expect(backend.count('subscribe:all'), 1);
      },
    );
  });

  group('PushOptOut', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('push_optout_test');
      Hive.init(dir.path);
      hiveBoxDir = dir.path;
      quarantinedBoxes.clear();
      PushOptOut.resetForTest();
    });

    tearDown(() async {
      PushOptOut.resetForTest();
      await Hive.deleteFromDisk();
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    Future<void> initIgnoringOrphanError() {
      final done = Completer<void>();
      runZonedGuarded(() async {
        try {
          await PushOptOut.init();
          done.complete();
        } catch (e, s) {
          done.completeError(e, s);
        }
      }, (_, _) {});
      return done.future.timeout(const Duration(seconds: 10));
    }

    test('corrupt privacy box fails closed and persists opt-out', () async {
      if (!Hive.isAdapterRegistered(116)) {
        Hive.registerAdapter(_LegacyAdapter());
      }
      final box = await Hive.openBox(PushOptOut.boxName);
      await box.put('push_notifications_opt_out', false);
      await box.put('legacy', _Legacy());
      await box.close();
      Hive.resetAdapters();

      await initIgnoringOrphanError();
      expect(quarantinedBoxes, contains(PushOptOut.boxName));
      expect(PushOptOut.optedOut, isTrue);
      expect(
        Hive.box(PushOptOut.boxName).get('push_notifications_opt_out'),
        isTrue,
      );
    });

    test('healthy stored opt-in is honoured, wrong type fails closed',
        () async {
      final box = await Hive.openBox(PushOptOut.boxName);
      await box.put('push_notifications_opt_out', false);
      await PushOptOut.init();
      expect(PushOptOut.optedOut, isFalse);
      await box.put('push_notifications_opt_out', 'yes-please');
      await PushOptOut.init();
      expect(PushOptOut.optedOut, isTrue);
    });

    test('failed persist of opt-out ON retries until durable', () async {
      PushOptOut.persistRetryDelay = const Duration(milliseconds: 10);
      final persisted = <bool>[];
      PushOptOut.persistOverrideForTest = (value) async {
        persisted.add(value);
      };
      await PushOptOut.set(false);
      expect(PushOptOut.optedOut, isFalse);

      var failuresLeft = 2;
      PushOptOut.persistOverrideForTest = (value) async {
        if (failuresLeft > 0) {
          failuresLeft--;
          throw StateError('disk busy');
        }
        persisted.add(value);
      };
      await PushOptOut.set(true);
      expect(PushOptOut.optedOut, isTrue);
      expect(persisted, [false]);
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(persisted, [false, true]);
      expect(PushOptOut.optedOut, isTrue);
    });
  });

  group('native defaults + disclosure', () {
    test('auto-init defaults off in manifest and plists', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(
        RegExp(
          r'firebase_messaging_auto_init_enabled"\s+android:value="false"',
        ).hasMatch(manifest),
        isTrue,
      );
      for (final plist in ['ios/Runner/Info.plist', 'tvos/Runner/Info.plist']) {
        final text = File(plist).readAsStringSync();
        expect(
          text,
          contains(
            '<key>FirebaseMessagingAutoInitEnabled</key>\n\t<false/>',
          ),
          reason: plist,
        );
      }
    });

    test('settings undo-opt-out uses PushGate.canUndoOptOut (L3)', () {
      final text = File(
        'lib/features/settings/settings_privacy.dart',
      ).readAsStringSync();
      expect(text, contains('PushGate('));
      expect(text, contains(').canUndoOptOut'));
    });

    test('strings exist in exactly 12 ARB files, disclosure names Firebase',
        () {
      const keys = [
        'pushNotificationsTitle',
        'pushNotificationsDisclosure',
        'pushNotificationsStatusActive',
        'pushNotificationsStatusClosed',
        'pushNotificationsStatusPermissionDenied',
        'pushNotificationsStatusFailed',
        'pushNotificationsStatusUnsupported',
      ];
      final files = Directory('lib/l10n')
          .listSync()
          .whereType<File>()
          .where((f) => RegExp(r'app_[^.]+\.arb$').hasMatch(f.path))
          .toList();
      expect(files, hasLength(12));
      for (final file in files) {
        final arb =
            jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
        for (final key in keys) {
          final value = arb[key];
          expect(value, isA<String>(), reason: '${file.path} missing $key');
          expect((value as String).trim(), isNotEmpty, reason: key);
        }
        expect(
          arb['pushNotificationsDisclosure'] as String,
          contains('Firebase'),
          reason: file.path,
        );
      }
    });
  });
}
