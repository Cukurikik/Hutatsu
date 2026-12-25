// Siklus152 durian: the include gate is read before the per-show
// try, so a gate that throws (profile store not ready) killed the
// whole sweep and escaped to the launch/resume caller. A gate
// error must fail closed for that show only; the rest still check.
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
    dir = await Directory.systemTemp.createTemp('subcheck152');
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

  test('a throwing include gate skips only that show', () async {
    final repo = _Router({'ani:ok|https://ok.test/1': 4});
    final checker = SubscriptionChecker(
      repo,
      store,
      null,
      (sub) {
        if (sub.sourceId == 'ani:bad') {
          throw StateError('profile store not ready');
        }
        return true;
      },
    );

    await checker.checkAll();

    expect(repo.asked, ['ani:ok|https://ok.test/1']);
    final ok = store.all().firstWhere((s) => s.sourceId == 'ani:ok');
    expect(ok.lastCount, 4);
    final bad = store.all().firstWhere((s) => s.sourceId == 'ani:bad');
    expect(bad.lastCount, 1);
  });

  test('gate true/false verdicts are preserved exactly', () async {
    final repo = _Router({
      'ani:bad|https://bad.test/1': 9,
      'ani:ok|https://ok.test/1': 4,
    });
    final checker = SubscriptionChecker(
      repo,
      store,
      null,
      (sub) => sub.sourceId != 'ani:bad',
    );

    await checker.checkAll();

    expect(repo.asked, ['ani:ok|https://ok.test/1']);
    expect(
      store.all().firstWhere((s) => s.sourceId == 'ani:bad').lastCount,
      1,
    );
    expect(
      store.all().firstWhere((s) => s.sourceId == 'ani:ok').lastCount,
      4,
    );
  });

  test('no gate still checks every show', () async {
    final repo = _Router({
      'ani:bad|https://bad.test/1': 2,
      'ani:ok|https://ok.test/1': 4,
    });

    await SubscriptionChecker(repo, store).checkAll();

    expect(repo.asked.length, 2);
    expect(
      store.all().firstWhere((s) => s.sourceId == 'ani:bad').lastCount,
      2,
    );
  });
}
