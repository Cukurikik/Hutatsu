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
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/page_content.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// P0 RB3 isi ulang 4: close the unproven item from isi ulang 3 —
/// downloading a MangaKatana chapter for offline reading. The live
/// provider was re-run on plantain 2026-12-21 (search "after god" 43
/// items, detail 108 chapters, chapter pages on i1.mangakatana.com
/// token URLs, first page HTTP 200 JPEG 215563 bytes with the
/// provider headers). Here the page URLs/headers keep that exact
/// shape and the bytes come from a fake adapter that records the
/// headers it receives, so the test proves the downloader forwards
/// the provider Referer/User-Agent instead of a bare GET.
class _KatanaPagesRepo implements SourceRepository {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  Future<List<PageImage>> pages(ChapterUrl chapterUrl,
          {SourceId? sourceId}) async =>
      [
        for (var i = 0; i < 3; i++)
          PageImage(
            url: WebUrl(
                'https://i1.mangakatana.com/token/testtoken/$i.jpg'),
            headers: const {
              'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) '
                  'AppleWebKit/537.36 (KHTML, like Gecko) '
                  'Chrome/120.0 Safari/537.36',
              'Referer': 'https://mangakatana.com/manga/after-god.26650/c1',
            },
          ),
      ];
}

class _RecordingAdapter implements HttpClientAdapter {
  final requested = <String>[];
  final seenHeaders = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, _, _) async {
    requested.add(o.uri.toString());
    seenHeaders.add(Map<String, dynamic>.from(o.headers));
    // JPEG magic + filler, shaped like the live page bytes.
    return ResponseBody.fromBytes(
        Uint8List.fromList([0xFF, 0xD8, 0xFF, ...List<int>.filled(61, 7)]),
        200);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late ChapterDownloadStore store;
  late _RecordingAdapter adapter;
  late ChapterDownloader downloader;

  const showId = 'after-god.26650';
  const chapterId = 'after-god.26650/c1';

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('katana_dl_flow');
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
    Hive.init(dir.path);
    await ChapterDownloadStore.init();
    await DownloadPrefs.init();
    await DownloadPrefs()
        .setLocation(ResourceUri('${dir.path}/drive'), 'Test drive');
    if (!sl.isRegistered<DownloadPrefs>()) {
      sl.registerSingleton<DownloadPrefs>(DownloadPrefs());
    }
    await MyListStore.init();
    store = ChapterDownloadStore();
    adapter = _RecordingAdapter();
    final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 2)));
    dio.httpClientAdapter = adapter;
    downloader = ChapterDownloader(_KatanaPagesRepo(), store, dio: dio);
  });

  tearDown(() async {
    if (sl.isRegistered<DownloadPrefs>()) {
      sl.unregister<DownloadPrefs>();
    }
    await Hive.deleteFromDisk();
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('MangaKatana chapter download forwards headers, offline, delete',
      () async {
    final chapter = Episode(
      id: EntityId(chapterId),
      title: 'Chapter 1',
      number: 1,
      url: WebUrl(chapterId),
    );
    await downloader.enqueue(
      chapter: chapter,
      sourceId: SourceId('mangakatana'),
      showId: ShowId(showId),
      showTitle: 'After God',
      mode: ContentMode.manga,
    );
    final id = EntityId(
        ChapterDownload.idFor(SourceId('mangakatana'), ChapterUrl(chapterId)));
    for (var i = 0; i < 600 && downloader.isBusy(id); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(downloader.isBusy(id), isFalse);
    expect(adapter.requested, hasLength(3));
    // The provider headers must reach the wire, not a bare GET.
    for (final h in adapter.seenHeaders) {
      expect(h['Referer'],
          'https://mangakatana.com/manga/after-god.26650/c1');
      expect(h['User-Agent'], contains('Chrome/120.0'));
    }
    expect(store.isDownloaded(SourceId('mangakatana'), ChapterUrl(chapterId)),
        isTrue);

    final rec = store.get(id)!;
    expect(rec.status, ChapterDownloadStatus.done);
    expect(rec.mode, ContentMode.manga);
    expect(rec.pageCount, 3);
    expect(rec.pagesDone, 3);
    expect(rec.bytes, greaterThan(0));

    final offlinePaths = <String>[
      if (rec.archivePath != null) rec.archivePath!,
      ...rec.pagePaths,
    ];
    expect(offlinePaths, isNotEmpty);
    for (final path in offlinePaths) {
      final file = File(path);
      expect(await file.exists(), isTrue, reason: path);
      expect(await file.length(), greaterThan(0), reason: path);
    }
    expect(store.all().map((d) => d.showTitle), contains('After God'));

    await store.remove(id);
    expect(store.get(id), isNull);
    expect(store.isDownloaded(SourceId('mangakatana'), ChapterUrl(chapterId)),
        isFalse);
    for (final path in offlinePaths) {
      expect(await File(path).exists(), isFalse, reason: path);
    }
  });

  test('guest bookmark of MangaKatana title shows in Library', () async {
    final item = MediaItem.fromJson({
      'id': showId,
      'title': 'After God',
      'cover': 'https://mangakatana.com/imgs/cover/09c/22/a71bc.jpg',
      'url': showId,
      'type': 'manga',
      'sourceId': 'mangakatana',
    });
    final guest = MyListStore(SupabaseService(), () => null);
    await guest.add(item);
    expect(guest.contains(item), isTrue);
    expect(guest.all().single.type, ProviderType.manga);
    expect(guest.all().single.sourceId, 'mangakatana');
  });
}
