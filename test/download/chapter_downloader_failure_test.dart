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
}
