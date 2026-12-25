// Siklus128 durian: a non-finite count/timestamp restored from a
// backup/sync must fail closed per field, not throw out of
// fromMap/removedAt/removals and kill every other subscription,
// and a negative removal timestamp must not poison the
// later-action-wins sync comparison.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Map<String, dynamic> entry() => {
  'sourceId': 'src',
  'url': 'https://x/show',
  'title': 'Show',
  'lastCount': 12,
  'mode': 'anime',
  'updatedAt': 1700000000000,
};

void main() {
  test('non-finite count/timestamp fall back, not throw', () {
    final s = Subscription.fromMap(
      entry()
        ..['lastCount'] = double.infinity
        ..['updatedAt'] = double.infinity,
    );
    expect(s.lastCount, 0);
    expect(s.updatedAt, isNull);
    expect(s.title, 'Show');
  });

  test('valid values are preserved exactly', () {
    final s = Subscription.fromMap(entry());
    expect(s.lastCount, 12);
    expect(s.updatedAt, 1700000000000);
  });

  test('negative/non-finite removal timestamp fails closed', () async {
    final dir =
        await Directory.systemTemp.createTemp('siklus128_durian');
    addTearDown(() async {
      await Hive.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    Hive.init(dir.path);
    await SubscriptionStore.init();
    final box = Hive.box(SubscriptionStore.boxName);
    await box.put('deleted:src|https://x/show',
        ['src', 'https://x/show', -5]);
    await box.put('deleted:src|https://x/other',
        ['src', 'https://x/other', double.infinity]);
    final store = SubscriptionStore();
    expect(
      store.removedAt(SourceId('src'), WebUrl('https://x/show')),
      isNull,
    );
    expect(
      store.removedAt(SourceId('src'), WebUrl('https://x/other')),
      isNull,
    );
    expect(store.removals(), hasLength(2));
    expect(store.removals().map((r) => r.at), everyElement(0));
  });
}
