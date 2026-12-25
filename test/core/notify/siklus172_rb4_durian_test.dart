// Siklus172 durian: cloud notification identity in notify_sync
// must fail closed like subscription identity (siklus171).
// _mergeNotifications read ref_id via (row['ref_id'] ?? '')
// .toString(), so a mistyped non-string cloud value became a
// non-empty garbage identity, passed isEmpty, and _noteFromRow
// passed raw id/title/body/type into restoreRow, whose cleanRow
// toString() stored a phantom notification that push then
// perpetuated to the account. A mistyped type (list/map) never
// equals 'download'/'extension' after toString(), so the UX4
// device-local guard was bypassed and the junk row restored as
// info. _noteRow pushed mistyped local id/title/body/type as
// garbage text to the account. Sane values are preserved.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';

class _Cloud implements NotifyRemote {
  _Cloud({this.cloudNotes = const []});
  final List<Map<String, dynamic>> cloudNotes;
  final List<Map<String, dynamic>> pushedNotes = [];
  @override
  Future<List<Map<String, dynamic>>> subscriptions(String uid) async => [];
  @override
  Future<List<Map<String, dynamic>>> notifications(String uid) async =>
      cloudNotes;
  @override
  Future<void> upsertSubscriptions(
      List<Map<String, dynamic>> rows) async {}
  @override
  Future<void> upsertNotifications(
      List<Map<String, dynamic>> rows) async {
    pushedNotes.addAll(rows);
  }
}

void main() {
  late Directory dir;
  late SubscriptionStore subs;
  late AnnouncementStore feed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus172_durian');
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

  Map<String, dynamic> note(Object? refId,
          {Object? title = 'Hello',
          Object? body = 'Body text',
          Object? type = 'info'}) =>
      {
        'ref_id': refId,
        'title': title,
        'body': body,
        'type': type,
        'seen': false,
        'received_at': 1767225600000,
        'deleted_at': null,
      };

  test('mistyped or blank cloud ref_id creates no phantom', () async {
    final cloud = _Cloud(cloudNotes: [
      note(123),
      note({'id': 'x'}),
      note(['x']),
      note(true),
      note('   '),
      note(null),
    ]);
    await make(cloud).reconcile();
    expect(feed.rows(), isEmpty);
    expect(cloud.pushedNotes, isEmpty);
  });

  test('mistyped type or title fails closed, mistyped body empties',
      () async {
    final cloud = _Cloud(cloudNotes: [
      note('n-download-list', type: ['download']),
      note('n-download-map', type: {'t': 'download'}),
      note('n-title', title: {'x': 1}),
      note('n-body', body: ['junk']),
      note('n-ok', title: 'Real', body: 'Keep me', type: 'update'),
    ]);
    await make(cloud).reconcile();
    final rows = feed.rows();
    final ids = rows.map((r) => r['id']).toSet();
    expect(ids, {'n-body', 'n-ok'});
    final body = rows.firstWhere((r) => r['id'] == 'n-body');
    expect(body['body'], '');
    final ok = rows.firstWhere((r) => r['id'] == 'n-ok');
    expect(ok['title'], 'Real');
    expect(ok['body'], 'Keep me');
    expect(ok['type'], 'update');
  });
}
