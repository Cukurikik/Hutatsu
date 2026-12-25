import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/alert_digest.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

DigestAlert _alert(
  String title, {
  int number = 3,
  int atMs = 100,
  bool redactTitle = false,
}) => DigestAlert(
  profileId: const ProfileId('p1'),
  title: title,
  number: number,
  atMs: atMs,
  redactTitle: redactTitle,
);

const _policy = DigestPolicy(
  activeProfileId: ProfileId('p1'),
  adultAllowed: true,
);

void main() {
  group('siklus138 digest dedupe/sort sanitized title', () {
    test('judul beda hanya bidi collapse satu baris redact menang', () {
      final plan = planAlertDigest(
        [
          _alert('Show\u202eFake', atMs: 200),
          _alert('Show Fake', atMs: 100, redactTitle: true),
        ],
        _policy,
      );
      expect(plan.lines, hasLength(1));
      expect(plan.lines.single.title, 'New episode');
      expect(plan.overflow, 0);
    });

    test('judul kontrol-only dan kosong collapse fallback satu', () {
      final plan = planAlertDigest(
        [_alert('\u202e\u200b\u0007', atMs: 200), _alert('  ', atMs: 100)],
        _policy,
      );
      expect(plan.lines, hasLength(1));
      expect(plan.lines.single.title, 'New episode');
    });

    test('sort ikut judul tampil bukan awalan kontrol mentah', () {
      final plan = planAlertDigest(
        [_alert('\u0001Zebra'), _alert('Apple')],
        _policy,
      );
      expect(plan.lines.map((l) => l.title), ['Apple', 'Zebra']);
    });

    test('case-insensitive collapse lama dan nomor beda utuh', () {
      final plan = planAlertDigest(
        [
          _alert('Frieren', atMs: 200),
          _alert('  frieren ', atMs: 100),
          _alert('Frieren', number: 4, atMs: 50),
        ],
        _policy,
      );
      expect(plan.lines, hasLength(2));
      expect(plan.lines.map((l) => l.number), [3, 4]);
    });
  });
}
