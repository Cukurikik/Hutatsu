// Siklus140 RB4 durian: judul tray terjadwal
// scheduleReleaseAlert adalah teks sumber tak-terpercaya
// (itemTitle/detail.title hanya di-trim pemanggil) — harus
// tampil lewat kontrak sanitize yang sama dengan
// digest/InboxLog/showNewEpisode, judul yang sanitize-nya
// kosong jatuh ke fallback Hutatsu, dan penjadwalan lewat
// seam pluginSchedule persis pola pluginShow supaya bisa
// dipin jujur. Body l10n pemanggil tidak disentuh.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('siklus140 scheduleReleaseAlert judul tray sanitize', () {
    Future<(bool, List<(String, String, String?)>)> schedule(
      String title, {
      DateTime? airsAtUtc,
    }) async {
      final scheduled = <(String, String, String?)>[];
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginSchedule: (id, t, body, when, details, payload) async {
          scheduled.add((t, body, payload));
        },
      );
      final ok = await svc.scheduleReleaseAlert(
        id: const EntityNumericId(11),
        title: title,
        body: 'Episode 4 is out now',
        airsAtUtc:
            airsAtUtc ??
            DateTime.now().toUtc().add(const Duration(hours: 2)),
        payload: 'src|https://example.com/show',
      );
      return (ok, scheduled);
    }

    test('bidi/kontrol/zero-width di judul terjadwal dibersihkan', () async {
      final (ok, scheduled) = await schedule('Show\u202eFake\u200b\u0007Name');
      expect(ok, isTrue);
      expect(scheduled, hasLength(1));
      expect(scheduled.single.$1, 'Show Fake Name');
      expect(scheduled.single.$2, 'Episode 4 is out now');
      expect(scheduled.single.$3, 'src|https://example.com/show');
    });

    test('whitespace-run judul terjadwal di-collapse dan di-trim', () async {
      final (_, scheduled) = await schedule('  My\t Show\n  Name  ');
      expect(scheduled.single.$1, 'My Show Name');
    });

    test('judul kontrol-only jatuh ke fallback Hutatsu', () async {
      final (_, scheduled) = await schedule('\u202e\u200b\u0007');
      expect(scheduled.single.$1, 'Hutatsu');
    });

    test('judul kosong jatuh ke fallback Hutatsu', () async {
      final (_, scheduled) = await schedule('   ');
      expect(scheduled.single.$1, 'Hutatsu');
    });

    test('judul sah tampil persis apa adanya', () async {
      final (_, scheduled) = await schedule("Frieren: Beyond Journey's End");
      expect(scheduled.single.$1, "Frieren: Beyond Journey's End");
      expect(scheduled.single.$2, 'Episode 4 is out now');
    });

    test('instant lewat tetap false dan tidak menjadwalkan', () async {
      final (ok, scheduled) = await schedule(
        'Show Name',
        airsAtUtc: DateTime.now().toUtc().subtract(
          const Duration(hours: 1),
        ),
      );
      expect(ok, isFalse);
      expect(scheduled, isEmpty);
    });
  });
}
