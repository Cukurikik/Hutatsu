// Siklus155 durian: the smart-download hook runs inside the
// per-show try before the alert, log and count write, so a
// throwing hook cancelled that show's notification and count
// and retried forever. A smart-download failure must never
// hold the alert hostage; the rest of the sweep still checks.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/episode.dart';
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
    dir = await Directory.systemTemp.createTemp('subcheck155');
    Hive.init(dir.path);
    await SubscriptionStore.init();
    store = SubscriptionStore();
    await store.add(_sub('ani:bad', 'https://bad.test/1'));
    await store.add(_sub('ani:ok', 'https://ok.test/1'));
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  int countOf(String sourceId) =>
      store.all().firstWhere((s) => s.sourceId == sourceId).lastCount;

  _Router router() => _Router({
    'ani:bad|https://bad.test/1': 3,
    'ani:ok|https://ok.test/1': 4,
  });

  test('a throwing smart hook still alerts and counts', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store);
    final hooked = <String>[];
    checker.onEpisodes = (sub, eps) {
      hooked.add('${sub.sourceId}:${eps.length}');
      if (sub.sourceId == 'ani:bad') {
        throw StateError('smart planner not ready');
      }
    };

    await checker.checkAll();

    expect(repo.asked.length, 2);
    expect(hooked, ['ani:bad:3', 'ani:ok:4']);
    expect(countOf('ani:bad'), 3);
    expect(countOf('ani:ok'), 4);
  });

  test('a valid smart hook is preserved exactly', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store);
    final hooked = <String>[];
    checker.onEpisodes = (sub, eps) =>
        hooked.add('${sub.sourceId}:${eps.length}');

    await checker.checkAll();

    expect(hooked, ['ani:bad:3', 'ani:ok:4']);
    expect(countOf('ani:bad'), 3);
    expect(countOf('ani:ok'), 4);
  });

  test('notifySmart false never calls the hook', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store);
    var calls = 0;
    checker.onEpisodes = (sub, eps) {
      calls++;
      throw StateError('must not run in background');
    };

    await checker.checkAll(notifySmart: false);

    expect(calls, 0);
    expect(countOf('ani:bad'), 3);
    expect(countOf('ani:ok'), 4);
  });

  test('no smart hook keeps per-show alerts', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store);

    await checker.checkAll();

    expect(countOf('ani:bad'), 3);
    expect(countOf('ani:ok'), 4);
  });
}
