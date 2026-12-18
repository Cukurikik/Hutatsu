import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/download/chapter_download.dart';
import 'package:hutatsu/core/download/chapter_download_store.dart';
import 'package:hutatsu/core/download/chapter_downloader.dart';
import 'package:hutatsu/core/download/download_prefs.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/page_content.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Every chapter has the same two pages.
class _PagesRepo implements SourceRepository {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  List<({EntityId id, String name})> get pickableSources => loadedSources;

  @override
  Future<List<PageImage>> pages(ChapterUrl chapterUrl, {SourceId? sourceId}) async =>
      [
        const PageImage(url: WebUrl('https://x/p0.jpg')),
        const PageImage(url: WebUrl('https://x/p1.jpg')),
      ];

  @override
  Future<ChapterText> chapterText(ChapterUrl chapterUrl, {SourceId? sourceId}) =>
      Completer<ChapterText>().future;
}

/// Answers every fetch with 4 bytes, optionally after a delay. The delay
/// matters for the progress-write test: the worker's progress write is
/// throttled to one Hive write per 500ms, so without a slow fetch the
/// worker's `_emit` returns before ever touching the store and a throwing
/// store is never exercised.
class _ImgAdapter implements HttpClientAdapter {
  _ImgAdapter({this.delay = Duration.zero});
  final Duration delay;

  @override
  Future<ResponseBody> fetch(RequestOptions o, _, _) async {
    if (delay > Duration.zero) {
      await Future<void>.delayed(delay);
    }
    return ResponseBody.fromBytes(Uint8List.fromList([1, 2, 3, 4]), 200);
  }

  @override
  void close({bool force = false}) {}
}

/// Page 0 lands (4 bytes), page 1 is a permanent 404: the chapter
/// fails with a measured .part partial on disk.
class _SecondPage404Adapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(RequestOptions o, _, _) async {
    if (o.uri.path.endsWith('p1.jpg')) {
      return ResponseBody.fromBytes(const [], 404);
    }
    return ResponseBody.fromBytes(Uint8List.fromList([1, 2, 3, 4]), 200);
  }

  @override
  void close({bool force = false}) {}
}

/// Throws from dirFor exactly once (the first chapter's lookup), then
/// behaves like the real store — a path_provider failure on one chapter.
class _ThrowOnceDirStore extends ChapterDownloadStore {
  var _calls = 0;

  @override
  Future<Directory> dirFor(ChapterDownload d) async {
    if (_calls++ == 0) throw StateError('path_provider failed');
    return super.dirFor(d);
  }
}

/// A Hive write for a progress report (downloading, pages already done)
/// throws; the initial writes (pagesDone 0) and the final done write go
/// through. Models a box that fails mid-download.
class _ProgressThrowingStore extends ChapterDownloadStore {
  @override
  Future<bool> put(ChapterDownload d) {
    if (d.pagesDone > 0 && d.status == ChapterDownloadStatus.downloading) {
      throw StateError('box write failed');
    }
    return super.put(d);
  }
}

/// Page fetches block until [gate] completes, so a test can pause /
/// cancel at an exact point in the unwind.
class _GatedAdapter implements HttpClientAdapter {
  final Completer<void> gate = Completer<void>();

  @override
  Future<ResponseBody> fetch(RequestOptions o, _, _) async {
    await gate.future;
    return ResponseBody.fromBytes(Uint8List.fromList([1, 2, 3, 4]), 200);
  }

  @override
  void close({bool force = false}) {}
}

/// Fires [onGet] once on the next record read. The paused unwind
/// reads the record right before measuring the .part folder, so
/// arming this just before releasing the fetch lands a user cancel
/// inside that async measurement deterministically.
class _GetHookStore extends ChapterDownloadStore {
  void Function()? onGet;

  @override
  ChapterDownload? get(EntityId id) {
    final rec = super.get(id);
    final hook = onGet;
    onGet = null;
    hook?.call();
    return rec;
  }
}

/// Blocks the first dirFor for [gateId] until [release]
/// completes. pauseForProfile removes a queued chapter from
/// live BEFORE resolving/measuring its .part folder, so arming
/// this lands a cancel/cancelAll/re-enqueue deterministically
/// inside that async measurement window.
class _DirForGateStore extends ChapterDownloadStore {
  EntityId? gateId;
  final Completer<void> entered = Completer<void>();
  final Completer<void> release = Completer<void>();
  var _used = false;

  @override
  Future<Directory> dirFor(ChapterDownload d) async {
    if (!_used && d.id == gateId) {
      _used = true;
      entered.complete();
      await release.future;
    }
    return super.dirFor(d);
  }
}

/// Blocks the first parked/failed put for [gateId] until
/// [release] completes, so a test can land a cancel after the
/// pre-put cancelled check but while the put is still in
/// flight. [gateOnError] picks the failure-persist put (error
/// set) instead of a park put (error null).
class _PutGateStore extends ChapterDownloadStore {
  EntityId? gateId;
  var gateOnError = false;
  final Completer<void> entered = Completer<void>();
  final Completer<void> release = Completer<void>();
  var _used = false;

  @override
  Future<bool> put(ChapterDownload d) async {
    final matches = d.id == gateId &&
        d.status == ChapterDownloadStatus.failed &&
        (gateOnError ? d.error != null : d.error == null);
    if (!_used && matches) {
      _used = true;
      entered.complete();
      await release.future;
    }
    return super.put(d);
  }
}

/// Blocks successive dirFor calls for [gateId], one gate per
/// armed slot, so two park owners of the same chapter can be
/// held in their measurement windows at the same time
/// (re-review4 double-owner probes).
class _MultiDirForGateStore extends ChapterDownloadStore {
  EntityId? gateId;
  final List<Completer<void>> entered = [];
  final List<Completer<void>> release = [];
  var _next = 0;

  void arm(int n) {
    for (var i = 0; i < n; i++) {
      entered.add(Completer<void>());
      release.add(Completer<void>());
    }
  }

  @override
  Future<Directory> dirFor(ChapterDownload d) async {
    if (d.id == gateId && _next < entered.length) {
      final i = _next++;
      entered[i].complete();
      await release[i].future;
    }
    return super.dirFor(d);
  }
}

/// Put-gate store whose identity-checked remove first runs a
/// hook — a fresh re-enqueue + park landing in the delete
/// phase, after the stale owner's folder delete and before
/// its row remove body runs (re-review4).
class _RemoveHookPutGateStore extends _PutGateStore {
  Future<void> Function()? onRemoveIfMatches;

  @override
  Future<bool> removeIfMatches(
    EntityId id, {
    required int createdAt,
  }) async {
    final hook = onRemoveIfMatches;
    if (hook != null && id == gateId) {
      onRemoveIfMatches = null;
      await hook();
    }
    return super.removeIfMatches(id, createdAt: createdAt);
  }
}

List<Episode> _chapters(int n) => [
  for (var i = 0; i < n; i++)
    Episode(
      id: EntityId('c$i'),
      title: 'Chapter ${i + 1}',
      url: WebUrl('https://x/c$i'),
      number: (i + 1).toDouble(),
    ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late ChapterDownloader downloader;

  Future<ChapterDownloader> buildDownloader(
    ChapterDownloadStore store, {
    Duration fetchDelay = Duration.zero,
    HttpClientAdapter? adapterOverride,
  }) async {
    final adapter = adapterOverride ?? _ImgAdapter(delay: fetchDelay);
    final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 2)));
    dio.httpClientAdapter = adapter;
    return ChapterDownloader(_PagesRepo(), store, dio: dio);
  }

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('chapter_failure');
    // The downloader resolves its staging folder through path_provider,
    // which has no implementation in a unit test.
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => dir.path,
        );
    Hive.init(dir.path);
    await ChapterDownloadStore.init();
    await DownloadPrefs.init();
    // A plain path (not content://) routes publish() through a bare
    // File.copy instead of the shared-storage platform channel, which
    // isn't mocked here.
    await DownloadPrefs().setLocation(ResourceUri('${dir.path}/drive'), 'Test drive');
    sl.registerSingleton<DownloadPrefs>(DownloadPrefs());
  });

  tearDown(() async {
    await downloader.cancelAll();
    await Future<void>.delayed(Duration.zero);
    sl.unregister<DownloadPrefs>();
    await Hive.deleteBoxFromDisk(ChapterDownloadStore.boxName);
    await Hive.deleteBoxFromDisk(DownloadPrefs.boxName);
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  /// Polls [check] until it is true or [timeout] passes. Returns false on
  /// timeout instead of failing, so the test's own expects name the
  /// failure.
  Future<bool> waitUntil(
    bool Function() check, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final sw = Stopwatch()..start();
    while (sw.elapsed < timeout) {
      if (check()) return true;
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    return check();
  }

  String chapterId(int i) =>
      ChapterDownload.idFor(SourceId('src'), ChapterUrl('https://x/c$i'));

  Future<void> enqueueN(int n) => downloader.enqueueMany(
        chapters: _chapters(n),
        sourceId: SourceId('src'),
        showId: ShowId('show'),
        showTitle: 'Show',
        mode: ContentMode.manga,
      );

  Future<void> waitDownloading(String id) async {
    final ok = await waitUntil(
      () =>
          downloader.progressOf(EntityId(id))?.status ==
          ChapterDownloadStatus.downloading,
    );
    expect(ok, isTrue, reason: 'chapter $id never started downloading');
  }

  Future<Directory> seedPart(
    ChapterDownloadStore store,
    String id,
    List<int> bytes,
  ) async {
    final rec = store.get(EntityId(id))!;
    final part = Directory(
      '${(await store.dirFor(rec)).path}'
      '${ChapterDownloadStore.partSuffix}',
    );
    await part.create(recursive: true);
    await File('${part.path}/001.jpg').writeAsBytes(bytes, flush: true);
    return part;
  }

  test(
    'a dirFor failure marks that chapter failed instead of abandoning '
    'the queue (ronde 21)',
    () async {
      final store = _ThrowOnceDirStore();
      downloader = await buildDownloader(store);
      final id0 = ChapterDownload.idFor(SourceId('src'), ChapterUrl('https://x/c0'));
      final id1 = ChapterDownload.idFor(SourceId('src'), ChapterUrl('https://x/c1'));

      await downloader.enqueueMany(
        chapters: _chapters(2),
        sourceId: SourceId('src'),
        showId: ShowId('show'),
        showTitle: 'Show',
        mode: ContentMode.manga,
      );

      // The second chapter must still download: on the old code dirFor
      // threw out of _download, _pump died, and the rest of the queue sat
      // queued forever with no record of the failure.
      final secondDone = await waitUntil(
        () => store.get(EntityId(id1))?.status == ChapterDownloadStatus.done,
      );
      expect(secondDone, isTrue, reason: 'the queued chapter never ran');
      expect(store.get(EntityId(id0))?.status, ChapterDownloadStatus.failed);
      expect(store.get(EntityId(id1))?.status, ChapterDownloadStatus.done);
    },
  );

  test(
    'a failing progress write does not fail a chapter whose pages are '
    'fine (ronde 21)',
    () async {
      final store = _ProgressThrowingStore();
      downloader = await buildDownloader(
        store,
        fetchDelay: const Duration(milliseconds: 600),
      );
      final id = ChapterDownload.idFor(SourceId('src'), ChapterUrl('https://x/c0'));

      await downloader.enqueue(
        chapter: _chapters(1).first,
        sourceId: SourceId('src'),
        showId: ShowId('show'),
        showTitle: 'Show',
        mode: ContentMode.manga,
      );

      await waitUntil(() => !downloader.isBusy(EntityId(id)));
      final rec = store.get(EntityId(id))!;
      if (rec.status == ChapterDownloadStatus.failed) {
        // Prove the failure was spurious: the pages actually landed in
        // the staging folder before the chapter was marked failed.
        final part = Directory(
          '${(await store.dirFor(rec)).path}'
          '${ChapterDownloadStore.partSuffix}',
        );
        expect(
          await File('${part.path}/001.jpg').exists(),
          isTrue,
          reason: 'the page downloaded fine — only its progress write '
              'failed',
        );
      }
      expect(rec.status, ChapterDownloadStatus.done);
    },
  );

  test(
    'a failed chapter persists its measured .part partial bytes',
    () async {
      // Reviewer probe: page 0 lands in .part, page 1 404s. The
      // failed record must carry the measured partial (4 bytes),
      // not the pre-download snapshot's 0 — 0 reads as
      // unknown-size to the smart budget gate and locks it.
      final store = ChapterDownloadStore();
      downloader = await buildDownloader(
        store,
        adapterOverride: _SecondPage404Adapter(),
      );
      final id = ChapterDownload.idFor(
        SourceId('src'),
        ChapterUrl('https://x/c0'),
      );
      await downloader.enqueue(
        chapter: _chapters(1).first,
        sourceId: SourceId('src'),
        showId: ShowId('show'),
        showTitle: 'Show',
        mode: ContentMode.manga,
      );
      // Queued/downloading records read back as failed+no-error
      // (mid-flight remap), so wait for the real failure message.
      final failed = await waitUntil(
        () => store.get(EntityId(id))?.error != null,
      );
      expect(failed, isTrue, reason: 'chapter never failed');
      final rec = store.get(EntityId(id))!;
      expect(rec.bytes, 4);
    },
  );

  test(
    'queued chapter paused for profile persists measured old .part bytes',
    () async {
      // Reviewer probe: chapter 1 is still queued behind a gated
      // chapter 0, but an old .part from a previous attempt holds
      // 7 bytes. pauseForProfile parks it as failed; the record
      // must carry those 7 measured bytes, not the queued
      // snapshot's 0 (0 reads as unknown-size to the budget gate).
      final store = ChapterDownloadStore();
      final adapter = _GatedAdapter();
      downloader = await buildDownloader(store, adapterOverride: adapter);
      final id0 =
          ChapterDownload.idFor(SourceId('src'), ChapterUrl('https://x/c0'));
      final id1 =
          ChapterDownload.idFor(SourceId('src'), ChapterUrl('https://x/c1'));
      await downloader.enqueueMany(
        chapters: _chapters(2),
        sourceId: SourceId('src'),
        showId: ShowId('show'),
        showTitle: 'Show',
        mode: ContentMode.manga,
      );
      final rec1 = store.get(EntityId(id1))!;
      final part1 = Directory(
        '${(await store.dirFor(rec1)).path}'
        '${ChapterDownloadStore.partSuffix}',
      );
      await part1.create(recursive: true);
      await File('${part1.path}/001.jpg')
          .writeAsBytes([1, 2, 3, 4, 5, 6, 7], flush: true);

      await downloader.pauseForProfile(ProfileId('default'));

      final parked = store.get(EntityId(id1))!;
      expect(parked.status, ChapterDownloadStatus.failed);
      expect(parked.error, isNull);
      expect(parked.bytes, 7);
      // Let the gated running chapter unwind as paused too.
      adapter.gate.complete();
      await waitUntil(() => !downloader.isBusy(EntityId(id0)));
    },
  );

  test(
    'cancel during paused .part measurement discards record and part',
    () async {
      // Reviewer probe: the running chapter is paused (BG window
      // closed) and, while its .part folder is being measured in
      // the unwind, the user cancels it. The cancel must win: no
      // failed record is persisted for a later retry/resume, and
      // the part folder is thrown away.
      final store = _GetHookStore();
      final adapter = _GatedAdapter();
      downloader = await buildDownloader(store, adapterOverride: adapter);
      final id =
          ChapterDownload.idFor(SourceId('src'), ChapterUrl('https://x/c0'));
      await downloader.enqueue(
        chapter: _chapters(1).first,
        sourceId: SourceId('src'),
        showId: ShowId('show'),
        showTitle: 'Show',
        mode: ContentMode.manga,
      );
      await waitUntil(
        () =>
            downloader.progressOf(EntityId(id))?.status ==
            ChapterDownloadStatus.downloading,
      );
      final rec = store.get(EntityId(id))!;
      final part = Directory(
        '${(await store.dirFor(rec)).path}'
        '${ChapterDownloadStore.partSuffix}',
      );
      await downloader.pauseForProfile(ProfileId('default'));
      // Arm the cancel to land inside the paused unwind's async
      // .part measurement (the record read right before it).
      store.onGet = () {
        scheduleMicrotask(() => downloader.cancel(EntityId(id)));
      };
      adapter.gate.complete();
      // Do NOT read the store yet: that read would fire the hook
      // before the unwind reaches the paused branch, and the
      // cancel would take the ordinary cancelled path instead of
      // landing inside the measurement. Live-removal happens
      // synchronously right before the hooked read in the unwind.
      await waitUntil(() => !downloader.isBusy(EntityId(id)));
      final gone = await waitUntil(
        () => store.get(EntityId(id)) == null,
        timeout: const Duration(seconds: 3),
      );
      expect(gone, isTrue,
          reason: 'cancel during measurement was ignored and a '
              'failed record was persisted');
      expect(await part.exists(), isFalse);
    },
  );
  test(
    'cancelAll during queued pause measurement discards record '
    'and part (re-review3)',
    () async {
      // The queued chapter is already out of live while
      // pauseForProfile measures its old .part; cancelAll used
      // to mark only live keys, so it was dropped and the
      // chapter parked as failed anyway.
      final store = _DirForGateStore();
      final adapter = _GatedAdapter();
      downloader = await buildDownloader(store, adapterOverride: adapter);
      final id0 = chapterId(0);
      final id1 = chapterId(1);
      await enqueueN(2);
      await waitDownloading(id0);
      final part1 = await seedPart(store, id1, [1, 2, 3, 4, 5, 6, 7]);

      store.gateId = EntityId(id1);
      final pauseFuture = downloader.pauseForProfile(ProfileId('default'));
      await store.entered.future.timeout(const Duration(seconds: 10));
      await downloader.cancelAll();
      store.release.complete();
      await pauseFuture;

      expect(store.get(EntityId(id1)), isNull,
          reason: 'cancelAll during measurement was ignored and a '
              'failed record was parked');
      expect(await part1.exists(), isFalse);
      adapter.gate.complete();
      final gone0 = await waitUntil(
        () => store.get(EntityId(id0)) == null,
        timeout: const Duration(seconds: 3),
      );
      expect(gone0, isTrue, reason: 'running chapter not discarded');
    },
  );

  test(
    'cancelAll during paused unwind measurement discards record '
    'and part (re-review3)',
    () async {
      // Same window on the running chapter: the paused unwind
      // takes it out of live before measuring, so cancelAll
      // used to miss it entirely.
      final store = _GetHookStore();
      final adapter = _GatedAdapter();
      downloader = await buildDownloader(store, adapterOverride: adapter);
      final id = chapterId(0);
      await enqueueN(1);
      await waitDownloading(id);
      final rec = store.get(EntityId(id))!;
      final part = Directory(
        '${(await store.dirFor(rec)).path}'
        '${ChapterDownloadStore.partSuffix}',
      );
      await downloader.pauseForProfile(ProfileId('default'));
      store.onGet = () {
        scheduleMicrotask(() => downloader.cancelAll());
      };
      adapter.gate.complete();
      await waitUntil(() => !downloader.isBusy(EntityId(id)));
      final gone = await waitUntil(
        () => store.get(EntityId(id)) == null,
        timeout: const Duration(seconds: 3),
      );
      expect(gone, isTrue,
          reason: 'cancelAll during measurement was ignored and a '
              'failed record was parked');
      expect(await part.exists(), isFalse);
    },
  );

  test(
    'cancel during queued park put does not resurrect the record '
    '(re-review3)',
    () async {
      // The cancelled check already passed; the cancel lands
      // while the park put is in flight and sees no live queued
      // record to remove, so the put used to resurrect it.
      final store = _PutGateStore();
      final adapter = _GatedAdapter();
      downloader = await buildDownloader(store, adapterOverride: adapter);
      final id0 = chapterId(0);
      final id1 = chapterId(1);
      await enqueueN(2);
      await waitDownloading(id0);
      final part1 = await seedPart(store, id1, [1, 2, 3, 4, 5, 6, 7]);

      store.gateId = EntityId(id1);
      final pauseFuture = downloader.pauseForProfile(ProfileId('default'));
      await store.entered.future.timeout(const Duration(seconds: 10));
      await downloader.cancel(EntityId(id1));
      store.release.complete();
      await pauseFuture;

      expect(store.get(EntityId(id1)), isNull,
          reason: 'cancel during the park put was ignored and the '
              'failed record was resurrected');
      expect(await part1.exists(), isFalse);
      adapter.gate.complete();
      await waitUntil(() => !downloader.isBusy(EntityId(id0)));
    },
  );

  test(
    'cancel during paused park put does not resurrect the record '
    '(re-review3)',
    () async {
      final store = _PutGateStore();
      final adapter = _GatedAdapter();
      downloader = await buildDownloader(store, adapterOverride: adapter);
      final id = chapterId(0);
      await enqueueN(1);
      await waitDownloading(id);
      final rec = store.get(EntityId(id))!;
      final part = Directory(
        '${(await store.dirFor(rec)).path}'
        '${ChapterDownloadStore.partSuffix}',
      );
      await downloader.pauseForProfile(ProfileId('default'));
      store.gateId = EntityId(id);
      adapter.gate.complete();
      await store.entered.future.timeout(const Duration(seconds: 10));
      await downloader.cancel(EntityId(id));
      store.release.complete();

      final gone = await waitUntil(
        () => store.get(EntityId(id)) == null,
        timeout: const Duration(seconds: 3),
      );
      expect(gone, isTrue,
          reason: 'cancel during the park put was ignored and the '
              'failed record was resurrected');
      expect(await part.exists(), isFalse);
    },
  );

  test(
    'cancelAll during failure persist put discards record and '
    'part (re-review3)',
    () async {
      // The catch path removes the chapter from live before
      // persisting the failed record; cancelAll in that window
      // used to miss it and the failed record survived.
      final store = _PutGateStore()..gateOnError = true;
      downloader = await buildDownloader(
        store,
        adapterOverride: _SecondPage404Adapter(),
      );
      final id = chapterId(0);
      store.gateId = EntityId(id);
      await enqueueN(1);
      await store.entered.future.timeout(const Duration(seconds: 10));
      final rec = store.get(EntityId(id))!;
      final part = Directory(
        '${(await store.dirFor(rec)).path}'
        '${ChapterDownloadStore.partSuffix}',
      );
      await downloader.cancelAll();
      store.release.complete();

      final gone = await waitUntil(
        () => store.get(EntityId(id)) == null,
        timeout: const Duration(seconds: 3),
      );
      expect(gone, isTrue,
          reason: 'cancelAll during the failure put was ignored '
              'and the failed record survived');
      expect(await part.exists(), isFalse);
    },
  );

  test(
    'stale pause snapshot does not kill a fresh re-enqueue of '
    'the next entry (re-review3)',
    () async {
      // pauseForProfile snapshots [running, A, B] and blocks
      // measuring A. Meanwhile B is cancelled and freshly
      // re-enqueued. The stale B snapshot entry used to remove
      // the fresh live record and park the old one over it.
      final store = _DirForGateStore();
      final adapter = _GatedAdapter();
      downloader = await buildDownloader(store, adapterOverride: adapter);
      final id0 = chapterId(0);
      final id1 = chapterId(1);
      final id2 = chapterId(2);
      await enqueueN(3);
      await waitDownloading(id0);

      store.gateId = EntityId(id1);
      final pauseFuture = downloader.pauseForProfile(ProfileId('default'));
      await store.entered.future.timeout(const Duration(seconds: 10));
      await downloader.cancel(EntityId(id2));
      await downloader.enqueue(
        chapter: _chapters(3)[2],
        sourceId: SourceId('src'),
        showId: ShowId('show'),
        showTitle: 'Show',
        mode: ContentMode.manga,
      );
      final freshCreatedAt =
          downloader.progressOf(EntityId(id2))!.createdAt;
      store.release.complete();
      await pauseFuture;

      // A parked as interrupted; fresh B still queued live.
      expect(store.get(EntityId(id1))?.error, isNull);
      expect(
        downloader.progressOf(EntityId(id2))?.status,
        ChapterDownloadStatus.queued,
        reason: 'stale snapshot removed the fresh re-enqueue',
      );
      expect(store.get(EntityId(id2))?.createdAt, freshCreatedAt);

      // And the fresh queue slot really runs to done once the
      // paused running chapter unwinds.
      adapter.gate.complete();
      final done = await waitUntil(
        () => store.get(EntityId(id2))?.status == ChapterDownloadStatus.done,
      );
      expect(done, isTrue, reason: 'fresh re-enqueue never downloaded');
    },
  );

  test(
    'cancelAll with two park owners measuring discards both '
    '(re-review4)',
    () async {
      // Owner A (queued pause) is held measuring; the chapter
      // is re-enqueued and owner B (second queued pause) is
      // held measuring too. cancelAll must discard BOTH: the
      // id-keyed cancelled flag used to be consumed by A, and
      // B then resurrected a failed record.
      final store = _MultiDirForGateStore();
      final adapter = _GatedAdapter();
      downloader = await buildDownloader(store, adapterOverride: adapter);
      final id0 = chapterId(0);
      final id1 = chapterId(1);
      await enqueueN(2);
      await waitDownloading(id0);
      final part1 = await seedPart(store, id1, [1, 2, 3, 4, 5, 6, 7]);

      store.gateId = EntityId(id1);
      store.arm(2);
      final pauseFuture1 =
          downloader.pauseForProfile(ProfileId('default'));
      await store.entered[0].future.timeout(const Duration(seconds: 10));
      await downloader.enqueue(
        chapter: _chapters(2)[1],
        sourceId: SourceId('src'),
        showId: ShowId('show'),
        showTitle: 'Show',
        mode: ContentMode.manga,
      );
      final pauseFuture2 =
          downloader.pauseForProfile(ProfileId('default'));
      await store.entered[1].future.timeout(const Duration(seconds: 10));

      await downloader.cancelAll();
      store.release[0].complete();
      await pauseFuture1;
      store.release[1].complete();
      await pauseFuture2;

      expect(store.get(EntityId(id1)), isNull,
          reason: 'second park owner resurrected a failed record '
              'after cancelAll');
      expect(await part1.exists(), isFalse);
      adapter.gate.complete();
      final gone0 = await waitUntil(
        () => store.get(EntityId(id0)) == null,
        timeout: const Duration(seconds: 3),
      );
      expect(gone0, isTrue, reason: 'running chapter not discarded');
    },
  );

  test(
    'stale park owner does not overwrite fresh parked record '
    '(re-review4)',
    () async {
      // Owner A is held measuring the old attempt; a fresh
      // re-enqueue parks completely under owner B and leaves
      // live. Releasing A must not park the stale record over
      // the fresh one — checking only live missed this because
      // B had already left live.
      final store = _MultiDirForGateStore();
      final adapter = _GatedAdapter();
      downloader = await buildDownloader(store, adapterOverride: adapter);
      final id0 = chapterId(0);
      final id1 = chapterId(1);
      await enqueueN(2);
      await waitDownloading(id0);
      await seedPart(store, id1, [1, 2, 3, 4, 5, 6, 7]);

      store.gateId = EntityId(id1);
      store.arm(2);
      final pauseFuture1 =
          downloader.pauseForProfile(ProfileId('default'));
      await store.entered[0].future.timeout(const Duration(seconds: 10));
      // Distinct createdAt for the fresh attempt.
      await Future<void>.delayed(const Duration(milliseconds: 5));
      await downloader.enqueue(
        chapter: _chapters(2)[1],
        sourceId: SourceId('src'),
        showId: ShowId('show'),
        showTitle: 'Show',
        mode: ContentMode.manga,
      );
      final freshCreatedAt =
          downloader.progressOf(EntityId(id1))!.createdAt;
      final pauseFuture2 =
          downloader.pauseForProfile(ProfileId('default'));
      await store.entered[1].future.timeout(const Duration(seconds: 10));
      store.release[1].complete();
      await pauseFuture2;
      expect(store.get(EntityId(id1))?.createdAt, freshCreatedAt);
      expect(store.get(EntityId(id1))?.status,
          ChapterDownloadStatus.failed);

      store.release[0].complete();
      await pauseFuture1;

      expect(store.get(EntityId(id1))?.createdAt, freshCreatedAt,
          reason: 'stale park owner overwrote the fresh parked '
              'record');
      expect(store.get(EntityId(id1))?.status,
          ChapterDownloadStatus.failed);
      adapter.gate.complete();
      await waitUntil(() => !downloader.isBusy(EntityId(id0)));
    },
  );

  test(
    'delete phase does not remove fresh re-enqueued row '
    '(re-review4)',
    () async {
      // Cancel lands during the park put; the owner deletes
      // the .part folder, and during that delete phase the
      // chapter is freshly re-enqueued and parks again. The
      // stale owner's row remove must not delete the fresh
      // row.
      final store = _RemoveHookPutGateStore();
      final adapter = _GatedAdapter();
      downloader = await buildDownloader(store, adapterOverride: adapter);
      final id0 = chapterId(0);
      final id1 = chapterId(1);
      await enqueueN(2);
      await waitDownloading(id0);
      await seedPart(store, id1, [1, 2, 3, 4, 5, 6, 7]);

      int? freshCreatedAt;
      store.onRemoveIfMatches = () async {
        await Future<void>.delayed(const Duration(milliseconds: 5));
        await downloader.enqueue(
          chapter: _chapters(2)[1],
          sourceId: SourceId('src'),
          showId: ShowId('show'),
          showTitle: 'Show',
          mode: ContentMode.manga,
        );
        freshCreatedAt =
            downloader.progressOf(EntityId(id1))!.createdAt;
        await downloader.pauseForProfile(ProfileId('default'));
      };
      store.gateId = EntityId(id1);
      final pauseFuture = downloader.pauseForProfile(ProfileId('default'));
      await store.entered.future.timeout(const Duration(seconds: 10));
      await downloader.cancel(EntityId(id1));
      store.release.complete();
      await pauseFuture;

      expect(freshCreatedAt, isNotNull,
          reason: 'fresh re-enqueue hook never ran');
      expect(store.get(EntityId(id1))?.createdAt, freshCreatedAt,
          reason: 'delete phase removed the fresh re-enqueued row');
      expect(store.get(EntityId(id1))?.status,
          ChapterDownloadStatus.failed);
      adapter.gate.complete();
      await waitUntil(() => !downloader.isBusy(EntityId(id0)));
    },
  );
}
