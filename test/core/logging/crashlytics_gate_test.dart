// Firebase F1: Crashlytics gate fail-closed, opt-out, sanitasi.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/logging/crash_reports.dart';

class _FakeBackend implements CrashlyticsBackend {
  final List<String> calls = [];
  final List<String> records = [];
  final List<String> logs = [];
  final Map<String, String> keys = {};
  Object? enableError;
  Completer<void>? enableGate;

  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    calls.add('setEnabled:$enabled');
    if (enabled && enableGate != null) await enableGate!.future;
    if (enabled && enableError != null) throw enableError!;
  }

  @override
  Future<void> deleteUnsentReports() async => calls.add('deleteUnsent');

  @override
  Future<void> recordError(
    String sanitizedError,
    StackTrace? stack, {
    required bool fatal,
  }) async {
    calls.add('record:$fatal');
    records.add(sanitizedError);
  }

  @override
  Future<void> log(String breadcrumb) async {
    calls.add('log');
    logs.add(breadcrumb);
  }

  @override
  Future<void> setCustomKey(String key, String value) async {
    calls.add('key:$key');
    keys[key] = value;
  }
}

CrashlyticsGate _gate({
  bool supported = true,
  bool firebaseReady = true,
  bool identityLoaded = true,
  bool signedInHealthy = true,
  bool isKids = false,
  bool incognito = false,
  bool optedOut = false,
  bool debugBuild = false,
}) => CrashlyticsGate(
  supported: supported,
  firebaseReady: firebaseReady,
  identityLoaded: identityLoaded,
  signedInHealthy: signedInHealthy,
  isKids: isKids,
  incognito: incognito,
  optedOut: optedOut,
  debugBuild: debugBuild,
);

void main() {
  group('CrashlyticsGate', () {
    test('opens only for loaded signed-in healthy non-Kids release', () {
      expect(_gate().open, isTrue);
      expect(_gate(supported: false).open, isFalse);
      expect(_gate(firebaseReady: false).open, isFalse);
      expect(_gate(identityLoaded: false).open, isFalse);
      expect(_gate(signedInHealthy: false).open, isFalse);
      expect(_gate(isKids: true).open, isFalse);
      expect(_gate(incognito: true).open, isFalse);
      expect(_gate(optedOut: true).open, isFalse);
      expect(_gate(debugBuild: true).open, isFalse);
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

  group('CrashlyticsService', () {
    test('gate-open enables and records sanitized fatal/non-fatal', () async {
      final backend = _FakeBackend();
      final service = CrashlyticsService(gate: _gate, backend: backend);
      await service.sync();
      expect(service.status.value, CrashlyticsStatus.active);
      expect(service.enabled, isTrue);
      expect(backend.keys['profile_kind'], 'adult');

      service.record(
        StateError(
          "failed 'Secret Title' at https://example.com/watch?q=secret "
          'token: abc123 user@mail.com /home/user/file.mp4',
        ),
        StackTrace.current,
      );
      service.record('boom', null, fatal: true);
      await Future<void>.delayed(Duration.zero);
      expect(backend.records, hasLength(2));
      final first = backend.records.first;
      expect(first, contains('StateError'));
      expect(first, isNot(contains('Secret Title')));
      expect(first, isNot(contains('example.com')));
      expect(first, isNot(contains('abc123')));
      expect(first, isNot(contains('user@mail.com')));
      expect(first, isNot(contains('/home/user')));
      expect(backend.calls, contains('record:true'));
      expect(backend.calls, contains('record:false'));
    });

    test('definitively closed states disable + delete, never record',
        () async {
      final closed = <String, CrashlyticsGate>{
        'guest': _gate(signedInHealthy: false),
        'kids': _gate(isKids: true),
        'incognito': _gate(incognito: true),
        'opted out': _gate(optedOut: true),
        'debug': _gate(debugBuild: true),
      };
      for (final entry in closed.entries) {
        final backend = _FakeBackend();
        final service = CrashlyticsService(
          gate: () => entry.value,
          backend: backend,
        );
        await service.sync();
        expect(service.enabled, isFalse, reason: entry.key);
        expect(
          backend.calls,
          ['setEnabled:false', 'deleteUnsent'],
          reason: entry.key,
        );
        service.record('boom', null, fatal: true);
        service.note('mode=anime');
        service.setKey('mode', 'anime');
        await Future<void>.delayed(Duration.zero);
        expect(backend.records, isEmpty, reason: entry.key);
        expect(backend.logs, isEmpty, reason: entry.key);
        // Repeated closed syncs do not keep touching the SDK.
        await service.sync();
        expect(backend.calls, hasLength(2), reason: entry.key);
      }
    });

    test('unknown identity disables only, keeps unsent until proven',
        () async {
      var gate = _gate(identityLoaded: false, signedInHealthy: false);
      final backend = _FakeBackend();
      final service = CrashlyticsService(gate: () => gate, backend: backend);
      await service.sync();
      expect(backend.calls, ['setEnabled:false']);
      expect(service.enabled, isFalse);
      // Same adult proves identity: enable, unsent may upload.
      gate = _gate();
      await service.sync();
      expect(backend.calls, contains('setEnabled:true'));
      expect(backend.calls, isNot(contains('deleteUnsent')));
      expect(service.enabled, isTrue);
    });

    test('unknown resolving to Kids deletes unsent', () async {
      var gate = _gate(identityLoaded: false, signedInHealthy: false);
      final backend = _FakeBackend();
      final service = CrashlyticsService(gate: () => gate, backend: backend);
      await service.sync();
      gate = _gate(isKids: true);
      await service.sync();
      expect(backend.calls, [
        'setEnabled:false',
        'setEnabled:false',
        'deleteUnsent',
      ]);
    });

    test('unsupported and firebase-not-ready never touch the SDK', () async {
      for (final gate in [
        _gate(supported: false),
        _gate(firebaseReady: false),
      ]) {
        final backend = _FakeBackend();
        final service = CrashlyticsService(
          gate: () => gate,
          backend: backend,
        );
        await service.sync();
        service.record('boom', null);
        await Future<void>.delayed(Duration.zero);
        expect(backend.calls, isEmpty);
      }
      final backend = _FakeBackend();
      final service = CrashlyticsService(
        gate: () => _gate(supported: false),
        backend: backend,
      );
      await service.sync();
      expect(service.status.value, CrashlyticsStatus.unsupported);
    });

    test('opt-out / Kids / logout transition closes + deletes', () async {
      var gate = _gate();
      final backend = _FakeBackend();
      final service = CrashlyticsService(gate: () => gate, backend: backend);
      await service.sync();
      expect(service.enabled, isTrue);
      gate = _gate(optedOut: true);
      // Live gate re-check stops recording before the queued close.
      service.record('boom', null);
      await service.sync();
      expect(service.enabled, isFalse);
      expect(backend.records, isEmpty);
      expect(
        backend.calls.sublist(backend.calls.length - 2),
        ['setEnabled:false', 'deleteUnsent'],
      );
    });

    test('profile switch adult-to-adult deletes then re-enables', () async {
      final backend = _FakeBackend();
      final service = CrashlyticsService(gate: _gate, backend: backend);
      await service.sync();
      backend.calls.clear();
      await service.identityContextChanged();
      expect(backend.calls, [
        'setEnabled:false',
        'deleteUnsent',
        'setEnabled:true',
        'key:profile_kind',
      ]);
      expect(service.enabled, isTrue);
    });

    test('suspend closes disable-only, resume re-evaluates', () async {
      final backend = _FakeBackend();
      final service = CrashlyticsService(gate: _gate, backend: backend);
      await service.sync();
      await service.suspend();
      expect(service.enabled, isFalse);
      expect(backend.calls.last, 'setEnabled:false');
      expect(backend.calls, isNot(contains('deleteUnsent')));
      service.record('boom', null);
      await Future<void>.delayed(Duration.zero);
      expect(backend.records, isEmpty);
      await service.resume();
      expect(service.enabled, isTrue);
      expect(backend.calls.last, 'key:profile_kind');
    });

    test('stale enable cannot outlive a gate that closed mid-flight',
        () async {
      var gate = _gate();
      final backend = _FakeBackend()..enableGate = Completer<void>();
      final service = CrashlyticsService(gate: () => gate, backend: backend);
      final pending = service.sync();
      await Future<void>.delayed(Duration.zero);
      gate = _gate(isKids: true);
      backend.enableGate!.complete();
      await pending;
      expect(service.enabled, isFalse);
      expect(backend.calls, [
        'setEnabled:true',
        'setEnabled:false',
        'deleteUnsent',
      ]);
    });

    test('enable failure reports failed and records nothing', () async {
      final backend = _FakeBackend()..enableError = StateError('sdk');
      final service = CrashlyticsService(gate: _gate, backend: backend);
      await service.sync();
      expect(service.status.value, CrashlyticsStatus.failed);
      expect(service.enabled, isFalse);
      service.record('boom', null);
      await Future<void>.delayed(Duration.zero);
      expect(backend.records, isEmpty);
    });

    test('breadcrumbs and keys pass only the static allowlist', () async {
      final backend = _FakeBackend();
      final service = CrashlyticsService(gate: _gate, backend: backend);
      await service.sync();
      service.note('route=/player');
      service.note('bloc_error=HomeCubit:TimeoutException');
      service.note('watching Secret Title episode 3');
      service.note('search=secret query');
      service.setKey('route', '/player');
      service.setKey('mode', 'anime');
      service.setKey('user_id', 'abc123');
      service.setKey('route', '/detail/secret-title');
      service.setKey('title', 'Secret Title');
      await Future<void>.delayed(Duration.zero);
      expect(backend.logs, [
        'route=/player',
        'bloc_error=HomeCubit:TimeoutException',
      ]);
      expect(backend.keys, {'profile_kind': 'adult', 'route': '/player', 'mode': 'anime'});
    });
  });

  group('native defaults + disclosure', () {
    test('collection defaults off in manifest and plists', () {
      final manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest, contains('firebase_crashlytics_collection_enabled'));
      expect(
        RegExp(
          r'firebase_crashlytics_collection_enabled"\s+android:value="false"',
        ).hasMatch(manifest),
        isTrue,
      );
      for (final plist in [
        'ios/Runner/Info.plist',
        'tvos/Runner/Info.plist',
      ]) {
        final text = File(plist).readAsStringSync();
        expect(
          text,
          contains(
            '<key>FirebaseCrashlyticsCollectionEnabled</key>\n\t<false/>',
          ),
          reason: plist,
        );
      }
    });

    test('strings exist in exactly 12 ARB files, disclosure names Firebase',
        () {
      const keys = [
        'crashReportsTitle',
        'crashReportsDisclosure',
        'crashReportsStatusActive',
        'crashReportsStatusClosed',
        'crashReportsStatusFailed',
        'crashReportsStatusUnsupported',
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
          arb['crashReportsDisclosure'] as String,
          contains('Firebase'),
          reason: file.path,
        );
      }
    });
  });
}
