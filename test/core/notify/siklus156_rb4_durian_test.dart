// Siklus156 durian: expired() calls the isCancelled callback
// unguarded. At the loop head and the digest emit that throw
// escapes checkAll to the launch/resume caller and kills the
// sweep; inside the per-show try it cancels that show's
// alert, log and count and retries forever. A broken cancel
// signal must fail closed: stop the sweep, no side effects.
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
    dir = await Directory.systemTemp.createTemp('subcheck156');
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

  test('a throwing cancel signal stops the sweep fail-closed', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store);

    await checker.checkAll(
      isCancelled: () => throw StateError('cancel signal broken'),
    );

    expect(repo.asked, isEmpty);
    expect(countOf('ani:bad'), 1);
    expect(countOf('ani:ok'), 1);
  });

  test('a cancel signal breaking mid-sweep writes no count', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store);
    var calls = 0;

    await checker.checkAll(
      isCancelled: () {
        calls++;
        if (calls > 1) throw StateError('cancel signal broke mid-sweep');
        return false;
      },
    );

    expect(repo.asked.length, 1);
    expect(countOf('ani:bad'), 1);
    expect(countOf('ani:ok'), 1);
  });

  test('a valid false cancel signal is preserved exactly', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store);

    await checker.checkAll(isCancelled: () => false);

    expect(repo.asked.length, 2);
    expect(countOf('ani:bad'), 3);
    expect(countOf('ani:ok'), 4);
  });

  test('a valid true cancel signal stops before any fetch', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store);

    await checker.checkAll(isCancelled: () => true);

    expect(repo.asked, isEmpty);
    expect(countOf('ani:bad'), 1);
    expect(countOf('ani:ok'), 1);
  });

  test('a past deadline still stops before any fetch', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store);

    await checker.checkAll(
      deadline: DateTime.now().subtract(const Duration(seconds: 1)),
    );

    expect(repo.asked, isEmpty);
    expect(countOf('ani:bad'), 1);
    expect(countOf('ani:ok'), 1);
  });
}
