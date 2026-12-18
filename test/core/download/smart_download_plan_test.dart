import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/download/smart_download.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Episode ep(double? n, {String? id, int? season}) => Episode(
  id: EntityId(id ?? 'e$n'),
  title: 'Episode $n',
  number: n,
  url: WebUrl('https://x/e$n${id == null ? '' : '-$id'}'),
  season: season,
);

List<Episode> eps(List<double> ns) => [for (final n in ns) ep(n)];

SmartAnchor anchor({
  double? number = 5,
  bool finished = true,
  int updatedAt = 1000,
  String sourceId = 'src',
  String showId = 'show',
  ContentMode mode = ContentMode.anime,
}) => SmartAnchor(
  sourceId: sourceId,
  showId: showId,
  showUrl: 'https://x/$showId',
  episodeId: 'e$number',
  episodeUrl: 'https://x/e$number',
  number: number,
  finished: finished,
  updatedAt: updatedAt,
  mode: mode,
);

SmartShowInput show({
  List<Episode>? episodes,
  SmartAnchor? anchorValue,
  bool withAnchor = true,
  Map<String, SmartItem> existing = const {},
  Map<String, int> estimates = const {},
  String sourceId = 'src',
  String showId = 'show',
  ContentMode mode = ContentMode.anime,
}) => SmartShowInput(
  sourceId: sourceId,
  showId: showId,
  showTitle: 'Show $showId',
  showUrl: 'https://x/$showId',
  mode: mode,
  anchor: withAnchor
      ? (anchorValue ??
            anchor(sourceId: sourceId, showId: showId, mode: mode))
      : null,
  episodes: episodes ?? eps([1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12]),
  existingByEpisodeId: existing,
  estimatedBytesByEpisodeId: estimates,
);

SmartItem item({
  String id = 'i1',
  DownloadOrigin origin = DownloadOrigin.smart,
  String? profileId = 'default',
  bool pinned = false,
  SmartItemStatus status = SmartItemStatus.done,
  int bytes = 100,
  int createdAt = 100,
  double? number = 4,
  bool isTorrent = false,
  int? finishedObservedAtMs = 500,
  int smartAttempts = 0,
  int? nextRetryAtMs,
  String sourceId = 'src',
  String showId = 'show',
  bool isChapter = false,
  ContentMode? mode,
}) => SmartItem(
  id: id,
  isChapter: isChapter,
  origin: origin,
  profileId: profileId,
  pinned: pinned,
  status: status,
  bytes: bytes,
  createdAt: createdAt,
  sourceId: sourceId,
  showId: showId,
  showUrl: 'https://x/$showId',
  number: number,
  isTorrent: isTorrent,
  finishedObservedAtMs: finishedObservedAtMs,
  smartAttempts: smartAttempts,
  nextRetryAtMs: nextRetryAtMs,
  mode: mode,
);

const prefsOn = SmartDownloadPrefs(enabled: true, count: 3);

SmartPlan plan({
  SmartDownloadPrefs prefs = prefsOn,
  List<SmartItem> items = const [],
  List<SmartShowInput>? shows,
  NetworkGateState network = NetworkGateState.wifi,
  int nowMs = 10000,
  String profile = 'default',
}) => planSmartDownloads(
  prefs: prefs,
  activeProfileId: profile,
  items: items,
  shows: shows ?? [show()],
  network: network,
  nowMs: nowMs,
);

List<double?> numbers(SmartPlan p) =>
    p.enqueue.map((e) => e.episode.number).toList();

void main() {
  group('next N window', () {
    test('N1 finished anchor downloads the next N in order', () {
      expect(numbers(plan()), [6, 7, 8]);
    });

    test('N2 unfinished anchor includes the current episode', () {
      final p = plan(shows: [show(anchorValue: anchor(finished: false))]);
      expect(numbers(p), [5, 6, 7]);
    });

    test('N3 done/active count toward the window, never shift it', () {
      final p = plan(
        shows: [
          show(
            existing: {
              'e6.0': item(id: 'a', number: 6),
              'e7.0': item(id: 'b', number: 7, status: SmartItemStatus.active),
            },
          ),
        ],
      );
      expect(numbers(p), [8]);
    });

    test('N3b finalizing counts as active in the window', () {
      // The host maps finalizing to SmartItemStatus.active; the planner
      // must not re-queue it.
      final p = plan(
        shows: [
          show(
            existing: {
              'e6.0': item(id: 'a', number: 6, status: SmartItemStatus.active),
            },
          ),
        ],
      );
      expect(numbers(p), [7, 8]);
    });

    test('N4 gaps follow list order, nothing invented', () {
      final p = plan(
        shows: [
          show(
            episodes: eps([4, 5, 7, 8, 9]),
            anchorValue: anchor(number: 5),
          ),
        ],
      );
      expect(numbers(p), [7, 8, 9]);
    });

    test('N5 decimals follow list order', () {
      final p = plan(
        prefs: const SmartDownloadPrefs(enabled: true, count: 2),
        shows: [
          show(
            episodes: eps([10, 10.5, 11, 11.5]),
            anchorValue: anchor(number: 10),
          ),
        ],
      );
      expect(numbers(p), [10.5, 11]);
    });

    test('N6 end of series downloads only what remains', () {
      final p = plan(
        prefs: const SmartDownloadPrefs(enabled: true, count: 5),
        shows: [show(anchorValue: anchor(number: 11))],
      );
      expect(numbers(p), [12]);
    });

    test('N7 anchor missing from list holds, never guesses', () {
      final p = plan(
        shows: [
          show(episodes: eps([1, 2, 3]), anchorValue: anchor(number: 5)),
        ],
      );
      expect(p.enqueue, isEmpty);
      expect(p.holds.values, contains(SmartHoldReason.anchorMissing));
    });

    test('N8 null numbers keep list order and are never evictable', () {
      final list = [ep(5), ep(null, id: 'x1'), ep(null, id: 'x2'), ep(6)];
      final p = plan(shows: [show(episodes: list)]);
      expect(p.enqueue.map((e) => e.episode.id), ['x1', 'x2', 'e6.0']);
      final candidate = item(number: null);
      expect(
        smartIsEvictionCandidate(
          item: candidate,
          activeProfileId: 'default',
          anchor: anchor(),
        ),
        isFalse,
      );
    });

    test('N9 duplicate numbers download once, first wins', () {
      final list = [
        ep(5),
        ep(6, id: 'g1'),
        ep(6, id: 'g2'),
        ep(7),
        ep(8),
      ];
      final p = plan(shows: [show(episodes: list)]);
      expect(p.enqueue.map((e) => e.episode.id), ['g1', 'e7.0', 'e8.0']);
    });

    test('N10 window crosses season boundary by list order', () {
      final list = [
        ep(11, season: 1),
        ep(12, season: 1),
        ep(1, id: 's2e1', season: 2),
        ep(2, id: 's2e2', season: 2),
      ];
      final p = plan(
        shows: [
          show(
            episodes: list,
            anchorValue: SmartAnchor(
              sourceId: 'src',
              showId: 'show',
              showUrl: 'https://x/show',
              episodeId: 'e12.0',
              episodeUrl: 'https://x/e12.0',
              number: 12,
              finished: true,
              updatedAt: 1,
            ),
          ),
        ],
      );
      expect(p.enqueue.map((e) => e.episode.id), ['s2e1', 's2e2']);
    });

    test('N11 chapters use the same window rules', () {
      final p = plan(
        shows: [
          show(
            mode: ContentMode.manga,
            episodes: eps([40, 40.5, 41, 42, 43]),
            anchorValue: anchor(number: 40.5, mode: ContentMode.manga),
          ),
        ],
      );
      expect(numbers(p), [41, 42, 43]);
    });

    test('N12 count zero/negative enqueues nothing, huge clamps to 10', () {
      expect(
        plan(prefs: const SmartDownloadPrefs(enabled: true, count: 0))
            .enqueue,
        isEmpty,
      );
      expect(
        plan(prefs: const SmartDownloadPrefs(enabled: true, count: -3))
            .enqueue,
        isEmpty,
      );
      final big = plan(
        prefs: const SmartDownloadPrefs(enabled: true, count: 999),
        shows: [
          show(
            episodes: eps([for (var i = 1; i <= 30; i++) i.toDouble()]),
            anchorValue: anchor(number: 1),
          ),
        ],
      );
      expect(big.enqueue.length, SmartDownloadPrefs.countMax);
    });

    test('N13 no history means no automatic download', () {
      final p = plan(shows: [show(withAnchor: false)]);
      expect(p.enqueue, isEmpty);
      expect(p.holds.values, contains(SmartHoldReason.noHistory));
    });
  });

  group('wifi gate', () {
    test('W1 metered holds everything as waitingWifi', () {
      final p = plan(network: NetworkGateState.metered);
      expect(p.enqueue, isEmpty);
      expect(p.waitingWifi, isTrue);
      expect(p.holds.values, contains(SmartHoldReason.waitingWifi));
    });

    test('W3 none and unknown are held like metered', () {
      for (final state in [NetworkGateState.none, NetworkGateState.unknown]) {
        final p = plan(network: state);
        expect(p.enqueue, isEmpty, reason: '$state');
        expect(p.waitingWifi, isTrue, reason: '$state');
      }
    });

    test('W4 wifi-only off respects the user on metered', () {
      final p = plan(
        prefs: const SmartDownloadPrefs(
          enabled: true,
          count: 3,
          wifiOnly: false,
        ),
        network: NetworkGateState.metered,
      );
      expect(numbers(p), [6, 7, 8]);
    });
  });

  group('cap and eviction', () {
    const capPrefs = SmartDownloadPrefs(
      enabled: true,
      count: 3,
      capBytes: 250,
    );

    test('S2 estimate landing exactly on the cap is allowed', () {
      final p = plan(
        prefs: capPrefs,
        items: [item(bytes: 150, number: 9)], // unfinished: pool only
        shows: [show(estimates: {'e6.0': 100})],
      );
      expect(numbers(p), contains(6));
    });

    test('S3 evicts oldest-finished only as much as needed, then enqueues',
        () {
      final a = item(id: 'a', bytes: 100, number: 3, finishedObservedAtMs: 100);
      final b = item(id: 'b', bytes: 100, number: 4, finishedObservedAtMs: 200);
      final c = item(id: 'c', bytes: 100, number: 9, finishedObservedAtMs: null);
      // Pool 300 > cap 250: evicting A alone reaches 200 <= 250.
      final p = plan(prefs: capPrefs, items: [b, c, a]);
      expect(p.evict.map((i) => i.id), ['a']);
      expect(p.storageFull, isFalse);
      expect(numbers(p), [6, 7, 8]);
    });

    test('S4 not enough candidates: hold, zero forced deletes', () {
      final pinned = item(id: 'p', bytes: 300, number: 3, pinned: true);
      final p = plan(prefs: capPrefs, items: [pinned]);
      expect(p.evict, isEmpty);
      expect(p.enqueue, isEmpty);
      expect(p.storageFull, isTrue);
      expect(p.holds.values, contains(SmartHoldReason.storageFull));
    });

    test('S5 cap 0 means no limit: no eviction, no hold', () {
      final huge = item(id: 'h', bytes: 1 << 40, number: 3);
      final p = plan(items: [huge]);
      expect(p.evict, isEmpty);
      expect(p.storageFull, isFalse);
      expect(numbers(p), [6, 7, 8]);
    });

    test('S6 lowering the cap evicts candidates only', () {
      final a = item(id: 'a', bytes: 100, number: 3, finishedObservedAtMs: 100);
      final manual = item(
        id: 'm',
        bytes: 100,
        number: 2,
        origin: DownloadOrigin.manual,
        profileId: 'default',
        finishedObservedAtMs: 50,
      );
      final p = plan(
        prefs: const SmartDownloadPrefs(enabled: true, count: 0, capBytes: 50),
        items: [a, manual],
      );
      // Manual is not in the pool at all; only A counts and is evicted.
      expect(p.poolBytes, 100);
      expect(p.evict.map((i) => i.id), ['a']);
    });

    test('S7 eviction order and the never-delete list', () {
      final a = item(id: 'a', bytes: 100, number: 3, finishedObservedAtMs: 100);
      final b = item(id: 'b', bytes: 100, number: 4, finishedObservedAtMs: 200);
      final manual = item(
        id: 'c',
        bytes: 100,
        number: 2,
        origin: DownloadOrigin.manual,
        profileId: 'default',
        finishedObservedAtMs: 10,
      );
      final pinned = item(id: 'd', bytes: 100, number: 3, pinned: true);
      final unwatched = item(id: 'e', bytes: 100, number: 9);
      final active = item(
        id: 'f',
        bytes: 100,
        number: 3,
        status: SmartItemStatus.active,
      );
      final otherProfile = item(id: 'g', bytes: 100, number: 3, profileId: 'kid');
      final torrent = item(id: 't', bytes: 100, number: 3, isTorrent: true);
      final failed = item(
        id: 'x',
        bytes: 100,
        number: 3,
        status: SmartItemStatus.failed,
      );
      // Pool = a+b+d+e+t = 500 (manual/active/failed/other-profile excluded).
      // Cap 300: evict a then b, stop at 300. d/e/t survive.
      final p = plan(
        prefs: const SmartDownloadPrefs(
          enabled: true,
          count: 0,
          capBytes: 300,
        ),
        items: [b, manual, pinned, unwatched, active, otherProfile, torrent, failed, a],
      );
      expect(p.poolBytes, 500);
      expect(p.evict.map((i) => i.id), ['a', 'b']);
    });

    test('S8 ties break deterministically (created, number, id)', () {
      final items = [
        item(id: 'z', bytes: 100, number: 4, createdAt: 100, finishedObservedAtMs: 500),
        item(id: 'y', bytes: 100, number: 3, createdAt: 100, finishedObservedAtMs: 500),
        item(id: 'x', bytes: 100, number: 3, createdAt: 100, finishedObservedAtMs: 500),
        item(id: 'w', bytes: 100, number: 4, createdAt: 50, finishedObservedAtMs: 500),
      ];
      final p = plan(
        prefs: const SmartDownloadPrefs(enabled: true, count: 0, capBytes: 1),
        items: items,
      );
      expect(p.evict.map((i) => i.id), ['w', 'x', 'y', 'z']);
      // Same inputs, same order on a repeat run.
      final again = plan(
        prefs: const SmartDownloadPrefs(enabled: true, count: 0, capBytes: 1),
        items: items.reversed.toList(),
      );
      expect(again.evict.map((i) => i.id), ['w', 'x', 'y', 'z']);
    });

    test('S9 overshoot file is kept, next enqueue held', () {
      final big = item(id: 'big', bytes: 999, number: 9); // unwatched
      final p = plan(prefs: capPrefs, items: [big]);
      expect(p.evict, isEmpty);
      expect(p.enqueue, isEmpty);
      expect(p.storageFull, isTrue);
    });

    test('S10 unknown size is not zero: enqueue held under a cap', () {
      final unknown = item(id: 'u', bytes: 0, number: 9);
      final p = plan(prefs: capPrefs, items: [unknown]);
      expect(p.poolBytes, 0);
      expect(p.poolUnknownCount, 1);
      expect(p.enqueue, isEmpty);
      expect(p.holds.values, contains(SmartHoldReason.unknownSize));
      // Without a cap, unknown size does not block.
      final noCap = plan(items: [unknown]);
      expect(numbers(noCap), [6, 7, 8]);
    });

    test('S12 delete-after-finished evicts under the cap too', () {
      final a = item(id: 'a', bytes: 10, number: 3);
      final pinned = item(id: 'p', bytes: 10, number: 3, pinned: true);
      final manual = item(
        id: 'm',
        bytes: 10,
        number: 3,
        origin: DownloadOrigin.manual,
        profileId: 'default',
      );
      final p = plan(
        prefs: const SmartDownloadPrefs(
          enabled: true,
          count: 0,
          deleteFinished: true,
        ),
        items: [a, pinned, manual],
      );
      expect(p.evict.map((i) => i.id), ['a']);
      // Off: nothing evicted while under/no cap.
      final off = plan(
        prefs: const SmartDownloadPrefs(enabled: true, count: 0),
        items: [a],
      );
      expect(off.evict, isEmpty);
    });

    test('unstamped finished items are stamped, not evicted, this cycle', () {
      final a = item(id: 'a', bytes: 100, number: 3, finishedObservedAtMs: null);
      final p = plan(
        prefs: const SmartDownloadPrefs(
          enabled: true,
          count: 0,
          capBytes: 1,
          deleteFinished: true,
        ),
        items: [a],
      );
      expect(p.stampFinishedIds, ['a']);
      expect(p.evict, isEmpty);
    });

    test('S13 one unwatched file over cap holds all smart, evicts none', () {
      final p = plan(
        prefs: capPrefs,
        items: [item(id: 'big', bytes: 10000, number: 12)],
      );
      expect(p.evict, isEmpty);
      expect(p.enqueue, isEmpty);
      expect(p.storageFull, isTrue);
    });

    test('estimate over cap holds that item, smaller show still evaluated',
        () {
      final p = plan(
        prefs: const SmartDownloadPrefs(enabled: true, count: 1, capBytes: 100),
        shows: [
          show(estimates: {'e6.0': 500}),
          show(
            sourceId: 'src2',
            showId: 'show2',
            anchorValue: anchor(sourceId: 'src2', showId: 'show2', updatedAt: 1),
            estimates: {'e6.0': 50},
          ),
        ],
      );
      expect(p.enqueue.length, 1);
      expect(p.enqueue.single.show.showId, 'show2');
    });
  });

  group('budget storage gate (v2)', () {
    test('B1 budget counts manual, other-profile and active downloads', () {
      final items = [
        item(id: 'm', origin: DownloadOrigin.manual, profileId: null,
            bytes: 600, number: 1),
        item(id: 'o', profileId: 'kid', bytes: 300, number: 2),
        item(id: 'a', origin: DownloadOrigin.manual, profileId: null,
            status: SmartItemStatus.active, bytes: 100, number: 3),
      ];
      final full = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 3, budgetBytes: 1000),
        items: items,
        shows: [show(estimates: {'e6.0': 1})],
      );
      expect(full.budgetUsageBytes, 1000);
      expect(full.budgetExceeded, isTrue);
      expect(full.enqueue, isEmpty);
      expect(full.evict, isEmpty);
      expect(full.holds.values, contains(SmartHoldReason.budgetExceeded));
      // Exactly-at-budget fits; the next item would pass it and holds.
      final fits = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 3, budgetBytes: 1100),
        items: items,
        shows: [show(estimates: {'e6.0': 100, 'e7.0': 100})],
      );
      expect(numbers(fits), [6]);
      expect(fits.holds.values, contains(SmartHoldReason.budgetExceeded));
    });

    test('B2 unknown done size fails safe only while a budget is set', () {
      final unknown = item(
          id: 'u', origin: DownloadOrigin.manual, profileId: null,
          bytes: 0, number: 1);
      final held = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 3, budgetBytes: 1000),
        items: [unknown],
      );
      expect(held.enqueue, isEmpty);
      expect(held.budgetUnknownCount, 1);
      expect(
          held.holds.values, contains(SmartHoldReason.budgetUnknownSize));
      expect(numbers(plan(items: [unknown])), [6, 7, 8]);
    });

    test('B3 one unknown-estimate item starts, the rest hold', () {
      final p = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 3, budgetBytes: 1000),
        items: [
          item(id: 'm', origin: DownloadOrigin.manual, profileId: null,
              bytes: 100, number: 1),
        ],
      );
      expect(numbers(p), [6]);
      expect(p.holds.values, contains(SmartHoldReason.budgetUnknownSize));
    });

    test('B4 active chapter partial bytes are unknown-final', () {
      final p = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 3, budgetBytes: 1000),
        items: [
          item(id: 'c', origin: DownloadOrigin.manual, profileId: null,
              isChapter: true, status: SmartItemStatus.active,
              bytes: 50, number: 1),
        ],
        shows: [show(estimates: {'e6.0': 10})],
      );
      expect(p.budgetUsageBytes, 50);
      expect(p.budgetUnknownCount, 1);
      expect(p.enqueue, isEmpty);
      expect(p.holds.values, contains(SmartHoldReason.budgetUnknownSize));
    });

    test('B5 budget alone never evicts, even finished smart items', () {
      final p = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 3, budgetBytes: 100),
        items: [item(id: 'done', bytes: 500, number: 4)],
      );
      expect(p.evict, isEmpty);
      expect(p.enqueue, isEmpty);
      expect(p.holds.values, contains(SmartHoldReason.budgetExceeded));
    });

    test('B6 legal opt-in eviction frees budget room in projection', () {
      final p = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 1, budgetBytes: 100,
            deleteFinished: true),
        items: [item(id: 'done', bytes: 500, number: 4)],
        shows: [show(estimates: {'e6.0': 50})],
      );
      expect(p.evict.map((i) => i.id), ['done']);
      expect(p.budgetUsageBytes, 0);
      expect(numbers(p), [6]);
    });

    test('B7 failed/canceled partial bytes occupy budget', () {
      // Behaviour changed deliberately (review 21:06): a failed or
      // canceled download leaves real partial bytes on disk (.part
      // pages / partial MP4), so its measured partial counts toward
      // the budget instead of reading as 0/free.
      final p = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 1, budgetBytes: 100),
        items: [
          item(id: 'f', status: SmartItemStatus.failed, bytes: 9999,
              number: 1),
          item(id: 'x', status: SmartItemStatus.canceled, bytes: 9999,
              number: 2),
        ],
        shows: [show(estimates: {'e6.0': 50})],
      );
      expect(p.budgetUsageBytes, 19998);
      expect(p.budgetExceeded, isTrue);
      expect(p.enqueue, isEmpty);
      expect(p.holds.values, contains(SmartHoldReason.budgetExceeded));
      // A small measured partial plus a fitting estimate still starts.
      final fits = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 1, budgetBytes: 100),
        items: [
          item(id: 'f', status: SmartItemStatus.failed, bytes: 40,
              number: 1),
        ],
        shows: [show(estimates: {'e6.0': 50})],
      );
      expect(fits.budgetUsageBytes, 40);
      expect(numbers(fits), [6]);
    });

    test('B7b unmeasured failed/canceled partial is unknown, not free',
        () {
      final p = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 1, budgetBytes: 100000),
        items: [
          item(id: 'f', status: SmartItemStatus.failed, bytes: 0,
              number: 1),
          item(id: 'x', status: SmartItemStatus.canceled, bytes: 0,
              number: 2),
          // Unsupported never landed bytes: still occupies nothing.
          item(id: 'u', status: SmartItemStatus.unsupported, bytes: 0,
              number: 3),
        ],
        shows: [show(estimates: {'e6.0': 50})],
      );
      expect(p.budgetUnknownCount, 2);
      expect(p.enqueue, isEmpty);
      expect(
          p.holds.values, contains(SmartHoldReason.budgetUnknownSize));
      // Without a budget the same items do not hold anything.
      expect(numbers(plan(items: [
        item(id: 'f', status: SmartItemStatus.failed, bytes: 0,
            number: 1),
      ])), [6, 7, 8]);
    });

    test('B8 unexecuted eviction is not credited to the budget', () {
      // The eviction is planned (delete-finished) but the executor
      // will not run it this cycle (grace stamp / failed delete):
      // crediting it would let usage 500 + estimate 600 pass a 1000
      // budget on phantom freed space.
      final items = [item(id: 'done', bytes: 500, number: 4)];
      const prefs = SmartDownloadPrefs(
          enabled: true, count: 1, budgetBytes: 1000,
          deleteFinished: true);
      final uncredited = planSmartDownloads(
        prefs: prefs,
        activeProfileId: 'default',
        items: items,
        shows: [show(estimates: {'e6.0': 600})],
        network: NetworkGateState.wifi,
        nowMs: 10000,
        creditedEvictIds: const {},
      );
      expect(uncredited.evict.map((i) => i.id), ['done']);
      expect(uncredited.budgetUsageBytes, 500);
      expect(uncredited.enqueue, isEmpty);
      expect(uncredited.holds.values,
          contains(SmartHoldReason.budgetExceeded));
      // Once actually evicted, the same plan credits it and fits.
      final credited = planSmartDownloads(
        prefs: prefs,
        activeProfileId: 'default',
        items: items,
        shows: [show(estimates: {'e6.0': 600})],
        network: NetworkGateState.wifi,
        nowMs: 10000,
        creditedEvictIds: const {'done'},
      );
      expect(credited.budgetUsageBytes, 0);
      expect(numbers(credited), [6]);
    });

    test('B9 int64 overflow saturates usage and projections', () {
      final usage = smartBudgetUsage([
        item(id: 'a', bytes: smartMaxBytes - 10, number: 1),
        item(id: 'b', bytes: 100, number: 2),
      ]);
      expect(usage.bytes, smartMaxBytes); // saturated, never wrapped
      expect(smartSaturatingAdd(smartMaxBytes, smartMaxBytes),
          smartMaxBytes);
      expect(
        smartProjectionExceeds(
          reservedBytes: smartMaxBytes - 50,
          estimateBytes: 100,
          limitBytes: smartMaxBytes,
        ),
        isTrue,
      );
      expect(
        smartProjectionExceeds(
          reservedBytes: smartMaxBytes - 50,
          estimateBytes: 50,
          limitBytes: smartMaxBytes,
        ),
        isFalse, // exactly at the limit fits
      );
      final p = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 1, budgetBytes: smartMaxBytes),
        items: [
          item(id: 'a', origin: DownloadOrigin.manual, profileId: null,
              bytes: smartMaxBytes - 10, number: 1),
          item(id: 'b', origin: DownloadOrigin.manual, profileId: null,
              bytes: 100, number: 2),
        ],
        shows: [show(estimates: {'e6.0': 1})],
      );
      expect(p.budgetUsageBytes, smartMaxBytes);
      expect(p.budgetExceeded, isTrue);
      expect(p.enqueue, isEmpty);
    });

    test('B10 manual unknown partial does not lock a due smart retry', () {
      // Reviewer probe: one failed MANUAL download with an
      // unmeasured partial (HLS/torrent/canceled) plus a due smart
      // retry whose own partial is also unmeasured. The retry gets
      // the one unknown slot; every other smart item still holds.
      final manualUnknown = item(
        id: 'm',
        origin: DownloadOrigin.manual,
        profileId: null,
        status: SmartItemStatus.failed,
        bytes: 0,
        number: 1,
      );
      final retry = item(
        id: 'f',
        status: SmartItemStatus.failed,
        bytes: 0,
        number: 6,
        smartAttempts: 1,
        nextRetryAtMs: 5000,
      );
      final p = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 3, budgetBytes: 100000),
        items: [manualUnknown, retry],
        shows: [
          show(
            existing: {'e6.0': retry},
            estimates: {'e6.0': 500, 'e7.0': 500, 'e8.0': 500},
          ),
        ],
      );
      expect(p.budgetUnknownCount, 2);
      expect(numbers(p), [6]); // the retry only
      expect(p.holds.values, contains(SmartHoldReason.budgetUnknownSize));
    });

    test('B10b without a due retry the unknown hold stays fail-safe', () {
      final manualUnknown = item(
        id: 'm',
        origin: DownloadOrigin.manual,
        profileId: null,
        status: SmartItemStatus.canceled,
        bytes: 0,
        number: 1,
      );
      // Retry still in backoff: no slot, nothing starts.
      final backoff = item(
        id: 'f',
        status: SmartItemStatus.failed,
        bytes: 0,
        number: 6,
        smartAttempts: 1,
        nextRetryAtMs: 20000,
      );
      final held = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 3, budgetBytes: 100000),
        items: [manualUnknown, backoff],
        shows: [
          show(
            existing: {'e6.0': backoff},
            estimates: {'e6.0': 500, 'e7.0': 500, 'e8.0': 500},
          ),
        ],
      );
      expect(held.enqueue, isEmpty);
      expect(held.holds.values,
          contains(SmartHoldReason.budgetUnknownSize));
      // Exhausted retry: also no slot.
      final exhausted = item(
        id: 'f',
        status: SmartItemStatus.failed,
        bytes: 0,
        number: 6,
        smartAttempts: 3,
      );
      final held2 = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 3, budgetBytes: 100000),
        items: [manualUnknown, exhausted],
        shows: [
          show(
            existing: {'e6.0': exhausted},
            estimates: {'e6.0': 500, 'e7.0': 500, 'e8.0': 500},
          ),
        ],
      );
      expect(held2.enqueue, isEmpty);
    });

    test('B10c only ONE due retry uses the unknown slot per cycle', () {
      SmartItem due(String id, double n) => item(
            id: id,
            status: SmartItemStatus.failed,
            bytes: 0,
            number: n,
            smartAttempts: 1,
            nextRetryAtMs: 5000,
          );
      final r6 = due('f6', 6);
      final r7 = due('f7', 7);
      final p = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 3, budgetBytes: 100000),
        items: [r6, r7],
        shows: [
          show(
            existing: {'e6.0': r6, 'e7.0': r7},
            estimates: {'e6.0': 500, 'e7.0': 500, 'e8.0': 500},
          ),
        ],
      );
      expect(numbers(p), [6]);
      expect(p.holds.values, contains(SmartHoldReason.budgetUnknownSize));
    });

    test('B11 retry projection is max(partial, estimate), not the sum',
        () {
      // Reviewer probe: measured partial 40 already in usage,
      // estimate 50, budget 80. Final size 50 fits; 40 + 50 = 90
      // double-counts the same item and must not hold.
      final retry = item(
        id: 'f',
        status: SmartItemStatus.failed,
        bytes: 40,
        number: 6,
        smartAttempts: 1,
        nextRetryAtMs: 5000,
      );
      final fits = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 1, budgetBytes: 80),
        items: [retry],
        shows: [
          show(existing: {'e6.0': retry}, estimates: {'e6.0': 50}),
        ],
      );
      expect(fits.budgetUsageBytes, 40);
      expect(numbers(fits), [6]);
      // A final size that truly passes the budget still holds.
      final tooBig = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 1, budgetBytes: 45),
        items: [retry],
        shows: [
          show(existing: {'e6.0': retry}, estimates: {'e6.0': 50}),
        ],
      );
      expect(tooBig.enqueue, isEmpty);
      expect(tooBig.holds.values,
          contains(SmartHoldReason.budgetExceeded));
    });

    test('B12 corrupt cap/budget holds explicitly, never unlimited', () {
      final budgetCorrupt = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 3, budgetCorrupt: true),
        shows: [show(estimates: {'e6.0': 1, 'e7.0': 1, 'e8.0': 1})],
      );
      expect(budgetCorrupt.enqueue, isEmpty);
      expect(budgetCorrupt.budgetCorrupt, isTrue);
      expect(budgetCorrupt.holds.values,
          contains(SmartHoldReason.budgetUnknownSize));
      final capCorrupt = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 3, capCorrupt: true),
        shows: [show(estimates: {'e6.0': 1, 'e7.0': 1, 'e8.0': 1})],
      );
      expect(capCorrupt.enqueue, isEmpty);
      expect(capCorrupt.capCorrupt, isTrue);
      expect(capCorrupt.holds.values,
          contains(SmartHoldReason.unknownSize));
      // Even a due retry gets no slot through a corrupt limit.
      final retry = item(
        id: 'f',
        status: SmartItemStatus.failed,
        bytes: 0,
        number: 6,
        smartAttempts: 1,
        nextRetryAtMs: 5000,
      );
      final retryHeld = plan(
        prefs: const SmartDownloadPrefs(
            enabled: true, count: 3, budgetCorrupt: true),
        items: [retry],
        shows: [
          show(existing: {'e6.0': retry}, estimates: {'e6.0': 1}),
        ],
      );
      expect(retryHeld.enqueue, isEmpty);
    });
  });

  group('priority, retry, opt-in, idempotent, profile', () {
    test('P1 most recently progressed show enqueues first', () {
      final p = plan(
        prefs: const SmartDownloadPrefs(enabled: true, count: 1),
        shows: [
          show(
            sourceId: 'old',
            showId: 'oldshow',
            anchorValue: anchor(
              sourceId: 'old',
              showId: 'oldshow',
              updatedAt: 100,
            ),
          ),
          show(anchorValue: anchor(updatedAt: 9999)),
        ],
      );
      expect(p.enqueue.map((e) => e.show.showId), ['show', 'oldshow']);
    });

    test('R1 failed smart retries after backoff, bounded at 3 attempts', () {
      SmartPlan withFailed(int attempts, int? retryAt) => plan(
        shows: [
          show(
            existing: {
              'e6.0': item(
                id: 'f',
                number: 6,
                status: SmartItemStatus.failed,
                smartAttempts: attempts,
                nextRetryAtMs: retryAt,
              ),
            },
          ),
        ],
      );
      // Backoff not yet due.
      var p = withFailed(1, 20000);
      expect(numbers(p), [7, 8]);
      expect(p.holds.values, contains(SmartHoldReason.retryBackoff));
      // Due: retried.
      p = withFailed(1, 5000);
      expect(numbers(p), [6, 7, 8]);
      // Exhausted: never again.
      p = withFailed(3, null); // literal bound: mutating the constant must fail
      expect(numbers(p), [7, 8]);
      expect(p.holds.values, contains(SmartHoldReason.retryExhausted));
      // Backoff schedule is bounded and growing.
      expect(smartRetryDelayMs(1), 15 * 60 * 1000);
      expect(smartRetryDelayMs(2), 30 * 60 * 1000);
      expect(smartRetryDelayMs(99), 6 * 60 * 60 * 1000);
    });

    test('R3 unsupported is terminal for smart', () {
      final p = plan(
        shows: [
          show(
            existing: {
              'e6.0': item(
                id: 'u',
                number: 6,
                status: SmartItemStatus.unsupported,
              ),
            },
          ),
        ],
      );
      expect(numbers(p), [7, 8]);
      expect(p.holds.values, contains(SmartHoldReason.unsupported));
    });

    test('O1 opt-in off: zero enqueue, zero eviction, zero stamps', () {
      final p = plan(
        prefs: const SmartDownloadPrefs(), // defaults: off
        items: [item(id: 'a', bytes: 100, number: 3, finishedObservedAtMs: null)],
      );
      expect(p.enqueue, isEmpty);
      expect(p.evict, isEmpty);
      expect(p.stampFinishedIds, isEmpty);
    });

    test('O3 defaults are the safe ones', () {
      const d = SmartDownloadPrefs();
      expect(d.enabled, isFalse);
      expect(d.wifiOnly, isTrue);
      expect(d.count, 3);
      expect(d.capBytes, 0);
      expect(d.deleteFinished, isFalse);
    });

    test('I3 manual record is never hijacked or overwritten', () {
      final p = plan(
        shows: [
          show(
            existing: {
              'e6.0': item(
                id: 'm',
                number: 6,
                origin: DownloadOrigin.manual,
                profileId: null,
                status: SmartItemStatus.failed,
              ),
            },
          ),
        ],
      );
      expect(numbers(p), [7, 8]);
    });

    test('F1 other profile pool is invisible to this profile', () {
      final other = item(id: 'o', bytes: 9999, number: 3, profileId: 'kid');
      final p = plan(
        prefs: const SmartDownloadPrefs(enabled: true, count: 3, capBytes: 10),
        items: [other],
      );
      expect(p.poolBytes, 0);
      expect(p.evict, isEmpty);
      expect(numbers(p), [6, 7, 8]);
    });

    test('finished inference needs proof', () {
      final a = anchor(number: 5, finished: false);
      expect(smartItemInferredFinished(item(number: 4), a), isTrue);
      expect(smartItemInferredFinished(item(number: 5), a), isFalse);
      expect(
        smartItemInferredFinished(item(number: 5), anchor(number: 5)),
        isTrue,
      );
      expect(smartItemInferredFinished(item(number: 6), a), isFalse);
      expect(smartItemInferredFinished(item(number: null), a), isFalse);
      expect(smartItemInferredFinished(item(number: 4), null), isFalse);
      expect(
        smartItemInferredFinished(item(number: 4, sourceId: 'other'), a),
        isFalse,
      );
    });

    test('clock going backwards keeps eviction order total', () {
      final future = item(
        id: 'f',
        bytes: 100,
        number: 3,
        finishedObservedAtMs: 999999,
      );
      final past = item(
        id: 'p',
        bytes: 100,
        number: 4,
        finishedObservedAtMs: 100,
      );
      final p = plan(
        prefs: const SmartDownloadPrefs(enabled: true, count: 0, capBytes: 1),
        items: [future, past],
        nowMs: 10000,
      );
      expect(p.evict.map((i) => i.id), ['p', 'f']);
    });

    test('R68 review HIGH: reading anchor never evicts a video item', () {
      // Reviewer probe B: video smart done #4, the only anchor is a
      // manga anchor at #50 finished, same source+show, cap exceeded.
      final video = item(id: 'v', bytes: 100, number: 4);
      final p = plan(
        prefs: const SmartDownloadPrefs(
          enabled: true,
          count: 0,
          capBytes: 50,
        ),
        items: [video],
        shows: [
          show(
            mode: ContentMode.manga,
            anchorValue: anchor(number: 50, mode: ContentMode.manga),
          ),
        ],
      );
      expect(p.evict, isEmpty);
      expect(p.stampFinishedIds, isEmpty);
      // Reverse: a chapter item against a watch anchor.
      final chapter = item(
        id: 'c',
        bytes: 100,
        number: 4,
        isChapter: true,
        mode: ContentMode.manga,
        finishedObservedAtMs: null,
      );
      final p2 = plan(
        prefs: const SmartDownloadPrefs(
          enabled: true,
          count: 0,
          deleteFinished: true,
        ),
        items: [chapter],
        shows: [show(anchorValue: anchor(number: 50))],
      );
      expect(p2.evict, isEmpty);
      expect(p2.stampFinishedIds, isEmpty);
      // Manga item against a novel anchor (exact mode known).
      expect(
        smartItemInferredFinished(
          chapter,
          anchor(number: 50, mode: ContentMode.novel),
        ),
        isFalse,
      );
      expect(
        smartItemInferredFinished(
          chapter,
          anchor(number: 50, mode: ContentMode.manga),
        ),
        isTrue,
      );
    });

    test('R68 review: other profile smart record is never hijacked', () {
      // Reviewer probe A: existing smart failed of profile kid inside
      // the default profile window must not be re-enqueued (ownership
      // would transfer to default, which could then evict it).
      for (final status in [
        SmartItemStatus.failed,
        SmartItemStatus.canceled,
      ]) {
        final p = plan(
          shows: [
            show(
              existing: {
                'e6.0': item(
                  id: 'kid6',
                  number: 6,
                  status: status,
                  profileId: 'kid',
                ),
              },
            ),
          ],
        );
        expect(numbers(p), [7, 8], reason: '$status');
      }
      // No owner at all is also not ours to take over.
      final p = plan(
        shows: [
          show(
            existing: {
              'e6.0': item(
                id: 'orphan',
                number: 6,
                status: SmartItemStatus.failed,
                profileId: null,
              ),
            },
          ),
        ],
      );
      expect(numbers(p), [7, 8]);
    });

    test('existing verdict is the shared planner/dispatch rule', () {
      bool blocked(SmartItem? e) => smartExistingVerdict(
        existing: e,
        activeProfileId: 'default',
        nowMs: 10000,
      ).blocked;
      expect(blocked(null), isFalse);
      expect(blocked(item(status: SmartItemStatus.done)), isTrue);
      expect(blocked(item(status: SmartItemStatus.active)), isTrue);
      expect(
        blocked(
          item(
            origin: DownloadOrigin.manual,
            profileId: null,
            status: SmartItemStatus.failed,
          ),
        ),
        isTrue,
      );
      expect(
        blocked(item(status: SmartItemStatus.failed, profileId: 'kid')),
        isTrue,
      );
      expect(blocked(item(status: SmartItemStatus.unsupported)), isTrue);
      expect(
        blocked(
          item(status: SmartItemStatus.failed, smartAttempts: 3),
        ),
        isTrue,
      );
      expect(
        blocked(
          item(
            status: SmartItemStatus.failed,
            smartAttempts: 1,
            nextRetryAtMs: 20000,
          ),
        ),
        isTrue,
      );
      expect(
        blocked(
          item(
            status: SmartItemStatus.failed,
            smartAttempts: 1,
            nextRetryAtMs: 5000,
          ),
        ),
        isFalse,
      );
      expect(blocked(item(status: SmartItemStatus.canceled)), isFalse);
    });

    test('unknown-size candidate not over-evicted when measured fits', () {
      // Reviewer probe: pool 500, cap 300. Evicting measured a+b
      // reaches 300; unknown u must survive.
      final u = item(
        id: 'u',
        bytes: 0,
        number: 2,
        finishedObservedAtMs: 100,
      );
      final a = item(id: 'a', bytes: 100, number: 3, finishedObservedAtMs: 200);
      final b = item(id: 'b', bytes: 100, number: 4, finishedObservedAtMs: 300);
      final unwatched = item(id: 'w', bytes: 300, number: 9);
      final p = plan(
        prefs: const SmartDownloadPrefs(
          enabled: true,
          count: 0,
          capBytes: 300,
        ),
        items: [u, a, b, unwatched],
      );
      expect(p.poolBytes, 500);
      expect(p.evict.map((i) => i.id), ['a', 'b']);
      // Measured candidates exhausted and still over: unknown is the
      // only remaining lever and is evicted after the measured ones.
      final p2 = plan(
        prefs: const SmartDownloadPrefs(
          enabled: true,
          count: 0,
          capBytes: 300,
        ),
        items: [
          u,
          a,
          item(id: 'w2', bytes: 400, number: 9),
        ],
      );
      expect(p2.evict.map((i) => i.id), ['a', 'u']);
    });

    test('eviction candidate predicate rejects other profile directly', () {
      // Locks the profile check inside the predicate itself, not just
      // the planner pool filter (reviewer mutation stayed green).
      expect(
        smartIsEvictionCandidate(
          item: item(profileId: 'kid'),
          activeProfileId: 'default',
          anchor: anchor(),
        ),
        isFalse,
      );
      expect(
        smartIsEvictionCandidate(
          item: item(profileId: 'default'),
          activeProfileId: 'default',
          anchor: anchor(),
        ),
        isTrue,
      );
    });

    test('finished stamp clamp decides eviction order after clock jump',
        () {
      // f was stamped in the future (clock moved backwards since);
      // clamped to now it ties with p and wins on older createdAt.
      // Without the clamp p (stamp == now) would evict first.
      final f = item(
        id: 'f',
        bytes: 100,
        number: 3,
        createdAt: 50,
        finishedObservedAtMs: 999999,
      );
      final pItem = item(
        id: 'p',
        bytes: 100,
        number: 4,
        createdAt: 100,
        finishedObservedAtMs: 10000,
      );
      final p = plan(
        prefs: const SmartDownloadPrefs(
          enabled: true,
          count: 0,
          capBytes: 150,
        ),
        items: [pItem, f],
        nowMs: 10000,
      );
      expect(p.evict.map((i) => i.id), ['f']);
    });

    test('nextRetryAtMs far future from clock skew is due, not held', () {
      final p = plan(
        shows: [
          show(
            existing: {
              'e6.0': item(
                id: 'f',
                number: 6,
                status: SmartItemStatus.failed,
                smartAttempts: 1,
                // A week out: no real backoff writes that; the clock
                // moved backwards after the failure was recorded.
                nextRetryAtMs: 10000 + 7 * 24 * 60 * 60 * 1000,
              ),
            },
          ),
        ],
      );
      expect(numbers(p), [6, 7, 8]);
      expect(p.holds.values, isNot(contains(SmartHoldReason.retryBackoff)));
    });
  });
}
