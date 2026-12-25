// Siklus151 RB4 durian: canShowAlerts adalah getter
// publik terakhir jalur notify tanpa best-effort.
// Plugin areNotificationsEnabled/checkPermissions
// invokeMethod bisa throw saat channel mati dan
// bocor ke pemanggil; fallback requestAlertPermission
// bahkan memanggilnya lagi (throw kedua, log ganda).
// Kegagalan harus dicatat lalu false fail-closed,
// sama seperti nilai absen/null existing.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(
    'dexterous.com/flutter/local_notifications',
  );
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  group('siklus151 canShowAlerts best-effort', () {
    test('channel Android throw selesai false tidak bocor', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'channel_dead');
      });
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
      );
      expect(await svc.canShowAlerts, isFalse);
    });

    test('nilai sah Android dipertahankan persis', () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      Object? answer = true;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'areNotificationsEnabled');
        return answer;
      });
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
      );
      expect(await svc.canShowAlerts, isTrue);
      answer = false;
      expect(await svc.canShowAlerts, isFalse);
      answer = null;
      expect(await svc.canShowAlerts, isFalse);
    });

    test('platform non-mobile false tanpa menyentuh channel',
        () async {
      var calls = 0;
      messenger.setMockMethodCallHandler(channel, (call) async {
        calls++;
        return true;
      });
      final svc = NotificationService.withPlatform(
        const PlatformInfo.linux(),
      );
      expect(await svc.canShowAlerts, isFalse);
      expect(calls, 0);
    });
  });
}
