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
  int unsubscribeFailures = 0;
  RemoteMessage? initialMessage;

  int count(String call) => calls.where((c) => c == call).length;

  @override
  Future<bool> requestPermission() async {
    calls.add('requestPermission');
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
  }

  @override
  Future<void> setForegroundPresentation(bool enabled) async {
    calls.add('foreground:$enabled');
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
        recorder: recorded.add,
        foregroundShower: (_) {},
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
        recorder: recorded.add,
        foregroundShower: shown.add,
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
          recorder: (_) => fail('closed gate must not record'),
          foregroundShower: (_) => fail('closed gate must not show'),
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

    test('unsupported and Firebase-not-ready never touch the SDK', () async {
      for (final gate in [
        _gate(supported: false),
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

    test('unknown identity unsubscribes only, then adult subscribes',
        () async {
      var gate = _gate(identityLoaded: false);
      final backend = _FakeBackend()
        ..initialMessage = _message(messageId: 'tap-launch');
      final recorded = <ValidatedPushMessage>[];
      final service = PushService(
        gate: () => gate,
        backend: backend,
        recorder: recorded.add,
        foregroundShower: (_) {},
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
        recorder: (_) => fail('Kids must not record'),
        foregroundShower: (_) => fail('Kids must not show'),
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
        recorder: recorded.add,
        foregroundShower: shown.add,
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
        recorder: (_) {},
        foregroundShower: (_) {},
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
        recorder: (_) {},
        foregroundShower: (_) {},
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

    test('throwing gate closure closes protectively, never throws',
        () async {
      final backend = _FakeBackend();
      final service = PushService(
        gate: () => throw StateError('gate exploded'),
        backend: backend,
      );
      await service.sync();
      expect(service.status.value, PushStatus.closed);
      expect(backend.calls, ['unsubscribe:all', 'autoInit:false']);
      expect(service.lastError, isA<StateError>());
    });
  });

  group('PushService permission + failure', () {
    test('denied: no subscribe, no re-prompt, resume re-checks', () async {
      final backend = _FakeBackend()
        ..permissionGranted = false
        ..hasPermissionGranted = false;
      final service = PushService(
        gate: _gate,
        backend: backend,
        recorder: (_) {},
        foregroundShower: (_) {},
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
        recorder: (_) {},
        foregroundShower: (_) {},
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
        recorder: (_) {},
        foregroundShower: (_) {},
        routeOpener: (_) {},
        now: () => now,
      );
      await service.sync();
      expect(service.status.value, PushStatus.failed);
      expect(service.lastError, isA<StateError>());
      expect(backend.count('subscribe:all'), 1);

      // Plain sync inside the backoff does not hammer the SDK.
      await service.sync();
      expect(backend.count('subscribe:all'), 1);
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
        recorder: (_) {},
        foregroundShower: (_) {},
        routeOpener: (_) {},
      );
      await service.sync();
      expect(service.status.value, PushStatus.failed);
      backend.subscribeError = null;
      await service.resume();
      expect(service.status.value, PushStatus.active);
    });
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
