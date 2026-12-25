// Siklus177 durian: _noteRow push side must mirror the
// receive-side caps for action label and date. Oversized
// values were pushed to the account cloud whole even
// though cleanRow caps them rune-safe at
// AnnouncementCaps.maxActionLabelLength (80) and
// maxDateLength (32) on receipt, so the cloud row was
// silently truncated on restore and never converged.
// Sane values push exactly; mistyped/blank stay null.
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
    dir = await Directory.systemTemp.createTemp('siklus177_durian');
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

  test('oversized action label and date push capped rune-safe', () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put(
        'k1',
        row('n-big', {
          'actionLabel': 'L' * 200,
          'date': '2026-12-24 ${'x' * 100}',
        }));
    // Surrogate pair straddling the cap must not split.
    await box.put(
        'k2',
        row('n-emoji', {
          'actionLabel': '${'a' * 79}\u{1F600}tail',
          'date': '${'d' * 31}\u{1F600}tail',
        }));
    final cloud = _Cloud();
    await make(cloud).reconcile();
    expect(cloud.pushedNotes.length, 2);
    Map<String, dynamic> byId(String id) =>
        cloud.pushedNotes.firstWhere((r) => r['ref_id'] == id);
    expect(byId('n-big')['action_label'], 'L' * 80);
    expect((byId('n-big')['date'] as String).runes.length, 32);
    expect(byId('n-emoji')['action_label'], '${'a' * 79}\u{1F600}');
    expect(byId('n-emoji')['date'], '${'d' * 31}\u{1F600}');
  });

  test('sane label and date kept exactly, mistyped blank null', () async {
    final box = Hive.box(AnnouncementStore.boxName);
    await box.put(
        'k1',
        row('n-ok', {
          'actionLabel': 'Watch now',
          'date': '2026-12-24',
        }));
    await box.put(
        'k2',
        row('n-junk', {
          'actionLabel': 42,
          'date': '   ',
        }));
    final cloud = _Cloud();
    await make(cloud).reconcile();
    expect(cloud.pushedNotes.length, 2);
    Map<String, dynamic> byId(String id) =>
        cloud.pushedNotes.firstWhere((r) => r['ref_id'] == id);
    expect(byId('n-ok')['action_label'], 'Watch now');
    expect(byId('n-ok')['date'], '2026-12-24');
    expect(byId('n-junk')['action_label'], isNull);
    expect(byId('n-junk')['date'], isNull);
  });
}
