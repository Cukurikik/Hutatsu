import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/tracker_retry_store.dart';

TrackerQueuedWrite _w() => const TrackerQueuedWrite(
      trackerName: 'AniList',
      op: 'scrobble',
      args: {'id': '1'},
      auto: true,
      attempts: 0,
      enqueuedAtMs: 1000,
      nextAttemptAtMs: 2000,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('retry-box225');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('225 Object? box save-load utuh auto flag terjaga', () async {
    await Hive.openBox<Object?>(HiveTrackerRetryStore.boxName);
    final s = HiveTrackerRetryStore();
    await s.save([_w()]);
    final loaded = await s.load();
    expect(loaded.length, 1);
    expect(loaded.single.auto, isTrue);
    expect(loaded.single.dedupeKey, _w().dedupeKey);
  });

  test('225 Object box mistyped fail-closed kosong lalu tertimpa', () async {
    final box = await Hive.openBox<Object>(HiveTrackerRetryStore.boxName);
    await box.put('entries', 'bukan-list');
    final s = HiveTrackerRetryStore();
    expect(await s.load(), isEmpty);
    await s.save([_w()]);
    expect((await s.load()).length, 1);
  });

  test('225 box asing int inert zero-write utuh tanpa reopen', () async {
    final foreign = await Hive.openBox<int>(HiveTrackerRetryStore.boxName);
    await foreign.put('keep', 7);
    final s = HiveTrackerRetryStore();
    expect(await s.load(), isEmpty);
    await expectLater(s.save([_w()]), throwsStateError);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(HiveTrackerRetryStore.boxName), isTrue);
  });

  test('225 tertutup load kosong save reopen jalur init sah', () async {
    final s = HiveTrackerRetryStore();
    expect(await s.load(), isEmpty);
    await s.save([_w()]);
    expect((await s.load()).length, 1);
  });
}
