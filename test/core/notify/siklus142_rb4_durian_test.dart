// Siklus142 RB4 durian: cancelReleaseAlert adalah
// satu-satunya jalur plugin tanpa seam dan tanpa catch.
// Kegagalan init/cancel bocor ke toggle unsubscribe
// (store sudah terhapus, toast tidak tampil) dan ke loop
// hapus profil (cancel baris sisa + purge sesudahnya
// berhenti). Cancel harus best-effort: kegagalan dicatat
// lalu selesai normal, gate platform + id persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('siklus142 cancelReleaseAlert best-effort', () {
    test('initializer throw tidak bocor ke pemanggil', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async => throw StateError('channel dead'),
      );
      await expectLater(
        svc.cancelReleaseAlert(const EntityNumericId(42)),
        completes,
      );
    });

    test('platform tanpa permukaan selesai normal', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.linux(),
        initializer: () async => throw StateError('must not run'),
      );
      await expectLater(
        svc.cancelReleaseAlert(const EntityNumericId(42)),
        completes,
      );
    });
    test('cancel lewat seam dengan id persis', () async {
      final cancelled = <int>[];
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginCancel: (id) async => cancelled.add(id),
      );
      await svc.cancelReleaseAlert(const EntityNumericId(42));
      expect(cancelled, [42]);
    });

    test('plugin cancel throw tidak bocor ke pemanggil', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginCancel: (id) async => throw StateError('channel dead'),
      );
      await expectLater(
        svc.cancelReleaseAlert(const EntityNumericId(42)),
        completes,
      );
    });

    test('platform tanpa permukaan tidak memanggil seam', () async {
      var calls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.linux(),
        initializer: () async {},
        pluginCancel: (id) async => calls++,
      );
      await svc.cancelReleaseAlert(const EntityNumericId(42));
      expect(calls, 0);
    });
  });
}
