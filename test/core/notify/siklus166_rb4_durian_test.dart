// Siklus166 durian: a huge-but-finite count/timestamp restored
// from a backup/sync must fail closed per field like the
// negative/non-finite ones (siklus127/128). 1e30 toInt()
// saturates to int64 max: as lastCount no real count ever
// exceeds it, so alerts die forever; as updatedAt/removedAt
// it poisons the later-action-wins sync comparison forever
// and the sync ISO conversion throws RangeError outside the
// DateTime range. Caps follow the same territory's precedents:
// episode_alert_log caps a number at 1000000 and the widget
// transport caps ms at 4102444800000 (2100-01-01).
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
  test('huge finite count/timestamp fall back, not saturate', () {
    final s = Subscription.fromMap(
      entry()
        ..['lastCount'] = 1e30
        ..['updatedAt'] = 1e30,
    );
    expect(s.lastCount, 0);
    expect(s.updatedAt, isNull);
    expect(s.title, 'Show');
  });

  test('values at the caps are preserved exactly', () {
    final s = Subscription.fromMap(
      entry()
        ..['lastCount'] = 1000000
        ..['updatedAt'] = 4102444800000,
    );
    expect(s.lastCount, 1000000);
    expect(s.updatedAt, 4102444800000);
    final over = Subscription.fromMap(
      entry()
        ..['lastCount'] = 1000001
        ..['updatedAt'] = 4102444800001,
    );
    expect(over.lastCount, 0);
    expect(over.updatedAt, isNull);
  });

  test('huge finite removal timestamp fails closed', () async {
    final dir =
        await Directory.systemTemp.createTemp('siklus166_durian');
    addTearDown(() async {
      await Hive.close();
      if (await dir.exists()) await dir.delete(recursive: true);
    });
    Hive.init(dir.path);
    await SubscriptionStore.init();
    final box = Hive.box(SubscriptionStore.boxName);
    await box.put('deleted:src|https://x/show',
        ['src', 'https://x/show', 1e30]);
    await box.put('deleted:src|https://x/other',
        ['src', 'https://x/other', 1700000000000]);
    final store = SubscriptionStore();
    expect(
      store.removedAt(SourceId('src'), WebUrl('https://x/show')),
      isNull,
    );
    expect(
      store.removedAt(SourceId('src'), WebUrl('https://x/other')),
      1700000000000,
    );
    final removals = store.removals();
    expect(
      removals.firstWhere((r) => r.url == 'https://x/show').at,
      0,
    );
    expect(
      removals.firstWhere((r) => r.url == 'https://x/other').at,
      1700000000000,
    );
  });
}
