// Siklus193 durian: NotifySync read its Hive boxes with plain
// Hive.box calls. A foreign-typed open box (library_sync_meta,
// subscriptions or announcements) threw HiveError: adoptUser,
// forgetUser and start crashed outright (the second watch never
// registered), and _flush lost the healthy side's push too after
// the dirty sets were already cleared. Fail closed per box: a
// foreign meta box is an unreadable owner stamp and wipes like a
// different account (siklus169), watches/pushes for the healthy
// side keep working, the foreign box stays untouched, and valid
// boxes behave exactly as before.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Cloud implements NotifyRemote {
  final List<Map<String, dynamic>> pushedSubs = [];
  final List<Map<String, dynamic>> pushedNotes = [];
  int pulls = 0;
  @override
  Future<List<Map<String, dynamic>>> subscriptions(String uid) async {
    pulls++;
    return [];
  }

  @override
  Future<List<Map<String, dynamic>>> notifications(String uid) async => [];
  @override
  Future<void> upsertSubscriptions(
      List<Map<String, dynamic>> rows) async {
    pushedSubs.addAll(rows);
  }

  @override
  Future<void> upsertNotifications(
      List<Map<String, dynamic>> rows) async {
    pushedNotes.addAll(rows);
  }
}

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus193_durian');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  NotifySync make(_Cloud cloud) => NotifySync(
        remote: cloud,
        subscriptions: SubscriptionStore(),
        announcements: AnnouncementStore(),
        currentUserId: () => 'user-a',
        pushDelay: const Duration(milliseconds: 10),
      );

  const sub = Subscription(
    sourceId: SourceId('ani:1'),
    url: WebUrl('https://one.test/1'),
    title: 'One',
  );

  test('foreign meta box: adopt/forget wipe, stale check runs, untouched',
      () async {
    await SubscriptionStore.init();
    await AnnouncementStore.init();
    final foreign = await Hive.openBox<int>('library_sync_meta');
    await foreign.put('keep', 7);
    final subs = SubscriptionStore();
    await subs.add(sub);

    final cloud = _Cloud();
    await make(cloud).adoptUser('user-a');
    expect(subs.all(), isEmpty);
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);

    await subs.add(sub);
    await make(cloud).forgetUser();
    expect(subs.all(), isEmpty);
    expect(foreign.get('keep'), 7);

    await make(cloud).reconcileIfStale();
    expect(cloud.pulls, greaterThan(0));
    expect(foreign.get('keep'), 7);
  });

  test('foreign subscriptions box: start survives, notes still push',
      () async {
    final foreign = await Hive.openBox<int>(SubscriptionStore.boxName);
    await foreign.put('keep', 7);
    await AnnouncementStore.init();
    await Hive.openBox('library_sync_meta');

    final cloud = _Cloud();
    final sync = make(cloud);
    sync.start();
    await Hive.box(AnnouncementStore.boxName).put('n1', {
      'id': 'n1',
      'title': 'Hi',
      'body': 'Body',
      'date': 1,
      'receivedAt': 1,
    });
    await Future<void>.delayed(const Duration(milliseconds: 80));
    sync.stop();
    expect(cloud.pushedNotes, hasLength(1));
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
  });

  test('valid boxes: watch pushes subs, same account keeps lists',
      () async {
    await SubscriptionStore.init();
    await AnnouncementStore.init();
    final meta = await Hive.openBox('library_sync_meta');
    await meta.put('notify_sync_user', 'user-a');
    final subs = SubscriptionStore();

    final cloud = _Cloud();
    final sync = make(cloud);
    await sync.adoptUser('user-a');
    sync.start();
    await subs.add(sub);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    sync.stop();
    expect(subs.all(), hasLength(1));
    expect(cloud.pushedSubs, isNotEmpty);
  });
}
