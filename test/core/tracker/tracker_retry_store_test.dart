import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/tracker_retry_store.dart';

TrackerQueuedWrite _entry219({bool auto = false}) => TrackerQueuedWrite(
      trackerName: 'AniList',
      op: 'scrobble',
      args: const {'id': 219, 'progress': 3},
      auto: auto,
      attempts: 1,
      enqueuedAtMs: 1000,
      nextAttemptAtMs: 2000,
      lastError: 'offline',
    );

void main() {
  group('pin219 box tipe asing fail-closed', () {
    late Directory dir219;
    setUp(() async {
      await Hive.close();
      dir219 = await Directory.systemTemp.createTemp('pin219plum');
      Hive.init(dir219.path);
    });
    tearDown(() async {
      await Hive.close();
      if (dir219.existsSync()) dir219.deleteSync(recursive: true);
    });
    test('pin219 box Object? sah terbaca-tertulis persisten', () async {
      final box = await Hive.openBox<Object?>(HiveTrackerRetryStore.boxName);
      final store = HiveTrackerRetryStore();
      expect(await store.load(), isEmpty);
      await store.save([_entry219(auto: true)]);
      final loaded = await store.load();
      expect(loaded, hasLength(1));
      expect(loaded.single.trackerName, 'AniList');
      expect(loaded.single.auto, isTrue);
      expect(loaded.single.attempts, 1);
      expect(box.get('entries'), isA<List>());
    });
    test('pin219 box Object sah terbaca-tertulis', () async {
      await Hive.openBox<Object>(HiveTrackerRetryStore.boxName);
      final store = HiveTrackerRetryStore();
      await store.save([_entry219()]);
      expect(await store.load(), hasLength(1));
      await store.save(const []);
      expect(await store.load(), isEmpty);
    });
    test('pin219 box asing int default zero-write utuh', () async {
      final box = await Hive.openBox<int>(HiveTrackerRetryStore.boxName);
      await box.put('sentinel', 7);
      final store = HiveTrackerRetryStore();
      expect(await store.load(), isEmpty);
      // jarum143: save asing StateError jujur, bukan inert.
      await expectLater(store.save([_entry219()]), throwsStateError);
      expect(box.get('sentinel'), 7);
      expect(box.length, 1);
    });
    test('pin219 mistyped default lalu tertimpa', () async {
      final box = await Hive.openBox(HiveTrackerRetryStore.boxName);
      await box.put('entries', [
        {
          'trackerName': 'AniList',
          'op': 'scrobble',
          'args': {'id': 219},
          'auto': 'yes',
          'attempts': 'x',
          'enqueuedAtMs': 'x',
          'nextAttemptAtMs': true,
          'lastError': 42,
        },
        'junk',
        42,
      ]);
      final store = HiveTrackerRetryStore();
      final loaded = await store.load();
      expect(loaded, hasLength(1));
      expect(loaded.single.auto, isFalse);
      expect(loaded.single.attempts, 0);
      expect(loaded.single.enqueuedAtMs, 0);
      expect(loaded.single.nextAttemptAtMs, 0);
      expect(loaded.single.lastError, isNull);
      await store.save([_entry219()]);
      expect((await store.load()).single.attempts, 1);
      await box.put('entries', 'x');
      expect(await store.load(), isEmpty);
    });
    test('pin219 box tertutup save reopen init (semantik 225)', () async {
      final store = HiveTrackerRetryStore();
      expect(await store.load(), isEmpty);
      await store.save([_entry219()]);
      expect(Hive.isBoxOpen(HiveTrackerRetryStore.boxName), isTrue);
      expect(await store.load(), hasLength(1));
    });
  });
}
