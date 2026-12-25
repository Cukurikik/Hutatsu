import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/announce/announcement.dart';
import 'package:hutatsu/core/notify/notify_sync.dart';
import 'package:hutatsu/core/notify/subscription_store.dart';
class _Cloud implements NotifyRemote {
  @override
  Future<List<Map<String, dynamic>>> subscriptions(String uid) async => [];
  @override
  Future<List<Map<String, dynamic>>> notifications(String uid) async => [];
  @override
  Future<void> upsertSubscriptions(List<Map<String, dynamic>> rows) async {}
  @override
  Future<void> upsertNotifications(List<Map<String, dynamic>> rows) async {}
}
void main() {
  late Directory dir;
  late NotifySync sync;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('notify152');
    Hive.init(dir.path);
    await AnnouncementStore.init();
    await SubscriptionStore.init();
    sync = NotifySync(
      remote: _Cloud(),
      subscriptions: SubscriptionStore(),
      announcements: AnnouncementStore(),
      currentUserId: () => 'user-a',
    );
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign typed library_sync_meta fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>('library_sync_meta');
    await foreign.put('k', 'v');
    await sync.adoptUser('user-a');
    await sync.forgetUser();
    await sync.reconcileIfStale();
    expect(foreign.length, 1);
    expect(foreign.get('k'), 'v');
  });
  test('mistyped dynamic meta treated as absent, overwrite works', () async {
    final box = await Hive.openBox<dynamic>('library_sync_meta');
    await box.put('notify_sync_user', 123);
    await box.put('notify_last_sync', 'soon');
    await sync.adoptUser('user-a');
    expect(box.get('notify_sync_user'), 'user-a');
    await sync.reconcileIfStale();
  });
  test('Object library_sync_meta read write delete round-trip', () async {
    final box = await Hive.openBox<Object>('library_sync_meta');
    await box.put('notify_sync_user', 'user-a');
    await box.put('notify_last_sync', 1);
    await sync.forgetUser();
    expect(box.get('notify_sync_user'), isNull);
    expect(box.get('notify_last_sync'), isNull);
    await sync.adoptUser('user-b');
    expect(box.get('notify_sync_user'), 'user-b');
  });
}
