// Siklus126 durian: one corrupt subscription entry (a cover or
// count restored with the wrong type) must not throw out of
// fromMap and kill all() for every other subscription, and a
// corrupt removal timestamp must not kill removedAt/removals.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Map<String, dynamic> entry() => {
  'sourceId': 'src',
  'url': 'https://x/show',
  'title': 'Show',
  'cover': 'https://x/cover.jpg',
  'lastCount': 12,
  'mode': 'anime',
  'updatedAt': 1700000000000,
};

void main() {
  test('corrupt cover/count/timestamp types fall back per field', () {
    final m = entry()
      ..['cover'] = 42
      ..['lastCount'] = '12'
      ..['updatedAt'] = 'yesterday';
    final s = Subscription.fromMap(m);
    expect(s.cover, isNull);
    expect(s.lastCount, 0);
    expect(s.updatedAt, isNull);
    expect(s.sourceId, SourceId('src'));
    expect(s.url, WebUrl('https://x/show'));
    expect(s.title, 'Show');
  });

  test('valid values are preserved exactly', () {
    final s = Subscription.fromMap(entry());
    expect(s.cover, ImageUrl('https://x/cover.jpg'));
    expect(s.lastCount, 12);
    expect(s.updatedAt, 1700000000000);
    final d = Subscription.fromMap(entry()..['lastCount'] = 12.9);
    expect(d.lastCount, 12);
  });

  test('corrupt removal timestamp reads as absent, not a throw',
      () async {
    final dir =
        await Directory.systemTemp.createTemp('siklus126_durian');
    addTearDown(() async {
      await Hive.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    Hive.init(dir.path);
    await SubscriptionStore.init();
    final box = Hive.box(SubscriptionStore.boxName);
    await box.put('deleted:src|https://x/show',
        ['src', 'https://x/show', 'yesterday']);
    final store = SubscriptionStore();
    expect(
      store.removedAt(SourceId('src'), WebUrl('https://x/show')),
      isNull,
    );
    expect(store.removals(), hasLength(1));
    expect(store.removals().single.at, 0);
  });
}
