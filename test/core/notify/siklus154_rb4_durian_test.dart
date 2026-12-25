// Siklus154 durian: the digest-policy callback reads the profile
// store, so a throw (profile not ready) cancelled that show's
// alert, log and count write at collect time inside the per-show
// try, and escaped checkAll entirely at emit time — the digest
// lost for good because the counts were already written. A policy
// error must fall back to the redacted per-show alert at collect
// time and skip the digest fail-closed at emit time; the rest of
// the sweep still checks.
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
    dir = await Directory.systemTemp.createTemp('subcheck154');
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

  test('a throwing digest policy still alerts and counts', () async {
    final repo = _Router({
      'ani:bad|https://bad.test/1': 3,
      'ani:ok|https://ok.test/1': 4,
    });
    final checker = SubscriptionChecker(repo, store);
    checker.digestPolicy = () =>
        throw StateError('profile store not ready');

    await checker.checkAll();

    expect(repo.asked.length, 2);
    expect(countOf('ani:bad'), 3);
    expect(countOf('ani:ok'), 4);
  });

  test('a digest policy throwing at emit does not escape', () async {
    final repo = _Router({
      'ani:bad|https://bad.test/1': 3,
      'ani:ok|https://ok.test/1': 4,
    });
    final checker = SubscriptionChecker(repo, store);
    var calls = 0;
    checker.digestPolicy = () {
      calls++;
      // Collect reads (one per alerting show) succeed; the emit
      // re-read is the one that lands on a broken profile store.
      if (calls > 2) throw StateError('profile store not ready');
      return const DigestPolicy(
        activeProfileId: ProfileId('p1'),
        adultAllowed: true,
      );
    };

    await checker.checkAll();

    expect(countOf('ani:bad'), 3);
    expect(countOf('ani:ok'), 4);
  });

  test('a valid digest policy is preserved exactly', () async {
    final repo = _Router({
      'ani:bad|https://bad.test/1': 3,
      'ani:ok|https://ok.test/1': 4,
    });
    final checker = SubscriptionChecker(repo, store);
    checker.digestPolicy = () => const DigestPolicy(
      activeProfileId: ProfileId('p1'),
      adultAllowed: true,
    );

    await checker.checkAll();

    expect(countOf('ani:bad'), 3);
    expect(countOf('ani:ok'), 4);
  });

  test('no digest policy keeps per-show alerts', () async {
    final repo = _Router({
      'ani:bad|https://bad.test/1': 3,
      'ani:ok|https://ok.test/1': 4,
    });
    final checker = SubscriptionChecker(repo, store);

    await checker.checkAll();

    expect(countOf('ani:bad'), 3);
    expect(countOf('ani:ok'), 4);
  });
}
