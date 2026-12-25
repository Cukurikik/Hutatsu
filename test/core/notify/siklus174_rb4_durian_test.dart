// Siklus174 durian: _noteRow passthrough fields on the push
// side of notify_sync must fail closed. actionLabel/actionUrl/
// date/imageUrl/sourceId/showUrl/mode land in text cloud
// columns, so a corrupt local row with mistyped values made
// the upsert reject the whole batch on every reconcile, and
// raw imageHeaders could carry authorization/cookie headers
// to the account cloud that _cleanHeaders bans on receipt.
// Sane values push exactly.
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
    dir = await Directory.systemTemp.createTemp('siklus174_durian');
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

  test('mistyped passthrough fields push as null, sane exact',
      () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put('k-corrupt', {
      'id': 'n-corrupt',
      'title': 'Corrupt extras',
      'body': 'Body',
      'type': 'info',
      'actionLabel': 42,
      'actionUrl': {'url': 'x'},
      'date': 1767225600000,
      'imageUrl': ['x'],
      'imageHeaders': {
        'Authorization': 'Bearer secret',
        'cookie': 'session=1',
        'X-Ok': 'yes',
        'X-Num': 7,
      },
      'sourceId': true,
      'showUrl': 3.5,
      'mode': ['anime'],
      'seen': false,
      'receivedAt': 1767225600000,
    });
    await box.put('k-ok', {
      'id': 'n-ok',
      'title': 'Real',
      'body': 'Body',
      'type': 'info',
      'actionLabel': 'Open',
      'actionUrl': 'https://example.com/a',
      'date': '2026-12-24',
      'imageUrl': 'https://example.com/i.jpg',
      'imageHeaders': {'Referer': 'https://example.com/'},
      'sourceId': 'src-1',
      'showUrl': 'https://example.com/show',
      'mode': 'anime',
      'seen': true,
      'receivedAt': 1767225600000,
    });
    final cloud = _Cloud();
    await make(cloud).reconcile();
    expect(cloud.pushedNotes.length, 2);
    final corrupt =
        cloud.pushedNotes.firstWhere((r) => r['ref_id'] == 'n-corrupt');
    for (final k in [
      'action_label',
      'action_url',
      'date',
      'image_url',
      'source_id',
      'show_url',
      'mode',
    ]) {
      expect(corrupt[k], isNull, reason: k);
    }
    expect(corrupt['image_headers'], {'X-Ok': 'yes'});
    final ok = cloud.pushedNotes.firstWhere((r) => r['ref_id'] == 'n-ok');
    expect(ok['action_label'], 'Open');
    expect(ok['action_url'], 'https://example.com/a');
    expect(ok['date'], '2026-12-24');
    expect(ok['image_url'], 'https://example.com/i.jpg');
    expect(ok['image_headers'], {'Referer': 'https://example.com/'});
    expect(ok['source_id'], 'src-1');
    expect(ok['show_url'], 'https://example.com/show');
    expect(ok['mode'], 'anime');
  });

  test('non-map imageHeaders and blank text push as null', () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put('k1', {
      'id': 'n-1',
      'title': 'One',
      'body': 'Body',
      'type': 'info',
      'actionLabel': '   ',
      'imageHeaders': 'Authorization: Bearer secret',
      'seen': false,
      'receivedAt': 1767225600000,
    });
    final cloud = _Cloud();
    await make(cloud).reconcile();
    expect(cloud.pushedNotes.length, 1);
    expect(cloud.pushedNotes.single['action_label'], isNull);
    expect(cloud.pushedNotes.single['image_headers'], isNull);
  });
}
