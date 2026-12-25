// Siklus175 durian: _noteRow push side must mirror the
// receive-side discipline. A non-whitelist mode string was
// pushed to the account cloud even though cleanRow only
// restores exact ContentMode names, so the cloud row carried
// junk that silently vanished on restore and never converged.
// _headersOrNull dropped banned/mistyped/blank entries but
// let CRLF/control values, illegal header names and oversized
// headers through to the cloud that _cleanHeaders drops on
// receipt. Sane values push exactly.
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
    dir = await Directory.systemTemp.createTemp('siklus175_durian');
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

  test('non-whitelist mode pushes as null, exact mode kept', () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put('k1', row('n-bogus', {'mode': 'bogus'}));
    await box.put('k2', row('n-upper', {'mode': 'ANIME'}));
    await box.put('k3', row('n-space', {'mode': ' anime '}));
    await box.put('k4', row('n-ok', {'mode': 'manga'}));
    final cloud = _Cloud();
    await make(cloud).reconcile();
    expect(cloud.pushedNotes.length, 4);
    Map<String, dynamic> byId(String id) =>
        cloud.pushedNotes.firstWhere((r) => r['ref_id'] == id);
    expect(byId('n-bogus')['mode'], isNull);
    expect(byId('n-upper')['mode'], isNull);
    expect(byId('n-space')['mode'], isNull);
    expect(byId('n-ok')['mode'], 'manga');
  });

  test('CRLF/control/illegal/oversized headers dropped, sane kept',
      () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put(
        'k1',
        row('n-hdr', {
          'imageHeaders': {
            'Referer': 'https://example.com/',
            'X-Crlf': 'ok\r\nInjected: 1',
            'X-Ctrl': 'a\x01b',
            'X Bad': 'space-name',
            'X-Big': 'v' * 513,
            'n' * 65: 'long-name',
          },
        }));
    await box.put(
        'k2',
        row('n-allbad', {
          'imageHeaders': {'X-Crlf': 'a\nb'},
        }));
    final cloud = _Cloud();
    await make(cloud).reconcile();
    expect(cloud.pushedNotes.length, 2);
    final hdr =
        cloud.pushedNotes.firstWhere((r) => r['ref_id'] == 'n-hdr');
    expect(hdr['image_headers'], {'Referer': 'https://example.com/'});
    final allBad =
        cloud.pushedNotes.firstWhere((r) => r['ref_id'] == 'n-allbad');
    expect(allBad['image_headers'], isNull);
  });
}
