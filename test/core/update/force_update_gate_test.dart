import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/update/force_update_gate.dart';

class _Source implements MinimumVersionSource {
  _Source(this.value);
  final String? value;
  @override
  Future<String?> fetchMinimumVersion() async => value;
}

class _ThrowingSource implements MinimumVersionSource {
  @override
  Future<String?> fetchMinimumVersion() async => throw StateError('offline');
}

class _HangingSource implements MinimumVersionSource {
  @override
  Future<String?> fetchMinimumVersion() => Completer<String?>().future;
}

void main() {
  group('ForceUpdateGate.evaluate', () {
    test('below a valid minimum blocks and reports the minimum', () {
      final d = ForceUpdateGate.evaluate(
        currentVersion: '2.3.7',
        minimumVersion: '2.4.0',
      );
      expect(d.isBlocked, isTrue);
      expect(d.minimumVersion, '2.4.0');
    });

    test('equal or newer than the minimum is allowed', () {
      for (final current in ['2.4.0', '2.4.1', '3.0.0']) {
        final d = ForceUpdateGate.evaluate(
          currentVersion: current,
          minimumVersion: '2.4.0',
        );
        expect(d.isBlocked, isFalse, reason: current);
        expect(d.minimumVersion, isNull);
      }
    });

    test('v prefix and short versions normalise', () {
      expect(
        ForceUpdateGate.evaluate(
          currentVersion: 'v2.3',
          minimumVersion: 'v2.4',
        ).isBlocked,
        isTrue,
      );
      expect(
        ForceUpdateGate.evaluate(
          currentVersion: '2',
          minimumVersion: '2.0.0',
        ).isBlocked,
        isFalse,
      );
    });

    test('a pre-release of the minimum is still below it', () {
      expect(
        ForceUpdateGate.evaluate(
          currentVersion: '2.4.0-beta2',
          minimumVersion: '2.4.0',
        ).isBlocked,
        isTrue,
      );
    });

    test('absent or empty minimum means the gate is off', () {
      for (final minimum in <String?>[null, '', '   ']) {
        expect(
          ForceUpdateGate.evaluate(
            currentVersion: '0.0.1',
            minimumVersion: minimum,
          ).isBlocked,
          isFalse,
          reason: '$minimum',
        );
      }
    });

    test('a malformed minimum never locks anyone out', () {
      for (final minimum in [
        'latest',
        '2.4.x',
        '2..4',
        '-2.4.0',
        '2.4.0.1.2',
        '23733',
        '2.4.0; rm',
        '9999.0.0',
      ]) {
        expect(
          ForceUpdateGate.evaluate(
            currentVersion: '0.0.1',
            minimumVersion: minimum,
          ).isBlocked,
          isFalse,
          reason: minimum,
        );
      }
    });

    test('an unreadable current version is allowed', () {
      for (final current in <String?>[null, '', 'unknown']) {
        expect(
          ForceUpdateGate.evaluate(
            currentVersion: current,
            minimumVersion: '99.0.0',
          ).isBlocked,
          isFalse,
          reason: '$current',
        );
      }
    });
  });

  test('Remote Config source is inert without a Firebase app', () async {
    // No Firebase.initializeApp in this test: the gate must answer at once
    // (fail-open), never hang on a platform channel nobody serves.
    expect(
      await const FirebaseRemoteConfigMinimumVersionSource()
          .fetchMinimumVersion(),
      isNull,
    );
  });

  group('ForceUpdateGate.check', () {
    const gate = ForceUpdateGate(timeout: Duration(milliseconds: 50));

    test('blocks when the source proves the build is too old', () async {
      final d = await gate.check(
        source: _Source('2.4.0'),
        currentVersion: () async => '2.3.7',
      );
      expect(d.isBlocked, isTrue);
    });

    test('a throwing source fails open', () async {
      final d = await gate.check(
        source: _ThrowingSource(),
        currentVersion: () async => '2.3.7',
      );
      expect(d.isBlocked, isFalse);
    });

    test('a hanging source times out fail-open', () async {
      final d = await gate.check(
        source: _HangingSource(),
        currentVersion: () async => '2.3.7',
      );
      expect(d.isBlocked, isFalse);
    });

    test('a throwing current-version read fails open', () async {
      final d = await gate.check(
        source: _Source('2.4.0'),
        currentVersion: () async => throw StateError('no package info'),
      );
      expect(d.isBlocked, isFalse);
    });
  });
}
