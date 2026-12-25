// Siklus143 RB4 durian: handleLaunch tanpa catch.
// Kegagalan init/plugin launch-details bocor ke
// postFrameCallback unawaited di hutatsu_app dan di
// Android menghentikan pemasangan handler channel
// native + getInitialNotification. Harus best-effort:
// kegagalan dicatat, Android tetap lanjut ke jalur
// native, gate platform persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('siklus143 handleLaunch best-effort', () {
    test('android initializer throw tidak bocor', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async => throw StateError('channel dead'),
      );
      await expectLater(svc.handleLaunch(), completes);
    });

    test('ios initializer throw tidak bocor', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.ios(),
        initializer: () async => throw StateError('channel dead'),
      );
      await expectLater(svc.handleLaunch(), completes);
    });

    test('android init sah, plugin launch-details gagal '
        'tetap selesai normal', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
      );
      await expectLater(svc.handleLaunch(), completes);
    });

    test('platform tanpa permukaan tidak menjalankan init',
        () async {
      var calls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.linux(),
        initializer: () async => calls++,
      );
      await svc.handleLaunch();
      expect(calls, 0);
    });
  });
}
