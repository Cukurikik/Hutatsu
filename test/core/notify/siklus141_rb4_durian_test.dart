// Siklus141 RB4 durian: showAlertDigest dan
// showSourceUpdates adalah dua jalur tray tersisa yang
// bypass seam pluginShow, jadi tampilan tray keduanya
// tidak bisa dipin jujur. DigestPlan publik juga bisa
// dibangun tanpa planAlertDigest, sehingga judul baris
// bidi/kontrol/zero-width tampil mentah di body digest;
// display harus sanitize ulang (idempoten untuk keluaran
// planner) dengan fallback label generik bila kosong.
// Teks statis source-updates dan nilai sah dipertahankan
// persis.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/alert_digest.dart';
import 'package:hutatsu/core/notify/notification_service.dart';
import 'package:hutatsu/core/platform/platform_info.dart';

void main() {
  group('siklus141 digest+source tray lewat pluginShow', () {
    Future<List<(int, String, String, String?)>> showDigest(
      DigestPlan plan,
    ) async {
      final shown = <(int, String, String, String?)>[];
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async {
          shown.add((id, t, body, payload));
        },
      );
      await svc.showAlertDigest(plan);
      return shown;
    }

    DigestPlan plan(List<DigestLine> lines, {int overflow = 0}) =>
        DigestPlan(
          lines: lines,
          overflow: overflow,
          suppressedOtherProfile: 0,
          suppressedAdult: 0,
          suppressedIncognito: 0,
        );

    test('bidi/kontrol/zero-width judul baris digest dibersihkan',
        () async {
      final shown = await showDigest(
        plan(const [
          DigestLine(
            title: 'Show\u202eFake\u200b\u0007Name',
            number: 3,
            reading: false,
          ),
        ]),
      );
      expect(shown, hasLength(1));
      expect(shown.single.$1, 90002);
      expect(shown.single.$2, '1 new release');
      expect(shown.single.$3, 'Show Fake Name — Episode 3 is out');
      expect(shown.single.$4, isNull);
    });

    test('whitespace-run collapse, chapter dan overflow persis',
        () async {
      final shown = await showDigest(
        plan(
          const [
            DigestLine(
              title: '  My\t Show\n  Name  ',
              number: 12,
              reading: true,
            ),
            DigestLine(title: 'Other Show', number: 4, reading: false),
          ],
          overflow: 2,
        ),
      );
      expect(shown.single.$2, '4 new releases');
      expect(
        shown.single.$3,
        'My Show Name — Chapter 12 is out\n'
        'Other Show — Episode 4 is out\n'
        '+2 more',
      );
    });

    test('judul kontrol-only jatuh ke label generik per reading',
        () async {
      final shown = await showDigest(
        plan(const [
          DigestLine(title: '\u202e\u200b\u0007', number: 5, reading: false),
          DigestLine(title: '   ', number: 6, reading: true),
        ]),
      );
      expect(shown.single.$2, '2 new releases');
      expect(
        shown.single.$3,
        'New episode — Episode 5 is out\n'
        'New chapter — Chapter 6 is out',
      );
    });

    test('judul sah keluaran planner tampil persis apa adanya',
        () async {
      final shown = await showDigest(
        plan(const [
          DigestLine(
            title: "Frieren: Beyond Journey's End",
            number: 7,
            reading: false,
          ),
        ]),
      );
      expect(
        shown.single.$3,
        "Frieren: Beyond Journey's End — Episode 7 is out",
      );
    });

    test('plan kosong tidak menampilkan apa pun', () async {
      final shown = await showDigest(plan(const []));
      expect(shown, isEmpty);
    });

    test('source updates tunggal lewat seam persis', () async {
      final shown = <(int, String, String, String?)>[];
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async {
          shown.add((id, t, body, payload));
        },
      );
      await svc.showSourceUpdates(count: 1);
      expect(shown, hasLength(1));
      expect(shown.single.$1, 90001);
      expect(shown.single.$2, 'Source updates available');
      expect(shown.single.$3, '1 source has an update');
      expect(shown.single.$4, isNull);
    });

    test('source updates jamak persis, count nol diam', () async {
      final shown = <(int, String, String, String?)>[];
      final svc = NotificationService.withPlatform(
        const PlatformInfo.android(),
        initializer: () async {},
        pluginShow: (id, t, body, details, payload) async {
          shown.add((id, t, body, payload));
        },
      );
      await svc.showSourceUpdates(count: 0);
      expect(shown, isEmpty);
      await svc.showSourceUpdates(count: 3);
      expect(shown, hasLength(1));
      expect(shown.single.$3, '3 sources have updates');
    });
  });
}
