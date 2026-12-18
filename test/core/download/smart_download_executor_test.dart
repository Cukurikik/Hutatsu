import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show ValueNotifier;

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/chapter_download.dart';
import 'package:hutatsu/core/download/download_manager.dart'
    show manualRetryRecord;
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/download/download_record.dart';
import 'package:hutatsu/core/download/smart_download.dart';
import 'package:hutatsu/core/download/smart_download_service.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Episode ep(double n) => Episode(
  id: EntityId('e$n'),
  title: 'Episode $n',
  number: n,
  url: WebUrl('https://x/e$n'),
);

SmartAnchor testAnchor({
  bool finished = true,
  double number = 5,
  ContentMode mode = ContentMode.anime,
  String showId = 'show',
  int updatedAt = 1000,
}) => SmartAnchor(
  sourceId: 'src',
  showId: showId,
  showUrl: 'https://x/$showId',
  episodeId: 'e$number',
  episodeUrl: 'https://x/e$number',
  number: number,
  finished: finished,
  updatedAt: updatedAt,
  mode: mode,
);

SmartItem testItem({
  String id = 'i1',
  SmartItemStatus status = SmartItemStatus.done,
  int bytes = 100,
  double? number = 4,
  bool pinned = false,
  DownloadOrigin origin = DownloadOrigin.smart,
  String? profileId = 'default',
  int? finishedObservedAtMs = 500,
  int smartAttempts = 0,
  bool isChapter = false,
  int? nextRetryAtMs,
  ContentMode? mode,
  String showId = 'show',
}) => SmartItem(
  id: id,
  isChapter: isChapter,
  origin: origin,
  profileId: profileId,
  pinned: pinned,
  status: status,
  bytes: bytes,
  createdAt: 100,
  sourceId: 'src',
  showId: showId,
  showUrl: 'https://x/$showId',
  number: number,
  finishedObservedAtMs: finishedObservedAtMs,
  smartAttempts: smartAttempts,
  nextRetryAtMs: nextRetryAtMs,
  mode: mode,
);

class FakeGate implements NetworkGate {
  FakeGate(this.value);
  NetworkGateState value;
  int calls = 0;
  @override
  Future<NetworkGateState> state() async {
    calls++;
    return value;
  }
}

class FakeHost implements SmartDownloadHost {
  final Map<String, SmartItem> store = {};
  List<SmartShowInput> showList = [];
  final List<String> enqueuedVideo = [];
  final List<String> enqueuedChapters = [];
  final List<String> evicted = [];
  final List<String> stamped = [];
  final List<String> cancelledQueued = [];
  final Set<String> failEvict = {};
  final Set<String> keepEvict = {}; // evict returns, item stays
  bool manual = false;
  void Function()? onShows;
  void Function()? onItems;
  void Function(SmartItem item)? onEvict;
  void Function()? onEnqueue;
  int showsCalls = 0;
  Completer<void>? showsBlocker;
  List<SmartAnchor>? anchorsList;

  SmartShowInput makeShow({
    ContentMode mode = ContentMode.anime,
    String showId = 'show',
    Map<String, int> estimates = const {},
    int anchorUpdatedAt = 1000,
  }) {
    final episodes = [for (var i = 1; i <= 10; i++) ep(i.toDouble())];
    return SmartShowInput(
      sourceId: 'src',
      showId: showId,
      showTitle: 'Show $showId',
      showUrl: 'https://x/$showId',
      mode: mode,
      anchor: testAnchor(
        mode: mode,
        showId: showId,
        updatedAt: anchorUpdatedAt,
      ),
      estimatedBytesByEpisodeId: estimates,
      episodes: episodes,
      existingByEpisodeId: {
        for (final i in store.values)
          if (i.number != null) 'e${i.number}': i,
      },
    );
  }

  @override
  List<SmartItem> items() {
    final snapshot = store.values.toList();
    onItems?.call();
    return snapshot;
  }

  @override
  SmartItem? itemById(String id) => store[id];

  @override
  List<SmartAnchor> anchors() => anchorsList ?? [testAnchor()];

  @override
  Future<List<SmartShowInput>> shows(
    Map<String, List<Episode>> fresh,
  ) async {
    showsCalls++;
    onShows?.call();
    final blocker = showsBlocker;
    if (blocker != null) await blocker.future;
    return showList;
  }

  @override
  SmartItem? existingFor(SmartShowInput show, Episode episode) {
    for (final i in store.values) {
      if (i.showId == show.showId && i.number == episode.number) {
        return i;
      }
    }
    return null;
  }

  @override
  bool get manualQueued => manual;

  @override
  Future<void> enqueueVideo(
    SmartShowInput show,
    List<Episode> episodes,
    String profileId,
    int nowMs,
  ) async {
    for (final e in episodes) {
      enqueuedVideo.add(e.id);
      store['${show.showId}-v${e.id}'] = testItem(
        id: '${show.showId}-v${e.id}',
        status: SmartItemStatus.active,
        number: e.number,
        profileId: profileId,
        showId: show.showId,
      );
    }
    onEnqueue?.call();
  }

  @override
  Future<void> enqueueChapters(
    SmartShowInput show,
    List<Episode> chapters,
    String profileId,
  ) async {
    for (final e in chapters) {
      enqueuedChapters.add(e.id);
      store['${show.showId}-c${e.id}'] = testItem(
        id: '${show.showId}-c${e.id}',
        status: SmartItemStatus.active,
        number: e.number,
        profileId: profileId,
        isChapter: true,
        showId: show.showId,
      );
    }
    onEnqueue?.call();
  }

  @override
  Future<void> evict(SmartItem item) async {
    if (failEvict.contains(item.id)) throw StateError('io');
    if (keepEvict.contains(item.id)) return; // silent no-op delete
    evicted.add(item.id);
    store.remove(item.id);
    onEvict?.call(item);
  }

  @override
  Future<void> stampFinished(String id, bool isChapter, int nowMs) async {
    stamped.add(id);
    final i = store[id];
    if (i != null) {
      store[id] = testItem(
        id: id,
        status: i.status,
        bytes: i.bytes,
        number: i.number,
        pinned: i.pinned,
        origin: i.origin,
        profileId: i.profileId,
        finishedObservedAtMs: nowMs,
        isChapter: i.isChapter,
        showId: i.showId,
      );
    }
  }

  @override
  Future<void> recordFailure(
    SmartItem item,
    int attempts,
    int? nextRetryAtMs,
  ) async {
    final i = store[item.id];
    if (i == null) return;
    store[item.id] = SmartItem(
      id: i.id,
      isChapter: i.isChapter,
      origin: i.origin,
      profileId: i.profileId,
      pinned: i.pinned,
      status: i.status,
      bytes: i.bytes,
      createdAt: i.createdAt,
      sourceId: i.sourceId,
      showId: i.showId,
      showUrl: i.showUrl,
      number: i.number,
      finishedObservedAtMs: i.finishedObservedAtMs,
      smartAttempts: attempts,
      nextRetryAtMs: nextRetryAtMs,
      mode: i.mode,
    );
  }

  @override
  Future<void> cancelQueuedSmart(String profileId) async {
    cancelledQueued.add(profileId);
    store.removeWhere(
      (_, i) =>
          i.origin == DownloadOrigin.smart &&
          i.profileId == profileId &&
          i.status == SmartItemStatus.active,
    );
  }
}

void main() {
  late FakeHost host;
  late FakeGate gate;
  late SmartDownloadPrefs prefs;
  late String profile;
  late FakeClock clock;
  late SmartDownloadService service;

  setUp(() {
    host = FakeHost();
    host.showList = [host.makeShow()];
    gate = FakeGate(NetworkGateState.wifi);
    prefs = const SmartDownloadPrefs(enabled: true, count: 3);
    profile = 'default';
    clock = FakeClock(DateTime.fromMillisecondsSinceEpoch(10000));
    service = SmartDownloadService(
      host: host,
      prefs: () => prefs,
      profileId: () => profile,
      networkGate: gate,
      clock: clock,
    );
  });

  tearDown(() => service.dispose());

  test('enqueues the next window through the host', () async {
    await service.runOnce();
    expect(host.enqueuedVideo, ['e6.0', 'e7.0', 'e8.0']);
  });

  test('I1 two concurrent triggers never double-queue', () async {
    final a = service.runOnce();
    final b = service.runOnce();
    await Future.wait([a, b]);
    await service.runOnce();
    expect(host.enqueuedVideo, ['e6.0', 'e7.0', 'e8.0']);
  });

  test('W5 network turning metered before dispatch holds the enqueue',
      () async {
    // Gate says wifi at planning, metered at dispatch recheck.
    var calls = 0;
    final flipGate = _FlipGate(() {
      calls++;
      return calls == 1
          ? NetworkGateState.wifi
          : NetworkGateState.metered;
    });
    final svc = SmartDownloadService(
      host: host,
      prefs: () => prefs,
      profileId: () => profile,
      networkGate: flipGate,
      clock: clock,
    );
    addTearDown(svc.dispose);
    await svc.runOnce();
    expect(host.enqueuedVideo, isEmpty);
    expect(svc.lastHold, SmartHoldReason.waitingWifi);
  });

  test('W2 metered then wifi enqueues the same items once', () async {
    gate.value = NetworkGateState.metered;
    await service.runOnce();
    expect(host.enqueuedVideo, isEmpty);
    expect(service.lastHold, SmartHoldReason.waitingWifi);
    gate.value = NetworkGateState.wifi;
    await service.runOnce();
    expect(host.enqueuedVideo, ['e6.0', 'e7.0', 'e8.0']);
  });

  test('I2 stale plan: item pinned after planning is not evicted', () async {
    prefs = const SmartDownloadPrefs(
      enabled: true,
      count: 0,
      capBytes: 50,
      deleteFinished: true,
    );
    host.store['a'] = testItem(id: 'a', number: 3);
    // Pin lands after the planning snapshot is read, before eviction
    // executes: revalidation must save it.
    host.onItems = () {
      host.store['a'] = testItem(id: 'a', number: 3, pinned: true);
    };
    await service.runOnce();
    expect(host.evicted, isEmpty);
    expect(host.store.containsKey('a'), isTrue);
  });

  test('S11 evict failure skips to the next candidate, no loop', () async {
    prefs = const SmartDownloadPrefs(
      enabled: true,
      count: 0,
      deleteFinished: true,
    );
    host.store['a'] = testItem(id: 'a', number: 3, finishedObservedAtMs: 100);
    host.store['b'] = testItem(id: 'b', number: 4, finishedObservedAtMs: 200);
    host.failEvict.add('a');
    await service.runOnce();
    expect(host.evicted, ['b']);
    expect(host.store.containsKey('a'), isTrue);
  });

  test('stamp then evict across two cycles', () async {
    prefs = const SmartDownloadPrefs(
      enabled: true,
      count: 0,
      deleteFinished: true,
    );
    host.store['a'] = testItem(id: 'a', number: 3, finishedObservedAtMs: null);
    await service.runOnce();
    expect(host.stamped, ['a']);
    expect(host.evicted, isEmpty);
    await service.runOnce();
    expect(host.evicted, ['a']);
  });

  test('O1 opt-in off does nothing at any trigger', () async {
    prefs = const SmartDownloadPrefs();
    host.store['a'] = testItem(id: 'a', number: 3, finishedObservedAtMs: null);
    await service.runOnce();
    service.handleEngineChange();
    await Future<void>.delayed(Duration.zero);
    expect(host.enqueuedVideo, isEmpty);
    expect(host.evicted, isEmpty);
    expect(host.stamped, isEmpty);
  });

  test('O2 disabling cancels queued smart, keeps done items', () async {
    await service.runOnce();
    expect(host.enqueuedVideo.length, 3);
    host.store['done1'] = testItem(id: 'done1', number: 3);
    prefs = const SmartDownloadPrefs();
    await service.onPrefsChanged();
    expect(host.cancelledQueued, ['default']);
    expect(host.store.containsKey('done1'), isTrue);
    expect(host.evicted, isEmpty);
  });

  test('F4 BG cancel: no stamp/evict after window closes', () async {
    prefs = const SmartDownloadPrefs(
      enabled: true,
      count: 0,
      deleteFinished: true,
    );
    host.store['a'] = testItem(id: 'a', number: 3, finishedObservedAtMs: 100);
    host.store['b'] =
        testItem(id: 'b', number: 4, finishedObservedAtMs: null);
    await service.runOnce(isCancelled: () => true);
    expect(host.evicted, isEmpty);
    expect(host.stamped, isEmpty);
    expect(host.store.containsKey('a'), isTrue);
  });

  test('F4 BG cancel during shows fetch: no enqueue after', () async {
    var cancelled = false;
    host.onShows = () => cancelled = true;
    await service.runOnce(isCancelled: () => cancelled);
    expect(host.enqueuedVideo, isEmpty);
    expect(host.enqueuedChapters, isEmpty);
  });

  test('F5 expected profile mismatch: no cycle at all', () async {
    await service.runOnce(
      isCancelled: () => false,
      expectedProfileId: 'bob',
    );
    expect(host.enqueuedVideo, isEmpty);
    expect(host.showsCalls, 0);
  });

  test('F2 interrupted chapter pause consumes no retry attempt',
      () async {
    host.store['c'] = testItem(
      id: 'c',
      status: SmartItemStatus.active,
      number: 6,
      isChapter: true,
    );
    service.handleEngineChange(); // seed prev status
    host.store['c'] = SmartItem(
      id: 'c',
      isChapter: true,
      origin: DownloadOrigin.smart,
      profileId: 'default',
      pinned: false,
      status: SmartItemStatus.failed,
      bytes: 0,
      createdAt: 100,
      sourceId: 'src',
      showId: 'show',
      number: 6,
      // error null = interrupted/paused, not a real failure
    );
    service.handleEngineChange();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(host.store['c']!.smartAttempts, 0);
    expect(host.store['c']!.nextRetryAtMs, isNull);
  });

  test('budget reached by manual downloads holds smart before fetch',
      () async {
    prefs = const SmartDownloadPrefs(enabled: true, count: 3,
        budgetBytes: 100);
    host.store['m'] = testItem(
        id: 'm', origin: DownloadOrigin.manual, profileId: null,
        bytes: 150, number: 1);
    await service.runOnce();
    expect(host.showsCalls, 0);
    expect(host.enqueuedVideo, isEmpty);
    expect(host.evicted, isEmpty);
    expect(service.lastHold, SmartHoldReason.budgetExceeded);
    expect(service.budgetSnapshot.usageBytes, 150);
    expect(service.budgetSnapshot.budgetBytes, 100);
  });

  test('budget unknown size holds, deleting it replans via engine change',
      () async {
    prefs = const SmartDownloadPrefs(enabled: true, count: 3,
        budgetBytes: 1000);
    host.store['m'] = testItem(
        id: 'm', origin: DownloadOrigin.manual, profileId: null,
        bytes: 0, number: 1);
    await service.runOnce();
    expect(host.showsCalls, 0);
    expect(host.enqueuedVideo, isEmpty);
    expect(service.lastHold, SmartHoldReason.budgetUnknownSize);
    service.handleEngineChange(); // observe the manual item
    host.store.remove('m'); // user deletes it themselves
    service.handleEngineChange();
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    // One unknown-estimate item starts; the rest hold this cycle.
    expect(host.enqueuedVideo, ['e6.0']);
  });

  test('manual queued goes first: smart dispatch waits', () async {
    host.manual = true;
    await service.runOnce();
    expect(host.enqueuedVideo, isEmpty);
    expect(service.lastHold, SmartHoldReason.manualFirst);
    host.manual = false;
    service.handleEngineChange();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(host.enqueuedVideo, ['e6.0', 'e7.0', 'e8.0']);
  });

  test('M1 budget lowered mid-dispatch holds the next show', () async {
    prefs = const SmartDownloadPrefs(
        enabled: true, count: 1, budgetBytes: 1000);
    host.showList = [
      host.makeShow(
          showId: 'showA', estimates: {'e6.0': 400}, anchorUpdatedAt: 2000),
      host.makeShow(
          showId: 'showB', estimates: {'e6.0': 400}, anchorUpdatedAt: 1000),
    ];
    host.anchorsList = [
      testAnchor(showId: 'showA', updatedAt: 2000),
      testAnchor(showId: 'showB', updatedAt: 1000),
    ];
    // User lowers the budget while the first show dispatches. The
    // reservation for show A (400) + show B estimate (400) no longer
    // fits 500, even though recorded usage alone would.
    host.onEnqueue = () {
      prefs = const SmartDownloadPrefs(
          enabled: true, count: 1, budgetBytes: 500);
    };
    await service.runOnce();
    expect(host.enqueuedVideo, ['e6.0']); // show A only
    expect(service.lastHold, SmartHoldReason.budgetExceeded);
  });

  test('M1 manual download landing mid-dispatch holds the next show',
      () async {
    prefs = const SmartDownloadPrefs(
        enabled: true, count: 1, budgetBytes: 1000);
    host.showList = [
      host.makeShow(
          showId: 'showA', estimates: {'e6.0': 400}, anchorUpdatedAt: 2000),
      host.makeShow(
          showId: 'showB', estimates: {'e6.0': 400}, anchorUpdatedAt: 1000),
    ];
    host.anchorsList = [
      testAnchor(showId: 'showA', updatedAt: 2000),
      testAnchor(showId: 'showB', updatedAt: 1000),
    ];
    host.onEnqueue = () {
      host.store['manual-big'] = testItem(
        id: 'manual-big',
        origin: DownloadOrigin.manual,
        profileId: null,
        bytes: 700,
        number: 99,
        showId: 'other',
      );
    };
    await service.runOnce();
    expect(host.enqueuedVideo, ['e6.0']);
    expect(service.lastHold, SmartHoldReason.budgetExceeded);
  });

  test('M1 unknown-size item appearing mid-dispatch holds next show',
      () async {
    prefs = const SmartDownloadPrefs(
        enabled: true, count: 1, budgetBytes: 1000);
    host.showList = [
      host.makeShow(
          showId: 'showA', estimates: {'e6.0': 100}, anchorUpdatedAt: 2000),
      host.makeShow(
          showId: 'showB', estimates: {'e6.0': 100}, anchorUpdatedAt: 1000),
    ];
    host.anchorsList = [
      testAnchor(showId: 'showA', updatedAt: 2000),
      testAnchor(showId: 'showB', updatedAt: 1000),
    ];
    host.onEnqueue = () {
      host.store['manual-unknown'] = testItem(
        id: 'manual-unknown',
        origin: DownloadOrigin.manual,
        profileId: null,
        bytes: 0,
        number: 99,
        showId: 'other',
      );
    };
    await service.runOnce();
    expect(host.enqueuedVideo, ['e6.0']);
    expect(service.lastHold, SmartHoldReason.budgetUnknownSize);
  });

  test('manual unknown partial + due retry: retry starts, rest hold',
      () async {
    // Reviewer probe at the executor level: the pre-fetch budget
    // gate must not return before fetching when a due smart retry
    // exists, or the manual unknown locks smart forever.
    prefs = const SmartDownloadPrefs(
        enabled: true, count: 3, budgetBytes: 100000);
    host.store['m'] = testItem(
      id: 'm',
      origin: DownloadOrigin.manual,
      profileId: null,
      status: SmartItemStatus.failed,
      bytes: 0, // unmeasured partial: unknown
      number: 1,
      showId: 'other',
    );
    host.store['f'] = testItem(
      id: 'f',
      status: SmartItemStatus.failed,
      bytes: 0, // its own partial is unmeasured too
      number: 6,
      smartAttempts: 1,
      nextRetryAtMs: 5000,
    );
    host.showList = [
      host.makeShow(estimates: {'e6.0': 500, 'e7.0': 500, 'e8.0': 500}),
    ];
    await service.runOnce();
    expect(host.showsCalls, 1); // fetched: gate let the retry through
    expect(host.enqueuedVideo, ['e6.0']); // the retry only
    expect(service.lastHold, SmartHoldReason.budgetUnknownSize);
  });

  test('M1 cap lowered mid-dispatch holds the next show storageFull',
      () async {
    // Reviewer probe: dispatch revalidation must cover the cap,
    // not only the budget. Show A reserves 400 of a 1000 cap; the
    // user lowers the cap to 500 while A dispatches, so show B
    // (400 more) must hold explicitly instead of passing the cap.
    prefs = const SmartDownloadPrefs(
        enabled: true, count: 1, capBytes: 1000);
    host.showList = [
      host.makeShow(
          showId: 'showA', estimates: {'e6.0': 400}, anchorUpdatedAt: 2000),
      host.makeShow(
          showId: 'showB', estimates: {'e6.0': 400}, anchorUpdatedAt: 1000),
    ];
    host.anchorsList = [
      testAnchor(showId: 'showA', updatedAt: 2000),
      testAnchor(showId: 'showB', updatedAt: 1000),
    ];
    host.onEnqueue = () {
      prefs = const SmartDownloadPrefs(
          enabled: true, count: 1, capBytes: 500);
    };
    await service.runOnce();
    expect(host.enqueuedVideo, ['e6.0']); // show A only
    expect(service.lastHold, SmartHoldReason.storageFull);
  });

  test('M1 pool unknown appearing mid-dispatch holds the next show',
      () async {
    prefs = const SmartDownloadPrefs(
        enabled: true, count: 1, capBytes: 100000);
    host.showList = [
      host.makeShow(
          showId: 'showA', estimates: {'e6.0': 100}, anchorUpdatedAt: 2000),
      host.makeShow(
          showId: 'showB', estimates: {'e6.0': 100}, anchorUpdatedAt: 1000),
    ];
    host.anchorsList = [
      testAnchor(showId: 'showA', updatedAt: 2000),
      testAnchor(showId: 'showB', updatedAt: 1000),
    ];
    host.onEnqueue = () {
      // A done smart item with unknown size (SAF) lands in the pool
      // while show A dispatches.
      host.store['pool-unknown'] = testItem(
        id: 'pool-unknown',
        bytes: 0,
        number: 99,
        showId: 'other',
      );
    };
    await service.runOnce();
    expect(host.enqueuedVideo, ['e6.0']);
    expect(service.lastHold, SmartHoldReason.unknownSize);
  });

  test('budget installed mid-dispatch: unknown reservation from a '
      'no-budget show holds the rest', () async {
    // Reviewer probe: three unknown-estimate shows, NO budget at
    // plan/dispatch of show A. The user installs a budget while A
    // dispatches. A's unknown reservation must survive into the
    // next shows' revalidation: only A starts, B and C hold.
    prefs = const SmartDownloadPrefs(enabled: true, count: 1);
    host.showList = [
      host.makeShow(showId: 'showA', anchorUpdatedAt: 3000),
      host.makeShow(showId: 'showB', anchorUpdatedAt: 2000),
      host.makeShow(showId: 'showC', anchorUpdatedAt: 1000),
    ];
    host.anchorsList = [
      testAnchor(showId: 'showA', updatedAt: 3000),
      testAnchor(showId: 'showB', updatedAt: 2000),
      testAnchor(showId: 'showC', updatedAt: 1000),
    ];
    host.onEnqueue = () {
      prefs = const SmartDownloadPrefs(
          enabled: true, count: 1, budgetBytes: 100000);
    };
    await service.runOnce();
    expect(host.enqueuedVideo, ['e6.0']); // show A only
    expect(service.lastHold, SmartHoldReason.budgetUnknownSize);
  });

  test('corrupt budget holds before fetch, never unlimited', () async {
    prefs = const SmartDownloadPrefs(
        enabled: true, count: 3, budgetCorrupt: true);
    await service.runOnce();
    expect(host.showsCalls, 0);
    expect(host.enqueuedVideo, isEmpty);
    expect(service.lastHold, SmartHoldReason.budgetUnknownSize);
    prefs = const SmartDownloadPrefs(
        enabled: true, count: 3, capCorrupt: true);
    await service.runOnce();
    expect(host.showsCalls, 0);
    expect(host.enqueuedVideo, isEmpty);
    expect(service.lastHold, SmartHoldReason.unknownSize);
  });

  test('M2 grace-cycle eviction gives no phantom budget credit',
      () async {
    prefs = const SmartDownloadPrefs(
        enabled: true, count: 1, budgetBytes: 1000,
        deleteFinished: true);
    // Finished smart item, first observed this cycle: stamped, kept
    // for its grace cycle. Its 500 bytes are still on disk, so
    // 500 + estimate 600 must NOT pass the 1000 budget.
    host.store['done'] = testItem(
        id: 'done', bytes: 500, number: 4, finishedObservedAtMs: null);
    host.showList = [host.makeShow(estimates: {'e6.0': 600})];
    await service.runOnce();
    expect(host.stamped, ['done']);
    expect(host.evicted, isEmpty);
    expect(host.enqueuedVideo, isEmpty);
    expect(service.lastHold, SmartHoldReason.budgetExceeded);
    // Next cycle the eviction really runs and the enqueue fits.
    await service.runOnce();
    expect(host.evicted, ['done']);
    expect(host.enqueuedVideo, ['e6.0']);
  });

  test('M2 failed eviction gives no phantom budget credit', () async {
    prefs = const SmartDownloadPrefs(
        enabled: true, count: 1, budgetBytes: 1000,
        deleteFinished: true);
    host.store['done'] = testItem(id: 'done', bytes: 500, number: 4);
    host.failEvict.add('done');
    host.showList = [host.makeShow(estimates: {'e6.0': 600})];
    await service.runOnce();
    expect(host.evicted, isEmpty);
    expect(host.store.containsKey('done'), isTrue);
    expect(host.enqueuedVideo, isEmpty);
    expect(service.lastHold, SmartHoldReason.budgetExceeded);
  });

  test('M2 silent no-op eviction gives no phantom budget credit',
      () async {
    prefs = const SmartDownloadPrefs(
        enabled: true, count: 1, budgetBytes: 1000,
        deleteFinished: true);
    host.store['done'] = testItem(id: 'done', bytes: 500, number: 4);
    host.keepEvict.add('done');
    host.showList = [host.makeShow(estimates: {'e6.0': 600})];
    await service.runOnce();
    expect(host.store.containsKey('done'), isTrue);
    expect(host.enqueuedVideo, isEmpty);
    expect(service.lastHold, SmartHoldReason.budgetExceeded);
  });

  test('M3 chapter deleted via store revision releases budget hold',
      () async {
    final revision = ValueNotifier<int>(0);
    addTearDown(revision.dispose);
    prefs = const SmartDownloadPrefs(
        enabled: true, count: 3, budgetBytes: 1000);
    final svc = SmartDownloadService(
      host: host,
      prefs: () => prefs,
      profileId: () => profile,
      networkGate: gate,
      clock: clock,
      storeRevision: revision,
    );
    addTearDown(svc.dispose);
    host.store['chap'] = testItem(
      id: 'chap',
      origin: DownloadOrigin.manual,
      profileId: null,
      bytes: 0, // unknown size chapter
      number: 1,
      isChapter: true,
      showId: 'other',
    );
    await svc.runOnce();
    expect(host.showsCalls, 0);
    expect(svc.lastHold, SmartHoldReason.budgetUnknownSize);
    // User deletes the chapter: ChapterDownloadStore.remove only
    // bumps its revision listenable, no engine notifier fires, and
    // the item was never engine-observed before the hold cycle.
    host.store.remove('chap');
    revision.value++;
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(host.enqueuedVideo, ['e6.0']);
  });

  test('M3 bytes-only change unknown to known releases hold', () async {
    final revision = ValueNotifier<int>(0);
    addTearDown(revision.dispose);
    prefs = const SmartDownloadPrefs(
        enabled: true, count: 3, budgetBytes: 1000);
    final svc = SmartDownloadService(
      host: host,
      prefs: () => prefs,
      profileId: () => profile,
      networkGate: gate,
      clock: clock,
      storeRevision: revision,
    );
    addTearDown(svc.dispose);
    host.store['chap'] = testItem(
      id: 'chap',
      origin: DownloadOrigin.manual,
      profileId: null,
      bytes: 0,
      number: 1,
      isChapter: true,
      showId: 'other',
    );
    await svc.runOnce();
    expect(svc.lastHold, SmartHoldReason.budgetUnknownSize);
    expect(host.enqueuedVideo, isEmpty);
    // Same status (done), only the measured size arrives.
    host.store['chap'] = testItem(
      id: 'chap',
      origin: DownloadOrigin.manual,
      profileId: null,
      bytes: 100,
      number: 1,
      isChapter: true,
      showId: 'other',
    );
    revision.value++;
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(host.enqueuedVideo, ['e6.0']);
  });

  test('partial bytes measure from progress, unmeasured stays 0', () {
    DownloadRecord rec({
      required DownloadStatus status,
      required double progress,
      required int bytesTotal,
    }) => DownloadRecord(
      id: const EntityId('x'),
      sourceId: const SourceId('s'),
      showId: const ShowId('sh'),
      showTitle: 'T',
      showUrl: const ShowUrl('u'),
      episodeId: const EpisodeId('e'),
      episodeUrl: const EpisodeUrl('eu'),
      episodeTitle: 'E1',
      category: 'sub',
      quality: 'best',
      createdAt: 1,
      status: status,
      progress: progress,
      bytesTotal: bytesTotal,
    );
    expect(
      smartVideoPartialBytes(
        rec(status: DownloadStatus.failed, progress: 0.5, bytesTotal: 1000),
      ),
      500,
    );
    expect(
      smartVideoPartialBytes(
        rec(status: DownloadStatus.canceled, progress: 0, bytesTotal: 1000),
      ),
      0, // cancel reset progress: unmeasured, budget reads unknown
    );
    expect(
      smartVideoPartialBytes(
        rec(status: DownloadStatus.failed, progress: 0.5, bytesTotal: 0),
      ),
      0,
    );
    expect(
      smartVideoPartialBytes(
        rec(status: DownloadStatus.failed, progress: 2, bytesTotal: 1000),
      ),
      1000, // clamped to the total
    );
    // Cancel captures the measured partial before progress resets:
    // a canceled record with progress 0 but a captured partialBytes
    // is measured, not unknown.
    final canceled = DownloadRecord(
      id: const EntityId('x'),
      sourceId: const SourceId('s'),
      showId: const ShowId('sh'),
      showTitle: 'T',
      showUrl: const ShowUrl('u'),
      episodeId: const EpisodeId('e'),
      episodeUrl: const EpisodeUrl('eu'),
      episodeTitle: 'E1',
      category: 'sub',
      quality: 'best',
      createdAt: 1,
      status: DownloadStatus.canceled,
      progress: 0,
      bytesTotal: 1000,
      partialBytes: 400,
    );
    expect(smartVideoPartialBytes(canceled), 400);
    // Round-trips, and (re)starting clears the stale partial.
    expect(DownloadRecord.fromMap(canceled.toMap()).partialBytes, 400);
    expect(
      canceled.copyWith(status: DownloadStatus.downloading).partialBytes,
      0,
    );
  });

  test('chapters enqueue through the chapter path', () async {
    host.showList = [host.makeShow(mode: ContentMode.manga)];
    await service.runOnce();
    expect(host.enqueuedChapters, ['e6.0', 'e7.0', 'e8.0']);
    expect(host.enqueuedVideo, isEmpty);
  });

  test('failed transition records bounded retry, holds do not', () async {
    host.store['f'] = testItem(
      id: 'f',
      status: SmartItemStatus.active,
      number: 6,
    );
    service.handleEngineChange(); // seed prev status
    host.store['f'] = testItem(
      id: 'f',
      status: SmartItemStatus.failed,
      number: 6,
    );
    service.handleEngineChange();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(host.store['f']!.smartAttempts, 1);
    expect(
      host.store['f']!.nextRetryAtMs,
      10000 + smartRetryDelayMs(1),
    );
  });

  test('unsupported transition is terminal for smart', () async {
    host.store['u'] = testItem(
      id: 'u',
      status: SmartItemStatus.active,
      number: 6,
    );
    service.handleEngineChange();
    host.store['u'] = testItem(
      id: 'u',
      status: SmartItemStatus.unsupported,
      number: 6,
    );
    service.handleEngineChange();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(host.store['u']!.smartAttempts, smartMaxAttempts);
    expect(host.store['u']!.nextRetryAtMs, isNull);
  });

  test('profile switch replans under the new profile only', () async {
    host.store['kid'] = testItem(id: 'kid', number: 3, profileId: 'kid');
    prefs = const SmartDownloadPrefs(
      enabled: true,
      count: 0,
      deleteFinished: true,
    );
    await service.runOnce();
    expect(host.evicted, isEmpty); // kid item untouched under default
    profile = 'kid';
    await service.runOnce();
    expect(host.evicted, ['kid']);
  });

  test('R68 review HIGH: executor never evicts across modes', () async {
    prefs = const SmartDownloadPrefs(
      enabled: true,
      count: 0,
      capBytes: 50,
      deleteFinished: true,
    );
    // Only a manga anchor exists; the video item must survive.
    host.anchorsList = [testAnchor(number: 50, mode: ContentMode.manga)];
    host.store['v'] = testItem(id: 'v', number: 4, mode: ContentMode.anime);
    await service.runOnce();
    expect(host.evicted, isEmpty);
    expect(host.store.containsKey('v'), isTrue);
    expect(host.showsCalls, 0); // count 0: no provider fetch at all
  });

  test('gate before fetch: metered evicts locally, fetches nothing',
      () async {
    prefs = const SmartDownloadPrefs(
      enabled: true,
      count: 3,
      deleteFinished: true,
    );
    gate.value = NetworkGateState.metered;
    host.store['a'] = testItem(id: 'a', number: 3);
    await service.runOnce();
    expect(host.evicted, ['a']); // eviction not queued behind fetch
    expect(host.showsCalls, 0); // Wi-Fi gate precedes expensive fetch
    expect(host.enqueuedVideo, isEmpty);
    expect(service.lastHold, SmartHoldReason.waitingWifi);
  });

  test('no anchor means no provider fetch', () async {
    host.anchorsList = [];
    await service.runOnce();
    expect(host.showsCalls, 0);
    expect(host.enqueuedVideo, isEmpty);
  });

  test('opt-in off mid-eviction stops the rest of the pass', () async {
    prefs = const SmartDownloadPrefs(
      enabled: true,
      count: 0,
      deleteFinished: true,
    );
    host.store['a'] = testItem(id: 'a', number: 3, finishedObservedAtMs: 100);
    host.store['b'] = testItem(id: 'b', number: 4, finishedObservedAtMs: 200);
    host.onEvict = (_) => prefs = const SmartDownloadPrefs();
    await service.runOnce();
    expect(host.evicted, ['a']);
    expect(host.store.containsKey('b'), isTrue);
  });

  test('dispatch revalidation is as strong as the planner', () async {
    // A record that changes between planning and dispatch into
    // unsupported / exhausted / backoff / another profile's smart
    // record must not be re-enqueued in the same cycle.
    final variants = <String, SmartItem>{
      'unsupported': testItem(
        id: 'x',
        number: 6,
        status: SmartItemStatus.unsupported,
      ),
      'exhausted': testItem(
        id: 'x',
        number: 6,
        status: SmartItemStatus.failed,
        smartAttempts: 3,
      ),
      'backoff': testItem(
        id: 'x',
        number: 6,
        status: SmartItemStatus.failed,
        smartAttempts: 1,
        nextRetryAtMs: 999999,
      ),
      'otherProfile': testItem(
        id: 'x',
        number: 6,
        status: SmartItemStatus.failed,
        profileId: 'kid',
      ),
    };
    for (final entry in variants.entries) {
      final h = FakeHost();
      h.showList = [h.makeShow()];
      h.onShows = () => h.store['x'] = entry.value;
      final svc = SmartDownloadService(
        host: h,
        prefs: () => const SmartDownloadPrefs(enabled: true, count: 3),
        profileId: () => 'default',
        networkGate: FakeGate(NetworkGateState.wifi),
        clock: clock,
      );
      addTearDown(svc.dispose);
      await svc.runOnce();
      expect(h.enqueuedVideo, ['e7.0', 'e8.0'], reason: entry.key);
      // The changed record itself is untouched (not overwritten).
      expect(h.store['x']!.profileId, entry.value.profileId,
          reason: entry.key);
      expect(h.store['x']!.status, entry.value.status, reason: entry.key);
    }
  });

  test('single-flight: concurrent trigger joins, never refetches',
      () async {
    host.showsBlocker = Completer<void>();
    final a = service.runOnce();
    final b = service.runOnce();
    expect(identical(a, b), isTrue);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    // Still blocked inside the first cycle's fetch: a second cycle
    // must not have started (removing single-flight fails here).
    expect(host.showsCalls, 1);
    host.showsBlocker!.complete();
    host.showsBlocker = null;
    await Future.wait([a, b]);
    expect(host.enqueuedVideo, ['e6.0', 'e7.0', 'e8.0']);
  });

  test('bounded fetch caps concurrency and preserves order', () async {
    var active = 0;
    var maxActive = 0;
    final tasks = <Future<int?> Function()>[
      for (var i = 0; i < 20; i++)
        () async {
          active++;
          if (active > maxActive) maxActive = active;
          await Future<void>.delayed(const Duration(milliseconds: 5));
          active--;
          if (i == 7) throw StateError('dead source');
          return i;
        },
    ];
    final results = await smartBoundedFetch(tasks, concurrency: 4);
    expect(maxActive, lessThanOrEqualTo(4));
    expect(maxActive, greaterThan(1)); // actually parallel
    expect(results.length, 20);
    expect(results[7], isNull); // failure isolated to its title
    expect(results[0], 0);
    expect(results[19], 19);
  });

  test('engine change ignores other profile, records restart failure',
      () async {
    host.store['kid'] = testItem(
      id: 'kid',
      number: 6,
      status: SmartItemStatus.failed,
      profileId: 'kid',
    );
    service.handleEngineChange();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(host.store['kid']!.smartAttempts, 0); // untouched
    expect(host.enqueuedVideo, isEmpty);

    // Failed while the app was dead (first sight, no bookkeeping):
    // recorded once with backoff, not a free unrecorded retry.
    host.store['f'] = testItem(
      id: 'f',
      number: 6,
      status: SmartItemStatus.failed,
    );
    service.handleEngineChange();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(host.store['f']!.smartAttempts, 1);
    expect(host.store['f']!.nextRetryAtMs, 10000 + smartRetryDelayMs(1));

    // Already-recorded failure on first sight is not counted twice.
    final h2 = FakeHost();
    h2.showList = [h2.makeShow()];
    h2.store['g'] = testItem(
      id: 'g',
      number: 6,
      status: SmartItemStatus.failed,
      smartAttempts: 1,
      nextRetryAtMs: 999999,
    );
    final svc2 = SmartDownloadService(
      host: h2,
      prefs: () => prefs,
      profileId: () => 'default',
      networkGate: gate,
      clock: clock,
    );
    addTearDown(svc2.dispose);
    svc2.handleEngineChange();
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(h2.store['g']!.smartAttempts, 1);
  });

  test('const prefs defaults lock deleteFinished off', () {
    const d = SmartDownloadPrefs();
    expect(d.enabled, isFalse);
    expect(d.deleteFinished, isFalse);
    expect(d.wifiOnly, isTrue);
    expect(d.count, 3);
    expect(d.capBytes, 0);
  });

  test('manual retry becomes manual and refuses finalizing', () {
    DownloadRecord rec(DownloadStatus status) => DownloadRecord(
      id: const EntityId('x'),
      sourceId: const SourceId('s'),
      showId: const ShowId('sh'),
      showTitle: 'T',
      showUrl: const ShowUrl('u'),
      episodeId: const EpisodeId('e'),
      episodeUrl: const EpisodeUrl('eu'),
      episodeTitle: 'E1',
      category: 'sub',
      quality: 'best',
      createdAt: 1,
      status: status,
      origin: DownloadOrigin.smart,
      profileId: const ProfileId('kid'),
      pinned: true,
      smartAttempts: 2,
      nextRetryAtMs: 42,
      finishedObservedAtMs: 7,
    );
    final retried = manualRetryRecord(rec(DownloadStatus.failed));
    expect(retried, isNotNull);
    expect(retried!.origin, DownloadOrigin.manual);
    expect(retried.profileId, isNull);
    expect(retried.smartAttempts, 0);
    expect(retried.nextRetryAtMs, isNull);
    expect(retried.finishedObservedAtMs, isNull);
    expect(retried.pinned, isTrue);
    expect(retried.status, DownloadStatus.queued);
    expect(manualRetryRecord(rec(DownloadStatus.finalizing)), isNull);
    expect(manualRetryRecord(rec(DownloadStatus.done)), isNull);
    expect(manualRetryRecord(rec(DownloadStatus.downloading)), isNull);
  });

  group('prefs per profile (F2/F3/O3)', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('smart_prefs');
      Hive.init(dir.path);
      await DownloadPrefs.init();
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('defaults from an empty box are the safe ones', () {
      final p = DownloadPrefs();
      expect(p.smart.enabled, isFalse);
      expect(p.smart.wifiOnly, isTrue);
      expect(p.smart.count, 3);
      expect(p.smart.capBytes, 0);
      expect(p.smart.budgetBytes, 0);
      expect(p.smart.deleteFinished, isFalse);
    });

    test('changing profile A does not change B or guest', () async {
      var current = const ProfileId('default');
      final p = DownloadPrefs(currentProfileId: () => current);
      await p.setSmart(
        const SmartDownloadPrefs(
          enabled: true,
          count: 5,
          wifiOnly: false,
          capBytes: 10 << 30,
          deleteFinished: true,
        ),
      );
      expect(p.smart.count, 5);
      current = const ProfileId('kid');
      expect(p.smart.enabled, isFalse);
      expect(p.smart.count, 3);
      current = const ProfileId('__device_guest__');
      expect(p.smart.enabled, isFalse);
      current = const ProfileId('default');
      expect(p.smart.enabled, isTrue);
      expect(p.smart.capBytes, 10 << 30);
    });

    test('count and cap clamp on write', () async {
      final p = DownloadPrefs();
      await p.setSmart(
        const SmartDownloadPrefs(
            enabled: true, count: 99, capBytes: -5, budgetBytes: -7),
      );
      expect(p.smart.count, SmartDownloadPrefs.countMax);
      expect(p.smart.capBytes, 0);
      expect(p.smart.budgetBytes, 0);
      await p.setSmart(
        const SmartDownloadPrefs(enabled: true, budgetBytes: 5 << 30),
      );
      expect(p.smart.budgetBytes, 5 << 30);
    });

    test('corrupt stored types hold explicitly, never crash/unlimited',
        () async {
      final box = Hive.box(DownloadPrefs.boxName);
      await box.put('smart:budgetBytes', 1.5); // double, not int
      await box.put('smart:capBytes', '5GB'); // String, not int
      await box.put('smart:count', 'three');
      await box.put('smart:enabled', 'yes');
      await box.put('smart:wifiOnly', 1);
      await box.put('smart:deleteFinished', 'no');
      final p = DownloadPrefs();
      // Values read 0 but flagged corrupt: the planner holds
      // smart starts instead of treating them as "no limit".
      expect(p.smart.budgetBytes, 0);
      expect(p.smart.budgetCorrupt, isTrue);
      expect(p.smart.capBytes, 0);
      expect(p.smart.capCorrupt, isTrue);
      expect(p.smart.count, 3);
      expect(p.smart.enabled, isFalse);
      expect(p.smart.wifiOnly, isTrue);
      expect(p.smart.deleteFinished, isFalse);
      await box.put('smart:budgetBytes', '1000000');
      expect(p.smart.budgetBytes, 0);
      expect(p.smart.budgetCorrupt, isTrue);
      // An unrelated toggle (flag still set) must not rewrite the
      // corrupt value as 0 = no limit.
      await p.setSmart(p.smart.copyWith(enabled: true));
      expect(p.smart.budgetCorrupt, isTrue);
      expect(p.smart.capCorrupt, isTrue);
      // Explicitly setting the limit clears the corruption.
      await p.setSmart(
        p.smart.copyWith(
          budgetBytes: 5 << 30,
          budgetCorrupt: false,
          capBytes: 0,
          capCorrupt: false,
        ),
      );
      expect(p.smart.budgetBytes, 5 << 30);
      expect(p.smart.budgetCorrupt, isFalse);
      expect(p.smart.capBytes, 0);
      expect(p.smart.capCorrupt, isFalse);
      // Negative stored values are corrupt too, absent is clean.
      await box.put('smart:budgetBytes', -5);
      expect(p.smart.budgetCorrupt, isTrue);
      await box.delete('smart:budgetBytes');
      expect(p.smart.budgetBytes, 0);
      expect(p.smart.budgetCorrupt, isFalse);
    });
  });

  group('record fields additive', () {
    test('legacy video record reads as manual/unpinned/no profile', () {
      final rec = DownloadRecord.fromMap({
        'id': 'x',
        'sourceId': 's',
        'showId': 'sh',
        'showTitle': 'T',
        'showUrl': 'u',
        'episodeId': 'e',
        'episodeUrl': 'eu',
        'episodeTitle': 'E1',
        'category': 'sub',
        'quality': 'best',
        'status': 'done',
        'bytesTotal': 123,
        'createdAt': 1,
      });
      expect(rec.origin, DownloadOrigin.manual);
      expect(rec.profileId, isNull);
      expect(rec.pinned, isFalse);
      expect(rec.smartAttempts, 0);
      expect(rec.nextRetryAtMs, isNull);
      expect(rec.finishedObservedAtMs, isNull);
    });

    test('smart video record round-trips its fields', () {
      final rec = DownloadRecord(
        id: const EntityId('x'),
        sourceId: const SourceId('s'),
        showId: const ShowId('sh'),
        showTitle: 'T',
        showUrl: const ShowUrl('u'),
        episodeId: const EpisodeId('e'),
        episodeUrl: const EpisodeUrl('eu'),
        episodeTitle: 'E1',
        category: 'sub',
        quality: 'best',
        createdAt: 1,
        origin: DownloadOrigin.smart,
        profileId: const ProfileId('kid'),
        pinned: true,
        smartAttempts: 2,
        nextRetryAtMs: 42,
        finishedObservedAtMs: 7,
      );
      final back = DownloadRecord.fromMap(rec.toMap());
      expect(back.origin, DownloadOrigin.smart);
      expect(back.profileId, const ProfileId('kid'));
      expect(back.pinned, isTrue);
      expect(back.smartAttempts, 2);
      expect(back.nextRetryAtMs, 42);
      expect(back.finishedObservedAtMs, 7);
      // copyWith (status updates) preserves smart fields.
      final moved = rec.copyWith(status: DownloadStatus.done);
      expect(moved.origin, DownloadOrigin.smart);
      expect(moved.pinned, isTrue);
    });

    test('legacy chapter reads manual, smart chapter round-trips', () {
      final legacy = ChapterDownload.fromJson({
        'id': 's|u',
        'sourceId': 's',
        'showId': 'sh',
        'showTitle': 'T',
        'chapterId': 'c',
        'chapterUrl': 'u',
        'chapterTitle': 'C1',
        'mode': 'manga',
        'status': 'done',
        'bytes': 10,
      });
      expect(legacy!.origin, DownloadOrigin.manual);
      expect(legacy.pinned, isFalse);

      final smart = ChapterDownload(
        id: const EntityId('s|u'),
        sourceId: const SourceId('s'),
        showId: const ShowId('sh'),
        showTitle: 'T',
        chapterId: const ChapterId('c'),
        chapterUrl: const ChapterUrl('u'),
        chapterTitle: 'C1',
        mode: ContentMode.manga,
        status: ChapterDownloadStatus.done,
        origin: DownloadOrigin.smart,
        profileId: const ProfileId('kid'),
        pinned: true,
        smartAttempts: 1,
        nextRetryAtMs: 9,
        finishedObservedAtMs: 3,
      );
      final back = ChapterDownload.fromJson(smart.toJson());
      expect(back!.origin, DownloadOrigin.smart);
      expect(back.profileId, const ProfileId('kid'));
      expect(back.pinned, isTrue);
      expect(back.smartAttempts, 1);
      expect(back.nextRetryAtMs, 9);
      expect(back.finishedObservedAtMs, 3);
    });
  });
  test('fix3 HIGH1 internal trigger mid-BG-cycle: no recursion, '
      'cancelled rerun never runs', () async {
    var cancelled = false;
    final blocker = Completer<void>();
    final showsStarted = Completer<void>();
    host.showsBlocker = blocker;
    host.onShows = () {
      if (!showsStarted.isCompleted) showsStarted.complete();
    };
    final running = service.runOnce(isCancelled: () => cancelled);
    await showsStarted.future;
    // Internal triggers landing inside the BG cycle used to
    // add a self-referential cancel closure: evaluating it
    // recursed until StackOverflow.
    service.onProfileChanged();
    service.handleEngineChange();
    cancelled = true;
    blocker.complete();
    await running;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(host.enqueuedVideo, isEmpty,
        reason: 'window closed before dispatch');
    expect(host.showsCalls, 1,
        reason: 'rerun queued by a cancelled window must not run');
  });

  test('fix3 HIGH1 internal trigger mid-BG-cycle, window stays '
      'open: rerun runs once, no double-queue', () async {
    final blocker = Completer<void>();
    final showsStarted = Completer<void>();
    host.showsBlocker = blocker;
    host.onShows = () {
      if (!showsStarted.isCompleted) showsStarted.complete();
    };
    final running = service.runOnce(isCancelled: () => false);
    await showsStarted.future;
    service.onProfileChanged();
    blocker.complete();
    await running;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(host.showsCalls, 2, reason: 'exactly one rerun');
    expect(host.enqueuedVideo, ['e6.0', 'e7.0', 'e8.0']);
  });

  test('fix3 MEDIUM workAllowed closing mid-cycle stops enqueue; '
      'closed at entry runs nothing', () async {
    var allowed = true;
    final svc = SmartDownloadService(
      host: host,
      prefs: () => prefs,
      profileId: () => profile,
      networkGate: gate,
      clock: clock,
      workAllowed: () => allowed,
    );
    addTearDown(svc.dispose);
    // App leaves the foreground (outside any BG window) while
    // the provider list is fetching.
    host.onShows = () => allowed = false;
    await svc.runOnce();
    expect(host.enqueuedVideo, isEmpty);
    host.onShows = null;
    await svc.runOnce();
    expect(host.showsCalls, 1,
        reason: 'closed gate at entry: no cycle at all');
    allowed = true;
    await svc.runOnce();
    expect(host.enqueuedVideo, ['e6.0', 'e7.0', 'e8.0']);
  });

  test('fix3 MEDIUM BG joining a foreground cycle suppresses '
      'the retry timer', () async {
    // Failed smart item with a due-soon retry: a foreground
    // cycle would schedule the retry timer (100ms out).
    host.store['f'] = testItem(
      id: 'f',
      status: SmartItemStatus.failed,
      number: 6,
      smartAttempts: 1,
      nextRetryAtMs: 10100,
    );
    final blocker = Completer<void>();
    final showsStarted = Completer<void>();
    host.showsBlocker = blocker;
    host.onShows = () {
      if (!showsStarted.isCompleted) showsStarted.complete();
    };
    final foreground = service.runOnce();
    await showsStarted.future;
    // BG window joins the foreground cycle already in flight.
    final joined = service.runOnce(isCancelled: () => false);
    blocker.complete();
    await Future.wait([foreground, joined]);
    // The join queues one rerun inside the window: 2 cycles.
    expect(host.showsCalls, 2);
    // Past the would-be retry time: no timer fired a cycle
    // outside any gated window.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(host.showsCalls, 2,
        reason: 'retry timer must not be scheduled on a BG join');
  });
}

class _FlipGate implements NetworkGate {
  _FlipGate(this._next);
  final NetworkGateState Function() _next;
  @override
  Future<NetworkGateState> state() async => _next();
}
