// Siklus146 RB4 durian: showMessage belum best-effort
// seperti jalur tray lain (139-145). Init/gate/pluginShow
// yang throw bocor ke pemanggil (home memanggil tanpa
// try), jadi plugin mati membocorkan error dan pesan
// hilang. Kegagalan harus dicatat lalu selesai normal;
// gate platform, recheck gate, dan tampilan sah
// dipertahankan persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('siklus146 showMessage best-effort', () {
    test('initializer throw tidak bocor ke pemanggil', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async => throw StateError('channel dead'),
        pluginShow: (id, t, body, details, payload) async {},
      );
      await expectLater(
        svc.showMessage(
          id: const EntityNumericId(7),
          title: 'Halo',
          body: 'Isi',
        ),
        completes,
      );
    });

    test('plugin show throw tidak bocor ke pemanggil', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async =>
            throw StateError('channel dead'),
      );
      await expectLater(
        svc.showMessage(
          id: const EntityNumericId(7),
          title: 'Halo',
          body: 'Isi',
        ),
        completes,
      );
    });

    test('gate throw tidak bocor dan tidak menampilkan', () async {
      var calls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async => calls++,
      );
      await expectLater(
        svc.showMessage(
          id: const EntityNumericId(7),
          title: 'Halo',
          body: 'Isi',
          shouldShow: () => throw StateError('gate dead'),
        ),
        completes,
      );
      expect(calls, 0);
    });

    test('pesan sah tampil persis lewat seam', () async {
      final shown = <(int, String, String, String?)>[];
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async {
          shown.add((id, t, body, payload));
        },
      );
      await svc.showMessage(
        id: const EntityNumericId(7),
        title: 'Halo',
        body: 'Isi',
        payload: 'tap-data',
        shouldShow: () => true,
      );
      expect(shown, [(7, 'Halo', 'Isi', 'tap-data')]);
    });

    test('gate tertutup tidak menampilkan', () async {
      var calls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async => calls++,
      );
      await svc.showMessage(
        id: const EntityNumericId(7),
        title: 'Halo',
        body: 'Isi',
        shouldShow: () => false,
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
      await expectLater(
        svc.showMessage(
          id: const EntityNumericId(7),
          title: 'Halo',
          body: 'Isi',
        ),
        completes,
      );
      expect(calls, 0);
    });
  });
}
