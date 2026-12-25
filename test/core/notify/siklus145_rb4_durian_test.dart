// Siklus145 RB4 durian: showAlertDigest belum
// best-effort seperti cancelReleaseAlert (142) dan
// handleLaunch (143). Init/pluginShow yang throw bocor
// ke pemanggil sweep (subscription_checker memanggil
// digest di akhir sweep tanpa try, sesudah setCount
// persisten), jadi plugin mati membocorkan error dan
// digest hilang. Kegagalan harus dicatat lalu selesai
// normal; plan kosong, gate platform, dan tampilan sah
// dipertahankan persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/alert_digest.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';

void main() {
  group('siklus145 showAlertDigest best-effort', () {
    DigestPlan plan() => const DigestPlan(
          lines: [
            DigestLine(title: 'My Show', number: 3, reading: false),
          ],
          overflow: 0,
          suppressedOtherProfile: 0,
          suppressedAdult: 0,
          suppressedIncognito: 0,
        );

    test('initializer throw tidak bocor ke pemanggil', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async => throw StateError('channel dead'),
        pluginShow: (id, t, body, details, payload) async {},
      );
      await expectLater(svc.showAlertDigest(plan()), completes);
    });

    test('plugin show throw tidak bocor ke pemanggil', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async =>
            throw StateError('channel dead'),
      );
      await expectLater(svc.showAlertDigest(plan()), completes);
    });

    test('plan sah tampil persis lewat seam', () async {
      final shown = <(int, String, String, String?)>[];
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async {
          shown.add((id, t, body, payload));
        },
      );
      await svc.showAlertDigest(plan());
      expect(shown, hasLength(1));
      expect(shown.single.$1, 90002);
      expect(shown.single.$2, '1 new release');
      expect(shown.single.$3, 'My Show — Episode 3 is out');
      expect(shown.single.$4, isNull);
    });

    test('plan kosong diam walau initializer throw', () async {
      var calls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async => throw StateError('must not run'),
        pluginShow: (id, t, body, details, payload) async => calls++,
      );
      await expectLater(
        svc.showAlertDigest(
          const DigestPlan(
            lines: [],
            overflow: 0,
            suppressedOtherProfile: 0,
            suppressedAdult: 0,
            suppressedIncognito: 0,
          ),
        ),
        completes,
      );
      expect(calls, 0);
    });

    test('platform tanpa permukaan tidak memanggil seam', () async {
      var calls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.linux(),
        initializer: () async => throw StateError('must not run'),
        pluginShow: (id, t, body, details, payload) async => calls++,
      );
      await expectLater(svc.showAlertDigest(plan()), completes);
      expect(calls, 0);
    });
  });
}
