import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus192 durian: SubscriptionStore._box was a plain Hive.box call — a
// foreign-typed or closed subscriptions box crashed HiveError on every
// read (all/contains/removals/removedAt) and write (add/put/remove/
// clearLocal/setCount). Fail closed: reads empty, writes inert zero-write,
// the foreign box stays untouched and a closed box is never reopened.
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('subscription192');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  const sub = Subscription(
    sourceId: SourceId('src'),
    url: WebUrl('https://one.test/1'),
    title: 'One',
  );

  test('foreign-typed box: reads empty, writes inert, foreign untouched',
      () async {
    final foreign = await Hive.openBox<int>(SubscriptionStore.boxName);
    await foreign.put('keep', 7);
    final store = SubscriptionStore();

    expect(store.all(), isEmpty);
    expect(store.contains(sub.sourceId, sub.url), isFalse);
    expect(store.removals(), isEmpty);
    expect(store.removedAt(sub.sourceId, sub.url), isNull);

    await store.add(sub);
    await store.put(sub);
    await store.remove(sub.sourceId, sub.url);
    await store.applyRemovedAt(sub.sourceId, sub.url, 123);
    await store.clearRemoval(sub.sourceId, sub.url);
    await store.setCount(sub.sourceId, sub.url, 5);
    await store.clearLocal();
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
  });

  test('closed box: reads empty, add reopen persists (semantik siklus200)', () async {
    await SubscriptionStore.init();
    await Hive.box(SubscriptionStore.boxName).close();
    final store = SubscriptionStore();

    expect(store.all(), isEmpty);
    expect(store.contains(sub.sourceId, sub.url), isFalse);
    expect(store.removals(), isEmpty);
    expect(store.removedAt(sub.sourceId, sub.url), isNull);
    await store.add(sub);
    expect(store.all().single.title, 'One');
    await store.remove(sub.sourceId, sub.url);
    expect(store.all(), isEmpty);
    await store.clearLocal();
    expect(Hive.isBoxOpen(SubscriptionStore.boxName), isTrue);
  });

  test('valid subscription round-trips, count, removal and clear', () async {
    await SubscriptionStore.init();
    final store = SubscriptionStore();

    await store.add(sub);
    expect(store.contains(sub.sourceId, sub.url), isTrue);
    expect(store.all().single.title, 'One');
    await store.setCount(sub.sourceId, sub.url, 5);
    expect(store.all().single.lastCount, 5);

    await store.remove(sub.sourceId, sub.url);
    expect(store.all(), isEmpty);
    expect(store.removals().single.sourceId, sub.sourceId);
    expect(store.removedAt(sub.sourceId, sub.url), isNotNull);
    await store.clearRemoval(sub.sourceId, sub.url);
    expect(store.removals(), isEmpty);
    expect(store.removedAt(sub.sourceId, sub.url), isNull);
  });
}
