import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/alert_digest.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

DigestAlert _alert(
  String title, {
  String profile = 'p1',
  int number = 1,
  int atMs = 100,
  bool reading = false,
  bool isAdult = false,
  bool redactTitle = false,
}) => DigestAlert(
  profileId: ProfileId(profile),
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
  group('alert digest planner', () {
    test('groups newest first, caps lines, counts overflow honestly', () {
      final plan = planAlertDigest(
        [
          _alert('Old Show', atMs: 1),
          _alert('New Show', atMs: 9),
          _alert('Mid Show', atMs: 5),
        ],
        const DigestPolicy(
          activeProfileId: ProfileId('p1'),
          adultAllowed: true,
          maxItems: 2,
        ),
      );
      expect(plan.lines.map((l) => l.title), ['New Show', 'Mid Show']);
      expect(plan.overflow, 1);
      expect(plan.total, 3);
    });

    test('another profile is suppressed and never titled', () {
      final plan = planAlertDigest(
        [_alert('Mine'), _alert('Theirs Secret', profile: 'p2')],
        _policy,
      );
      expect(plan.lines.map((l) => l.title), ['Mine']);
      expect(plan.suppressedOtherProfile, 1);
    });

    test('incognito suppresses the whole digest', () {
      final plan = planAlertDigest(
        [_alert('Mine'), _alert('Theirs', profile: 'p2')],
        const DigestPolicy(
          activeProfileId: ProfileId('p1'),
          adultAllowed: true,
          incognito: true,
        ),
      );
      expect(plan.isEmpty, isTrue);
      expect(plan.suppressedIncognito, 2);
    });

    test('adult dropped when not allowed; Kids titles generic', () {
      final plan = planAlertDigest(
        [_alert('Clean Show'), _alert('Adult Show', isAdult: true)],
        const DigestPolicy(
          activeProfileId: ProfileId('p1'),
          adultAllowed: false,
          isKids: true,
        ),
      );
      expect(plan.suppressedAdult, 1);
      expect(plan.lines.single.title, 'New episode');
    });

    test('redacted alert carries a generic title', () {
      final plan = planAlertDigest(
        [_alert('Secret Show', redactTitle: true, reading: true)],
        _policy,
      );
      expect(plan.lines.single.title, 'New chapter');
      expect(plan.lines.single.reading, isTrue);
    });

    test('duplicates collapse by show and number', () {
      final plan = planAlertDigest(
        [_alert('Show', number: 3), _alert('show', number: 3, atMs: 200)],
        _policy,
      );
      expect(plan.total, 1);
    });

    test('empty input plans an empty digest', () {
      final plan = planAlertDigest(const [], _policy);
      expect(plan.isEmpty, isTrue);
      expect(plan.total, 0);
    });
  });
}
