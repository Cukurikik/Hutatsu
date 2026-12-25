// Siklus178 durian: _noteRow push side must mirror the
// receive-side caps for title and body. Oversized values
// were pushed to the account cloud whole even though
// cleanRow caps them rune-safe at
// AnnouncementCaps.maxTitleLength (200) and
// maxBodyLength (4000) on receipt, so the cloud row was
// silently truncated on restore and never converged.
// Sane values push exactly; mistyped/blank stay empty.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';

class _Cloud implements NotifyRemote {
  final List<Map<String, dynamic>> pushedNotes = [];
  @override
  Future<List<Map<String, dynamic>>> subscriptions(String uid) async => [];
  @override
  Future<List<Map<String, dynamic>>> notifications(String uid) async => [];
  @override
  Future<void> upsertSubscriptions(
      List<Map<String, dynamic>> rows) async {}
  @override
  Future<void> upsertNotifications(List<Map<String, dynamic>> rows) async {
    pushedNotes.addAll(rows);
  }
}

void main() {
  late Directory dir;
  late SubscriptionStore subs;
  late AnnouncementStore feed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus178_durian');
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

  Map<String, dynamic> row(String id, Map<String, dynamic> extra) => {
        'id': id,
        'title': 'T-$id',
        'body': 'Body',
        'type': 'info',
        'seen': false,
        'receivedAt': 1767225600000,
        ...extra,
      };

  test('oversized title and body push capped rune-safe', () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put(
        'k1',
        row('n-big', {
          'title': 'T' * 500,
          'body': 'B' * 9000,
        }));
    await box.put(
        'k2',
        row('n-emoji', {
          'title': '${'a' * 199}\u{1F600}tail',
          'body': '${'b' * 3999}\u{1F600}tail',
        }));
    final cloud = _Cloud();
    await make(cloud).reconcile();
    expect(cloud.pushedNotes.length, 2);
    Map<String, dynamic> byId(String id) =>
        cloud.pushedNotes.firstWhere((r) => r['ref_id'] == id);
    expect(byId('n-big')['title'], 'T' * 200);
    expect(byId('n-big')['body'], 'B' * 4000);
    expect(byId('n-emoji')['title'], '${'a' * 199}\u{1F600}');
    expect(byId('n-emoji')['body'], '${'b' * 3999}\u{1F600}');
  });

  test('sane title and body kept exactly, mistyped blank empty', () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put(
        'k1',
        row('n-ok', {
          'title': 'Halo dunia',
          'body': 'Isi persis  ',
        }));
    await box.put(
        'k2',
        row('n-junk', {
          'title': 42,
          'body': '   ',
        }));
    final cloud = _Cloud();
    await make(cloud).reconcile();
    expect(cloud.pushedNotes.length, 2);
    Map<String, dynamic> byId(String id) =>
        cloud.pushedNotes.firstWhere((r) => r['ref_id'] == id);
    expect(byId('n-ok')['title'], 'Halo dunia');
    expect(byId('n-ok')['body'], 'Isi persis  ');
    expect(byId('n-junk')['title'], '');
    expect(byId('n-junk')['body'], '');
  });
}
