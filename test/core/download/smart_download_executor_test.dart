import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/chapter_download.dart';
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

SmartAnchor testAnchor({bool finished = true}) => SmartAnchor(
  sourceId: 'src',
  showId: 'show',
  showUrl: 'https://x/show',
  episodeId: 'e5.0',
  episodeUrl: 'https://x/e5.0',
  number: 5,
  finished: finished,
  updatedAt: 1000,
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
  showId: 'show',
  showUrl: 'https://x/show',
  number: number,
  finishedObservedAtMs: finishedObservedAtMs,
  smartAttempts: smartAttempts,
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
  bool manual = false;
  void Function()? onShows;

  SmartShowInput makeShow({ContentMode mode = ContentMode.anime}) {
    final episodes = [for (var i = 1; i <= 10; i++) ep(i.toDouble())];
    return SmartShowInput(
      sourceId: 'src',
      showId: 'show',
      showTitle: 'Show',
      showUrl: 'https://x/show',
      mode: mode,
      anchor: testAnchor(),
      episodes: episodes,
      existingByEpisodeId: {
        for (final i in store.values)
          if (i.number != null) 'e${i.number}': i,
      },
    );
  }

  @override
  List<SmartItem> items() => store.values.toList();

  @override
  SmartItem? itemById(String id) => store[id];

  @override
  List<SmartAnchor> anchors() => [testAnchor()];

  @override
  Future<List<SmartShowInput>> shows(
    Map<String, List<Episode>> fresh,
  ) async {
    onShows?.call();
    return showList;
  }

  @override
  SmartItem? existingFor(SmartShowInput show, Episode episode) {
    for (final i in store.values) {
      if (i.number == episode.number) return i;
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
      store['v${e.id}'] = testItem(
        id: 'v${e.id}',
        status: SmartItemStatus.active,
        number: e.number,
        profileId: profileId,
      );
    }
  }

  @override
  Future<void> enqueueChapters(
    SmartShowInput show,
    List<Episode> chapters,
    String profileId,
  ) async {
    for (final e in chapters) {
      enqueuedChapters.add(e.id);
      store['c${e.id}'] = testItem(
        id: 'c${e.id}',
        status: SmartItemStatus.active,
        number: e.number,
        profileId: profileId,
        isChapter: true,
      );
    }
  }

  @override
  Future<void> evict(SmartItem item) async {
    if (failEvict.contains(item.id)) throw StateError('io');
    evicted.add(item.id);
    store.remove(item.id);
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
    // Pin lands while shows are being fetched (after planning inputs are
    // read, before eviction executes): revalidation must save it.
    host.onShows = () {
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
        const SmartDownloadPrefs(enabled: true, count: 99, capBytes: -5),
      );
      expect(p.smart.count, SmartDownloadPrefs.countMax);
      expect(p.smart.capBytes, 0);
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
}

class _FlipGate implements NetworkGate {
  _FlipGate(this._next);
  final NetworkGateState Function() _next;
  @override
  Future<NetworkGateState> state() async => _next();
}
