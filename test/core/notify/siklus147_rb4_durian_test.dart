// Siklus147 RB4 durian: scheduleReleaseAlert belum
// best-effort seperti jalur tray lain (139-146).
// Init/pluginSchedule yang throw bocor ke pemanggil
// detail (try/finally tanpa catch sesudah baris
// langganan tersimpan), jadi plugin mati membocorkan
// error ke onTap dan toast hilang. Kegagalan harus
// dicatat lalu return false persis kontrak platform
// lampau/tidak didukung; gate platform, gate waktu,
// dan jadwal sah dipertahankan persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('siklus147 scheduleReleaseAlert best-effort', () {
    final future = DateTime.now().toUtc().add(const Duration(days: 1));

    test('initializer throw return false tidak bocor', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async => throw StateError('channel dead'),
        pluginSchedule: (id, t, body, when, details, payload) async {},
      );
      expect(
        await svc.scheduleReleaseAlert(
          id: const EntityNumericId(7),
          title: 'Halo',
          body: 'Isi',
          airsAtUtc: future,
        ),
        isFalse,
      );
    });

    test('plugin schedule throw return false tidak bocor', () async {
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginSchedule: (id, t, body, when, details, payload) async =>
            throw StateError('channel dead'),
      );
      expect(
        await svc.scheduleReleaseAlert(
          id: const EntityNumericId(7),
          title: 'Halo',
          body: 'Isi',
          airsAtUtc: future,
        ),
        isFalse,
      );
    });

    test('jadwal sah return true persis lewat seam', () async {
      final shown = <(int, String, String, DateTime, String?)>[];
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginSchedule: (id, t, body, when, details, payload) async {
          shown.add((id.value, t, body, when, payload));
        },
      );
      expect(
        await svc.scheduleReleaseAlert(
          id: const EntityNumericId(7),
          title: 'Halo',
          body: 'Isi',
          airsAtUtc: future,
          payload: 'tap-data',
        ),
        isTrue,
      );
      expect(shown, [(7, 'Halo', 'Isi', future, 'tap-data')]);
    });

    test('waktu lampau return false tanpa seam', () async {
      var calls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async => throw StateError('must not run'),
        pluginSchedule: (id, t, body, when, details, payload) async =>
            calls++,
      );
      expect(
        await svc.scheduleReleaseAlert(
          id: const EntityNumericId(7),
          title: 'Halo',
          body: 'Isi',
          airsAtUtc: DateTime.now().toUtc().subtract(
            const Duration(days: 1),
          ),
        ),
        isFalse,
      );
      expect(calls, 0);
    });

    test('platform tanpa permukaan return false tanpa seam', () async {
      var calls = 0;
      final svc = NotificationService.withPlatform(
        const PlatformInfo.linux(),
        initializer: () async => throw StateError('must not run'),
        pluginSchedule: (id, t, body, when, details, payload) async =>
            calls++,
      );
      expect(
        await svc.scheduleReleaseAlert(
          id: const EntityNumericId(7),
          title: 'Halo',
          body: 'Isi',
          airsAtUtc: future,
        ),
        isFalse,
      );
      expect(calls, 0);
    });
  });
}
