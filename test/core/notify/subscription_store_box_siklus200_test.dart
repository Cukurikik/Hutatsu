import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Subscription _sub() => const Subscription(
      sourceId: SourceId('src'),
      url: WebUrl('https://example.test/show'),
      title: 'Show',
    );

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('subs200');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed subscriptions fails closed, zero writes', () async {
    final foreign = await Hive.openBox<List>(SubscriptionStore.boxName);
    await foreign.put('k', ['x']);
    final store = SubscriptionStore();
    expect(store.all(), isEmpty);
    expect(store.contains(const SourceId('src'), const WebUrl('u')), isFalse);
    expect(store.removedAt(const SourceId('src'), const WebUrl('u')), isNull);
    expect(store.removals(), isEmpty);
    await store.add(_sub());
    await store.remove(const SourceId('src'), const WebUrl('u'));
    await store.clearLocal();
    expect(foreign.length, 1);
    expect(foreign.get('k'), ['x']);
  });

  test('mistyped values read fail-closed without throwing', () async {
    final box = await Hive.openBox(SubscriptionStore.boxName);
    await box.put('a', {
      'sourceId': 'src',
      'url': 'https://example.test/a',
      'title': 'A',
      'cover': 42,
      'lastCount': 'many',
      'updatedAt': double.infinity,
    });
    await box.put('b', {
      'sourceId': 'src',
      'url': 'https://example.test/b',
      'title': 'B',
      'lastCount': -5,
      'updatedAt': -1,
    });
    await box.put('deleted:x', ['src', 'https://example.test/a', 'soon']);
    final store = SubscriptionStore();
    final all = store.all();
    expect(all.length, 2);
    final a = all.firstWhere((s) => s.title == 'A');
    expect(a.cover, isNull);
    expect(a.lastCount, 0);
    expect(a.updatedAt, isNull);
    final b = all.firstWhere((s) => s.title == 'B');
    expect(b.lastCount, 0);
    expect(b.updatedAt, isNull);
    expect(store.removals().single.at, 0);
  });

  test('Object subscriptions box is read written and removed', () async {
    final box = await Hive.openBox<Object>(SubscriptionStore.boxName);
    final store = SubscriptionStore();
    await store.add(_sub());
    expect(store.all().single.title, 'Show');
    expect(store.contains(_sub().sourceId, _sub().url), isTrue);
    await store.remove(_sub().sourceId, _sub().url);
    expect(store.all(), isEmpty);
    expect(store.removedAt(_sub().sourceId, _sub().url), isNotNull);
    expect(box.length, 1);
  });

  test('Object? subscriptions box is read written and removed', () async {
    await Hive.openBox<Object?>(SubscriptionStore.boxName);
    final store = SubscriptionStore();
    await store.add(_sub());
    expect(store.all().single.title, 'Show');
    await store.setCount(_sub().sourceId, _sub().url, 3);
    expect(store.all().single.lastCount, 3);
    await store.remove(_sub().sourceId, _sub().url);
    expect(store.all(), isEmpty);
    expect(store.removedAt(_sub().sourceId, _sub().url), isNotNull);
  });

  test('closed subscriptions reads empty, add opens safely persists', () async {
    final store = SubscriptionStore();
    expect(store.all(), isEmpty);
    expect(store.contains(const SourceId('src'), const WebUrl('u')), isFalse);
    await store.add(_sub());
    expect(store.all().single.title, 'Show');
    await Hive.box<dynamic>(SubscriptionStore.boxName).close();
    expect(store.all(), isEmpty);
    await SubscriptionStore.init();
    expect(store.all().single.title, 'Show');
  });
}
