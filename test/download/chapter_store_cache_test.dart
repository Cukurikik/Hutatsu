import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/chapter_download.dart';
import 'package:hutatsu/core/download/chapter_download_store.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  late ChapterDownloadStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('chapter_store_perf');
    Hive.init(dir.path);
    await ChapterDownloadStore.init();
    store = ChapterDownloadStore();
    await store.putAll([
      for (var i = 0; i < 4000; i++)
        ChapterDownload(
          id: EntityId(ChapterDownload.idFor(SourceId('src'), ChapterUrl('https://x/c$i'))),
          sourceId: SourceId('src'),
          showId: ShowId('show'),
          showTitle: 'Show',
          chapterId: ChapterId('c$i'),
          chapterUrl: ChapterUrl('https://x/c$i'),
          chapterTitle: 'Chapter $i',
          mode: i.isEven ? ContentMode.manga : ContentMode.novel,
          status: ChapterDownloadStatus.done,
          createdAt: i,
        ),
    ]);
  });

  tearDown(() async {
    await Hive.deleteBoxFromDisk(ChapterDownloadStore.boxName);
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('closed box: reads fall back, writes are quiet no-ops', () async {
    // A download unwinding after cancel/shutdown races the box
    // closing under it; that must not throw HiveError into an
    // already-finished operation.
    await Hive.box<Map>(ChapterDownloadStore.boxName).close();
    expect(store.get(const EntityId('src|https://x/c0')), isNull);
    store.invalidateCache();
    expect(store.all(), isEmpty);
    expect(store.countDone(ContentMode.manga), 0);
    await store.put(
      ChapterDownload(
        id: const EntityId('src|https://x/c0'),
        sourceId: const SourceId('src'),
        showId: const ShowId('show'),
        showTitle: 'Show',
        chapterId: const ChapterId('c0'),
        chapterUrl: const ChapterUrl('https://x/c0'),
        chapterTitle: 'Chapter 0',
        mode: ContentMode.manga,
        status: ChapterDownloadStatus.done,
      ),
    );
    await store.remove(const EntityId('src|https://x/c0'));
  });

  test('repeat all() calls are served from cache', () {
    final first = Stopwatch()..start();
    store.all();
    first.stop();
    final second = Stopwatch()..start();
    for (var i = 0; i < 50; i++) {
      store.all();
    }
    second.stop();
    // 50 cached reads must cost less than one cold parse.
    expect(second.elapsedMicroseconds, lessThan(first.elapsedMicroseconds));
  });

  test('countDone is cheaper than parsing everything', () {
    store.invalidateCache();
    final parse = Stopwatch()..start();
    store.all().where((c) => c.mode == ContentMode.manga).length;
    parse.stop();
    store.invalidateCache();
    final count = Stopwatch()..start();
    store.countDone(ContentMode.manga);
    count.stop();
    expect(store.countDone(ContentMode.manga), 2000);
    expect(count.elapsedMicroseconds, lessThan(parse.elapsedMicroseconds));
  });

  test('a write drops the cache', () async {
    final before = store.all().length;
    await store.put(
      ChapterDownload(
        id: EntityId('src|https://x/new'),
        sourceId: SourceId('src'),
        showId: ShowId('show'),
        showTitle: 'Show',
        chapterId: ChapterId('new'),
        chapterUrl: ChapterUrl('https://x/new'),
        chapterTitle: 'New',
        mode: ContentMode.manga,
        status: ChapterDownloadStatus.done,
      ),
    );
    expect(store.all().length, before + 1);
  });
}
