// jarum155: ChapterDownloadStore atas box chapter_downloads
// yang terbuka tipe asing/tertutup tidak boleh throw
// HiveError mentah. Doc: _openBoxOrNull quiet no-op bukan
// HiveError, put/remove false jujur bila box tertutup.
// Tulis ke box asing/tertutup zero-write, box asing utuh.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';

import 'package:hutatsu/core/download/chapter_download.dart';
import 'package:hutatsu/core/download/chapter_download_store.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum155');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  ChapterDownload rec() => ChapterDownload(
    id: EntityId('src|https://x.test/c1'),
    sourceId: SourceId('src'),
    showId: ShowId('show'),
    showTitle: 'Show',
    chapterId: ChapterId('c1'),
    chapterUrl: ChapterUrl('https://x.test/c1'),
    chapterTitle: 'Chapter 1',
    mode: ContentMode.manga,
    status: ChapterDownloadStatus.done,
    createdAt: 7,
  );

  group('jarum155 chapter downloads box tipe asing fail-closed', () {
    test('Box<String> asing: default kosong, tulis zero-write utuh',
        () async {
      final foreign =
          await Hive.openBox<String>(ChapterDownloadStore.boxName);
      await foreign.put('foreign', 'keep');
      final s = ChapterDownloadStore()..invalidateCache();
      expect(s.all(), isEmpty);
      expect(s.countDone(ContentMode.manga), 0);
      expect(s.get(rec().id), isNull);
      expect(await s.put(rec()), isFalse);
      expect(await s.putAll([rec()]), isFalse);
      expect(await s.remove(rec().id), isFalse);
      expect(foreign.get('foreign'), 'keep');
      expect(foreign.length, 1);
    });

    test('tertutup: default kosong, tulis false jujur', () async {
      final s = ChapterDownloadStore()..invalidateCache();
      expect(s.all(), isEmpty);
      expect(s.get(rec().id), isNull);
      expect(await s.put(rec()), isFalse);
      expect(await s.remove(rec().id), isFalse);
    });

    test('Box<dynamic> sah: terbaca-tertulis-terhapus, junk disaring',
        () async {
      final box = await Hive.openBox<dynamic>(ChapterDownloadStore.boxName);
      await box.put('junk', 'bukan-map');
      final s = ChapterDownloadStore()..invalidateCache();
      expect(await s.put(rec()), isTrue);
      expect(s.get(rec().id)?.chapterTitle, 'Chapter 1');
      expect(s.all(), hasLength(1));
      expect(s.countDone(ContentMode.manga), 1);
      expect(await s.remove(rec().id), isTrue);
      expect(s.get(rec().id), isNull);
      expect(box.get('junk'), 'bukan-map');
    });

    test('Box<Object?> sah: terbaca-tertulis-terhapus', () async {
      await Hive.openBox<Object?>(ChapterDownloadStore.boxName);
      final s = ChapterDownloadStore()..invalidateCache();
      expect(await s.put(rec()), isTrue);
      expect(s.all(), hasLength(1));
      expect(await s.remove(rec().id), isTrue);
      expect(s.all(), isEmpty);
    });

    test('Box<Map> sah (init): terbaca-tertulis-terhapus', () async {
      await Hive.openBox<Map>(ChapterDownloadStore.boxName);
      final s = ChapterDownloadStore()..invalidateCache();
      expect(await s.putAll([rec()]), isTrue);
      expect(s.countDone(ContentMode.manga), 1);
      expect(s.isDownloaded(rec().sourceId, rec().chapterUrl), isTrue);
      expect(await s.remove(rec().id), isTrue);
      expect(s.all(), isEmpty);
    });
  });
}
