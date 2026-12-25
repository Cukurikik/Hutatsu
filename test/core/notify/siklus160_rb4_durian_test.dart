// Siklus160 durian: expired() is re-checked after the alert
// has already shown (or been collected for the digest) and
// again after the log write, before setCount. A deadline or
// cancel landing during the notification/log awaits therefore
// cancels the log and the count write for an alert the user
// already saw, so the next sweep re-alerts the same episode.
// Once the alert is out, record+setCount are completion
// bookkeeping and must finish; the expired gates before the
// fetch, before the alert and at digest emit stay exact.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/notify/alert_digest.dart';
import 'package:hutatsu/core/notify/subscription_checker.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/repository/catalogue_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Router implements CatalogueRepository {
  _Router(this.counts);
  final Map<String, int> counts;
  final asked = <String>[];

  @override
  Future<List<Episode>> episodes(
    WebUrl url, {
    String category = 'sub',
    SourceId? sourceId,
  }) async {
    asked.add('$sourceId|$url');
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

Subscription _sub(String sourceId, String url) => Subscription(
  sourceId: SourceId(sourceId),
  url: WebUrl(url),
  title: 'A Show',
  lastCount: 1,
  mode: ContentMode.anime,
);

void main() {
  late Directory dir;
  late SubscriptionStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('subcheck160');
    Hive.init(dir.path);
    await SubscriptionStore.init();
    store = SubscriptionStore();
    await store.add(_sub('ani:one', 'https://one.test/1'));
    await store.add(_sub('ani:two', 'https://two.test/1'));
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  int countOf(String sourceId) =>
      store.all().firstWhere((s) => s.sourceId == sourceId).lastCount;

  _Router router() => _Router({
    'ani:one|https://one.test/1': 3,
    'ani:two|https://two.test/1': 4,
  });

  // expired() reads, one subscription, alert path: loop head,
  // after fetch, before alert, after alert (before log), after
  // log (before setCount). Cancelling only from a given read
  // onwards models the deadline landing at that exact await.
  bool Function() cancelFrom(int read) {
    var calls = 0;
    return () {
      calls++;
      return calls >= read;
    };
  }

  test('cancel after the alert still writes the count', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store);

    await checker.checkAll(isCancelled: cancelFrom(4));

    // The first alert already showed; its count must advance or
    // the next sweep alerts the same episode again. The sweep
    // still stops: the second show is never fetched.
    expect(countOf('ani:one'), 3);
    expect(repo.asked.length, 1);
    expect(countOf('ani:two'), 1);
  });

  test('a fresh-subscribe seed still honours the deadline', () async {
    await store.add(
      Subscription(
        sourceId: const SourceId('ani:seed'),
        url: const WebUrl('https://seed.test/1'),
        title: 'Seed Show',
        lastCount: 0,
        mode: ContentMode.anime,
      ),
    );
    final repo = _Router({'ani:seed|https://seed.test/1': 3});
    final checker = SubscriptionChecker(
      repo,
      store,
      null,
      (sub) => sub.sourceId == 'ani:seed',
    );

    // Cancel lands after the seed fetch: the first expired()
    // read past the fetch (after-fetch gate) still passes, the
    // seed count gate sees the cancel. No alert fires for a
    // seed, so the deadline still stops the count write.
    var readsPastFetch = 0;
    await checker.checkAll(
      isCancelled: () =>
          repo.asked.isNotEmpty && ++readsPastFetch > 1,
    );

    expect(repo.asked.length, 1);
    expect(countOf('ani:seed'), 0);
  });

  test('cancel after digest collect still writes the count', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store)
      ..digestPolicy = () => const DigestPolicy(
        activeProfileId: ProfileId('p1'),
        adultAllowed: true,
      );

    await checker.checkAll(isCancelled: cancelFrom(4));

    expect(countOf('ani:one'), 3);
    expect(repo.asked.length, 1);
    expect(countOf('ani:two'), 1);
  });

  test('a valid false cancel signal is preserved exactly', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store);

    await checker.checkAll(isCancelled: () => false);

    expect(repo.asked.length, 2);
    expect(countOf('ani:one'), 3);
    expect(countOf('ani:two'), 4);
  });

  test('cancel before any alert writes no count', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store);

    await checker.checkAll(isCancelled: () => true);

    expect(repo.asked, isEmpty);
    expect(countOf('ani:one'), 1);
    expect(countOf('ani:two'), 1);
  });
}
