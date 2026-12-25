// Siklus169 durian: mistyped values at the remaining
// notify_sync cast points must fail closed like
// siklus166-168. A mistyped notify_sync_user meta value
// threw a TypeError in adoptUser, so the account-change
// wipe/adopt never ran on any sign-in; a present but
// unreadable owner cannot prove the local lists are this
// account's, so it wipes like a different account (a guest
// with no value still keeps theirs). A mistyped removal
// time in _flush threw and discarded the whole push batch
// after the dirty sets were already cleared, and a
// huge-but-finite time saturated into a far-future
// deleted_at; both read as 0, the discipline removals()
// already applies. Sane values are preserved exactly.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Cloud implements NotifyRemote {
  final List<Map<String, dynamic>> pushedSubs = [];
  @override
  Future<List<Map<String, dynamic>>> subscriptions(String uid) async => [];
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
    dir = await Directory.systemTemp.createTemp('siklus169_durian');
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

  Subscription show(String url) => Subscription(
        sourceId: const SourceId('ani:1'),
        url: WebUrl(url),
        title: 'Show $url',
      );

  test('mistyped sync-user meta wipes like an unknown account',
      () async {
    await subs.add(show('mine'));
    final meta = Hive.box('library_sync_meta');
    await meta.put('notify_sync_user', 42);
    await make(_Cloud()).adoptUser('user-a');
    expect(subs.all(), isEmpty);
    expect(meta.get('notify_sync_user'), 'user-a');
    // The same account signing in again keeps its lists.
    await subs.add(show('mine'));
    await make(_Cloud()).adoptUser('user-a');
    expect(subs.all(), hasLength(1));
  });

  test('mistyped/huge removal time flushes as 0, batch survives',
      () async {
    final cloud = _Cloud();
    final sync = make(cloud)..start();
    final box = Hive.box(SubscriptionStore.boxName);
    await box.put('deleted:ani:1|gone', ['ani:1', 'gone', 'soon']);
    await box.put('deleted:ani:1|huge', ['ani:1', 'huge', 1e300]);
    await box.put(
        'deleted:ani:1|ok', ['ani:1', 'ok', 1764000000000]);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    sync.stop();
    final byUrl = {for (final r in cloud.pushedSubs) r['url']: r};
    expect(byUrl.keys, containsAll(['gone', 'huge', 'ok']));
    expect(byUrl['gone']!['deleted_at'], '1970-01-01T00:00:00.000Z');
    expect(byUrl['huge']!['deleted_at'], '1970-01-01T00:00:00.000Z');
    expect(
      byUrl['ok']!['deleted_at'],
      DateTime.fromMillisecondsSinceEpoch(1764000000000, isUtc: true)
          .toIso8601String(),
    );
  });
}
