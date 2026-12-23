import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/app_badge_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';

AppBadgeGateContext gate({
  bool identityLoaded = true,
  bool isIncognito = false,
  bool adultToggle18 = false,
  bool unseenMayIncludeAdultContent = false,
  String profileScope = 'profile-a',
}) {
  return AppBadgeGateContext(
    identityLoaded: identityLoaded,
    isIncognito: isIncognito,
    adultToggle18: adultToggle18,
    unseenMayIncludeAdultContent: unseenMayIncludeAdultContent,
    profileScope: profileScope,
  );
}

class FakeBadge {
  final List<int> calls = [];
  Object? error;
  Completer<void>? gateCompleter;

  Future<void> update(int count) async {
    calls.add(count);
    final pending = gateCompleter;
    if (pending != null) await pending.future;
    final e = error;
    if (e != null) throw e;
  }
}

AppBadgeService service(
  FakeBadge fake, {
  int? Function()? unseen,
  PlatformInfo platform = const PlatformInfo.android(),
  bool appleTv = false,
}) {
  return AppBadgeService(
    unseenCount: unseen ?? () => 3,
    platformUpdate: fake.update,
    platform: platform,
    isAppleTvDevice: () => appleTv,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('real count, cap, clear', () {
    test('requests the real unseen count', () async {
      final fake = FakeBadge();
      final result = await service(fake, unseen: () => 7).sync(gate());
      expect(result.outcome, AppBadgeOutcome.requested);
      expect(result.requestedCount, 7);
      expect(result.capped, isFalse);
      expect(fake.calls, [7]);
    });

    test('zero unseen clears', () async {
      final fake = FakeBadge();
      final result = await service(fake, unseen: () => 0).sync(gate());
      expect(result.outcome, AppBadgeOutcome.cleared);
      expect(fake.calls, [0]);
    });

    test('count is capped at 99', () async {
      final fake = FakeBadge();
      final result = await service(fake, unseen: () => 12345).sync(gate());
      expect(result.outcome, AppBadgeOutcome.requested);
      expect(result.requestedCount, AppBadgeService.maxBadgeCount);
      expect(result.capped, isTrue);
      expect(fake.calls, [99]);
    });

    test('exactly 99 is not capped', () async {
      final fake = FakeBadge();
      final result = await service(fake, unseen: () => 99).sync(gate());
      expect(result.capped, isFalse);
      expect(fake.calls, [99]);
    });

    test('same scope and count dedupes; force re-requests', () async {
      final fake = FakeBadge();
      var unseen = 4;
      final svc = service(fake, unseen: () => unseen);
      await svc.sync(gate());
      final again = await svc.sync(gate());
      expect(again.outcome, AppBadgeOutcome.unchanged);
      expect(fake.calls, [4]);
      final forced = await svc.sync(gate(), force: true);
      expect(forced.outcome, AppBadgeOutcome.requested);
      expect(fake.calls, [4, 4]);
      unseen = 5;
      await svc.sync(gate());
      expect(fake.calls, [4, 4, 5]);
    });
  });

  group('unknown count fails closed', () {
    test('null reader clears instead of guessing', () async {
      final fake = FakeBadge();
      final result = await service(fake, unseen: () => null).sync(gate());
      expect(result.outcome, AppBadgeOutcome.unknownCountCleared);
      expect(fake.calls, [0]);
    });

    test('negative reader clears instead of guessing', () async {
      final fake = FakeBadge();
      final result = await service(fake, unseen: () => -2).sync(gate());
      expect(result.outcome, AppBadgeOutcome.unknownCountCleared);
      expect(fake.calls, [0]);
    });

    test('throwing reader clears and records the error', () async {
      final fake = FakeBadge();
      final result = await service(
        fake,
        unseen: () => throw StateError('box closed'),
      ).sync(gate());
      expect(result.outcome, AppBadgeOutcome.unknownCountCleared);
      expect(result.error, isStateError);
      expect(fake.calls, [0]);
    });

    test('unknown count whose clear also fails is failed, not cleared',
        () async {
      final fake = FakeBadge()..error = PlatformException(code: 'x');
      final result = await service(fake, unseen: () => null).sync(gate());
      expect(result.outcome, AppBadgeOutcome.failed);
      expect(fake.calls, [0]);
    });
  });

  group('gate suppression', () {
    test('identity not loaded suppresses and clears, reader untouched',
        () async {
      final fake = FakeBadge();
      var read = false;
      final svc = service(fake, unseen: () {
        read = true;
        return 9;
      });
      final result = await svc.sync(gate(identityLoaded: false));
      expect(result.outcome, AppBadgeOutcome.suppressed);
      expect(result.suppression, AppBadgeSuppression.identityNotLoaded);
      expect(fake.calls, [0]);
      expect(read, isFalse);
    });

    test('empty profile scope is identity not loaded', () async {
      final fake = FakeBadge();
      final result =
          await service(fake).sync(gate(profileScope: '   '));
      expect(result.suppression, AppBadgeSuppression.identityNotLoaded);
      expect(fake.calls, [0]);
    });

    test('incognito after a requested count clears totally', () async {
      final fake = FakeBadge();
      final svc = service(fake, unseen: () => 12);
      await svc.sync(gate());
      final result = await svc.sync(gate(isIncognito: true));
      expect(result.outcome, AppBadgeOutcome.suppressed);
      expect(result.suppression, AppBadgeSuppression.incognito);
      expect(fake.calls, [12, 0]);
    });

    test('incognito suppresses totally', () async {
      final fake = FakeBadge();
      final result =
          await service(fake, unseen: () => 12).sync(gate(isIncognito: true));
      expect(result.suppression, AppBadgeSuppression.incognito);
      expect(fake.calls, [0]);
    });

    test('adult unseen without the 18+ toggle suppresses totally',
        () async {
      final fake = FakeBadge();
      final result = await service(fake, unseen: () => 12).sync(
        gate(unseenMayIncludeAdultContent: true),
      );
      expect(result.suppression, AppBadgeSuppression.adultContentHidden);
      expect(fake.calls, [0]);
    });

    test('adult unseen with the 18+ toggle shows only the number',
        () async {
      final fake = FakeBadge();
      final result = await service(fake, unseen: () => 12).sync(
        gate(unseenMayIncludeAdultContent: true, adultToggle18: true),
      );
      expect(result.outcome, AppBadgeOutcome.requested);
      expect(fake.calls, [12]);
    });

    test('identity not loaded wins over the adult toggle', () async {
      final fake = FakeBadge();
      final result = await service(fake, unseen: () => 12).sync(
        gate(
          identityLoaded: false,
          unseenMayIncludeAdultContent: true,
          adultToggle18: true,
        ),
      );
      expect(result.suppression, AppBadgeSuppression.identityNotLoaded);
      expect(fake.calls, [0]);
    });

    test('repeated suppression does not spam the platform', () async {
      final fake = FakeBadge();
      final svc = service(fake, unseen: () => 12);
      await svc.sync(gate(isIncognito: true));
      final again = await svc.sync(gate(isIncognito: true));
      expect(again.outcome, AppBadgeOutcome.suppressed);
      expect(fake.calls, [0]);
    });

    test('leaving suppression applies the real count again', () async {
      final fake = FakeBadge();
      final svc = service(fake, unseen: () => 6);
      await svc.sync(gate(isIncognito: true));
      final result = await svc.sync(gate());
      expect(result.outcome, AppBadgeOutcome.requested);
      expect(fake.calls, [0, 6]);
    });
  });

  group('profile change and logout', () {
    test('scope change clears before applying the new count', () async {
      final fake = FakeBadge();
      var unseen = 8;
      final svc = service(fake, unseen: () => unseen);
      await svc.sync(gate(profileScope: 'profile-a'));
      unseen = 2;
      final result = await svc.sync(gate(profileScope: 'profile-b'));
      expect(result.outcome, AppBadgeOutcome.requested);
      expect(fake.calls, [8, 0, 2]);
    });

    test('scope change into incognito clears and applies nothing', () async {
      final fake = FakeBadge();
      final svc = service(fake, unseen: () => 8);
      await svc.sync(gate(profileScope: 'profile-a'));
      final result =
          await svc.sync(gate(profileScope: 'profile-b', isIncognito: true));
      expect(result.outcome, AppBadgeOutcome.suppressed);
      expect(fake.calls, [8, 0]);
    });

    test('failed clear on scope change blocks the new count', () async {
      final fake = FakeBadge();
      final svc = service(fake, unseen: () => 8);
      await svc.sync(gate(profileScope: 'profile-a'));
      fake.error = PlatformException(code: 'launcher');
      final result = await svc.sync(gate(profileScope: 'profile-b'));
      expect(result.outcome, AppBadgeOutcome.failed);
      expect(fake.calls, [8, 0]);
      // And a retry after the platform recovers still clears first.
      fake.error = null;
      final retry = await svc.sync(gate(profileScope: 'profile-b'));
      expect(retry.outcome, AppBadgeOutcome.requested);
      expect(fake.calls, [8, 0, 0, 8]);
    });

    test('logout clears and forgets the scope', () async {
      final fake = FakeBadge();
      final svc = service(fake, unseen: () => 8);
      await svc.sync(gate());
      final cleared = await svc.clearForLogout();
      expect(cleared.outcome, AppBadgeOutcome.cleared);
      expect(fake.calls, [8, 0]);
      // Same unseen total under a new account is applied, not
      // deduped against the signed-out account.
      final result = await svc.sync(gate(profileScope: 'other'));
      expect(result.outcome, AppBadgeOutcome.requested);
      expect(fake.calls, [8, 0, 8]);
    });

    test('profile-change clear is explicit and always handed over',
        () async {
      final fake = FakeBadge();
      final svc = service(fake, unseen: () => 0);
      await svc.sync(gate());
      final result = await svc.clearForProfileChange();
      expect(result.outcome, AppBadgeOutcome.cleared);
      expect(fake.calls, [0, 0]);
    });
  });

  group('platform honesty', () {
    test('Windows is an honest no-op, platform untouched', () async {
      final fake = FakeBadge();
      final result = await service(
        fake,
        platform: const PlatformInfo.windows(),
      ).sync(gate());
      expect(result.outcome, AppBadgeOutcome.unsupportedPlatform);
      expect(fake.calls, isEmpty);
    });

    test('Linux and other are honest no-ops', () async {
      for (final platform in [
        const PlatformInfo.linux(),
        const PlatformInfo.other(),
      ]) {
        final fake = FakeBadge();
        final result = await service(fake, platform: platform).sync(gate());
        expect(result.outcome, AppBadgeOutcome.unsupportedPlatform);
        expect(fake.calls, isEmpty);
      }
    });

    test('tvOS (iOS with Apple TV) is unsupported, channel untouched',
        () async {
      final fake = FakeBadge();
      final result = await service(
        fake,
        platform: const PlatformInfo.ios(),
        appleTv: true,
      ).sync(gate());
      expect(result.outcome, AppBadgeOutcome.unsupportedPlatform);
      expect(fake.calls, isEmpty);
    });

    test('iPhone and macOS are supported platforms', () async {
      for (final platform in [
        const PlatformInfo.ios(),
        const PlatformInfo.macos(),
      ]) {
        final fake = FakeBadge();
        final result = await service(fake, platform: platform).sync(gate());
        expect(result.outcome, AppBadgeOutcome.requested);
        expect(fake.calls, [3]);
      }
    });

    test('logout clear on unsupported platform claims nothing', () async {
      final fake = FakeBadge();
      final result = await service(
        fake,
        platform: const PlatformInfo.windows(),
      ).clearForLogout();
      expect(result.outcome, AppBadgeOutcome.unsupportedPlatform);
      expect(fake.calls, isEmpty);
    });

    test('platform error is failed, recorded, and retried next sync',
        () async {
      final fake = FakeBadge()
        ..error = MissingPluginException('no plugin');
      final svc = service(fake, unseen: () => 5);
      final failed = await svc.sync(gate());
      expect(failed.outcome, AppBadgeOutcome.failed);
      expect(failed.error, isA<MissingPluginException>());
      fake.error = null;
      final retry = await svc.sync(gate());
      expect(retry.outcome, AppBadgeOutcome.requested);
      expect(fake.calls, [5, 5]);
    });

    test('default updater uses the app_badge_plus channel, count only, '
        'and never isSupported', () async {
      final methods = <String>[];
      final args = <Object?>[];
      const channel = MethodChannel('app_badge_plus');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        methods.add(call.method);
        args.add(call.arguments);
        return null;
      });
      addTearDown(() {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });
      final svc = AppBadgeService(
        unseenCount: () => 42,
        platform: const PlatformInfo.android(),
        isAppleTvDevice: () => false,
      );
      final result = await svc.sync(gate());
      expect(result.outcome, AppBadgeOutcome.requested);
      // isSupported() on Android erases the badge while probing and
      // false-positives on MIUI; the seam must never call it.
      expect(methods, ['updateBadge']);
      expect(args, [
        {'count': 42},
      ]);
    });
  });

  group('serialization and lifecycle', () {
    test('concurrent operations run in order, never interleaved',
        () async {
      final fake = FakeBadge();
      var unseen = 8;
      final svc = service(fake, unseen: () => unseen);
      fake.gateCompleter = Completer<void>();
      final first = svc.sync(gate());
      final second = svc.sync(gate(profileScope: 'profile-b'));
      final third = svc.clearForLogout();
      // Let the first operation reach the platform. The count is
      // read when an operation runs, not when it is enqueued, so
      // the unseen total only changes after the first is in flight.
      await Future<void>.delayed(Duration.zero);
      expect(fake.calls, [8]);
      unseen = 1;
      fake.gateCompleter!.complete();
      fake.gateCompleter = null;
      expect((await first).outcome, AppBadgeOutcome.requested);
      expect((await second).outcome, AppBadgeOutcome.requested);
      expect((await third).outcome, AppBadgeOutcome.cleared);
      expect(fake.calls, [8, 0, 1, 0]);
    });

    test('disposed service touches nothing', () async {
      final fake = FakeBadge();
      final svc = service(fake)..dispose();
      expect((await svc.sync(gate())).outcome, AppBadgeOutcome.disposed);
      expect(
        (await svc.clearForLogout()).outcome,
        AppBadgeOutcome.disposed,
      );
      expect(fake.calls, isEmpty);
    });

    test('lastResult records the latest outcome honestly', () async {
      final fake = FakeBadge();
      final svc = service(fake, unseen: () => 3);
      expect(svc.lastResult, isNull);
      await svc.sync(gate(isIncognito: true));
      expect(svc.lastResult?.outcome, AppBadgeOutcome.suppressed);
      expect(svc.lastResult?.suppression, AppBadgeSuppression.incognito);
    });

    test('logSummary carries no scope or content detail', () async {
      final fake = FakeBadge();
      final result = await service(fake, unseen: () => 500).sync(
        gate(profileScope: 'secret-account-id'),
      );
      expect(result.logSummary, contains('outcome=requested'));
      expect(result.logSummary, contains('count=99'));
      expect(result.logSummary, contains('capped=true'));
      expect(result.logSummary, isNot(contains('secret-account-id')));
    });
  });
}
