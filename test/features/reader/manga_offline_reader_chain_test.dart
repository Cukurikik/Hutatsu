@Tags(['golden'])
library;

// P0 RB3 isi ulang 6 (plantain): the full manga chain that was
// still unproven after isi ulang 4/5 — download a chapter from
// EACH bundled manga source, open it in the reader OFFLINE
// (the repository must serve local pages; no JS provider is
// loaded in this test, so any network/provider path would
// throw "Provider not loaded"), then delete the download and
// prove the next open no longer serves local pages.
//
// Real-data shape, re-probed live from plantain 2026-12-21
// before writing this: mangakatana.com home 200, search
// "after god" 200 (detail after-god.26650, 108 chapters in
// isi ulang 5), api.mangadex.org manga search 200. Page URLs
// keep the exact live shapes (i1.mangakatana.com token URLs
// with Referer/UA headers; uploads.mangadex.network data
// URLs); page bytes come from a fake adapter returning a
// valid 1x1 PNG so the reader really decodes local pages.
// Device fresh-install proof stays open.
//
// P0 RB3 isi ulang 14 (plantain): third bundled source
// MangaGoku joins the chain. Live from plantain 2026-12-21:
// getChapters a-match-with-me = 30 chapters, chapter-1
// getPages = 221 pages img-r1.2xstorage.com/a-match-with-me/
// 1/<0..220>.webp; page 0 with provider headers HTTP 200
// image/webp 68398 bytes (RIFF/WEBP), bare GET 403, last page
// 220 = 200 webp 217818 bytes. Without the Referer the
// downloader would save 403 bodies, so this chain also
// records and asserts the headers the adapter receives.
//
// P0 RB3 isi ulang 17 (plantain): fourth bundled source
// MangaPill joins the chain. Re-probed live from plantain
// 2026-12-21 with the production provider before writing:
// home 5 rows x50, search "berserk" 4 hits first 1/berserk,
// detail ongoing/1989/10 genres/405 chapters, chapter
// 1-20001000/berserk-chapter-1 = 37 pages
// cdn.readdetectiveconan.com/file/mangap/1/20001000/<1..37>.jpg,
// page 1 bare GET 403, with Referer https://mangapill.com/
// 200 image/jpeg 229853 bytes ffd8ff, last page 200 58557
// bytes. Same 403-without-Referer trap as MangaGoku, so the
// header assertion applies here too.
//
// P0 RB3 isi ulang 19 (plantain): fifth bundled source
// MangaSushi joins the chain. Re-probed live from plantain
// 2026-12-21 with the production provider before writing:
// home Recently Updated 20 + Action/Fantasy/Romance/Comedy
// x12, search "game of familia" 1 hit
// game-of-familia-kazoku-senki, no-match 0, detail ongoing/
// 7 genres/87 chapters chapter-1..chapter-88, chapter-1 =
// 60 pages wp-content/uploads/WP-manga/data/manga_61d579c30b602/
// d2de6c17f60492e42f5414312a3a5b7a/<0..60>.jpg one fetch,
// chapter-2 = 40 pages, page 0 bare GET 200 image/jpeg
// 879956 bytes ffd8ff (Referer https://mangasushi.org/ sent
// anyway by the provider), last page 200 234752 bytes.
//
// P0 RB3 isi ulang 21 (plantain): sixth bundled source
// MangaRead joins the chain. Re-probed live from plantain
// 2026-12-21 with the production provider before writing:
// home Recently Updated 30 + Action/Fantasy/Romance/Comedy
// x12, search "one piece" 12 hits incl. one-piece, no-match
// 0, detail ongoing/6 genres/1209 chapters
// chapter-1-romance-dawn..chapter-1202 (title-suffixed ids),
// chapter-1 = 54 pages wp-content/uploads/WP-manga/data/
// manga_5db9315acf069/e828459eb025e52d420b460c4d3a8f79/
// one_piece_1_<1..54>.jpg one fetch, chapter-2 = 23 pages,
// page 1 bare GET 200 image/jpeg 161748 bytes ffd8ff
// (Referer https://www.mangaread.org/ sent anyway), last
// page 200 150715 bytes.
//
// P0 RB3 isi ulang 23 (plantain): seventh bundled source
// MangaFreak joins the chain. Re-probed live from plantain
// 2026-12-21 with the production provider before writing:
// home Latest Releases 30 + Action/Fantasy/Romance/Comedy
// x15, search "one piece" 7 hits first One_Piece, no-match
// 0, detail One_Piece ongoing/1997/7 genres/1208 chapters
// Read1_One_Piece_1..Read1_One_Piece_1202, chapter 1 = 54
// pages images.mangafreak.me/mangas/one_piece/one_piece_1/
// one_piece_1_<1..54>.jpg one fetch, chapter 2 = 23 pages,
// page 1 bare GET 200 image/jpeg 169378 bytes ffd8ff
// (Referer https://ww3.mangafreak.me/ sent anyway), last
// page 200 158802 bytes, cover manga_images/one_piece.jpg
// bare 200 26599 bytes.
//
// P0 RB3 isi ulang 25 (plantain): eighth bundled source
// Mgeko joins the chain. Re-probed live from plantain
// 2026-12-21 with the production provider before writing:
// home Latest Updates 24 + Popular This Week 24 +
// Action/Fantasy/Romance/Comedy x24, page 2 disjoint,
// search "astral" 3 hits first astral-pet-store, no-match
// 0, detail Astral Pet Store ongoing/author Ancient xi/
// 233 chapters astral-pet-store-chapter-0-eng-li..
// chapter-232, chapter 1 = 23 pages one fetch
// imgsrv5.com/mg2/cdn_mangaraw/ral-pet-store/chapter-1/
// <0..21>.jpg + credits-mgeko.png, chapter 2 = 15 pages,
// page 0 bare GET 200 image/jpeg 90350 bytes ffd8ff
// (Referer https://www.mgeko.cc/ sent anyway), cover
// imgsrv5.com/avatar/288x412/media/manga_covers/
// astral-pet-store.jpeg bare 200 62290 bytes, unknown
// slug throws HTTP 404.
//
// P0 RB3 isi ulang 27 (plantain): ninth bundled source
// Comizy joins the chain. Re-probed live from plantain
// 2026-12-21 with the production provider before writing:
// home Latest Updates 24 + Action/Fantasy/Romance/Comedy
// x24, page 2 disjoint, search "astral pet store" 24 hits
// first astral-pet-store, no-match 0, detail ongoing/2022,
// 284 chapters astral-pet-store/chapter-0..chapter-232,
// chapter 1 = 17 pages one fetch, opaque-token .webp on
// ex.cmzcdna.site/e/<token>.webp, page 0 bare GET 403,
// with Referer https://comizy.io/ 200 image/webp 160808
// bytes RIFF/WEBP, chapter 2 = 12 pages, cover
// rx.comizy.io/covers/9ca7f03df376.webp bare 200 16404
// bytes, unknown slug throws HTTP 404. Same
// 403-without-Referer trap as MangaGoku/MangaPill, so the
// header assertion applies here too.
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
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
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/reader/manga_reader_screen.dart';

const _katanaChapter = 'https://mangakatana.com/manga/after-god.26650/c1';
const _dexChapter = 'd9109fa8-8fc7-48ee-b6ca-43f979edd4d1';
const _gokuChapter = 'a-match-with-me/chapter-1';
const _pillChapter = '1-20001000/berserk-chapter-1';
const _sushiChapter = 'game-of-familia-kazoku-senki/chapter-1';
const _readChapter = 'one-piece/chapter-1-romance-dawn';
const _freakChapter = 'Read1_One_Piece_1';
const _mgekoChapter = 'astral-pet-store-chapter-1-eng-li';
const _comizyChapter = 'astral-pet-store/chapter-1';

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=');

/// Pages the downloader sees, shaped exactly like the live
/// providers return them.
class _DownloadPagesRepo implements SourceRepository {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  Future<List<PageImage>> pages(ChapterUrl chapterUrl,
      {SourceId? sourceId}) async {
    if (sourceId == SourceId('mangakatana')) {
      return [
        for (var i = 1; i <= 3; i++)
          PageImage(
            url: WebUrl('https://i1.mangakatana.com/token/testtoken/$i.jpg'),
            headers: const {
              'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) '
                  'AppleWebKit/537.36 (KHTML, like Gecko) '
                  'Chrome/120.0 Safari/537.36',
              'Referer': _katanaChapter,
            },
          ),
      ];
    }
    if (sourceId == SourceId('mangagoku')) {
      // Live shape: pages are 0-based .webp on the storage CDN
      // and 403 without the site Referer.
      return [
        for (var i = 0; i < 5; i++)
          PageImage(
            url: WebUrl(
                'https://img-r1.2xstorage.com/a-match-with-me/1/$i.webp'),
            headers: const {
              'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) '
                  'AppleWebKit/537.36 (KHTML, like Gecko) '
                  'Chrome/131.0 Safari/537.36',
              'Referer': 'https://www.mangagoku.com/',
            },
          ),
      ];
    }
    if (sourceId == SourceId('mangapill')) {
      // Live shape: pages are 1-based .jpg on the CDN and 403
      // without the site Referer.
      return [
        for (var i = 1; i <= 6; i++)
          PageImage(
            url: WebUrl(
                'https://cdn.readdetectiveconan.com/file/mangap/1/20001000/$i.jpg'),
            headers: const {
              'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) '
                  'AppleWebKit/537.36 (KHTML, like Gecko) '
                  'Chrome/131.0 Safari/537.36',
              'Referer': 'https://mangapill.com/',
            },
          ),
      ];
    }
    if (sourceId == SourceId('mangasushi')) {
      // Live shape: pages are 0-based .jpg under WP-manga/data
      // and carry the site Referer (bare GET also 200 live).
      return [
        for (var i = 0; i < 6; i++)
          PageImage(
            url: WebUrl(
                'https://mangasushi.org/wp-content/uploads/WP-manga/data/manga_61d579c30b602/d2de6c17f60492e42f5414312a3a5b7a/$i.jpg'),
            headers: const {
              'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) '
                  'AppleWebKit/537.36 (KHTML, like Gecko) '
                  'Chrome/131.0 Safari/537.36',
              'Referer': 'https://mangasushi.org/',
            },
          ),
      ];
    }
    if (sourceId == SourceId('mangaread')) {
      // Live shape: 1-based one_piece_1_<n>.jpg under
      // WP-manga/data and the site Referer (bare GET also 200).
      return [
        for (var i = 1; i <= 6; i++)
          PageImage(
            url: WebUrl(
                'https://www.mangaread.org/wp-content/uploads/WP-manga/data/manga_5db9315acf069/e828459eb025e52d420b460c4d3a8f79/one_piece_1_$i.jpg'),
            headers: const {
              'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) '
                  'AppleWebKit/537.36 (KHTML, like Gecko) '
                  'Chrome/131.0 Safari/537.36',
              'Referer': 'https://www.mangaread.org/',
            },
          ),
      ];
    }
    if (sourceId == SourceId('mangafreak')) {
      // Live shape: 1-based one_piece_1_<n>.jpg on
      // images.mangafreak.me and the site Referer (bare 200).
      return [
        for (var i = 1; i <= 6; i++)
          PageImage(
            url: WebUrl(
                'https://images.mangafreak.me/mangas/one_piece/one_piece_1/one_piece_1_$i.jpg'),
            headers: const {
              'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) '
                  'AppleWebKit/537.36 (KHTML, like Gecko) '
                  'Chrome/131.0 Safari/537.36',
              'Referer': 'https://ww3.mangafreak.me/',
            },
          ),
      ];
    }
    if (sourceId == SourceId('mgeko')) {
      // Live shape: 0-based <n>.jpg on imgsrv5.com under
      // mg2/cdn_mangaraw and the site Referer (bare 200).
      return [
        for (var i = 0; i < 6; i++)
          PageImage(
            url: WebUrl(
                'https://imgsrv5.com/mg2/cdn_mangaraw/ral-pet-store/chapter-1/$i.jpg'),
            headers: const {
              'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) '
                  'AppleWebKit/537.36 (KHTML, like Gecko) '
                  'Chrome/131.0 Safari/537.36',
              'Referer': 'https://www.mgeko.cc/',
            },
          ),
      ];
    }
    if (sourceId == SourceId('comizy')) {
      // Live shape: opaque-token .webp pages on the CDN and
      // 403 without the site Referer.
      return [
        for (var i = 0; i < 6; i++)
          PageImage(
            url: WebUrl(
                'https://ex.cmzcdna.site/e/E0BUDwcaBA5SB00DUQpQBlMAVBkEBAALUVYFUVEDB1M$i.webp'),
            headers: const {
              'User-Agent': 'Mozilla/5.0 (X11; Linux x86_64) '
                  'AppleWebKit/537.36 (KHTML, like Gecko) '
                  'Chrome/131.0 Safari/537.36',
              'Referer': 'https://comizy.io/',
            },
          ),
      ];
    }
    return [
      for (var i = 1; i <= 4; i++)
        PageImage(
          url: WebUrl('https://uploads.mangadex.network/data/hash/page$i.jpg'),
        ),
    ];
  }
}

class _PngAdapter implements HttpClientAdapter {
  final requested = <String>[];
  final seenHeaders = <Map<String, dynamic>>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, _, _) async {
    requested.add(o.uri.toString());
    seenHeaders.add(Map<String, dynamic>.from(o.headers));
    return ResponseBody.fromBytes(Uint8List.fromList(_png), 200);
  }

  @override
  void close({bool force = false}) {}
}

/// The real repository (no JS provider loaded) plus a record
/// of what pages() returned or threw, so the test can prove
/// the reader was served local pages offline and that after
/// deletion the local path is gone.
class _RecordingRepo extends SourceRepository {
  _RecordingRepo()
      : super(
          manager: ProviderManager(dio: Dio()),
          csManager: CloudStreamManager(),
          aniManager: AniyomiManager(),
          activeSource: ActiveSourceCubit(),
          prefs: PlaybackPrefs(),
        );

  final servedUrls = <String>[];
  final errors = <Object>[];

  @override
  Future<List<PageImage>> pages(ChapterUrl chapterUrl,
      {SourceId? sourceId}) async {
    try {
      final pages = await super.pages(chapterUrl, sourceId: sourceId);
      servedUrls.addAll(pages.map((p) => p.url));
      return pages;
    } catch (e) {
      errors.add(e);
      rethrow;
    }
  }
}

Widget _reader({
  required String sourceId,
  required String showId,
  required String showTitle,
  required String chapterId,
  required String chapterUrl,
}) =>
    MaterialApp(
      home: MangaReaderScreen(
        sourceId: SourceId(sourceId),
        showId: ShowId(showId),
        showTitle: showTitle,
        cover: null,
        chapters: [
          Episode(
            id: EntityId(chapterId),
            title: 'Chapter 1',
            url: WebUrl(chapterUrl),
            number: 1,
          ),
        ],
        startIndex: 0,
      ),
    );

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _dispose(WidgetTester tester) async {
  await tester.runAsync(() async {
    await tester.pumpWidget(const SizedBox());
    await Future<void>.delayed(const Duration(milliseconds: 50));
  });
  await tester.pump(const Duration(seconds: 11));
  await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)));
  await tester.pump(const Duration(seconds: 11));
}

void main() {
  late Directory dir;
  late ChapterDownloadStore store;
  late _RecordingRepo repo;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rb3_offline_chain');
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    Hive.init(dir.path);
    IncognitoMode.notifier.value = false;
    await ChapterDownloadStore.init();
    await DownloadPrefs.init();
    await DownloadPrefs()
        .setLocation(ResourceUri('${dir.path}/drive'), 'Test drive');
    await ReadStore.init();
    await ReadHistory.init();
    await ReaderPrefs.init();
    await ViewerProfileStore.init();
    store = ChapterDownloadStore();
    sl.registerSingleton<ChapterDownloadStore>(store);
    sl.registerSingleton<DownloadPrefs>(DownloadPrefs());
    sl.registerSingleton<ReadStore>(ReadStore());
    sl.registerSingleton<ReadHistory>(
        ReadHistory(SupabaseService(), () => null));
    sl.registerSingleton<ReaderPrefs>(ReaderPrefs());
    final profiles = ViewerProfileStore();
    await profiles.loadForUser(displayName: 'Guest');
    sl.registerSingleton<ViewerProfileStore>(profiles);
    repo = _RecordingRepo();
    sl.registerSingleton<SourceRepository>(repo);
  });

  tearDown(() async {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'), null);
    await sl.reset();
    await Hive.deleteFromDisk();
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<void> runChain(
    WidgetTester tester, {
    required String sourceId,
    required String showId,
    required String showTitle,
    required String chapterId,
    required String chapterUrl,
    required int pageCount,
    required String golden,
    String? expectedReferer,
    String? expectedPageExt,
  }) async {
    // 1. Download the chapter (real downloader + store).
    final adapter = _PngAdapter();
    final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 2)));
    dio.httpClientAdapter = adapter;
    final downloader = ChapterDownloader(_DownloadPagesRepo(), store, dio: dio);
    final id = EntityId(
        ChapterDownload.idFor(SourceId(sourceId), ChapterUrl(chapterUrl)));
    await tester.runAsync(() async {
      await downloader.enqueue(
        chapter: Episode(
          id: EntityId(chapterId),
          title: 'Chapter 1',
          url: WebUrl(chapterUrl),
          number: 1,
        ),
        sourceId: SourceId(sourceId),
        showId: ShowId(showId),
        showTitle: showTitle,
        mode: ContentMode.manga,
      );
      for (var i = 0; i < 600 && downloader.isBusy(id); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
    });
    expect(downloader.isBusy(id), isFalse, reason: sourceId);
    expect(adapter.requested, hasLength(pageCount), reason: sourceId);
    if (expectedReferer != null) {
      // The provider headers must reach the wire: MangaGoku
      // pages are 403 without the Referer (probed live).
      for (final h in adapter.seenHeaders) {
        expect(h['Referer'], expectedReferer, reason: sourceId);
        expect(h['User-Agent'], contains('Chrome/'), reason: sourceId);
      }
    }
    final rec = store.get(id)!;
    expect(rec.status, ChapterDownloadStatus.done, reason: sourceId);
    expect(rec.pageCount, pageCount, reason: sourceId);
    final offlinePaths = <String>[
      if (rec.archivePath != null) rec.archivePath!,
      ...rec.pagePaths,
    ];
    expect(offlinePaths, isNotEmpty, reason: sourceId);
    if (expectedPageExt != null) {
      for (final path in rec.pagePaths) {
        expect(path.endsWith(expectedPageExt), isTrue,
            reason: '$sourceId offline page lost its extension: $path');
      }
    }
    await tester.runAsync(() async {
      for (final path in offlinePaths) {
        expect(await File(path).exists(), isTrue, reason: path);
      }
    });

    // 2. Open in the reader OFFLINE: no provider is loaded, so
    // pages can only come from the download on disk.
    repo.servedUrls.clear();
    repo.errors.clear();
    await tester.pumpWidget(_reader(
      sourceId: sourceId,
      showId: showId,
      showTitle: showTitle,
      chapterId: chapterId,
      chapterUrl: chapterUrl,
    ));
    for (var i = 0;
        i < 30 && repo.servedUrls.isEmpty && repo.errors.isEmpty;
        i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await _settle(tester);
    }
    expect(repo.errors, isEmpty, reason: '$sourceId offline open');
    expect(repo.servedUrls, hasLength(pageCount), reason: sourceId);
    for (final url in repo.servedUrls) {
      expect(url.startsWith('http'), isFalse,
          reason: '$sourceId served non-local page offline: $url');
    }
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    expect(find.textContaining('pg 1/$pageCount'), findsWidgets,
        reason: sourceId);
    final pv = tester.widget<PageView>(find.byType(PageView));
    pv.controller!.jumpToPage(1);
    await _settle(tester);
    expect(find.textContaining('pg 2/$pageCount'), findsWidgets,
        reason: sourceId);
    await expectLater(
        find.byType(MaterialApp), matchesGoldenFile(golden));
    await _dispose(tester);

    // 3. Delete: record + files go, and the next open no
    // longer serves local pages (it falls through to the
    // provider, which is not loaded here — the honest proof
    // the offline copy is really gone).
    await tester.runAsync(() => store.remove(id));
    expect(store.get(id), isNull, reason: sourceId);
    expect(store.isDownloaded(SourceId(sourceId), ChapterUrl(chapterUrl)),
        isFalse,
        reason: sourceId);
    await tester.runAsync(() async {
      for (final path in offlinePaths) {
        expect(await File(path).exists(), isFalse, reason: path);
      }
    });
    repo.servedUrls.clear();
    repo.errors.clear();
    await tester.pumpWidget(_reader(
      sourceId: sourceId,
      showId: showId,
      showTitle: showTitle,
      chapterId: chapterId,
      chapterUrl: chapterUrl,
    ));
    for (var i = 0;
        i < 30 && repo.servedUrls.isEmpty && repo.errors.isEmpty;
        i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)));
      await _settle(tester);
    }
    expect(repo.servedUrls, isEmpty,
        reason: '$sourceId still served pages after delete');
    expect(repo.errors, isNotEmpty,
        reason: '$sourceId open after delete did not reach provider');
    await _dispose(tester);
  }

  testWidgets(
      'download -> offline reader -> delete, all nine bundled manga sources',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => sl<ReaderPrefs>().setDirection('ltr'));

    await runChain(
      tester,
      sourceId: 'mangakatana',
      showId: 'after-god.26650',
      showTitle: 'After God',
      chapterId: 'after-god.26650/c1',
      chapterUrl: _katanaChapter,
      pageCount: 3,
      golden: 'goldens/manga_offline_reader_katana.png',
      expectedReferer: _katanaChapter,
    );
    await runChain(
      tester,
      sourceId: 'mangadex',
      showId: 'a96676e5-8ae2-425e-b549-7f15c3b6de16',
      showTitle: 'Na Honjaman Level-Up',
      chapterId: _dexChapter,
      chapterUrl: _dexChapter,
      pageCount: 4,
      golden: 'goldens/manga_offline_reader_dex.png',
    );
    await runChain(
      tester,
      sourceId: 'mangagoku',
      showId: 'a-match-with-me',
      showTitle: 'A Match with Me',
      chapterId: _gokuChapter,
      chapterUrl: _gokuChapter,
      pageCount: 5,
      golden: 'goldens/manga_offline_reader_goku.png',
      expectedReferer: 'https://www.mangagoku.com/',
      expectedPageExt: '.webp',
    );
    await runChain(
      tester,
      sourceId: 'mangapill',
      showId: '1/berserk',
      showTitle: 'Berserk',
      chapterId: _pillChapter,
      chapterUrl: _pillChapter,
      pageCount: 6,
      golden: 'goldens/manga_offline_reader_pill.png',
      expectedReferer: 'https://mangapill.com/',
      expectedPageExt: '.jpg',
    );
    await runChain(
      tester,
      sourceId: 'mangasushi',
      showId: 'game-of-familia-kazoku-senki',
      showTitle: 'Game of Familia: Kazoku Senki',
      chapterId: _sushiChapter,
      chapterUrl: _sushiChapter,
      pageCount: 6,
      golden: 'goldens/manga_offline_reader_sushi.png',
      expectedReferer: 'https://mangasushi.org/',
      expectedPageExt: '.jpg',
    );
    await runChain(
      tester,
      sourceId: 'mangaread',
      showId: 'one-piece',
      showTitle: 'One Piece',
      chapterId: _readChapter,
      chapterUrl: _readChapter,
      pageCount: 6,
      golden: 'goldens/manga_offline_reader_read.png',
      expectedReferer: 'https://www.mangaread.org/',
      expectedPageExt: '.jpg',
    );
    await runChain(
      tester,
      sourceId: 'mangafreak',
      showId: 'One_Piece',
      showTitle: 'One Piece',
      chapterId: _freakChapter,
      chapterUrl: _freakChapter,
      pageCount: 6,
      golden: 'goldens/manga_offline_reader_freak.png',
      expectedReferer: 'https://ww3.mangafreak.me/',
      expectedPageExt: '.jpg',
    );
    await runChain(
      tester,
      sourceId: 'mgeko',
      showId: 'astral-pet-store',
      showTitle: 'Astral Pet Store',
      chapterId: _mgekoChapter,
      chapterUrl: _mgekoChapter,
      pageCount: 6,
      golden: 'goldens/manga_offline_reader_mgeko.png',
      expectedReferer: 'https://www.mgeko.cc/',
      expectedPageExt: '.jpg',
    );
    await runChain(
      tester,
      sourceId: 'comizy',
      showId: 'astral-pet-store',
      showTitle: 'Astral Pet Store',
      chapterId: _comizyChapter,
      chapterUrl: _comizyChapter,
      pageCount: 6,
      golden: 'goldens/manga_offline_reader_comizy.png',
      expectedReferer: 'https://comizy.io/',
      expectedPageExt: '.webp',
    );
  });
}
