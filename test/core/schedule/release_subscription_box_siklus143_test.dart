import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/schedule/release_subscription_store.dart';

ReleaseSubscription sub() => ReleaseSubscription(
      owner: 'o1',
      profileId: 'p1',
      sourceId: 's1',
      url: 'https://example.invalid/title',
      episode: 3,
      airsAtUtc: DateTime.utc(2026, 12, 24),
      source: 'src',
      isAdult: false,
      createdAtMs: 7,
    );

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('relsub143');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed release_subscriptions fails closed, zero writes',
      () async {
    final foreign =
        await Hive.openBox<String>(ReleaseSubscriptionStore.boxName);
    await foreign.put('k', 'v');
    final store = ReleaseSubscriptionStore();
    expect(store.get('o1', 'p1', 's1', sub().url), isNull);
    expect(store.allFor('o1', 'p1'), isEmpty);
    await store.put(sub());
    await store.remove('o1', 'p1', 's1', sub().url);
    expect(await store.forgetProfile('o1', 'p1'), isEmpty);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });

  test('closed release_subscriptions reads empty, writes never throw',
      () async {
    final store = ReleaseSubscriptionStore();
    expect(store.get('o1', 'p1', 's1', sub().url), isNull);
    expect(store.allFor('o1', 'p1'), isEmpty);
    await store.put(sub());
    await store.remove('o1', 'p1', 's1', sub().url);
  });

  test('Object release_subscriptions is read written and removed', () async {
    await Hive.openBox<Object>(ReleaseSubscriptionStore.boxName);
    final store = ReleaseSubscriptionStore();
    await store.put(sub());
    expect(store.get('o1', 'p1', 's1', sub().url)?.episode, 3);
    expect(store.allFor('o1', 'p1').single.url, sub().url);
    expect(store.allFor('other', 'p1'), isEmpty);
    await store.remove('o1', 'p1', 's1', sub().url);
    expect(store.allFor('o1', 'p1'), isEmpty);
  });

  test('dynamic release_subscriptions is read and written', () async {
    await Hive.openBox<dynamic>(ReleaseSubscriptionStore.boxName);
    final store = ReleaseSubscriptionStore();
    await store.put(sub());
    expect(store.contains('o1', 'p1', 's1', sub().url), isTrue);
  });
}
