import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/alert_digest.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

DigestAlert _alert(
  String title, {
  int number = 3,
  int atMs = 100,
  bool reading = false,
  bool isAdult = false,
  bool redactTitle = false,
}) => DigestAlert(
  profileId: const ProfileId('p1'),
  title: title,
  number: number,
  atMs: atMs,
  reading: reading,
  isAdult: isAdult,
  redactTitle: redactTitle,
);

const _policy = DigestPolicy(
  activeProfileId: ProfileId('p1'),
  adultAllowed: true,
);

void main() {
  group('siklus121 alert digest duplicate merge', () {
    test('redacted duplicate wins over clean first copy', () {
      final plan = planAlertDigest(
        [_alert('Secret Show'), _alert('secret show', redactTitle: true)],
        _policy,
      );
      expect(plan.total, 1);
      expect(plan.lines.single.title, 'New episode');
    });

    test('adult duplicate wins over clean first copy', () {
      final plan = planAlertDigest(
        [_alert('Mixed Show'), _alert('Mixed Show', isAdult: true)],
        const DigestPolicy(
          activeProfileId: ProfileId('p1'),
          adultAllowed: false,
        ),
      );
      expect(plan.lines, isEmpty);
      expect(plan.suppressedAdult, 1);
      expect(plan.total, 0);
    });

    test('newest duplicate timestamp orders the merged line', () {
      final plan = planAlertDigest(
        [
          _alert('Merged Show', atMs: 100),
          _alert('Other Show', number: 4, atMs: 150),
          _alert('merged show', atMs: 200),
        ],
        _policy,
      );
      expect(plan.lines.map((l) => l.title), ['Merged Show', 'Other Show']);
      expect(plan.total, 2);
    });

    test('single clean alert is unchanged', () {
      final plan = planAlertDigest([_alert('Clean Show')], _policy);
      expect(plan.lines.single.title, 'Clean Show');
      expect(plan.lines.single.number, 3);
      expect(plan.total, 1);
      expect(plan.suppressedAdult, 0);
    });
  });
}
