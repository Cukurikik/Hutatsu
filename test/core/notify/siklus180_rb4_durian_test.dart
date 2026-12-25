// Siklus180 durian: episode sourceId/showUrl are identity
// and navigation fields, never display text. cleanRow and
// fromMap passed them through with no cap or control check,
// and _noteRow pushed them whole, so an oversized or
// whitespace/control junk pair from a backup or the cloud
// was stored, read back as a real episode alert and pushed
// to the account unchanged. Identity is never truncated
// (a truncated show is the wrong show): junk fails closed
// to null on both sides, sane values keep exact form,
// including internal-scheme showUrl values.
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
    dir = await Directory.systemTemp.createTemp('siklus180_durian');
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

  test('junk sourceId/showUrl never push whole, sane exact', () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put(
        'k1',
        row('n-sane', {
          'sourceId': 'cs:A B',
          'showUrl': 'hutatsu://show/anime/1',
        }));
    await box.put(
        'k2',
        row('n-big-src', {
          'sourceId': 's' * (AnnouncementCaps.maxIdLength + 1),
          'showUrl': 'https://example.com/show/1',
        }));
    await box.put(
        'k3',
        row('n-big-url', {
          'sourceId': 'cs:api-a',
          'showUrl': 'https://example.com/${'u' * AnnouncementCaps.maxUrlLength}',
        }));
    await box.put(
        'k4',
        row('n-ctrl', {
          'sourceId': 'cs:apia',
          'showUrl': 'https://example.com/sh ow',
        }));
    await box.put('k5', row('n-junk', {'sourceId': 42, 'showUrl': true}));
    final cloud = _Cloud();
    await make(cloud).reconcile();
    Map<String, dynamic> byId(String id) =>
        cloud.pushedNotes.firstWhere((r) => r['ref_id'] == id);
    expect(byId('n-sane')['source_id'], 'cs:A B');
    expect(byId('n-sane')['show_url'], 'hutatsu://show/anime/1');
    expect(byId('n-big-src')['source_id'], isNull);
    expect(byId('n-big-src')['show_url'], 'https://example.com/show/1');
    expect(byId('n-big-url')['source_id'], 'cs:api-a');
    expect(byId('n-big-url')['show_url'], isNull);
    expect(byId('n-ctrl')['source_id'], isNull);
    expect(byId('n-ctrl')['show_url'], isNull);
    expect(byId('n-junk')['source_id'], isNull);
    expect(byId('n-junk')['show_url'], isNull);
  });

  test('junk sourceId/showUrl never restore or read as episode alert',
      () async {
    final cloud = _Cloud()
      ..cloudNotes = [
        {
          'ref_id': 'n-cloud-sane',
          'title': 'Judul',
          'body': 'Body',
          'type': 'episode',
          'source_id': 'cs:api-a',
          'show_url': 'hutatsu://show/anime/1',
          'seen': false,
          'received_at': 1767225600000,
          'deleted_at': null,
        },
        {
          'ref_id': 'n-cloud-junk',
          'title': 'Judul',
          'body': 'Body',
          'type': 'episode',
          'source_id': 's' * (AnnouncementCaps.maxIdLength + 1),
          'show_url': 'https://example.com/sh ow',
          'seen': false,
          'received_at': 1767225600000,
          'deleted_at': null,
        },
      ];
    await make(cloud).reconcile();
    Map<dynamic, dynamic> byId(String id) =>
        feed.rows().firstWhere((r) => r['id'] == id);
    expect(byId('n-cloud-sane')['sourceId'], 'cs:api-a');
    expect(byId('n-cloud-sane')['showUrl'], 'hutatsu://show/anime/1');
    expect(byId('n-cloud-junk')['sourceId'], isNull);
    expect(byId('n-cloud-junk')['showUrl'], isNull);

    final junk = Announcement.fromMap(row('n-map-junk', {
      'sourceId': 'cs:api\u0001a',
      'showUrl': 'u' * (AnnouncementCaps.maxUrlLength + 1),
    }));
    expect(junk.sourceId, isNull);
    expect(junk.showUrl, isNull);
    expect(junk.isEpisodeAlert, isFalse);
    final sane = Announcement.fromMap(row('n-map-sane', {
      'sourceId': 'cs:api-a',
      'showUrl': 'hutatsu://show/anime/1',
    }));
    expect(sane.sourceId, 'cs:api-a');
    expect(sane.showUrl, 'hutatsu://show/anime/1');
    expect(sane.isEpisodeAlert, isTrue);
  });
}
