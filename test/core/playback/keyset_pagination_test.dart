import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/collections/keyset_cursor.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/watch_history.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

import '../reading/read_history_test.dart' show FakeReadingHistoryRemote;
import 'watch_history_supabase_test.dart' show FakeHistoryRemote;

/// Ronde 64 keyset pagination, store layer: pull/loadMore sessions
/// against the in-memory fakes, whose pageFor is an oracle written
/// from the specification (strictly-after tuple), not the production
/// predicate. Pure encoding/state rules are in
/// keyset_cursor_test.dart; the real wire format (quoted ids, the
/// novel double-`or`, seed/notify enumeration cursors) is captured
/// from actual HTTP requests in keyset_remote_vps_test.dart.
void main() {
  late Directory tmpDir;
  late FakeHistoryRemote fake;
  late WatchHistory history;
  late FakeReadingHistoryRemote readFake;
  late ReadHistory reading;

  setUp(() async {
    tmpDir = await Directory.systemTemp.createTemp('keyset_pagination');
    Hive.init(tmpDir.path);
    await WatchHistory.init();
    await ReadHistory.init();
    fake = FakeHistoryRemote();
    history = WatchHistory(SupabaseService(), () => 'user1', remote: fake);
    readFake = FakeReadingHistoryRemote();
    reading = ReadHistory(
      SupabaseService(),
      () => 'user1',
      remote: readFake,
    );
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
  });

  Map<String, dynamic> wRow(
    String show, {
    required int updated,
    String source = 'src',
    String user = 'user1',
    String? profile,
    String? title,
  }) => {
    'user_key': user,
    'profile_id': profile,
    'source_id': source,
    'show_id': show,
    'show_title': title ?? 'T $show',
    'cover': null,
    'cover_headers': null,
    'show_url': 'https://x/$show',
    'category': 'sub',
    'episode_id': 'ep1',
    'episode_number': 1,
    'episode_url': 'https://x/$show/ep1',
    'position_ms': 1000,
    'duration_ms': 10000,
    'updated_at': updated,
    'mal_id': null,
  };

  /// [n] rows, show000 newest ... show(n-1) oldest, updated strictly
  /// decreasing so cloud order is show000, show001, ...
  void seedWatch(int n) {
    for (var i = 0; i < n; i++) {
      fake.rows.add(
        wRow('show${i.toString().padLeft(3, '0')}', updated: 100000 - i),
      );
    }
  }

  Set<String> localWatchIds() =>
      history.all().map((e) => '${e.showId}').toSet();

  Future<void> drainWatch() async {
    var guard = 0;
    while (history.hasMoreCloudPages()) {
      expect(++guard, lessThan(10), reason: 'session must terminate');
      await history.loadMoreFromCloud();
    }
  }

  group('watch boundaries (T1-T4)', () {
    for (final n in [0, 1, 199, 200, 201, 400, 401]) {
      test('$n rows: session delivers each exactly once', () async {
        seedWatch(n);
        await history.pullFromCloud();
        await drainWatch();
        expect(localWatchIds(), hasLength(n));
        expect(history.hasMoreCloudPages(), isFalse);
        // Cursors requested: first page from the top, then strictly
        // forward, never repeating within the session.
        expect(fake.pageCursors.first, isNull);
        final rest = fake.pageCursors.skip(1).whereType<HistoryCursor>();
        final seen = <HistoryCursor>{};
        HistoryCursor? prev;
        for (final cursor in rest) {
          expect(seen.add(cursor), isTrue, reason: 'cursor repeated');
          if (prev != null) expect(cursor.isAfter(prev), isTrue);
          prev = cursor;
        }
      });
    }

    test('exactly 200: one extra empty fetch, then no fetch at all',
        () async {
      seedWatch(200);
      await history.pullFromCloud();
      expect(history.hasMoreCloudPages(), isTrue); // full page
      expect(await history.loadMoreFromCloud(), isFalse); // empty page
      expect(history.hasMoreCloudPages(), isFalse);
      final calls = fake.pageCursors.length;
      expect(await history.loadMoreFromCloud(), isFalse);
      expect(fake.pageCursors, hasLength(calls)); // zero remote calls
    });

    test('empty cloud: hasMore false, no cursor invented, local kept',
        () async {
      await history.pullFromCloud();
      expect(history.hasMoreCloudPages(), isFalse);
      final state = Hive.box(
        WatchHistory.syncMetaBox,
      ).get('watch_history_page:user1') as Map;
      expect(state['v'], 2);
      expect(state['cursor'], isNull);
      expect(state.containsKey('offset'), isFalse);
    });
  });

  group('watch mutation between pages (T5-T13)', () {
    test('insert at front + delete at front: no duplicate, no skip',
        () async {
      seedWatch(401);
      await history.pullFromCloud();
      expect(localWatchIds(), hasLength(200));
      // The two offset-drift killers at once.
      fake.rows.add(wRow('brand-new', updated: 200000));
      fake.rows.removeWhere((r) => r['show_id'] == 'show000');
      await drainWatch();
      // brand-new waits for the next pull; every stable row arrived;
      // show000 was already local and merge never deletes.
      expect(localWatchIds(), hasLength(401));
      expect(localWatchIds(), isNot(contains('brand-new')));
      expect(localWatchIds(), contains('show200'));
      expect(localWatchIds(), contains('show400'));
      await history.pullFromCloud();
      expect(localWatchIds(), contains('brand-new'));
    });

    test('insert behind cursor, delete behind, delete cursor row',
        () async {
      seedWatch(401);
      await history.pullFromCloud();
      final cursorShow = 'show199'; // last row of page one
      fake.rows.removeWhere((r) => r['show_id'] == cursorShow);
      fake.rows.removeWhere((r) => r['show_id'] == 'show300');
      // Behind the cursor (older than page one) and at the very tail.
      fake.rows.add(wRow('behind', updated: 100000 - 250));
      fake.rows.add(wRow('tail', updated: 1));
      await drainWatch();
      final ids = localWatchIds();
      expect(ids, containsAll(['behind', 'tail', 'show200', 'show400']));
      expect(ids, isNot(contains('show300'))); // deleted before its turn
      expect(ids, hasLength(402)); // page one + 200 remaining + 2 inserted
    });

    test('update crossing the cursor both ways', () async {
      seedWatch(401);
      await history.pullFromCloud();
      // Not yet fetched, jumps in front of the cursor: skipped this
      // session, delivered by the next pull at the top.
      fake.rows.firstWhere((r) => r['show_id'] == 'show350')['updated_at'] =
          300000;
      // Already fetched, updated newer: not refetched, no duplicate.
      fake.rows.firstWhere((r) => r['show_id'] == 'show010')['updated_at'] =
          300001;
      await drainWatch();
      expect(localWatchIds(), hasLength(400));
      expect(localWatchIds(), isNot(contains('show350')));
      await history.pullFromCloud();
      expect(localWatchIds(), hasLength(401));
      expect(history.all().first.showId, 'show010');
    });

    test('mass mutation: stable rows all arrive exactly once', () async {
      seedWatch(401);
      await history.pullFromCloud();
      for (var i = 0; i < 50; i++) {
        fake.rows.add(wRow('front$i', updated: 200000 + i));
      }
      fake.rows.removeWhere((r) {
        final id = '${r['show_id']}';
        return id.startsWith('show3') && int.parse(id.substring(4)) < 350;
      }); // show300..show349 gone before their turn
      for (var i = 200; i < 250; i++) {
        fake.rows.firstWhere(
          (r) => r['show_id'] == 'show$i',
        )['updated_at'] = 400000 + i; // jump in front of the cursor
      }
      await drainWatch();
      final ids = localWatchIds();
      // 200 page one + show250..show299 + show350..show400.
      expect(ids, hasLength(200 + 50 + 51));
      expect(ids, containsAll(['show250', 'show299', 'show350', 'show400']));
      expect(ids.where((id) => id.startsWith('front')), isEmpty);
    });

    test('seeded random mutations: stable subset complete, terminates',
        () async {
      final rng = Random(42);
      for (var i = 0; i < 450; i++) {
        fake.rows.add(
          wRow(
            'r${i.toString().padLeft(3, '0')}',
            updated: rng.nextInt(6), // heavy ties
            source: 'src${i % 3}',
          ),
        );
      }
      final stable = fake.rows.map((r) => '${r['show_id']}').toSet();
      await history.pullFromCloud();
      var inserted = 0;
      var guard = 0;
      while (history.hasMoreCloudPages()) {
        expect(++guard, lessThan(12));
        for (var m = 0, n = rng.nextInt(15); m < n; m++) {
          switch (rng.nextInt(3)) {
            case 0:
              fake.rows.add(
                wRow('ins${inserted++}', updated: rng.nextInt(9)),
              );
            case 1:
              if (fake.rows.isNotEmpty) {
                final victim = fake.rows.removeAt(
                  rng.nextInt(fake.rows.length),
                );
                stable.remove('${victim['show_id']}');
              }
            case 2:
              if (fake.rows.isNotEmpty) {
                final row = fake.rows[rng.nextInt(fake.rows.length)];
                stable.remove('${row['show_id']}');
                row['updated_at'] = rng.nextInt(9);
              }
          }
        }
        await history.loadMoreFromCloud();
      }
      final ids = localWatchIds();
      expect(ids, containsAll(stable));
      expect(history.all(), hasLength(ids.length)); // no local duplicates
    });
  });

  group('watch ties and tie-break (T15-T19)', () {
    test('401 rows, one timestamp: boundary inside the tie group',
        () async {
      for (var i = 0; i < 401; i++) {
        fake.rows.add(
          wRow('show${i.toString().padLeft(3, '0')}', updated: 777),
        );
      }
      await history.pullFromCloud();
      await drainWatch();
      expect(localWatchIds(), hasLength(401));
    });

    test('same timestamp and source: show id alone breaks the tie',
        () async {
      for (var i = 0; i < 401; i++) {
        fake.rows.add(
          wRow('s${i.toString().padLeft(3, '0')}', updated: 5, source: 'one'),
        );
      }
      await history.pullFromCloud();
      // Cursor is page one's last cloud row, s199.
      await history.loadMoreFromCloud();
      expect(
        fake.pageCursors.last,
        const HistoryCursor(updated: 5, sourceId: 'one', showId: 's199'),
      );
      await drainWatch();
      expect(localWatchIds(), hasLength(401));
    });

    test('title order never becomes the cursor (T17)', () async {
      // Titles sort exactly opposite to (source, show): a cursor
      // taken from the local title-sorted display would skip rows.
      for (var i = 0; i < 401; i++) {
        fake.rows.add(
          wRow(
            'show${i.toString().padLeft(3, '0')}',
            updated: 42,
            title: 'T${(400 - i).toString().padLeft(3, '0')}',
          ),
        );
      }
      await history.pullFromCloud();
      await history.loadMoreFromCloud();
      expect(
        fake.pageCursors.last,
        const HistoryCursor(updated: 42, sourceId: 'src', showId: 'show199'),
      );
      await drainWatch();
      expect(localWatchIds(), hasLength(401));
    });

    test('updated=0 legacy tail crossing a page boundary', () async {
      seedWatch(150);
      for (var i = 0; i < 150; i++) {
        fake.rows.add(
          wRow('legacy${i.toString().padLeft(3, '0')}', updated: 0),
        );
      }
      await history.pullFromCloud();
      await drainWatch();
      expect(localWatchIds(), hasLength(300));
    });
  });

  group('watch pull reset, legacy and corrupt state (T31, T32, T40)',
      () {
    test('pull resets the cursor to the end of page one', () async {
      seedWatch(401);
      await history.pullFromCloud();
      await history.loadMoreFromCloud();
      expect(localWatchIds(), hasLength(400));
      fake.rows.add(wRow('brand-new', updated: 200000));
      await history.pullFromCloud();
      expect(localWatchIds(), contains('brand-new'));
      // Next loadMore continues from page one's end (show198 is now
      // the 200th row), it does not jump to the old deep cursor and
      // strand show199/show200.
      await history.loadMoreFromCloud();
      expect(
        fake.pageCursors.last,
        const HistoryCursor(updated: 100000 - 198, sourceId: 'src', showId: 'show198'),
      );
      await drainWatch();
      expect(localWatchIds(), hasLength(402));
    });

    test('legacy {offset: 400} state is ignored, starts at the top',
        () async {
      seedWatch(401);
      await Hive.box(WatchHistory.syncMetaBox).put(
        'watch_history_page:user1',
        {'offset': 400, 'hasMore': true},
      );
      expect(await history.loadMoreFromCloud(), isTrue);
      expect(localWatchIds(), hasLength(200));
      expect(localWatchIds(), contains('show000'));
      await drainWatch();
      expect(localWatchIds(), hasLength(401));
      final state = Hive.box(
        WatchHistory.syncMetaBox,
      ).get('watch_history_page:user1') as Map;
      expect(state['v'], 2);
      expect(state.containsKey('offset'), isFalse);
    });

    test('legacy {offset: 0, hasMore: false} does not bury history',
        () async {
      seedWatch(201);
      await Hive.box(WatchHistory.syncMetaBox).put(
        'watch_history_page:user1',
        {'offset': 0, 'hasMore': false},
      );
      expect(history.hasMoreCloudPages(), isTrue);
      await drainWatch();
      expect(localWatchIds(), hasLength(201));
    });

    test('corrupt and foreign states reset to a full first page',
        () async {
      seedWatch(201);
      final corrupt = <Object>[
        'junk',
        42,
        {'v': 3, 'scope': 'watch_history_page:user1', 'hasMore': false},
        {
          'v': 2,
          'scope': 'watch_history_page:someone-else',
          'cursor': {'u': 1, 's': 'src', 'h': 'show400'},
          'hasMore': false,
        },
        {
          'v': 2,
          'scope': 'watch_history_page:user1',
          'cursor': {'u': 'soon', 's': 'src', 'h': 'show199'},
          'hasMore': true,
        },
        {
          'v': 2,
          'scope': 'watch_history_page:user1',
          'cursor': {'u': 5, 's': 'src'},
          'hasMore': true,
        },
      ];
      for (final raw in corrupt) {
        await history.clearLocal();
        await Hive.box(
          WatchHistory.syncMetaBox,
        ).put('watch_history_page:user1', raw);
        expect(history.hasMoreCloudPages(), isTrue, reason: '$raw');
        expect(await history.loadMoreFromCloud(), isTrue, reason: '$raw');
        expect(localWatchIds(), hasLength(200), reason: '$raw');
        await drainWatch();
        expect(localWatchIds(), hasLength(201), reason: '$raw');
      }
    });

    test('failed page retries with exactly the same cursor (T37)',
        () async {
      seedWatch(401);
      await history.pullFromCloud();
      fake.failNextPage = true;
      expect(await history.loadMoreFromCloud(), isTrue);
      expect(localWatchIds(), hasLength(200));
      expect(await history.loadMoreFromCloud(), isTrue);
      expect(localWatchIds(), hasLength(400));
      // pull(null), failed(cursor), retry(same cursor)
      expect(fake.pageCursors, hasLength(3));
      expect(fake.pageCursors[1], isNotNull);
      expect(fake.pageCursors[2], fake.pageCursors[1]);
    });

    test('malformed last row of a full page does not advance (T24)',
        () async {
      // All updated=0: cloud order is show id order, page one ends
      // at show199, whose updated_at is null (foreign backend row).
      for (var i = 0; i < 201; i++) {
        fake.rows.add(
          wRow('show${i.toString().padLeft(3, '0')}', updated: 0),
        );
      }
      fake.rows.firstWhere(
        (r) => r['show_id'] == 'show199',
      )['updated_at'] = null;
      await history.pullFromCloud();
      expect(localWatchIds(), hasLength(200));
      // State reset to the top with hasMore true: loadMore refetches
      // page one instead of guessing past the unknown tuple.
      expect(history.hasMoreCloudPages(), isTrue);
      fake.rows.firstWhere((r) => r['show_id'] == 'show199')['updated_at'] =
          0;
      await drainWatch();
      expect(localWatchIds(), hasLength(201));
      expect(fake.pageCursors[1], isNull); // refetched from the top
    });

    test('concurrent loadMore / pull+loadMore never skip (T38)', () async {
      seedWatch(401);
      await history.pullFromCloud();
      await Future.wait([
        history.loadMoreFromCloud(),
        history.loadMoreFromCloud(),
      ]);
      await drainWatch();
      expect(localWatchIds(), hasLength(401));
      // Pull racing loadMore: whichever state write lands last, the
      // cursor is page-one-end or page-two-end, and draining after
      // it completes the session with no gap.
      await Future.wait([
        history.pullFromCloud(),
        history.loadMoreFromCloud(),
      ]);
      await drainWatch();
      expect(localWatchIds(), hasLength(401));
      expect(history.all(), hasLength(401));
    });

    test('clearLocal drops the cursor state (T35)', () async {
      seedWatch(401);
      await history.pullFromCloud();
      await history.loadMoreFromCloud();
      await history.clearLocal();
      expect(history.all(), isEmpty);
      await history.pullFromCloud();
      expect(localWatchIds(), hasLength(200));
      await drainWatch();
      expect(localWatchIds(), hasLength(401));
    });
  });


  group('watch pull/loadMore race (MEDIUM-1)', () {
    // 601 rows; pull + 2x loadMore leaves the cursor at show599 with
    // hasMore true and 600 rows local. Then 60 new rows land in front
    // and show250 is updated on another device to rank ~252 with new
    // progress. A loadMore that finishes after the pull reset must
    // not overwrite that reset with its deep cursor + hasMore=false:
    // that stranded show250's progress with the drain stopped, which
    // is exactly what the pull reset exists to prevent. The gates
    // force the late completion deterministically, no timers.
    Future<({_GatedWatchRemote remote, WatchHistory store})>
    deepWatch() async {
      final remote = _GatedWatchRemote();
      for (var i = 0; i < 601; i++) {
        remote.rows.add(
          wRow('show${i.toString().padLeft(3, '0')}', updated: 100000 - i),
        );
      }
      final store = WatchHistory(
        SupabaseService(),
        () => 'user1',
        remote: remote,
      );
      await store.pullFromCloud();
      await store.loadMoreFromCloud();
      await store.loadMoreFromCloud();
      expect(store.all(), hasLength(600));
      expect(store.hasMoreCloudPages(), isTrue);
      for (var i = 0; i < 60; i++) {
        remote.rows.add(
          wRow('new${i.toString().padLeft(2, '0')}', updated: 200000 - i),
        );
      }
      final moved = remote.rows.firstWhere((r) => r['show_id'] == 'show250');
      // Ties show190's timestamp and sorts after it: rank 252.
      moved['updated_at'] = 100000 - 190;
      moved['position_ms'] = 7777;
      return (remote: remote, store: store);
    }

    void expectResetWon(WatchHistory store) {
      // Page one is now the 60 new rows + show000..show139.
      expect(store.hasMoreCloudPages(), isTrue);
      final state = Hive.box(
        WatchHistory.syncMetaBox,
      ).get('watch_history_page:user1') as Map;
      expect(state['hasMore'], isTrue);
      expect((state['cursor'] as Map)['h'], 'show139');
    }

    Future<void> expectDrainDeliversUpdate(WatchHistory store) async {
      var guard = 0;
      while (store.hasMoreCloudPages()) {
        expect(++guard, lessThan(10), reason: 'drain must terminate');
        await store.loadMoreFromCloud();
      }
      expect(store.all(), hasLength(661));
      final entry = store.all().firstWhere(
        (e) => '${e.showId}' == 'show250',
      );
      expect(entry.position.inMilliseconds, 7777);
      expect(entry.updatedAt, 100000 - 190);
    }

    test('loadMore started before pull, finishing after, loses to '
        'the reset', () async {
      final (:remote, :store) = await deepWatch();
      final deepGate = Completer<void>();
      remote.deepPageGate = deepGate;
      final lateLoadMore = store.loadMoreFromCloud(); // parked in pageFor
      await store.pullFromCloud(); // the reset lands first
      deepGate.complete();
      // Reports the reset's hasMore, not its own exhausted deep page.
      expect(await lateLoadMore, isTrue);
      expectResetWon(store);
      await expectDrainDeliversUpdate(store);
    });

    test('loadMore started during pull, finishing after, loses to '
        'the reset', () async {
      final (:remote, :store) = await deepWatch();
      final firstGate = Completer<void>();
      final deepGate = Completer<void>();
      remote.firstPageGate = firstGate;
      remote.deepPageGate = deepGate;
      final pull = store.pullFromCloud(); // parked fetching page one
      // Reads the still-deep stored cursor, then parks in pageFor.
      final lateLoadMore = store.loadMoreFromCloud();
      firstGate.complete();
      await pull;
      deepGate.complete();
      expect(await lateLoadMore, isTrue);
      expectResetWon(store);
      await expectDrainDeliversUpdate(store);
    });


    test('older pull finishing after a newer pull does not bury '
        'rows', () async {
      final remote = _GatedWatchRemote();
      for (var i = 0; i < 150; i++) {
        remote.rows.add(
          wRow('show${i.toString().padLeft(3, '0')}', updated: 100000 - i),
        );
      }
      final store = WatchHistory(
        SupabaseService(),
        () => 'user1',
        remote: remote,
      );
      await store.pullFromCloud();
      expect(store.hasMoreCloudPages(), isFalse);
      // This pull's page-one snapshot is the short 150-row page; its
      // response is parked while 400 rows arrive and a newer pull
      // resets the cursor with hasMore=true.
      final staleGate = Completer<void>();
      remote.firstPageGate = staleGate;
      final stalePull = store.pullFromCloud();
      for (var i = 0; i < 400; i++) {
        remote.rows.add(
          wRow('new${i.toString().padLeft(3, '0')}', updated: 200000 - i),
        );
      }
      await store.pullFromCloud();
      expect(store.hasMoreCloudPages(), isTrue);
      staleGate.complete();
      await stalePull;
      // The stale pull must not overwrite the reset with its short
      // page's hasMore=false.
      expect(store.hasMoreCloudPages(), isTrue);
      var guard = 0;
      while (store.hasMoreCloudPages()) {
        expect(++guard, lessThan(10), reason: 'drain must terminate');
        await store.loadMoreFromCloud();
      }
      expect(store.all(), hasLength(550));
    });

    test('loadMore finishing after clearAll does not resurrect the '
        'page state', () async {
      final remote = _GatedWatchRemote();
      for (var i = 0; i < 401; i++) {
        remote.rows.add(
          wRow('show${i.toString().padLeft(3, '0')}', updated: 100000 - i),
        );
      }
      final store = WatchHistory(
        SupabaseService(),
        () => 'user1',
        remote: remote,
      );
      await store.pullFromCloud();
      await store.loadMoreFromCloud();
      final deepGate = Completer<void>();
      remote.deepPageGate = deepGate;
      final lateLoadMore = store.loadMoreFromCloud(); // parked in pageFor
      await store.clearAll();
      deepGate.complete();
      await lateLoadMore;
      expect(
        Hive.box(WatchHistory.syncMetaBox).get('watch_history_page:user1'),
        isNull,
      );
    });

    test('loadMore starting mid-clearLocal loop does not resurrect '
        'the page state (LOW-4)', () async {
      // clearLocal bumps all epochs, clears the box, bumps again,
      // then deletes meta keys one by one. A loadMore that starts
      // after that second bump but before its state key is deleted
      // captures a still-current epoch and reads the deep cursor;
      // without a closing bump after the loop its late write
      // resurrects {cursor: show600, hasMore: false} over the
      // cleared state. Filler keys stretch the loop so the starter
      // deterministically lands inside it, state key last.
      final remote = _GatedWatchRemote();
      for (var i = 0; i < 601; i++) {
        remote.rows.add(
          wRow('show${i.toString().padLeft(3, '0')}', updated: 100000 - i),
        );
      }
      final store = WatchHistory(
        SupabaseService(),
        () => 'user1',
        remote: remote,
      );
      await store.pullFromCloud();
      await store.loadMoreFromCloud();
      await store.loadMoreFromCloud();
      expect(store.hasMoreCloudPages(), isTrue); // cursor at show599
      final meta = Hive.box(WatchHistory.syncMetaBox);
      const stateKey = 'watch_history_page:user1';
      final deepState = meta.get(stateKey);
      await meta.putAll({for (var i = 0; i < 3000; i++) 'p:filler$i': i});
      // Re-insert the state last so the delete loop reaches it last.
      await meta.delete(stateKey);
      await meta.put(stateKey, deepState);
      final initialLength = meta.length;
      final clear = store.clearLocal();
      // Wait until the delete loop is demonstrably running (keys
      // already gone, so the second bumpAll has happened) while
      // the state key is still present: the starter window.
      var guard = 0;
      while (meta.length > initialLength - 100) {
        expect(++guard, lessThan(100000), reason: 'loop must start');
        await Future<void>.delayed(Duration.zero);
      }
      expect(meta.get(stateKey), isNotNull);
      expect(meta.length, greaterThan(1000)); // loop still running
      final deepGate = Completer<void>();
      remote.deepPageGate = deepGate;
      final lateLoadMore = store.loadMoreFromCloud(); // parks in pageFor
      await clear;
      deepGate.complete();
      // Superseded by the closing bump: reports the stored
      // (absent, so hasMore) state and writes nothing back.
      expect(await lateLoadMore, isTrue);
      expect(meta.get(stateKey), isNull);
    });
  });

  group('watch scope isolation (T36, T39)', () {
    test('two profiles page independently when interleaved', () async {
      var activeProfile = 'default';
      final scoped = WatchHistory(
        SupabaseService(),
        () => 'user1',
        remote: fake,
        currentProfileId: () => activeProfile,
      );
      seedWatch(201);
      for (var i = 0; i < 201; i++) {
        fake.rows.add(
          wRow(
            'kid${i.toString().padLeft(3, '0')}',
            updated: 50000 - i,
            profile: 'kid',
          ),
        );
      }
      await scoped.pullFromCloud();
      activeProfile = 'kid';
      await scoped.pullFromCloud();
      expect(scoped.all(), hasLength(200));
      await scoped.loadMoreFromCloud();
      expect(scoped.all(), hasLength(201));
      activeProfile = 'default';
      expect(scoped.all(), hasLength(200)); // kid paging moved nothing
      await scoped.loadMoreFromCloud();
      expect(scoped.all(), hasLength(201));
    });

    test('signed out: no pages, no fetch', () async {
      final signedOut = WatchHistory(
        SupabaseService(),
        () => null,
        remote: fake,
      );
      seedWatch(201);
      expect(signedOut.hasMoreCloudPages(), isFalse);
      expect(await signedOut.loadMoreFromCloud(), isFalse);
      expect(fake.pageCursors, isEmpty);
    });
  });

  group('reading keyset (T30, T36, T40)', () {
    Map<String, dynamic> rRow(
      String show, {
      required int updated,
      required String? type,
    }) => {
      'user_key': 'user1',
      'profile_id': null,
      'source_id': 'src',
      'show_id': show,
      'title': 'T $show',
      'cover': null,
      'chapter_id': 'ch1',
      'chapter_number': 1,
      'chapter_url': 'u',
      'pos': 1,
      'total': 20,
      'updated_ms': updated,
      'type': type,
    };

    test('novel legacy type=null rows cross the page boundary, '
        'manga does not leak in', () async {
      for (var i = 0; i < 201; i++) {
        readFake.rows.add(
          rRow(
            'novel${i.toString().padLeft(3, '0')}',
            updated: 100000 - i,
            type: null, // legacy row: novel
          ),
        );
      }
      for (var i = 0; i < 50; i++) {
        readFake.rows.add(
          rRow('manga$i', updated: 200000 - i, type: 'manga'),
        );
      }
      await reading.pullFromCloud();
      expect(
        reading.all().where((e) => e.type == ProviderType.novel),
        hasLength(200),
      );
      expect(
        reading.all().where((e) => e.type == ProviderType.manga),
        hasLength(50),
      );
      expect(reading.hasMoreCloudPages(ProviderType.manga), isFalse);
      expect(await reading.loadMoreFromCloud(ProviderType.novel), isFalse);
      expect(
        reading.all().where((e) => e.type == ProviderType.novel),
        hasLength(201),
      );
    });

    test('manga and novel cursors are independent when interleaved',
        () async {
      for (var i = 0; i < 201; i++) {
        readFake.rows.add(
          rRow(
            'manga${i.toString().padLeft(3, '0')}',
            updated: 100000 - i,
            type: 'manga',
          ),
        );
        readFake.rows.add(
          rRow(
            'novel${i.toString().padLeft(3, '0')}',
            updated: 100000 - i,
            type: 'novel',
          ),
        );
      }
      await reading.pullFromCloud();
      expect(reading.all(), hasLength(400));
      await reading.loadMoreFromCloud(ProviderType.manga);
      expect(reading.all(), hasLength(401));
      expect(reading.hasMoreCloudPages(ProviderType.novel), isTrue);
      await reading.loadMoreFromCloud(ProviderType.novel);
      expect(reading.all(), hasLength(402));
    });

    test('pull resets each type cursor to its page-one end', () async {
      for (var i = 0; i < 201; i++) {
        readFake.rows.add(
          rRow(
            'novel${i.toString().padLeft(3, '0')}',
            updated: 100000 - i,
            type: 'novel',
          ),
        );
      }
      await reading.pullFromCloud();
      await reading.loadMoreFromCloud(ProviderType.novel);
      expect(reading.hasMoreCloudPages(ProviderType.novel), isFalse);
      await reading.pullFromCloud();
      expect(reading.hasMoreCloudPages(ProviderType.novel), isTrue);
      await reading.loadMoreFromCloud(ProviderType.novel);
      final novelCursors = readFake.pageCursors
          .where((c) => c.$1 == ProviderType.novel)
          .map((c) => c.$2)
          .toList();
      // pull(null), loadMore(cursor199), pull(null), loadMore(cursor199)
      expect(novelCursors, hasLength(4));
      expect(novelCursors[0], isNull);
      expect(novelCursors[1], isNotNull);
      expect(novelCursors[2], isNull);
      expect(novelCursors[3], novelCursors[1]);
      expect(reading.all(), hasLength(201)); // refetch merged, no dupes
    });

    test('legacy/corrupt reading state resets that type to the top',
        () async {
      for (var i = 0; i < 201; i++) {
        readFake.rows.add(
          rRow(
            'novel${i.toString().padLeft(3, '0')}',
            updated: 100000 - i,
            type: 'novel',
          ),
        );
      }
      await Hive.box(ReadHistory.syncMetaBox).put(
        'reading_history_page:user1:novel',
        {'offset': 400, 'hasMore': false},
      );
      expect(reading.hasMoreCloudPages(ProviderType.novel), isTrue);
      expect(await reading.loadMoreFromCloud(ProviderType.novel), isTrue);
      expect(reading.all(), hasLength(200));
      expect(await reading.loadMoreFromCloud(ProviderType.novel), isFalse);
      expect(reading.all(), hasLength(201));
    });

    test('a manga state copied into the novel key is foreign', () async {
      for (var i = 0; i < 201; i++) {
        readFake.rows.add(
          rRow(
            'novel${i.toString().padLeft(3, '0')}',
            updated: 100000 - i,
            type: 'novel',
          ),
        );
      }
      await reading.pullFromCloud(); // writes both type states
      final meta = Hive.box(ReadHistory.syncMetaBox);
      final mangaState = meta.get('reading_history_page:user1:manga');
      await meta.put('reading_history_page:user1:novel', mangaState);
      await reading.clearLocal();
      await meta.put('reading_history_page:user1:novel', mangaState);
      // Foreign scope marker: reset, first page again, nothing buried.
      expect(await reading.loadMoreFromCloud(ProviderType.novel), isTrue);
      expect(reading.all(), hasLength(200));
    });

    test('novel loadMore finishing after pull loses to the reset '
        '(MEDIUM-1)', () async {
      // Reading twin of the watch race: 601 novel rows, cursor deep
      // at novel599, then 60 new rows in front and novel250 updated
      // on another device to rank ~252. The late loadMore must not
      // overwrite the pull reset with hasMore=false and strand it.
      final remote = _GatedReadingRemote();
      for (var i = 0; i < 601; i++) {
        remote.rows.add(
          rRow(
            'novel${i.toString().padLeft(3, '0')}',
            updated: 100000 - i,
            type: 'novel',
          ),
        );
      }
      final store = ReadHistory(
        SupabaseService(),
        () => 'user1',
        remote: remote,
      );
      await store.pullFromCloud();
      await store.loadMoreFromCloud(ProviderType.novel);
      await store.loadMoreFromCloud(ProviderType.novel);
      expect(store.all(), hasLength(600));
      expect(store.hasMoreCloudPages(ProviderType.novel), isTrue);
      for (var i = 0; i < 60; i++) {
        remote.rows.add(
          rRow(
            'new${i.toString().padLeft(2, '0')}',
            updated: 200000 - i,
            type: 'novel',
          ),
        );
      }
      final moved = remote.rows.firstWhere(
        (r) => r['show_id'] == 'novel250',
      );
      moved['updated_ms'] = 100000 - 190; // ties novel190, sorts after it
      moved['pos'] = 7;
      final deepGate = Completer<void>();
      remote.deepPageGate = deepGate;
      final lateLoadMore = store.loadMoreFromCloud(
        ProviderType.novel,
      ); // parked in pageFor
      await store.pullFromCloud(); // the reset lands first
      deepGate.complete();
      expect(await lateLoadMore, isTrue);
      expect(store.hasMoreCloudPages(ProviderType.novel), isTrue);
      final state = Hive.box(
        ReadHistory.syncMetaBox,
      ).get('reading_history_page:user1:novel') as Map;
      expect(state['hasMore'], isTrue);
      // Page one is now the 60 new rows + novel000..novel139.
      expect((state['cursor'] as Map)['h'], 'novel139');
      var guard = 0;
      while (store.hasMoreCloudPages(ProviderType.novel)) {
        expect(++guard, lessThan(10), reason: 'drain must terminate');
        await store.loadMoreFromCloud(ProviderType.novel);
      }
      expect(store.all(), hasLength(661));
      final entry = store.all().firstWhere(
        (e) => '${e.showId}' == 'novel250',
      );
      expect(entry.pos, 7);
      expect(entry.updatedMs, 100000 - 190);
    });

    test('novel loadMore starting mid-clearLocal loop does not '
        'resurrect the page state (LOW-4)', () async {
      // Reading twin of the watch starter race: the loadMore
      // starts after clearLocal's second bumpAll but before the
      // novel state key is deleted, captures a still-current
      // epoch, and parks; without a closing bump after the loop
      // its late write resurrects the deep novel cursor with
      // hasMore=false over the cleared state.
      final remote = _GatedReadingRemote();
      for (var i = 0; i < 601; i++) {
        remote.rows.add(
          rRow(
            'novel${i.toString().padLeft(3, '0')}',
            updated: 100000 - i,
            type: 'novel',
          ),
        );
      }
      final store = ReadHistory(
        SupabaseService(),
        () => 'user1',
        remote: remote,
      );
      await store.pullFromCloud();
      await store.loadMoreFromCloud(ProviderType.novel);
      await store.loadMoreFromCloud(ProviderType.novel);
      expect(store.hasMoreCloudPages(ProviderType.novel), isTrue);
      final meta = Hive.box(ReadHistory.syncMetaBox);
      const stateKey = 'reading_history_page:user1:novel';
      final deepState = meta.get(stateKey);
      await meta.putAll({for (var i = 0; i < 3000; i++) 'p:filler$i': i});
      // Re-insert the state last so the delete loop reaches it last.
      await meta.delete(stateKey);
      await meta.put(stateKey, deepState);
      final initialLength = meta.length;
      final clear = store.clearLocal();
      var guard = 0;
      while (meta.length > initialLength - 100) {
        expect(++guard, lessThan(100000), reason: 'loop must start');
        await Future<void>.delayed(Duration.zero);
      }
      expect(meta.get(stateKey), isNotNull);
      expect(meta.length, greaterThan(1000)); // loop still running
      final deepGate = Completer<void>();
      remote.deepPageGate = deepGate;
      final lateLoadMore = store.loadMoreFromCloud(
        ProviderType.novel,
      ); // parks in pageFor
      await clear;
      deepGate.complete();
      expect(await lateLoadMore, isTrue);
      expect(meta.get(stateKey), isNull);
    });
  });
}

/// Fake whose page responses can be parked on a [Completer] so race
/// tests force an operation to finish after a pull reset (or a
/// clear) deterministically instead of relying on timer delays. The
/// page is computed when the request arrives and only the response
/// is delayed, like a slow network; each gate is consumed by the
/// first matching request.
class _GatedWatchRemote extends FakeHistoryRemote {
  Completer<void>? firstPageGate;
  Completer<void>? deepPageGate;

  @override
  Future<List<Map<String, dynamic>>> pageFor(
    String userKey, {
    ProfileId? profileId,
    HistoryCursor? after,
  }) async {
    final gate = after == null ? firstPageGate : deepPageGate;
    if (after == null) {
      firstPageGate = null;
    } else {
      deepPageGate = null;
    }
    final page = await super.pageFor(
      userKey,
      profileId: profileId,
      after: after,
    );
    if (gate != null) await gate.future;
    return page;
  }
}

class _GatedReadingRemote extends FakeReadingHistoryRemote {
  Completer<void>? deepPageGate;

  @override
  Future<List<Map<String, dynamic>>> pageFor(
    String userKey, {
    ProfileId? profileId,
    required ProviderType type,
    HistoryCursor? after,
  }) async {
    final gate = after == null ? null : deepPageGate;
    deepPageGate = null;
    final page = await super.pageFor(
      userKey,
      profileId: profileId,
      type: type,
      after: after,
    );
    if (gate != null) await gate.future;
    return page;
  }
}
