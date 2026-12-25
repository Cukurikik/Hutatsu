// Siklus149 RB4 durian: showSourceUpdates adalah
// satu-satunya jalur tray tersisa tanpa best-effort
// seperti showNewEpisode148/showAlertDigest/
// showMessage. Init/pluginShow yang throw bocor ke
// pemanggil; kegagalan harus dicatat lalu selesai
// normal. Gate Android/count, id stabil, teks statis
// dipertahankan persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';

void main() {
  group('siklus149 showSourceUpdates best-effort', () {
    test('initializer throw selesai normal tidak bocor', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async => throw StateError('channel dead'),
        pluginShow: (id, t, body, details, payload) async {},
      );
      await svc.showSourceUpdates(count: 2);
    });

    test('plugin show throw selesai normal tidak bocor', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async =>
            throw StateError('channel dead'),
      );
      await svc.showSourceUpdates(count: 2);
    });

    test('tampilan sah persis lewat seam', () async {
      final shown = <(int, String, String, String?)>[];
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async {
          shown.add((id, t, body, payload));
        },
      );
      await svc.showSourceUpdates(count: 1);
      await svc.showSourceUpdates(count: 3);
      expect(shown, [
        (90001, 'Source updates available', '1 source has an update', null),
        (90001, 'Source updates available', '3 sources have updates', null),
      ]);
    });

    test('count nol dan platform lain tanpa seam', () async {
      var calls = 0;
      final android = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async => throw StateError('must not run'),
        pluginShow: (id, t, body, details, payload) async => calls++,
      );
      await android.showSourceUpdates(count: 0);
      final linux = NotificationService.withPlatform(
        const PlatformInfo.linux(),
        initializer: () async => throw StateError('must not run'),
        pluginShow: (id, t, body, details, payload) async => calls++,
      );
      await linux.showSourceUpdates(count: 2);
      expect(calls, 0);
    });
  });
}
