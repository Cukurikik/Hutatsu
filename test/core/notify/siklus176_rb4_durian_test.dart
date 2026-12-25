// Siklus176 durian: _noteRow push side must mirror the
// receive-side discipline for type and web URLs. A junk
// type string was pushed to the account cloud even though
// cleanRow restores only AnnouncementCaps.storedTypes
// (trimmed, lowercased) and folds the rest to info, so the
// cloud row never converged. Non-http action/image URLs,
// embedded credentials, hostless and oversized URLs were
// pushed even though _webUrlOrNull drops them on receipt.
// Sane values push exactly; showUrl is an internal scheme
// and is not web-validated.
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
    dir = await Directory.systemTemp.createTemp('siklus176_durian');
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

  test('junk type folds to info, stored type normalised, sane kept',
      () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put('k1', row('n-bogus', {'type': 'bogus'}));
    await box.put('k2', row('n-upper', {'type': ' WARNING '}));
    await box.put('k3', row('n-ep', {'type': 'episode'}));
    await box.put('k4', row('n-mistyped', {'type': 42}));
    final cloud = _Cloud();
    await make(cloud).reconcile();
    expect(cloud.pushedNotes.length, 4);
    Map<String, dynamic> byId(String id) =>
        cloud.pushedNotes.firstWhere((r) => r['ref_id'] == id);
    expect(byId('n-bogus')['type'], 'info');
    expect(byId('n-upper')['type'], 'warning');
    expect(byId('n-ep')['type'], 'episode');
    expect(byId('n-mistyped')['type'], 'info');
  });

  test('non-web action/image urls push as null, sane kept exactly',
      () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put(
        'k1',
        row('n-js', {
          'actionUrl': 'javascript:alert(1)',
          'imageUrl': 'file:///etc/passwd',
        }));
    await box.put(
        'k2',
        row('n-cred', {
          'actionUrl': 'https://user:pass@example.com/x',
          'imageUrl': 'https:///no-host.png',
        }));
    await box.put(
        'k3',
        row('n-big', {
          'actionUrl': 'https://example.com/${'a' * 2050}',
          'imageUrl': 'https://example.com/a b.png',
        }));
    await box.put(
        'k4',
        row('n-ok', {
          'actionUrl': 'https://example.com/watch?id=1',
          'imageUrl': 'http://cdn.example.com/cover.png',
          'showUrl': 'hutatsu://show/anime/1',
        }));
    final cloud = _Cloud();
    await make(cloud).reconcile();
    expect(cloud.pushedNotes.length, 4);
    Map<String, dynamic> byId(String id) =>
        cloud.pushedNotes.firstWhere((r) => r['ref_id'] == id);
    expect(byId('n-js')['action_url'], isNull);
    expect(byId('n-js')['image_url'], isNull);
    expect(byId('n-cred')['action_url'], isNull);
    expect(byId('n-cred')['image_url'], isNull);
    expect(byId('n-big')['action_url'], isNull);
    expect(byId('n-big')['image_url'], isNull);
    expect(byId('n-ok')['action_url'], 'https://example.com/watch?id=1');
    expect(byId('n-ok')['image_url'], 'http://cdn.example.com/cover.png');
    expect(byId('n-ok')['show_url'], 'hutatsu://show/anime/1');
  });
}
