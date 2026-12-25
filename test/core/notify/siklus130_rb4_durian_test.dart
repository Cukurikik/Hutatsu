// Siklus130 durian: the whitespace class siklus129 closed for
// identity strings still leaked through cover/coverHeaders and
// removals. A cover of '   ' is non-null, so the subscriptions
// screen feeds it to the image loader instead of the fallback
// icon and notify sync pushes the phantom cover to the account;
// header entries with an empty/whitespace name or value become
// invalid httpHeaders; a removal whose sourceId/url is
// whitespace-only is pushed to the account as a phantom
// unsubscription other devices then apply.
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';

import 'dart:io';

Map<String, dynamic> entry() => {
  'sourceId': 'src',
  'url': 'https://x/show',
  'title': 'Show',
  'cover': 'https://x/cover.jpg',
  'coverHeaders': {'Referer': 'https://x/'},
  'lastCount': 12,
  'mode': 'anime',
  'updatedAt': 1700000000000,
};

void main() {
  test('empty/whitespace cover and headers fail closed', () {
    final s = Subscription.fromMap(
      entry()
        ..['cover'] = '   '
        ..['coverHeaders'] = {
          '': 'https://x/',
          '  ': 'https://x/',
          'Referer': '   ',
          'X-Empty': '',
        },
    );
    expect(s.cover, isNull);
    expect(s.coverHeaders, isNull);
    final empty = Subscription.fromMap(entry()..['cover'] = '');
    expect(empty.cover, isNull);
  });

  test('valid cover/headers incl. padding preserved exactly', () {
    final s = Subscription.fromMap(
      entry()
        ..['coverHeaders'] = {'Referer': ' https://x/ ', '  ': 'drop'},
    );
    expect(s.cover, 'https://x/cover.jpg');
    expect(s.coverHeaders, {'Referer': ' https://x/ '});
  });

  test('whitespace removal identity is not synced', () async {
    final dir = await Directory.systemTemp.createTemp('s130');
    Hive.init(dir.path);
    await SubscriptionStore.init();
    final box = Hive.box(SubscriptionStore.boxName);
    await box.put('deleted:phantom', ['  ', 'https://x/show', 1000]);
    await box.put('deleted:phantom2', ['src', ' \t ', 1000]);
    await box.put('deleted:real', ['src', 'https://x/show', 1000]);
    final removals = SubscriptionStore().removals();
    expect(removals, hasLength(1));
    expect(removals.single.sourceId, 'src');
    expect(removals.single.url, 'https://x/show');
    await Hive.close();
    await dir.delete(recursive: true);
  });
}
