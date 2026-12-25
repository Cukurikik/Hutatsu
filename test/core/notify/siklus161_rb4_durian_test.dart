// Siklus161 durian: setCount throws after the alert has
// already shown (or been collected for the digest) and the
// log row is recorded. The throw fell into the per-show
// catch, lastCount stayed stale, and the next sweep
// re-alerted and re-logged the same episode. The checker
// is a singleton, so it remembers the alerted-but-
// unpersisted count in-process: the same (or a smaller)
// count retries only the count write, a larger count is a
// genuine new episode and alerts again.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/notify/alert_digest.dart';
import 'package:hutatsu/core/notify/episode_alert_log.dart';
import 'package:hutatsu/core/notify/subscription_checker.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Router implements CatalogueRepository {
  _Router(this.counts);
  final Map<String, int> counts;

  @override
  Future<List<Episode>> episodes(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    final n = counts['$sourceId|$url'] ?? 0;
    return [
      for (var i = 0; i < n; i++)
        Episode(
          id: EntityId('$i'),
          number: i + 1,
          title: 'Ep $i',
          url: WebUrl('$url/ep/$i'),
        ),
    ];
  }

  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _FlakyStore extends SubscriptionStore {
  int failures = 0;

  @override
  Future<void> setCount(SourceId sourceId, WebUrl url, int count) async {
    if (failures > 0) {
      failures--;
      throw StateError('box broken');
    }
    return super.setCount(sourceId, url, count);
  }
}

class _CountingLog extends EpisodeAlertLog {
  _CountingLog() : super(AnnouncementStore());
  final recorded = <int>[];

  @override
  Future<void> record({
    required SourceId sourceId,
    required WebUrl url,
    required String title,
    required int number,
    required ContentMode mode,
    ImageUrl? cover,
    Map<String, String>? coverHeaders,
    DateTime? at,
  }) async {
    recorded.add(number);
  }
}

Subscription _sub(String sourceId, String url, int lastCount) =>
    Subscription(
      sourceId: SourceId(sourceId),
      url: WebUrl(url),
      title: 'A Show',
      lastCount: lastCount,
      mode: ContentMode.anime,
    );

void main() {
  late Directory dir;
  late _FlakyStore store;
  late _CountingLog log;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('subcheck161');
    Hive.init(dir.path);
    await SubscriptionStore.init();
    store = _FlakyStore();
    log = _CountingLog();
    await store.add(_sub('ani:one', 'https://one.test/1', 1));
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  int countOf(String sourceId) =>
      store.all().firstWhere((s) => s.sourceId == sourceId).lastCount;

  test('setCount throw after alert does not re-alert next sweep',
      () async {
    final repo = _Router({'ani:one|https://one.test/1': 3});
    final checker = SubscriptionChecker(repo, store, log);
    store.failures = 1;

    await checker.checkAll();
    expect(log.recorded, [3]);
    expect(countOf('ani:one'), 1);

    // The box works again: only the count write is retried,
    // the episode the user already saw is not alerted again.
    await checker.checkAll();
    expect(log.recorded, [3]);
    expect(countOf('ani:one'), 3);
  });

  test('permanent setCount failure still alerts a newer count',
      () async {
    final repo = _Router({'ani:one|https://one.test/1': 3});
    final checker = SubscriptionChecker(repo, store, log);
    store.failures = 99;

    await checker.checkAll();
    await checker.checkAll();
    expect(log.recorded, [3]);
    expect(countOf('ani:one'), 1);

    repo.counts['ani:one|https://one.test/1'] = 4;
    await checker.checkAll();
    expect(log.recorded, [3, 4]);
    expect(countOf('ani:one'), 1);
  });

  test('digest collect with setCount throw does not re-collect',
      () async {
    final repo = _Router({'ani:one|https://one.test/1': 3});
    final checker = SubscriptionChecker(repo, store, log)
      ..digestPolicy = () => const DigestPolicy(
        activeProfileId: ProfileId('p1'),
        adultAllowed: true,
      );
    store.failures = 1;

    await checker.checkAll();
    expect(log.recorded, [3]);
    expect(countOf('ani:one'), 1);

    await checker.checkAll();
    expect(log.recorded, [3]);
    expect(countOf('ani:one'), 3);
  });

  test('a successful setCount is preserved exactly', () async {
    final repo = _Router({'ani:one|https://one.test/1': 3});
    final checker = SubscriptionChecker(repo, store, log);

    await checker.checkAll();
    await checker.checkAll();

    expect(log.recorded, [3]);
    expect(countOf('ani:one'), 3);
  });

  test('a seed setCount throw retries the seed without alerting',
      () async {
    await store.add(_sub('ani:seed', 'https://seed.test/1', 0));
    final repo = _Router({
      'ani:one|https://one.test/1': 1,
      'ani:seed|https://seed.test/1': 3,
    });
    final checker = SubscriptionChecker(repo, store, log);
    store.failures = 1;

    await checker.checkAll();
    expect(log.recorded, isEmpty);
    expect(countOf('ani:seed'), 0);

    await checker.checkAll();
    expect(log.recorded, isEmpty);
    expect(countOf('ani:seed'), 3);
  });
}
