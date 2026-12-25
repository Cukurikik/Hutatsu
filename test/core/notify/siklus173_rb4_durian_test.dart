// Siklus173 durian: local notification identity on the push
// side of notify_sync must fail closed like the cloud side
// (siklus172). _mergeNotifications keyed local rows by
// (r['id'] ?? '').toString() and pushed every row the account
// had not seen, so a corrupt local row with a mistyped, blank
// or absent id was pushed as a phantom with ref_id '' and
// id hiveKey(''), again on every reconcile. The watch _flush
// path pushed the same phantom. Sane rows push exactly.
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
    dir = await Directory.systemTemp.createTemp('siklus173_durian');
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

  Map<String, dynamic> local(Object? id, {String title = 'Hello'}) => {
        'id': ?id,
        'title': title,
        'body': 'Body text',
        'type': 'info',
        'seen': false,
        'receivedAt': 1767225600000,
      };

  test('mistyped blank or absent local id pushes no phantom', () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put('k-int', local(123));
    await box.put('k-map', local({'id': 'x'}));
    await box.put('k-list', local(['x']));
    await box.put('k-blank', local('   '));
    await box.put('k-absent', local(null));
    await box.put('k-ok', local('n-ok', title: 'Real'));
    final cloud = _Cloud();
    await make(cloud).reconcile();
    expect(cloud.pushedNotes.length, 1);
    expect(cloud.pushedNotes.single['ref_id'], 'n-ok');
    expect(cloud.pushedNotes.single['title'], 'Real');
  });

  test('watch flush pushes no phantom for corrupt local id', () async {
    final cloud = _Cloud();
    final sync = make(cloud)..start();
    addTearDown(sync.stop);
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put('k-int', local(456));
    await box.put('k-blank', local('  '));
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(cloud.pushedNotes, isEmpty);
    await box.put('k-ok', local('n-live', title: 'Live'));
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(cloud.pushedNotes.length, 1);
    expect(cloud.pushedNotes.single['ref_id'], 'n-live');
  });
}
