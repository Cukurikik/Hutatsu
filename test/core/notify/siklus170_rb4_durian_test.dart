// Siklus170 durian: the received stamp in notify_sync must
// fail closed like siklus166-169. _noteRow pushed
// received_at as (raw['receivedAt'] as num).toInt() with no
// finite/range check: NaN/Infinity threw and discarded the
// whole _flush batch after the dirty sets were cleared (and
// aborted reconcile), a huge-but-finite stamp saturated
// into a far-future received_at poisoning history order,
// and a negative stamp passed through. _noteFromRow handed
// the cloud received_at raw to restoreRow, whose cleanRow
// repeats the same unchecked toInt(). Both directions read
// an unusable stamp as 0; sane stamps are preserved exactly.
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
    dir = await Directory.systemTemp.createTemp('siklus170_durian');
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

  test('unusable local receivedAt flushes as 0, batch survives',
      () async {
    final cloud = _Cloud();
    final sync = make(cloud)..start();
    final box = Hive.box(AnnouncementStore.boxName);
    final stamps = <String, Object?>{
      'nan': double.nan,
      'inf': double.infinity,
      'huge': 1e300,
      'neg': -5,
      'ok': 1764000000000,
    };
    for (final e in stamps.entries) {
      await box.put('row-${e.key}', {
        'id': 'note-${e.key}',
        'title': 'T ${e.key}',
        'receivedAt': e.value,
      });
    }
    await Future<void>.delayed(const Duration(milliseconds: 300));
    sync.stop();
    final byId = {for (final r in cloud.pushedNotes) r['ref_id']: r};
    expect(byId.keys, containsAll(stamps.keys.map((k) => 'note-$k')));
    for (final k in ['nan', 'inf', 'huge', 'neg']) {
      expect(byId['note-$k']!['received_at'], 0, reason: k);
    }
    expect(byId['note-ok']!['received_at'], 1764000000000);
  });

  test('unusable cloud received_at restores as 0, reconcile survives',
      () async {
    Map<String, dynamic> row(String id, Object? at) => {
          'ref_id': id,
          'title': 'T $id',
          'body': '',
          'type': 'info',
          'seen': false,
          'received_at': at,
        };
    final cloud = _Cloud(cloudNotes: [
      row('cloud-nan', double.nan),
      row('cloud-huge', 1e300),
      row('cloud-neg', -5),
      row('cloud-ok', 1764000000000),
    ]);
    await make(cloud).reconcile();
    final byId = {for (final r in feed.rows()) r['id']: r};
    expect(
      byId.keys,
      containsAll(['cloud-nan', 'cloud-huge', 'cloud-neg', 'cloud-ok']),
    );
    for (final k in ['cloud-nan', 'cloud-huge', 'cloud-neg']) {
      expect(byId[k]!['receivedAt'], 0, reason: k);
    }
    expect(byId['cloud-ok']!['receivedAt'], 1764000000000);
  });
}
