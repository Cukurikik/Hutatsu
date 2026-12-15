import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/push_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';

// Ronde 60: PushService.init() guard. Before this, a build without
// Firebase (no google-services.json / GoogleService-Info.plist, or an
// unregistered flavor package) threw out of the unawaited init() call
// and could never be retried. Now it is a recorded, retryable no-op.

void main() {
  group('PushService guard (ronde 60)', () {
    test('without Firebase: honest unavailable, no throw, starter untouched',
        () async {
      var starts = 0;
      final push = PushService.withPlatform(
        const PlatformInfo.android(),
        firebaseReady: () => false,
        starter: () async => starts++,
      );

      await push.init();
      expect(push.state, PushInitState.unavailable);
      expect(push.isActive, isFalse);
      expect(push.lastError, isNotNull);
      expect(starts, 0);

      // Still unavailable on a second attempt while Firebase is absent —
      // and still no throw escaping to the unawaited caller.
      await push.init();
      expect(push.state, PushInitState.unavailable);
      expect(starts, 0);
    });

    test('retry succeeds once Firebase becomes ready, then init is a no-op',
        () async {
      var ready = false;
      var starts = 0;
      final push = PushService.withPlatform(
        const PlatformInfo.ios(),
        firebaseReady: () => ready,
        starter: () async => starts++,
      );

      await push.init();
      expect(push.state, PushInitState.unavailable);
      expect(starts, 0);

      ready = true;
      await push.init();
      expect(push.state, PushInitState.active);
      expect(push.isActive, isTrue);
      expect(push.lastError, isNull);
      expect(starts, 1);

      await push.init();
      expect(starts, 1, reason: 'active init must not restart messaging');
    });

    test('starter failure is caught, recorded, and retryable', () async {
      var starts = 0;
      final push = PushService.withPlatform(
        const PlatformInfo.android(),
        firebaseReady: () => true,
        starter: () async {
          starts++;
          if (starts == 1) throw StateError('APNs not configured');
        },
      );

      await push.init();
      expect(push.state, PushInitState.unavailable);
      expect(push.lastError, isA<StateError>());

      await push.init();
      expect(push.state, PushInitState.active);
      expect(starts, 2);
    });

    test('concurrent init calls share one attempt', () async {
      var starts = 0;
      final gate = Completer<void>();
      final push = PushService.withPlatform(
        const PlatformInfo.android(),
        firebaseReady: () => true,
        starter: () {
          starts++;
          return gate.future;
        },
      );

      final a = push.init();
      final b = push.init();
      gate.complete();
      await Future.wait([a, b]);

      expect(starts, 1);
      expect(push.state, PushInitState.active);
    });

    test('off mobile stays notStarted and never touches Firebase', () async {
      var starts = 0;
      final push = PushService.withPlatform(
        const PlatformInfo.other(),
        firebaseReady: () => true,
        starter: () async => starts++,
      );

      await push.init();
      expect(push.state, PushInitState.notStarted);
      expect(starts, 0);
    });

    test('default guard: no Firebase app in this process, init no-ops',
        () async {
      // No Firebase.initializeApp() has run in this test process, which
      // is exactly the no-config build. The real default readiness check
      // must turn that into unavailable, not an uncaught [core/no-app].
      final push = PushService.withPlatform(const PlatformInfo.android());
      await push.init();
      expect(push.state, PushInitState.unavailable);
      expect(push.lastError, isNotNull);
    });
  });
}
