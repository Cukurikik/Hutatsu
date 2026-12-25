// Siklus171 durian: cloud subscription identity in notify_sync
// must fail closed like the local store. _mergeSubscriptions
// read source_id/url via (row[...] ?? '').toString(), so a
// mistyped non-string cloud value (int/map/list/bool from a
// corrupt payload) became a non-empty garbage string, passed
// isEmpty, and _fromRow's matching toString() stored a phantom
// subscription that seen/push then perpetuated to the account.
// Whitespace-only identity passed too. A mistyped title became
// garbage text and a whitespace source_name blocked the name
// fallback. Subscription.fromMap already fails closed per field
// via _text; the cloud path now mirrors it. Sane values,
// padding included, are preserved exactly.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';

class _Cloud implements NotifyRemote {
  _Cloud({this.cloudSubs = const []});
  final List<Map<String, dynamic>> cloudSubs;
  final List<Map<String, dynamic>> pushedSubs = [];
  @override
  Future<List<Map<String, dynamic>>> subscriptions(String uid) async =>
      cloudSubs;
  @override
  Future<List<Map<String, dynamic>>> notifications(String uid) async => [];
  @override
  Future<void> upsertSubscriptions(
      List<Map<String, dynamic>> rows) async {
    pushedSubs.addAll(rows);
  }

  @override
  Future<void> upsertNotifications(
      List<Map<String, dynamic>> rows) async {}
}

void main() {
  late Directory dir;
  late SubscriptionStore subs;
  late AnnouncementStore feed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus171_durian');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    await SubscriptionStore.init();
    await Hive.openBox('library_sync_meta');
    subs = SubscriptionStore();
    feed = AnnouncementStore();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  NotifySync make(_Cloud cloud) => NotifySync(
        remote: cloud,
        subscriptions: subs,
        announcements: feed,
        currentUserId: () => 'user-a',
        pushDelay: const Duration(milliseconds: 10),
      );

  Map<String, dynamic> row(Object? sourceId, Object? url,
          {Object? title = 'Show', Object? sourceName}) =>
      {
        'source_id': sourceId,
        'url': url,
        'title': title,
        'source_name': sourceName,
        'last_count': 3,
        'mode': 'anime',
        'updated_at': '2026-12-01T00:00:00.000Z',
        'deleted_at': null,
      };

  test('mistyped or blank cloud identity creates no phantom', () async {
    final cloud = _Cloud(cloudSubs: [
      row(123, 'https://example.com/a'),
      row('src', {'href': 'https://example.com/b'}),
      row(['src'], 'https://example.com/c'),
      row('src', true),
      row('   ', 'https://example.com/d'),
      row('src', '   '),
      row(null, 'https://example.com/e'),
    ]);
    await make(cloud).reconcile();
    expect(subs.all(), isEmpty);
    expect(cloud.pushedSubs, isEmpty);
  });

  test('mistyped title and blank source_name fail closed, sane kept',
      () async {
    final cloud = _Cloud(cloudSubs: [
      row('src', 'https://example.com/ok',
          title: {'x': 1}, sourceName: '   '),
      row('src2', 'https://example.com/ok2',
          title: '  Padded Title  ', sourceName: 'Real Name'),
    ]);
    await make(cloud).reconcile();
    final all = subs.all();
    expect(all, hasLength(2));
    final first = all.firstWhere((s) => s.sourceId == 'src');
    expect(first.title, '');
    expect(first.sourceName, isNull);
    expect(first.lastCount, 3);
    final second = all.firstWhere((s) => s.sourceId == 'src2');
    expect(second.title, '  Padded Title  ');
    expect(second.sourceName, 'Real Name');
  });
}
