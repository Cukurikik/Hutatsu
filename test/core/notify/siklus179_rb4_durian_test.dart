// Siklus179 durian: the profile stamp of a personal
// notification must survive account sync. _noteRow never
// sent profile_id and _noteFromRow never read it, so an
// episode row restored on another device lost its stamp
// and inboxVisible showed it to every profile, even though
// cleanRow keeps the stamp verbatim (capped, control
// characters stripped) precisely so a personal row never
// becomes visible to everyone. Legacy cloud rows without
// the field stay unstamped; mistyped stamps fail closed.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';

class _Cloud implements NotifyRemote {
  final List<Map<String, dynamic>> pushedNotes = [];
  List<Map<String, dynamic>> cloudNotes = [];
  @override
  Future<List<Map<String, dynamic>>> subscriptions(String uid) async => [];
  @override
  Future<List<Map<String, dynamic>>> notifications(String uid) async =>
      cloudNotes;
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
    dir = await Directory.systemTemp.createTemp('siklus179_durian');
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
        'title': 'Judul',
        'body': 'Body',
        'type': 'episode',
        'seen': false,
        'receivedAt': 1767225600000,
        ...extra,
      };

  test('profile stamp pushes cleaned like cleanRow keeps it', () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put('k1', row('n-p1', {'profileId': 'profile-a'}));
    await box.put('k2', row('n-junk', {'profileId': 42}));
    await box.put(
        'k3', row('n-ctrl', {'profileId': ' prof\u0001ile-b '}));
    await box.put('k4', row('n-big', {'profileId': 'p' * 100}));
    await box.put('k5', row('n-legacy', {}));
    final cloud = _Cloud();
    await make(cloud).reconcile();
    Map<String, dynamic> byId(String id) =>
        cloud.pushedNotes.firstWhere((r) => r['ref_id'] == id);
    expect(byId('n-p1')['profile_id'], 'profile-a');
    expect(byId('n-junk')['profile_id'], isNull);
    expect(byId('n-ctrl')['profile_id'], 'profile-b');
    // Siklus182: a 100-char stamp is a valid profile id
    // length, so it pushes verbatim instead of truncating.
    expect(byId('n-big')['profile_id'], 'p' * 100);
    expect(byId('n-legacy')['profile_id'], isNull);
  });

  test('cloud profile stamp restores, legacy row stays unstamped',
      () async {
    final cloud = _Cloud()
      ..cloudNotes = [
        {
          'ref_id': 'n-cloud-p',
          'title': 'Judul',
          'body': 'Body',
          'type': 'episode',
          'profile_id': 'profile-a',
          'seen': false,
          'received_at': 1767225600000,
          'deleted_at': null,
        },
        {
          'ref_id': 'n-cloud-legacy',
          'title': 'Judul',
          'body': 'Body',
          'type': 'info',
          'seen': false,
          'received_at': 1767225600000,
          'deleted_at': null,
        },
      ];
    await make(cloud).reconcile();
    Map<dynamic, dynamic> byId(String id) =>
        feed.rows().firstWhere((r) => r['id'] == id);
    expect(byId('n-cloud-p')['profileId'], 'profile-a');
    expect(byId('n-cloud-legacy')['profileId'], isNull);
  });
}
