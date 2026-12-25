import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/alert_digest.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

DigestAlert _alert(String title, {bool reading = false}) => DigestAlert(
  profileId: const ProfileId('p1'),
  title: title,
  number: 3,
  atMs: 100,
  reading: reading,
);

const _policy = DigestPolicy(
  activeProfileId: ProfileId('p1'),
  adultAllowed: true,
);

void main() {
  group('siklus137 digest title sanitize', () {
    test('bidi/newline inner judul sumber tidak lolos ke tray', () {
      final plan = planAlertDigest(
        [_alert('Show\u202eFake\nNew episode')],
        _policy,
      );
      expect(plan.lines.single.title, 'Show Fake New episode');
    });

    test('judul kontrol-only jatuh fallback persis', () {
      final plan = planAlertDigest([_alert('\u202e\u200b\u0007')], _policy);
      expect(plan.lines.single.title, 'New episode');
    });

    test('judul zero-width reading jatuh fallback chapter', () {
      final plan = planAlertDigest(
        [_alert('\u200b\u2060', reading: true)],
        _policy,
      );
      expect(plan.lines.single.title, 'New chapter');
    });

    test('judul sah normal dipertahankan persis', () {
      final plan = planAlertDigest([_alert('  Frieren: Beyond  ')], _policy);
      expect(plan.lines.single.title, 'Frieren: Beyond');
    });
  });
}
