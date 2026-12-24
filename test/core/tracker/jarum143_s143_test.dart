// jarum143: HiveTrackerRetryStore atas box tracker_retry_queue
// yang terbuka tipe asing tidak boleh throw HiveError mentah.
// load tertutup/non-List sudah fail-closed []; save yang tak
// tersimpan harus StateError, box asing utuh.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/tracker_retry_store.dart';

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum143');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  TrackerQueuedWrite entry() => TrackerQueuedWrite(
        trackerName: 'AniList',
        op: 'scrobble',
        args: const {'id': 999, 'progress': 3},
        auto: false,
        attempts: 0,
        enqueuedAtMs: DateTime.now().millisecondsSinceEpoch,
        nextAttemptAtMs: DateTime.now().millisecondsSinceEpoch,
      );

  Matcher unavailable() => throwsA(
        isA<StateError>().having(
          (e) => e.message,
          'message',
          'tracker_retry_queue unavailable',
        ),
      );

  group('jarum143 tracker_retry_queue tipe asing fail-closed', () {
    test(
        'Box<String> asing: load [] degradasi, save StateError, '
        'box utuh', () async {
      final foreign =
          await Hive.openBox<String>(HiveTrackerRetryStore.boxName);
      await foreign.put('foreign', 'keep');
      final s = HiveTrackerRetryStore();

      expect(await s.load(), isEmpty);
      await expectLater(s.save([entry()]), unavailable());
      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 1);
    });

    test('tertutup: load [], save init+buka sah utuh', () async {
      final s = HiveTrackerRetryStore();
      expect(await s.load(), isEmpty);
      await s.save([entry()]);
      final loaded = await s.load();
      expect(loaded, hasLength(1));
      expect(loaded.single.trackerName, 'AniList');
      expect(loaded.single.op, 'scrobble');
      expect(loaded.single.args['id'], 999);
    });

    test('dynamic sah: save+load+save kosong utuh', () async {
      await HiveTrackerRetryStore.init();
      final s = HiveTrackerRetryStore();
      await s.save([entry()]);
      expect(await s.load(), hasLength(1));
      await s.save(const []);
      expect(await s.load(), isEmpty);
    });

    test('Box<Object?> dan Box<Object> terbaca-tertulis', () async {
      final s = HiveTrackerRetryStore();
      await Hive.openBox<Object?>(HiveTrackerRetryStore.boxName);
      await s.save([entry()]);
      expect(await s.load(), hasLength(1));
      await Hive.close();
      Hive.init(dir.path);

      await Hive.openBox<Object>(HiveTrackerRetryStore.boxName);
      expect(await s.load(), hasLength(1));
      await s.save(const []);
      expect(await s.load(), isEmpty);
    });
  });
}
