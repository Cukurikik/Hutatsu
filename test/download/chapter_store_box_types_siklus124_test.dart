import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/chapter_download.dart';
import 'package:hutatsu/core/download/chapter_download_store.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus124: box chapter_downloads terbuka tipe lain
// jalur lain tidak boleh abort store HiveError.
ChapterDownload _d(String id) => ChapterDownload(
      id: EntityId(id),
      sourceId: const SourceId('src'),
      showId: const ShowId('show'),
      showTitle: 'Show',
      chapterId: const ChapterId('c0'),
      chapterUrl: const ChapterUrl('https://x/c0'),
      chapterTitle: 'Chapter 0',
      mode: ContentMode.manga,
      status: ChapterDownloadStatus.done,
      createdAt: 1,
    );

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('chapter_box124');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('siklus124 box String asing fail-closed utuh', () async {
    final foreign =
        await Hive.openBox<String>(ChapterDownloadStore.boxName);
    await foreign.put('k', 'v');
    final store = ChapterDownloadStore()..invalidateCache();
    expect(store.all(), isEmpty);
    expect(store.countDone(ContentMode.manga), 0);
    expect(store.get(const EntityId('src|https://x/c0')), isNull);
    expect(await store.put(_d('src|https://x/c0')), isFalse);
    expect(await store.putAll([_d('src|https://x/c0')]), isFalse);
    expect(await store.remove(const EntityId('k')), isFalse);
    expect(foreign.get('k'), 'v');
  });

  test('siklus124 box dynamic terbaca+tertulis', () async {
    final dyn = await Hive.openBox<dynamic>(ChapterDownloadStore.boxName);
    await dyn.put('junk', 'bukan-map');
    final store = ChapterDownloadStore()..invalidateCache();
    expect(await store.put(_d('src|https://x/c0')), isTrue);
    store.invalidateCache();
    expect(store.all(), hasLength(1));
    expect(store.countDone(ContentMode.manga), 1);
    expect(store.get(const EntityId('src|https://x/c0')), isNotNull);
    expect(await store.remove(const EntityId('src|https://x/c0')), isTrue);
    expect(dyn.get('junk'), 'bukan-map');
  });
}
