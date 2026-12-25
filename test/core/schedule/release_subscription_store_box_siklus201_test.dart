import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/schedule/release_subscription_store.dart';

ReleaseSubscription _sub({String owner = 'o1', String profileId = 'p1'}) =>
    ReleaseSubscription(
      owner: owner,
      profileId: profileId,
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
  late ReleaseSubscriptionStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('relsub201');
    Hive.init(dir.path);
    store = ReleaseSubscriptionStore();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed release_subscriptions fails closed zero-write',
      () async {
    final foreign =
        await Hive.openBox<String>(ReleaseSubscriptionStore.boxName);
    await foreign.put('k', 'v');
    await ReleaseSubscriptionStore.init();
    expect(store.get('o1', 'p1', 's1', _sub().url), isNull);
    expect(store.contains('o1', 'p1', 's1', _sub().url), isFalse);
    expect(store.allFor('o1', 'p1'), isEmpty);
    await store.put(_sub());
    await store.remove('o1', 'p1', 's1', _sub().url);
    expect(await store.forgetProfile('o1', 'p1'), isEmpty);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });

  test('mistyped release rows default then overwritten', () async {
    final box =
        await Hive.openBox<dynamic>(ReleaseSubscriptionStore.boxName);
    await box.put('o1|p1|s1|${_sub().url}', 'bukan-map');
    await box.put('rusak', {'owner': 42, 'episode': 'tiga'});
    expect(store.get('o1', 'p1', 's1', _sub().url), isNull);
    expect(store.allFor('o1', 'p1'), isEmpty);
    await store.put(_sub());
    expect(store.get('o1', 'p1', 's1', _sub().url)?.episode, 3);
    expect(store.allFor('o1', 'p1').single.url, _sub().url);
  });

  test('Object release_subscriptions read written removed, isolated',
      () async {
    await Hive.openBox<Object>(ReleaseSubscriptionStore.boxName);
    await store.put(_sub());
    await store.put(_sub(profileId: 'p2'));
    expect(store.get('o1', 'p1', 's1', _sub().url)?.episode, 3);
    expect(store.allFor('o1', 'p1').single.profileId, 'p1');
    expect(store.allFor('other', 'p1'), isEmpty);
    final forgotten = await store.forgetProfile('o1', 'p1');
    expect(forgotten.single.profileId, 'p1');
    expect(store.allFor('o1', 'p1'), isEmpty);
    expect(store.allFor('o1', 'p2').single.profileId, 'p2');
    await store.remove('o1', 'p2', 's1', _sub().url);
    expect(store.allFor('o1', 'p2'), isEmpty);
  });

  test('Object? release_subscriptions read and written', () async {
    await Hive.openBox<Object?>(ReleaseSubscriptionStore.boxName);
    await store.put(_sub());
    expect(store.contains('o1', 'p1', 's1', _sub().url), isTrue);
    expect(store.allFor('o1', 'p1').single.episode, 3);
  });

  test('closed release_subscriptions reopened on write and persists',
      () async {
    expect(store.get('o1', 'p1', 's1', _sub().url), isNull);
    expect(store.allFor('o1', 'p1'), isEmpty);
    await store.put(_sub());
    expect(Hive.isBoxOpen(ReleaseSubscriptionStore.boxName), isTrue);
    expect(store.get('o1', 'p1', 's1', _sub().url)?.episode, 3);
    await Hive.box<dynamic>(ReleaseSubscriptionStore.boxName).close();
    expect(store.allFor('o1', 'p1'), isEmpty);
    await ReleaseSubscriptionStore.init();
    expect(store.allFor('o1', 'p1').single.episode, 3);
  });
}
