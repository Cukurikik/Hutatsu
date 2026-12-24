import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/onesignal_service.dart';

void main() {
  group('OneSignalPushService', () {
    test('app id is the public Hutatsu App id, defined once', () {
      expect(hutatsuOneSignalAppId, '501f9d52-2cb5-44d3-9ae0-17e51afbe55f');
      // One definition in lib/: no second copy of the id can drift.
      var occurrences = 0;
      for (final entity in Directory('lib').listSync(recursive: true)) {
        if (entity is File && entity.path.endsWith('.dart')) {
          occurrences += hutatsuOneSignalAppId
              .allMatches(entity.readAsStringSync())
              .length;
        }
      }
      expect(occurrences, 1);
    });

    test(
      'initialize passes the app id and never requests permission',
      () async {
        final initializedWith = <String>[];
        var permissionRequests = 0;
        final service = OneSignalPushService(
          initializeSdk: (appId) async => initializedWith.add(appId),
          requestPermissionSdk: () async {
            permissionRequests++;
            return true;
          },
          log: (_) {},
        );

        expect(await service.initialize(), isTrue);
        expect(initializedWith, [hutatsuOneSignalAppId]);
        // Fresh install must not see a permission prompt from boot init.
        expect(permissionRequests, 0);
        expect(service.initialized, isTrue);
      },
    );

    test('initialize failure degrades honestly and never throws', () async {
      final logs = <String>[];
      final service = OneSignalPushService(
        initializeSdk: (_) async => throw StateError('no platform'),
        requestPermissionSdk: () async => true,
        log: logs.add,
      );

      expect(await service.initialize(), isFalse);
      expect(service.initialized, isFalse);
      expect(logs.join('\n'), contains('degraded'));
    });

    test('initialize timeout degrades and never blocks boot', () async {
      final service = OneSignalPushService(
        initializeSdk: (_) => Completer<void>().future,
        requestPermissionSdk: () async => true,
        log: (_) {},
        timeout: const Duration(milliseconds: 50),
      );

      expect(await service.initialize(), isFalse);
      expect(service.initialized, isFalse);
    });

    test('initialize is idempotent after success', () async {
      var calls = 0;
      final service = OneSignalPushService(
        initializeSdk: (_) async => calls++,
        requestPermissionSdk: () async => true,
        log: (_) {},
      );

      expect(await service.initialize(), isTrue);
      expect(await service.initialize(), isTrue);
      expect(calls, 1);
    });

    test('permission is requested only through the explicit opt-in', () async {
      var permissionRequests = 0;
      final service = OneSignalPushService(
        initializeSdk: (_) async {},
        requestPermissionSdk: () async {
          permissionRequests++;
          return true;
        },
        log: (_) {},
      );

      await service.initialize();
      expect(permissionRequests, 0);
      expect(await service.requestPermissionOptIn(), isTrue);
      expect(permissionRequests, 1);
    });

    test('opt-in failure returns false and never throws', () async {
      final service = OneSignalPushService(
        initializeSdk: (_) async {},
        requestPermissionSdk: () async => throw StateError('denied'),
        log: (_) {},
      );

      expect(await service.requestPermissionOptIn(), isFalse);
    });
  });
}
