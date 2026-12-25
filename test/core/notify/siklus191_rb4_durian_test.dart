// Siklus191 durian: EpisodeAlertLog.idFor concatenated the raw
// sourceId and url between '|' separators. A '|' inside either
// component (a url may carry one; the id/url wrappers validate
// nothing) made two different subscriptions share one
// announcement id: the second alert was swallowed by
// saveNew/has, and deleting one tombstoned the other.
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('separator ambiguity never shares one announcement id', () {
    expect(
      EpisodeAlertLog.idFor(
        const SourceId('ani:one|https://one.test/1'),
        const WebUrl('b'),
        3,
      ),
      isNot(
        EpisodeAlertLog.idFor(
          const SourceId('ani:one'),
          const WebUrl('https://one.test/1|b'),
          3,
        ),
      ),
    );
    expect(
      EpisodeAlertLog.idFor(const SourceId('a|b'), const WebUrl('c'), 1),
      isNot(
        EpisodeAlertLog.idFor(const SourceId('a'), const WebUrl('b|c'), 1),
      ),
    );
  });

  test('pipe-free identities keep the legacy id exactly', () {
    expect(
      EpisodeAlertLog.idFor(
        const SourceId('ani:one'),
        const WebUrl('https://one.test/1'),
        3,
      ),
      'ep:ani:one|https://one.test/1|3',
    );
  });

  test('same pipe identity is stable, number still separates', () {
    final a = EpisodeAlertLog.idFor(
      const SourceId('a|b'),
      const WebUrl('https://x.test/?q=1|2'),
      3,
    );
    expect(
      a,
      EpisodeAlertLog.idFor(
        const SourceId('a|b'),
        const WebUrl('https://x.test/?q=1|2'),
        3,
      ),
    );
    expect(
      a,
      isNot(
        EpisodeAlertLog.idFor(
          const SourceId('a|b'),
          const WebUrl('https://x.test/?q=1|2'),
          4,
        ),
      ),
    );
    expect(
      a,
      isNot(
        EpisodeAlertLog.idFor(
          const SourceId('a'),
          const WebUrl('b|https://x.test/?q=1|2'),
          3,
        ),
      ),
    );
  });
}
