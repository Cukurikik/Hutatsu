// Siklus157 durian: checkAll reads _store.all() outside the
// per-show try (the outer block is try/finally with no catch),
// so a store read that throws — Hive box not open yet, or a
// corrupt row Subscription.fromMap cannot parse — escapes
// checkAll to the launch/resume caller and kills the sweep.
// A broken store read must fail closed: log, sweep nothing,
// no side effects, and the next sweep can run again.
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

class _FlakyStore extends SubscriptionStore {
  bool broken = true;

  @override
  List<Subscription> all() {
    if (broken) throw StateError('subscription box not open');
    return super.all();
  }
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
  late _FlakyStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('subcheck157');
    Hive.init(dir.path);
    await SubscriptionStore.init();
    store = _FlakyStore();
    await store.add(_sub('ani:bad', 'https://bad.test/1'));
    await store.add(_sub('ani:ok', 'https://ok.test/1'));
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  int countOf(String sourceId) {
    store.broken = false;
    return store.all().firstWhere((s) => s.sourceId == sourceId).lastCount;
  }

  _Router router() => _Router({
    'ani:bad|https://bad.test/1': 3,
    'ani:ok|https://ok.test/1': 4,
  });

  test('a throwing store read stops the sweep fail-closed', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store);

    await checker.checkAll();

    expect(repo.asked, isEmpty);
    expect(countOf('ani:bad'), 1);
    expect(countOf('ani:ok'), 1);
  });

  test('the sweep can run again after a broken store read', () async {
    final repo = router();
    final checker = SubscriptionChecker(repo, store);

    await checker.checkAll();
    expect(repo.asked, isEmpty);

    store.broken = false;
    await checker.checkAll();

    expect(repo.asked.length, 2);
    expect(countOf('ani:bad'), 3);
    expect(countOf('ani:ok'), 4);
  });

  test('a valid store read is preserved exactly', () async {
    store.broken = false;
    final repo = router();
    final checker = SubscriptionChecker(repo, store);

    await checker.checkAll();

    expect(repo.asked.length, 2);
    expect(countOf('ani:bad'), 3);
    expect(countOf('ani:ok'), 4);
  });

  test('an empty store sweeps nothing and completes', () async {
    store.broken = false;
    await store.remove(SourceId('ani:bad'), WebUrl('https://bad.test/1'));
    await store.remove(SourceId('ani:ok'), WebUrl('https://ok.test/1'));
    final repo = router();
    final checker = SubscriptionChecker(repo, store);

    await checker.checkAll();

    expect(repo.asked, isEmpty);
  });
}
