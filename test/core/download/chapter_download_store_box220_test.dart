import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/download/chapter_download.dart';
import 'package:hutatsu/core/download/chapter_download_store.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

ChapterDownload _rec(String id) => ChapterDownload(
      id: EntityId(id),
      sourceId: const SourceId('s'),
      showId: const ShowId('sh'),
      showTitle: 'T',
      chapterId: const ChapterId('c'),
      chapterUrl: const ChapterUrl('u'),
      chapterTitle: 'C1',
      mode: ContentMode.manga,
      status: ChapterDownloadStatus.done,
      createdAt: 7,
    );

void main() {
  late Directory dir;
  late ChapterDownloadStore store;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('chapter_box220');
    Hive.init(dir.path);
    store = ChapterDownloadStore()..invalidateCache();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('tertutup inert tanpa reopen', () async {
    expect(store.all(), isEmpty);
    expect(store.get(const EntityId('a')), isNull);
    expect(store.countDone(ContentMode.manga), 0);
    expect(await store.put(_rec('a')), isFalse);
    expect(Hive.isBoxOpen(ChapterDownloadStore.boxName), isFalse);
  });

  for (final kind in ['dynamic', 'Object?', 'Object']) {
    test('box $kind sah terbaca-tertulis', () async {
      if (kind == 'dynamic') {
        await Hive.openBox<dynamic>(ChapterDownloadStore.boxName);
      } else if (kind == 'Object?') {
        await Hive.openBox<Object?>(ChapterDownloadStore.boxName);
      } else {
        await Hive.openBox<Object>(ChapterDownloadStore.boxName);
      }
      expect(await store.put(_rec('a')), isTrue);
      store.invalidateCache();
      expect(store.all().map((d) => d.id), [const EntityId('a')]);
      expect(store.get(const EntityId('a'))?.chapterTitle, 'C1');
      expect(store.countDone(ContentMode.manga), 1);
      expect(await store.remove(const EntityId('a')), isTrue);
      expect(store.all(), isEmpty);
    });
  }

  test('box asing String inert zero-write utuh tanpa reopen', () async {
    final box = await Hive.openBox<String>(ChapterDownloadStore.boxName);
    await box.put('sentinel', 'keep');
    expect(store.all(), isEmpty);
    expect(store.get(const EntityId('a')), isNull);
    expect(store.countDone(ContentMode.manga), 0);
    expect(await store.put(_rec('a')), isFalse);
    expect(await store.putAll([_rec('b')]), isFalse);
    expect(await store.remove(const EntityId('a')), isFalse);
    expect(box.get('sentinel'), 'keep');
    expect(box.length, 1);
    expect(Hive.isBoxOpen(ChapterDownloadStore.boxName), isTrue);
  });

  test('mistyped non-Map di box dynamic disaring, sah tetap', () async {
    final box = await Hive.openBox<dynamic>(ChapterDownloadStore.boxName);
    await box.put('junk', 'bukan-map');
    await box.put('a', _rec('a').toJson());
    store.invalidateCache();
    expect(store.all().map((d) => d.id), [const EntityId('a')]);
    expect(store.countDone(ContentMode.manga), 1);
    expect(store.get(const EntityId('junk')), isNull);
  });

  test('Map sah persisten sesudah reopen', () async {
    await ChapterDownloadStore.init();
    expect(await store.put(_rec('a')), isTrue);
    await Hive.close();
    await ChapterDownloadStore.init();
    store.invalidateCache();
    expect(store.get(const EntityId('a'))?.status,
        ChapterDownloadStatus.done);
  });
}
