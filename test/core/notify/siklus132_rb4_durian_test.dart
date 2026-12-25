import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/alert_digest.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

DigestAlert _alert(
  String title, {
  int number = 1,
  int atMs = 100,
  bool isAdult = false,
  bool redactTitle = false,
}) => DigestAlert(
  profileId: const ProfileId('p1'),
  title: title,
  number: number,
  atMs: atMs,
  isAdult: isAdult,
  redactTitle: redactTitle,
);

void main() {
  group('siklus132 rb4 durian alert digest duplicate merge', () {
    test('redacted duplicate wins over earlier clean duplicate', () {
      final plan = planAlertDigest(
        [
          _alert('Secret Show', atMs: 100),
          _alert('Secret Show', atMs: 200, redactTitle: true),
        ],
        const DigestPolicy(
          activeProfileId: ProfileId('p1'),
          adultAllowed: true,
        ),
      );
      expect(plan.total, 1);
      expect(plan.lines.single.title, 'New episode');
    });

    test('adult duplicate suppresses earlier clean duplicate', () {
      final plan = planAlertDigest(
        [
          _alert('Mixed Show', atMs: 100),
          _alert('Mixed Show', atMs: 200, isAdult: true),
        ],
        const DigestPolicy(
          activeProfileId: ProfileId('p1'),
          adultAllowed: false,
        ),
      );
      expect(plan.lines, isEmpty);
      expect(plan.suppressedAdult, 1);
    });

    test('newest duplicate time decides digest order', () {
      final plan = planAlertDigest(
        [
          _alert('Dup Show', atMs: 10),
          _alert('Mid Show', atMs: 50),
          _alert('Dup Show', atMs: 90),
        ],
        const DigestPolicy(
          activeProfileId: ProfileId('p1'),
          adultAllowed: true,
        ),
      );
      expect(plan.lines.map((l) => l.title), ['Dup Show', 'Mid Show']);
    });

    test('valid single and identical duplicates unchanged', () {
      final plan = planAlertDigest(
        [_alert('Clean Show'), _alert('clean show', atMs: 200)],
        const DigestPolicy(
          activeProfileId: ProfileId('p1'),
          adultAllowed: true,
        ),
      );
      expect(plan.total, 1);
      expect(plan.lines.single.title, 'Clean Show'); // first title wins (main/yuzu121), newest time only orders
      expect(plan.suppressedAdult, 0);
    });
  });
}
