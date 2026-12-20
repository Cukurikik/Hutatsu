import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:hutatsu/core/boot/boot_gate.dart';
import 'package:hutatsu/core/boot/boot_progress.dart';
import 'package:hutatsu/core/platform/apple_tv.dart';
import 'package:hutatsu/core/supabase/auth_route.dart';

/// Audit ronde 1 (B1-B4): a boot stage that hangs or throws must end as a
/// failed stage behind the Retry / Continue gate -- never a dead splash,
/// and never an auto-Continue. The watchdog only marks the failure; the
/// tap decision stays with the user.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('guardBootStage', () {
    test('passes through a successful stage', () async {
      expect(
        await guardBootStage(
          () async => true,
          timeout: const Duration(seconds: 1),
        ),
        isTrue,
      );
    });

    test('a throwing stage is a failed stage, error reported', () async {
      Object? seen;
      final ok = await guardBootStage(
        () async => throw StateError('boom'),
        timeout: const Duration(seconds: 1),
        onError: (e, _) => seen = e,
      );
      expect(ok, isFalse);
      expect(seen, isA<StateError>());
    });

    test('a hanging stage times out as failed, not dead splash', () async {
      final ok = await guardBootStage(
        () => Completer<bool>().future,
        timeout: const Duration(milliseconds: 50),
      );
      expect(ok, isFalse);
    });
  });

  group('guardBootValue', () {
    test('throw yields the fallback', () async {
      expect(
        await guardBootValue<String>(
          () async => throw StateError('boom'),
          timeout: const Duration(seconds: 1),
          fallback: 'cloud',
        ),
        'cloud',
      );
    });

    test('hang yields the fallback', () async {
      expect(
        await guardBootValue<String>(
          () => Completer<String>().future,
          timeout: const Duration(milliseconds: 50),
          fallback: 'cloud',
        ),
        'cloud',
      );
    });
  });

  group('gate retry watchdog (B3)', () {
    Future<void> pumpQueue([int times = 10]) async {
      for (var i = 0; i < times; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    test('retry that throws fails the stage again, Continue ends gate',
        () async {
      final controller = BootProgressController();
      final dismissed = <BootStage>{};
      controller.markFailed(BootStage.firebase);
      final done = awaitBootDecisions(
        controller,
        {
          BootStage.firebase: () async => throw StateError('retry boom'),
        },
        dismissed: dismissed,
      );
      controller.decideRetry(BootStage.firebase);
      await pumpQueue();
      expect(controller.value.failed, contains(BootStage.firebase));
      controller.decideContinue(BootStage.firebase);
      await done.timeout(const Duration(seconds: 5));
      expect(dismissed, contains(BootStage.firebase));
    });

    test('retry that hangs times out as failed, Continue ends gate',
        () async {
      final controller = BootProgressController();
      final dismissed = <BootStage>{};
      controller.markFailed(BootStage.mediaKit);
      final done = awaitBootDecisions(
        controller,
        {BootStage.mediaKit: () => Completer<bool>().future},
        dismissed: dismissed,
        retryTimeout: const Duration(milliseconds: 50),
      );
      controller.decideRetry(BootStage.mediaKit);
      await pumpQueue();
      await Future<void>.delayed(const Duration(milliseconds: 120));
      expect(controller.value.failed, contains(BootStage.mediaKit));
      controller.decideContinue(BootStage.mediaKit);
      await done.timeout(const Duration(seconds: 5));
      expect(dismissed, contains(BootStage.mediaKit));
    });
  });

  group('auth route corrupted cache (B2)', () {
    test('wrong-typed legacy value lands on cloud, changed', () async {
      SharedPreferences.setMockInitialValues({'auth_route_v1': 123});
      final prefs = await SharedPreferences.getInstance();
      final decision = await AuthRouteResolver(preferences: prefs)
          .resolve()
          .timeout(const Duration(seconds: 5));
      expect(decision.route.authority, 'cloud');
      expect(decision.changed, isTrue);
    });
  });

  group('apple tv channel watchdog (B1)', () {
    setUp(resetAppleTvCacheForTest);
    tearDown(resetAppleTvCacheForTest);

    test('hung probe falls back uncached, later answer still lands',
        () async {
      final first = await resolveAppleTv(
        isIos: true,
        probe: () => Completer<bool?>().future,
        timeout: const Duration(milliseconds: 50),
      );
      expect(first, isFalse);
      final second = await resolveAppleTv(
        isIos: true,
        probe: () async => true,
        timeout: const Duration(seconds: 1),
      );
      expect(second, isTrue);
      expect(isAppleTv, isTrue);
    });
  });
}
