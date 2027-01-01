// Siklus167 durian: a corrupt cloud row must fail closed per
// field like the local store (siklus166). last_count 1e30
// toInt() saturates to int64 max, so the merge overwrites a
// sane local count (the store then fail-closes it to 0 and
// old episodes re-announce). A far-future/pre-epoch updated_at/deleted_at
// poisons the later-action-wins comparison forever. Caps
// follow siklus166: count 1000000, ms 4102444800000.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Cloud implements NotifyRemote {
  final List<Map<String, dynamic>> rows;
  _Cloud(this.rows);
  @override
  Future<List<Map<String, dynamic>>> subscriptions(String uid) async =>
      [for (final r in rows) Map<String, dynamic>.from(r)];
  @override
  Future<List<Map<String, dynamic>>> notifications(String uid) async => [];
  @override
  Future<void> upsertSubscriptions(
      List<Map<String, dynamic>> rows) async {}
  @override
  Future<void> upsertNotifications(
      List<Map<String, dynamic>> rows) async {}
}

Map<String, dynamic> row({
  Object? count = 7,
  String? updated = '2026-11-29T12:00:00.000Z',
  String? deleted,
}) =>
    {
      'user_key': 'user-a',
      'profile_id': '',
      'id': 'x',
      'source_id': 'ani:1',
      'source_name': 'Ani',
      'url': 'a',
      'title': 'Show a',
      'cover': null,
      'cover_headers': null,
      'last_count': count,
      'mode': 'manga',
      'updated_at': updated,
      'deleted_at': deleted,
    };

void main() {
  late Directory dir;
  late SubscriptionStore subs;
  late AnnouncementStore feed;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('siklus167_durian');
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

  NotifySync make(List<Map<String, dynamic>> rows) => NotifySync(
        remote: _Cloud(rows),
        subscriptions: subs,
        announcements: feed,
        currentUserId: () => 'user-a',
      );

  test('huge cloud count/timestamp restore fail-closed, caps exact',
      () async {
    await make([
      row(count: 1e30, updated: '9999-12-31T00:00:00.000Z'),
    ]).reconcile();
    final s = subs.all().single;
    expect(s.lastCount, 0);
    expect(s.updatedAt, isNull);
    expect(s.title, 'Show a');
  });

  test('values at the caps are preserved exactly', () async {
    await make([
      row(count: 1000000, updated: '2100-01-01T00:00:00.000Z'),
    ]).reconcile();
    final s = subs.all().single;
    expect(s.lastCount, 1000000);
    expect(s.updatedAt, 4102444800000);
  });

  test('huge cloud count never overwrites a sane local count',
      () async {
    await subs.add(Subscription(
      sourceId: SourceId('ani:1'),
      url: WebUrl('a'),
      title: 'Show a',
      lastCount: 5,
      mode: ContentMode.manga,
      updatedAt: 1700000000000,
    ));
    await make([row(count: 1e30)]).reconcile();
    expect(subs.all().single.lastCount, 5);
  });

  test('far-future deleted_at does not delete, sane one does',
      () async {
    await subs.add(Subscription(
      sourceId: SourceId('ani:1'),
      url: WebUrl('a'),
      title: 'Show a',
      lastCount: 5,
      mode: ContentMode.manga,
      updatedAt: 1700000000000,
    ));
    await make([
      row(deleted: '9999-12-31T00:00:00.000Z'),
    ]).reconcile();
    expect(subs.all(), hasLength(1));
    // Sane = under the 2100 cap but after the local subscribe stamp
    // (add() stamps now): a hardcoded near date turned into a time
    // bomb once the calendar passed it (failed 1 Jan 2027).
    await make([
      row(deleted: '2099-01-01T12:00:00.000Z'),
    ]).reconcile();
    expect(subs.all(), isEmpty);
  });
}
