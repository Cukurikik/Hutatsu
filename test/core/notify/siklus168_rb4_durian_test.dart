// Siklus168 durian: mistyped values at notify_sync cast
// points must fail closed per field like siklus166/167.
// A cloud row whose cover is not a string threw a TypeError
// in _fromRow, aborting the whole reconcile merge/push on
// every retry (the poison row never clears). A mistyped
// notify_last_sync meta value threw in reconcileIfStale, so
// sync never ran again. Corrupt reads as absent/null; sane
// values are preserved exactly.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';

class _Cloud implements NotifyRemote {
  final List<Map<String, dynamic>> rows;
  int subReads = 0;
  _Cloud(this.rows);
  @override
  Future<List<Map<String, dynamic>>> subscriptions(String uid) async {
    subReads++;
    return [for (final r in rows) Map<String, dynamic>.from(r)];
  }

  @override
  Future<List<Map<String, dynamic>>> notifications(String uid) async => [];
  @override
  Future<void> upsertSubscriptions(
      List<Map<String, dynamic>> rows) async {}
  @override
  Future<void> upsertNotifications(
      List<Map<String, dynamic>> rows) async {}
}

Map<String, dynamic> row({Object? cover, String url = 'a'}) => {
      'user_key': 'user-a',
      'profile_id': '',
      'id': 'x-$url',
      'source_id': 'ani:1',
      'source_name': 'Ani',
      'url': url,
      'title': 'Show $url',
      'cover': cover,
      'cover_headers': null,
      'last_count': 7,
      'mode': 'manga',
      'updated_at': '2026-11-29T12:00:00.000Z',
      'deleted_at': null,
    };

void main() {
  late Directory dir;
  late SubscriptionStore subs;
  late AnnouncementStore feed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus168_durian');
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
      );

  test('mistyped cloud cover restores as null, merge continues',
      () async {
    await make(_Cloud([
      row(cover: 42),
      row(cover: 'https://x/cover.jpg', url: 'b'),
    ])).reconcile();
    expect(subs.all(), hasLength(2));
    final byUrl = {for (final s in subs.all()) s.url.toString(): s};
    expect(byUrl['a']!.cover, isNull);
    expect(byUrl['a']!.title, 'Show a');
    expect(byUrl['b']!.cover.toString(), 'https://x/cover.jpg');
  });

  test('mistyped last-sync meta reads as absent, reconcile runs',
      () async {
    final meta = Hive.box('library_sync_meta');
    await meta.put('notify_last_sync', 'yesterday');
    final cloud = _Cloud([row(cover: null)]);
    await make(cloud).reconcileIfStale();
    expect(cloud.subReads, 1);
    expect(subs.all(), hasLength(1));
    // A sane fresh stamp still suppresses the reconcile.
    await meta.put(
        'notify_last_sync', DateTime.now().millisecondsSinceEpoch);
    await make(cloud).reconcileIfStale();
    expect(cloud.subReads, 1);
  });
}
