// Siklus190 durian: DigestAlert.dedupeKey concatenated the
// raw sourceKey between '|' separators. A sourceKey holding
// '|' (sub.key is sourceId|url; a url/title may carry '|')
// collided with a different subscription whose title held
// the rest, collapsing two shows into one digest line. And
// the raw key was never canonicalised: trim/control/bidi/
// zero-width variants of the same identity, and a
// whitespace-only key versus '' (no identity), failed to
// merge, double-counting one alert. The title side was
// already canonicalised (siklus137); the sourceKey side
// (siklus165) was not.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/alert_digest.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

DigestAlert _alert(
  String title,
  String sourceKey, {
  bool redact = false,
  int atMs = 1000,
}) => DigestAlert(
  profileId: const ProfileId('p1'),
  title: title,
  number: 3,
  atMs: atMs,
  sourceKey: sourceKey,
  redactTitle: redact,
);

const _policy = DigestPolicy(
  activeProfileId: ProfileId('p1'),
  adultAllowed: true,
);

void main() {
  test('separator ambiguity never collapses two subscriptions', () {
    final plan = planAlertDigest(
      [
        _alert('C', 'ani:one|https://one.test/1|b'),
        _alert('b|C', 'ani:one|https://one.test/1'),
      ],
      _policy,
    );
    expect(plan.total, 2);
    expect(plan.lines, hasLength(2));
  });

  test('spoof variants of one identity merge fail-closed', () {
    final plan = planAlertDigest(
      [
        _alert('Same Title', 'ani:one|https://one.test/1'),
        _alert(
          'Same Title',
          ' ani:one\u200b|https://one.test/1\u202e ',
          redact: true,
          atMs: 2000,
        ),
        _alert('Same Title', 'ani:one|https://one.test/1\u0001'),
      ],
      _policy,
    );
    expect(plan.total, 1);
    expect(plan.lines.single.title, 'New episode');
  });

  test('whitespace-only key is no identity, sane keys stay apart', () {
    final legacy = planAlertDigest(
      [_alert('Same Title', ''), _alert('Same Title', '  \u200b ')],
      _policy,
    );
    expect(legacy.total, 1);

    final two = planAlertDigest(
      [
        _alert('Same Title', 'ani:one|https://one.test/1'),
        _alert('Same Title', 'ani:two|https://two.test/1'),
      ],
      _policy,
    );
    expect(two.total, 2);
  });
}
