// Siklus148 RB4 durian: showNewEpisode belum
// best-effort seperti jalur tray lain (digest,
// showMessage, scheduleReleaseAlert147).
// Init/pluginShow yang throw bocor ke catch
// per-sub subscription_checker sehingga log dan
// setCount sesudahnya hilang dan episode yang
// sama alert ulang tiap sweep. Kegagalan harus
// dicatat lalu selesai normal; gate platform,
// sanitize judul, dan tampilan sah dipertahankan
// persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('siklus148 showNewEpisode best-effort', () {
    test('initializer throw selesai normal tidak bocor', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async => throw StateError('channel dead'),
        pluginShow: (id, t, body, details, payload) async {},
      );
      await svc.showNewEpisode(
        id: const EntityNumericId(7),
        title: 'Halo',
        episode: 3,
      );
    });

    test('plugin show throw selesai normal tidak bocor', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async =>
            throw StateError('channel dead'),
      );
      await svc.showNewEpisode(
        id: const EntityNumericId(7),
        title: 'Halo',
        episode: 3,
      );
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
      await svc.showNewEpisode(
        id: const EntityNumericId(7),
        title: 'Halo',
        episode: 3,
        payload: 'src|url',
      );
      expect(shown, [(7, 'Halo', 'Episode 3 is out', 'src|url')]);
    });

    test('judul kosong sanitize label generik reading', () async {
      final shown = <(String, String)>[];
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async {
          shown.add((t, body));
        },
      );
      await svc.showNewEpisode(
        id: const EntityNumericId(7),
        title: '   ',
        episode: 5,
        reading: true,
      );
      expect(shown, [('New chapter', 'Chapter 5 is out')]);
    });

    test('platform tanpa permukaan tanpa seam', () async {
      var calls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.linux(),
        initializer: () async => throw StateError('must not run'),
        pluginShow: (id, t, body, details, payload) async => calls++,
      );
      await svc.showNewEpisode(
        id: const EntityNumericId(7),
        title: 'Halo',
        episode: 3,
      );
      expect(calls, 0);
    });
  });
}
