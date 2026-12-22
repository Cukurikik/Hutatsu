import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/backup/library_backup.dart';
import 'package:hutatsu/core/backup/notifications_backup.dart';
import 'package:hutatsu/core/backup/settings_backup.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// AY18: extension coverHeaders (can carry Cookie/API keys) never ride
/// sync or backup, exactly like LAN transfer; secret-shaped preference
/// keys never ride a settings backup/restore, and restore counts what
/// it refused.
class _Cloud implements NotifyRemote {
  final Map<String, Map<String, dynamic>> subs = {};
  @override
  Future<List<Map<String, dynamic>>> subscriptions(String uid) async => [
    for (final r in subs.values)
      if (r['user_key'] == uid) Map<String, dynamic>.from(r),
  ];
  @override
  Future<List<Map<String, dynamic>>> notifications(String uid) async => [];
  @override
  Future<void> upsertSubscriptions(List<Map<String, dynamic>> rows) async {
    for (final r in rows) {
      subs['${r['user_key']}|${r['id']}'] = {
        ...?subs['${r['user_key']}|${r['id']}'],
        ...r,
      };
    }
  }

  @override
  Future<void> upsertNotifications(List<Map<String, dynamic>> rows) async {}
}

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('ay18');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    await SubscriptionStore.init();
    await Hive.openBox('library_sync_meta');
    await Hive.openBox<Map>('my_list');
    await Hive.openBox<Map>('watch_history');
    await Hive.openBox<Map>('read_history');
    await Hive.openBox<Map>('read_positions');
    await Hive.openBox('list_status');
    await Hive.openBox('playback_prefs');
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  Subscription sub() => Subscription(
    sourceId: SourceId('ani:1'),
    url: WebUrl('a'),
    title: 'Show a',
    cover: ImageUrl('https://c.test/a.jpg'),
    coverHeaders: const {'Cookie': 'session=abc', 'Referer': 'https://c.test'},
    lastCount: 3,
    mode: ContentMode.manga,
    updatedAt: 1000,
  );

  test('sync row carries no cover_headers and cloud headers are not adopted',
      () async {
    final subs = SubscriptionStore();
    await subs.add(sub());
    final cloud = _Cloud();
    NotifySync make() => NotifySync(
      remote: cloud,
      subscriptions: subs,
      announcements: AnnouncementStore(),
      currentUserId: () => 'user-a',
      pushDelay: const Duration(hours: 1),
    );
    await make().reconcile();
    expect(cloud.subs.values.single['cover_headers'], isNull);
    // Local headers stay on this device.
    expect(subs.all().single.coverHeaders, isNotNull);

    // A legacy/foreign cloud row still carrying headers: a fresh
    // install must not adopt them.
    cloud.subs.values.single['cover_headers'] = {'Cookie': 'session=abc'};
    await Hive.deleteFromDisk();
    Hive.init(dir.path);
    await SubscriptionStore.init();
    await AnnouncementStore.init();
    await Hive.openBox('library_sync_meta');
    await make().reconcile();
    expect(subs.all().single.coverHeaders, isNull);
  });

  test('notifications backup carries no coverHeaders either way', () async {
    final subs = SubscriptionStore();
    await subs.add(sub());
    final backup = NotificationsBackup(
      subscriptions: () => subs,
      announcements: () => AnnouncementStore(),
    );
    final data = backup.build();
    final row = (data['subscriptions'] as List).single as Map;
    expect(row.containsKey('coverHeaders'), isFalse);

    final failures = await backup.merge({
      'subscriptions': [
        {
          'sourceId': 'ani:2',
          'url': 'b',
          'title': 'Show b',
          'coverHeaders': {'Cookie': 'session=abc'},
          'lastCount': 1,
          'mode': 'manga',
        },
      ],
    });
    expect(failures, isEmpty);
    final restored = subs.all().firstWhere((s) => s.url == 'b');
    expect(restored.coverHeaders, isNull);
  });

  test('library backup strips coverHeaders on build and on merge', () async {
    Hive.box<Map>('my_list').put('src::1', {
      'id': '1',
      'sourceId': 'src',
      'title': 'A',
      'url': 'u1',
      'type': 'anime',
      'coverHeaders': {'Cookie': 'session=abc'},
    });
    final data = LibraryBackup().build();
    final row = (data['myList'] as List).single as Map;
    expect(row.containsKey('coverHeaders'), isFalse);
    expect(row['title'], 'A');

    await LibraryBackup().merge({
      'myList': [
        {
          'id': '2',
          'sourceId': 'src',
          'title': 'B',
          'url': 'u2',
          'type': 'anime',
          'coverHeaders': {'Cookie': 'session=abc'},
          'cover_headers': {'Cookie': 'session=abc'},
        },
      ],
    });
    final stored = Hive.box<Map>('my_list').get('src::2')!;
    expect(stored.containsKey('coverHeaders'), isFalse);
    expect(stored.containsKey('cover_headers'), isFalse);
  });

  test('settings backup strips secret-shaped pref keys, keeps legit prefs',
      () async {
    final prefs = Hive.box('playback_prefs');
    await prefs.put('defaultSpeed', 1.5);
    await prefs.put('apiToken', 'test-only');
    await prefs.put('nested', {'refresh_token': 'test-only', 'quality': '720p'});
    final data = SettingsBackup().build();
    final box = data['playback_prefs'] as Map;
    expect(box['defaultSpeed'], 1.5);
    expect(box.containsKey('apiToken'), isFalse);
    expect((box['nested'] as Map).containsKey('refresh_token'), isFalse);
    expect((box['nested'] as Map)['quality'], '720p');
  });

  test('settings restore refuses secret keys and foreign boxes, counted',
      () async {
    final rejected = await SettingsBackup().merge({
      'playback_prefs': {'defaultSpeed': 2.0, 'authToken': 'injected'},
      'auth_cache': {'token': 'injected', 'other': 1},
    });
    expect(Hive.box('playback_prefs').get('defaultSpeed'), 2.0);
    expect(Hive.box('playback_prefs').containsKey('authToken'), isFalse);
    expect(rejected, 3);
  });
}
