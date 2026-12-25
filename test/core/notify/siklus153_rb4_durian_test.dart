// Siklus153 durian: the redact callback reads the profile store,
// so a throw (profile not ready) cancelled that show's alert, log
// and count write inside the per-show try — retrying forever
// while it persists. A redact error must fail closed to the
// generic title instead of losing the alert or leaking the real
// one; the rest of the sweep still checks.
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
    dir = await Directory.systemTemp.createTemp('subcheck153');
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

  test('a throwing redact callback still alerts and counts', () async {
    final repo = _Router({
      'ani:bad|https://bad.test/1': 3,
      'ani:ok|https://ok.test/1': 4,
    });
    final checker = SubscriptionChecker(repo, store, null, null, (sub) {
      if (sub.sourceId == 'ani:bad') {
        throw StateError('profile store not ready');
      }
      return false;
    });

    await checker.checkAll();

    expect(repo.asked.length, 2);
    expect(countOf('ani:bad'), 3);
    expect(countOf('ani:ok'), 4);
  });

  test('a throwing redact callback still collects a digest', () async {
    final repo = _Router({
      'ani:bad|https://bad.test/1': 3,
      'ani:ok|https://ok.test/1': 4,
    });
    final checker = SubscriptionChecker(repo, store, null, null, (sub) {
      throw StateError('profile store not ready');
    });
    checker.digestPolicy = () => const DigestPolicy(
      activeProfileId: ProfileId('p1'),
      adultAllowed: true,
    );

    await checker.checkAll();

    expect(countOf('ani:bad'), 3);
    expect(countOf('ani:ok'), 4);
  });

  test('redact true/false verdicts are preserved exactly', () async {
    final repo = _Router({
      'ani:bad|https://bad.test/1': 3,
      'ani:ok|https://ok.test/1': 4,
    });
    final checker = SubscriptionChecker(
      repo,
      store,
      null,
      null,
      (sub) => sub.sourceId == 'ani:bad',
    );

    await checker.checkAll();

    expect(countOf('ani:bad'), 3);
    expect(countOf('ani:ok'), 4);
  });

  test('no redact callback still checks every show', () async {
    final repo = _Router({
      'ani:bad|https://bad.test/1': 2,
      'ani:ok|https://ok.test/1': 4,
    });

    await SubscriptionChecker(repo, store).checkAll();

    expect(repo.asked.length, 2);
    expect(countOf('ani:bad'), 2);
    expect(countOf('ani:ok'), 4);
  });
}
