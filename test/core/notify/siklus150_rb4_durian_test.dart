// Siklus150 RB4 durian: init() adalah satu-satunya
// jalur notify publik tersisa tanpa best-effort.
// Initializer/plugin yang throw bocor ke boot
// (checkSubscriptions ikut terlewat) dan ke tap
// detail sesudah store tertulis. Kegagalan harus
// dicatat lalu selesai normal; _inited hanya true
// sesudah sukses supaya panggilan berikut retry.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';

void main() {
  group('siklus150 init best-effort', () {
    test('initializer throw selesai normal tidak bocor', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async => throw StateError('channel dead'),
      );
      await svc.init();
    });

    test('gagal tidak menandai inited, panggilan berikut retry', () async {
      var calls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {
          calls++;
          if (calls == 1) throw StateError('channel dead');
        },
      );
      await svc.init();
      await svc.init();
      expect(calls, 2);
    });

    test('sukses sekali, panggilan berikut tanpa initializer lagi',
        () async {
      var calls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async => calls++,
      );
      await svc.init();
      await svc.init();
      expect(calls, 1);
    });

    test('platform non-mobile tanpa initializer', () async {
      var calls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.linux(),
        initializer: () async => calls++,
      );
      await svc.init();
      expect(calls, 0);
    });
  });
}
