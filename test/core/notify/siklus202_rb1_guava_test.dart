import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/time/clock.dart';

class _Cloud implements NotifyRemote {
  List<Map<String, dynamic>> subRows = [];
  @override
  Future<List<Map<String, dynamic>>> subscriptions(String uid) async => subRows;
  @override
  Future<List<Map<String, dynamic>>> notifications(String uid) async => [];
  @override
  Future<void> upsertSubscriptions(
    List<Map<String, dynamic>> rows,
  ) async {}
  @override
  Future<void> upsertNotifications(
    List<Map<String, dynamic>> rows,
  ) async {}
}

Map<String, dynamic> _row(Object? coverHeaders) => {
  'user_key': 'user-a',
  'profile_id': '',
  'id': 'ani:1|a',
  'source_id': 'ani:1',
  'url': 'a',
  'title': 'Show a',
  'cover': 'https://c.test/a.jpg',
  'cover_headers': coverHeaders,
  'last_count': 7,
  'mode': 'manga',
  'updated_at': '2026-11-29T12:00:00.000Z',
  'deleted_at': null,
  'source_name': null,
};

void main() {
  late Directory dir;
  late SubscriptionStore subs;
  late _Cloud cloud;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rb1s202');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    await SubscriptionStore.init();
    await Hive.openBox('library_sync_meta');
    subs = SubscriptionStore();
    cloud = _Cloud();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  NotifySync make() => NotifySync(
    remote: cloud,
    subscriptions: subs,
    announcements: AnnouncementStore(),
    currentUserId: () => 'user-a',
    clock: FakeClock(DateTime.utc(2026, 11, 29, 12)),
    pushDelay: const Duration(hours: 1),
  );

  test('pin202 mistyped cloud cover_headers entries are dropped', () async {
    cloud.subRows = [
      _row(<dynamic, dynamic>{
        'Referer': 'https://c.test',
        123: true,
        'X-List': ['x'],
        'X-Null': null,
        'X-Num': 42,
      }),
    ];
    await make().reconcile();
    final s = subs.all().single;
    expect(s.mode, ContentMode.manga);
    // AY18 (main): cover_headers cloud tidak pernah diadopsi,
    // lebih kuat dari pin202 yang hanya membuang entri mistyped.
    expect(s.coverHeaders, isNull);
  });

  test('pin202 absent cover_headers stays null', () async {
    cloud.subRows = [_row(null)];
    await make().reconcile();
    expect(subs.all().single.coverHeaders, isNull);
  });
}
