// Firebase F1: Crashlytics gate fail-closed, opt-out, sanitasi.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/safe_box.dart';
import 'package:hutatsu/core/logging/crash_reports.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeBackend implements CrashlyticsBackend {
  final List<String> calls = [];
  final List<String> records = [];
  final List<String> logs = [];
  final Map<String, String> keys = {};
  Object? enableError;
  Completer<void>? enableGate;
  int deleteFailures = 0;
  final List<StackTrace?> stacks = [];

  @override
  Future<void> setCollectionEnabled(bool enabled) async {
    calls.add('setEnabled:$enabled');
    if (enabled && enableGate != null) await enableGate!.future;
    if (enabled && enableError != null) throw enableError!;
  }

  @override
  Future<void> deleteUnsentReports() async {
    calls.add('deleteUnsent');
    if (deleteFailures > 0) {
      deleteFailures--;
      throw StateError('delete failed');
    }
  }

  @override
  Future<void> recordError(
    String sanitizedError,
    StackTrace? stack, {
    required bool fatal,
  }) async {
    calls.add('record:$fatal');
    records.add(sanitizedError);
    stacks.add(stack);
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

/// A value only an old build could read (typeId 116), used to make
/// the privacy box unreadable exactly as on a real corrupt device.
class _Legacy {}

class _LegacyAdapter extends TypeAdapter<_Legacy> {
  @override
  final EntityNumericId typeId = EntityNumericId(116);
  @override
  _Legacy read(BinaryReader reader) => _Legacy();
  @override
  void write(BinaryWriter writer, _Legacy obj) {}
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
    test('gate-open enables and records error type only, fatal/non-fatal',
        () async {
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
      // Type only: no fragment of the message may leave, quoted
      // or not, and the stack trace still rides along.
      expect(backend.records, ['StateError', 'String']);
      expect(backend.stacks.first, isNotNull);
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
    test('unquoted title/id/UUID/domain/slug in message never sent', () async {
      final backend = _FakeBackend();
      final service = CrashlyticsService(gate: _gate, backend: backend);
      await service.sync();
      // None of these ride in quotes — a sanitizer keyed on
      // quotes/URLs would pass every one of them through.
      service.record(
        StateError(
          'One Piece Episode 1000 failed on AniWatch source '
          'id 123456 uuid 550e8400-e29b-41d4-a716-446655440000 '
          'host secret-source.example.com slug one-piece-episode-1000',
        ),
        StackTrace.current,
        fatal: true,
      );
      service.record(
        ArgumentError('search naruto shippuden returned 404 for user 98765'),
        null,
      );
      await Future<void>.delayed(Duration.zero);
      expect(backend.records, ['StateError', 'ArgumentError']);
      final sent = backend.records.join(' ');
      for (final leak in [
        'One Piece',
        'AniWatch',
        '123456',
        '550e8400',
        'secret-source.example.com',
        'one-piece-episode-1000',
        'naruto',
        '98765',
      ]) {
        expect(sent, isNot(contains(leak)), reason: leak);
      }
    });

    test('route slug shaped like a route is dropped, exact names pass',
        () async {
      final backend = _FakeBackend();
      final service = CrashlyticsService(gate: _gate, backend: backend);
      await service.sync();
      service.note('route=/one-piece-episode-1000');
      service.note('route=/home');
      service.note('route=/cover');
      service.note('route=/player');
      service.setKey('route', '/one-piece-episode-1000');
      service.setKey('route', '/detail-plain');
      await Future<void>.delayed(Duration.zero);
      expect(backend.logs, ['route=/player']);
      expect(backend.keys['route'], '/detail-plain');
    });

    test('route set in crash_reports matches observability 63 exactly', () {
      Set<String> routeSetOf(String path) {
        final text = File(path).readAsStringSync();
        final match = RegExp(
          r'static const Set<String> _routeNames = \{([^}]*)\};',
        ).firstMatch(text);
        expect(match, isNotNull, reason: path);
        return RegExp(r"'([^']+)'")
            .allMatches(match!.group(1)!)
            .map((m) => m.group(1)!)
            .toSet();
      }

      final observability = routeSetOf('lib/core/logging/observability.dart');
      final crash = routeSetOf('lib/core/logging/crash_reports.dart');
      expect(observability, hasLength(63));
      expect(crash, observability);
    });

    test('failed delete retries on schedule until it lands', () async {
      final backend = _FakeBackend()..deleteFailures = 2;
      final service = CrashlyticsService(
        gate: () => _gate(optedOut: true),
        backend: backend,
        closeRetryDelay: const Duration(milliseconds: 10),
      );
      await service.sync();
      expect(
        backend.calls.where((c) => c == 'deleteUnsent'),
        hasLength(1),
      );
      // No further sync: the scheduled retry must do it alone.
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(
        backend.calls.where((c) => c == 'deleteUnsent'),
        hasLength(3),
      );
      // Landed: no more retries keep firing.
      final settled = backend.calls.length;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(backend.calls, hasLength(settled));
    });

    test('close retry never deletes under a gate that reopened', () async {
      var gate = _gate(optedOut: true);
      final backend = _FakeBackend()..deleteFailures = 1;
      final service = CrashlyticsService(
        gate: () => gate,
        backend: backend,
        closeRetryDelay: const Duration(milliseconds: 30),
      );
      await service.sync();
      gate = _gate();
      await service.sync();
      expect(service.enabled, isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 90));
      expect(
        backend.calls.where((c) => c == 'deleteUnsent'),
        hasLength(1),
      );
    });

    test('throwing gate closure disables collection natively', () async {
      var throwGate = false;
      final backend = _FakeBackend();
      final service = CrashlyticsService(
        gate: () {
          if (throwGate) throw StateError('gate blew up');
          return _gate();
        },
        backend: backend,
      );
      await service.sync();
      expect(service.enabled, isTrue);
      throwGate = true;
      await service.sync();
      expect(service.status.value, CrashlyticsStatus.closed);
      expect(service.enabled, isFalse);
      expect(backend.calls.last, 'setEnabled:false');
      service.record('boom', null, fatal: true);
      await Future<void>.delayed(Duration.zero);
      expect(backend.records, isEmpty);
    });
  });


  group('CrashlyticsOptOut', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('crash_optout_test');
      Hive.init(dir.path);
      hiveBoxDir = dir.path;
      quarantinedBoxes.clear();
      CrashlyticsOptOut.resetForTest();
    });

    tearDown(() async {
      CrashlyticsOptOut.resetForTest();
      await Hive.deleteFromDisk();
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    /// Hive leaves an orphan errored completer behind a failed
    /// openBox; swallow only that, surface anything real.
    Future<void> initIgnoringOrphanError() {
      final done = Completer<void>();
      runZonedGuarded(() async {
        try {
          await CrashlyticsOptOut.init();
          done.complete();
        } catch (e, s) {
          done.completeError(e, s);
        }
      }, (_, _) {});
      return done.future.timeout(const Duration(seconds: 10));
    }

    test('corrupt privacy box fails closed and persists opt-out', () async {
      // Seed a box holding an explicit opt-in plus a value this
      // build cannot read: the whole file is quarantined and
      // reopened empty, which must not resurrect reporting.
      if (!Hive.isAdapterRegistered(116)) {
        Hive.registerAdapter(_LegacyAdapter());
      }
      final box = await Hive.openBox(CrashlyticsOptOut.boxName);
      await box.put('crashlytics_opt_out', false);
      await box.put('legacy', _Legacy());
      await box.close();
      Hive.resetAdapters();

      await initIgnoringOrphanError();
      expect(quarantinedBoxes, contains(CrashlyticsOptOut.boxName));
      expect(CrashlyticsOptOut.optedOut, isTrue);
      // Persisted into the fresh box, so the next launch reads
      // the opt-out back instead of defaulting to reporting.
      expect(
        Hive.box(CrashlyticsOptOut.boxName).get('crashlytics_opt_out'),
        isTrue,
      );
    });

    test('healthy stored opt-in is honoured, wrong type fails closed',
        () async {
      final box = await Hive.openBox(CrashlyticsOptOut.boxName);
      await box.put('crashlytics_opt_out', false);
      await CrashlyticsOptOut.init();
      expect(CrashlyticsOptOut.optedOut, isFalse);
      await box.put('crashlytics_opt_out', 'yes-please');
      await CrashlyticsOptOut.init();
      expect(CrashlyticsOptOut.optedOut, isTrue);
    });

    test('failed persist of opt-out ON retries until durable', () async {
      CrashlyticsOptOut.persistRetryDelay = const Duration(milliseconds: 10);
      final persisted = <bool>[];
      CrashlyticsOptOut.persistOverrideForTest = (value) async {
        persisted.add(value);
      };
      await CrashlyticsOptOut.set(false);
      expect(CrashlyticsOptOut.optedOut, isFalse);

      var failuresLeft = 2;
      CrashlyticsOptOut.persistOverrideForTest = (value) async {
        if (failuresLeft > 0) {
          failuresLeft--;
          throw StateError('disk busy');
        }
        persisted.add(value);
      };
      await CrashlyticsOptOut.set(true);
      // ON takes effect immediately, disk or no disk...
      expect(CrashlyticsOptOut.optedOut, isTrue);
      expect(persisted, [false]);
      // ...and the scheduled retry makes it durable on its own.
      await Future<void>.delayed(const Duration(milliseconds: 150));
      expect(persisted, [false, true]);
      expect(CrashlyticsOptOut.optedOut, isTrue);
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
