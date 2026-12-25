// Siklus139 RB4 durian: judul tray non-digest showNewEpisode
// adalah teks sumber tak-terpercaya — harus tampil lewat
// kontrak sanitize yang sama dengan digest/InboxLog, judul
// yang sanitize-nya kosong jatuh ke label generik digest,
// dan tampilnya lewat seam pluginShow yang sama dengan
// showMessage supaya bisa dipin jujur.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('siklus139 showNewEpisode judul tray sanitize', () {
    Future<List<(String, String, String?)>> show(
      String title, {
      bool reading = false,
      int episode = 3,
    }) async {
      final shown = <(String, String, String?)>[];
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async {
          shown.add((t, body, payload));
        },
      );
      await svc.showNewEpisode(
        id: const EntityNumericId(7),
        title: title,
        episode: episode,
        payload: 'src|https://example.com/show',
        reading: reading,
      );
      return shown;
    }

    test('bidi/kontrol/zero-width di judul tray dibersihkan', () async {
      final shown = await show('Show\u202eFake\u200b\u0007Name');
      expect(shown, hasLength(1));
      expect(shown.single.$1, 'Show Fake Name');
      expect(shown.single.$2, 'Episode 3 is out');
      expect(shown.single.$3, 'src|https://example.com/show');
    });

    test('whitespace-run judul tray di-collapse dan di-trim', () async {
      final shown = await show('  My\t Show\n  Name  ');
      expect(shown.single.$1, 'My Show Name');
    });

    test('judul kontrol-only jatuh ke label generik episode', () async {
      final shown = await show('\u202e\u200b\u0007');
      expect(shown.single.$1, 'New episode');
    });

    test('judul kosong reading jatuh ke label generik chapter', () async {
      final shown = await show('   ', reading: true, episode: 12);
      expect(shown.single.$1, 'New chapter');
      expect(shown.single.$2, 'Chapter 12 is out');
    });

    test('judul sah tampil persis apa adanya', () async {
      final shown = await show('Frieren: Beyond Journey\'s End');
      expect(shown.single.$1, 'Frieren: Beyond Journey\'s End');
      expect(shown.single.$2, 'Episode 3 is out');
    });
  });
}
