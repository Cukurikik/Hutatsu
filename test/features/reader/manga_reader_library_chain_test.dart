@Tags(['golden'])
library;

// P0 RB3 isi ulang 5 (plantain): the manga reader chain that was
// still unproven after isi ulang 4, exercised end to end in one
// flow — tap the page-bookmark in the reader chrome, leave,
// reopen and land on the exact saved page, continue to the next
// chapter, and see the bookmarked title in the Library (MyList).
//
// Real-data shape: MangaKatana was re-probed live from plantain
// 2026-12-21 before writing this (home 200, search "after god"
// finds after-god.26650, detail lists 108 chapters, MangaDex API
// 200). Chapter/page URLs below keep that exact shape; page bytes
// are not fetched in the sandbox, so this proves the app chain,
// not the network. Device fresh-install proof stays open.
//
// P0 RB3 isi ulang 15 (plantain): same chain for the third source,
// MangaGoku, plus the history leg the Katana test never asserted.
// Re-probed live from plantain 2026-12-21 with the production
// provider before writing: home rows latest/new/genre:* 24 each,
// search "a match with me" 1 hit, detail genres Drama/Action/
// School life/Shounen/Manga score 98, 30 chapters (chapter-1 then
// chapter-1-1), chapter 1 = 221 webp pages 0-based on
// img-r1.2xstorage.com with Referer https://www.mangagoku.com/,
// page 0 = 200 image/webp 68398 bytes RIFF/WEBP. URLs below keep
// that exact shape.
//
// P0 RB3 isi ulang 17 (plantain): same chain for the fourth
// source, MangaPill. Re-probed live from plantain 2026-12-21
// with the production provider before writing: home 5 rows
// x50, search "berserk" 4 hits, detail 1/berserk ongoing/
// 1989/10 genres/405 chapters, chapter ids
// 1-20001000/berserk-chapter-1 (37 pages) then
// 1-20002000/berserk-chapter-2, pages 1-based .jpg on
// cdn.readdetectiveconan.com/file/mangap/1/20001000/ with
// Referer https://mangapill.com/ (bare GET 403, with Referer
// 200 image/jpeg 229853 bytes), cover
// cdn.readdetectiveconan.com/file/mangapill/i/1.jpeg.
// P0 RB3 isi ulang 19 (plantain): same chain for the fifth
// source, MangaSushi. Re-probed live from plantain 2026-12-21
// with the production provider before writing: home Recently
// Updated 20 + genre rows x12, search "game of familia" 1 hit,
// detail game-of-familia-kazoku-senki ongoing/7 genres/87
// chapters (ids .../chapter-1, .../chapter-2, last chapter-88),
// chapter-1 = 60 pages 0-based .jpg under
// wp-content/uploads/WP-manga/data/manga_61d579c30b602/
// d2de6c17f60492e42f5414312a3a5b7a/ with Referer
// https://mangasushi.org/ (bare GET 200 image/jpeg 879956
// bytes), chapter-2 = 40 pages, cover
// wp-content/uploads/2022/01/game-obu.jpg.
// P0 RB3 isi ulang 21 (plantain): same chain for the sixth
// source, MangaRead. Re-probed live from plantain 2026-12-21
// with the production provider before writing: home Recently
// Updated 30 + genre rows x12, search "one piece" 12 hits,
// detail one-piece ongoing/6 genres/1209 chapters (ids
// one-piece/chapter-1-romance-dawn, chapter-2-they-call-him-
// strawhat-luffy, last chapter-1202), chapter-1 = 54 pages
// one_piece_1_<1..54>.jpg under wp-content/uploads/WP-manga/
// data/manga_5db9315acf069/e828459eb025e52d420b460c4d3a8f79/
// with Referer https://www.mangaread.org/ (bare GET 200
// image/jpeg 161748 bytes), chapter-2 = 23 pages, cover
// wp-content/uploads/2019/10/444.gif (200 image/gif).
// P0 RB3 isi ulang 23 (plantain): same chain for the seventh
// source, MangaFreak. Re-probed live from plantain 2026-12-21
// with the production provider before writing: home Latest
// Releases 30 + genre rows x15, search "one piece" 7 hits,
// detail One_Piece ongoing/1997/7 genres/1208 chapters (ids
// Read1_One_Piece_1, Read1_One_Piece_2, last
// Read1_One_Piece_1202), chapter 1 = 54 pages
// images.mangafreak.me/mangas/one_piece/one_piece_1/
// one_piece_1_<1..54>.jpg with Referer
// https://ww3.mangafreak.me/ (bare GET 200 image/jpeg 169378
// bytes), chapter 2 = 23 pages, cover
// images.mangafreak.me/manga_images/one_piece.jpg (200,
// 26599 bytes).
// P0 RB3 isi ulang 25 (plantain): same chain for the eighth
// source, Mgeko. Re-probed live from plantain 2026-12-21
// with the production provider before writing: home
// Latest Updates 24 + Popular This Week 24 + genre rows
// x24, search "astral" 3 hits, detail astral-pet-store
// ongoing/author Ancient xi/233 chapters (ids
// astral-pet-store-chapter-0-eng-li, chapter-1, chapter-2,
// last chapter-232), chapter 1 = 23 pages 0-based .jpg on
// imgsrv5.com/mg2/cdn_mangaraw/ral-pet-store/chapter-1/
// with Referer https://www.mgeko.cc/ (bare GET 200
// image/jpeg 90350 bytes), chapter 2 = 15 pages, cover
// imgsrv5.com/avatar/288x412/media/manga_covers/
// astral-pet-store.jpeg (200, 62290 bytes).
// P0 RB3 isi ulang 27 (plantain): same chain for the ninth
// source, Comizy. Re-probed live from plantain 2026-12-21
// with the production provider before writing: home Latest
// Updates 24 + genre rows x24, search "astral pet store"
// 24 hits, detail astral-pet-store ongoing/2022/284
// chapters (ids astral-pet-store/chapter-0, chapter-1,
// chapter-2, last chapter-232), chapter 1 = 17 pages
// opaque-token .webp on ex.cmzcdna.site/e/<token>.webp
// with Referer https://comizy.io/ (bare GET 403, with
// Referer 200 image/webp 160808 bytes RIFF/WEBP),
// chapter 2 = 12 pages, cover
// rx.comizy.io/covers/9ca7f03df376.webp (bare 200,
// 16404 bytes).
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/page_content.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/playback/my_list.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/provider/base_provider.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/reading_provider.dart';
import 'package:hutatsu/core/reading/page_mark_store.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/theme/app_colors.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/reader/manga_reader_screen.dart';

const _src = 'ani:m';
const _show = 'after-god.26650';
const _ch1 = 'https://mangakatana.com/manga/after-god.26650/c1';
const _ch2 = 'https://mangakatana.com/manga/after-god.26650/c2';
const _gokuShow = 'a-match-with-me';
const _gokuCh1 = 'a-match-with-me/chapter-1';
const _gokuCh2 = 'a-match-with-me/chapter-1-1';
const _pillShow = '1/berserk';
const _pillCh1 = '1-20001000/berserk-chapter-1';
const _pillCh2 = '1-20002000/berserk-chapter-2';
const _sushiShow = 'game-of-familia-kazoku-senki';
const _sushiCh1 = 'game-of-familia-kazoku-senki/chapter-1';
const _sushiCh2 = 'game-of-familia-kazoku-senki/chapter-2';
const _readShow = 'one-piece';
const _readCh1 = 'one-piece/chapter-1-romance-dawn';
const _readCh2 = 'one-piece/chapter-2-they-call-him-strawhat-luffy';
const _freakShow = 'One_Piece';
const _freakCh1 = 'Read1_One_Piece_1';
const _freakCh2 = 'Read1_One_Piece_2';
const _mgekoShow = 'astral-pet-store';
const _mgekoCh1 = 'astral-pet-store-chapter-1-eng-li';
const _mgekoCh2 = 'astral-pet-store-chapter-2-eng-li';
const _comizyShow = 'astral-pet-store';
const _comizyCh1 = 'astral-pet-store/chapter-1';
const _comizyCh2 = 'astral-pet-store/chapter-2';

List<PageImage> _katanaPages(int n, String token) => [
      for (var i = 1; i <= n; i++)
        PageImage(
          url: WebUrl('https://i1.mangakatana.com/token/$token/$i.jpg'),
          headers: const {
            'User-Agent': 'Mozilla/5.0 Chrome/120.0 Safari/537.36',
            'Referer': _ch1,
          },
        ),
    ];

List<PageImage> _gokuPages(int n, String chapter) => [
      for (var i = 0; i < n; i++)
        PageImage(
          url: WebUrl(
              'https://img-r1.2xstorage.com/a-match-with-me/$chapter/$i.webp'),
          headers: const {
            'User-Agent':
                'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
                    '(KHTML, like Gecko) Chrome/131.0 Safari/537.36',
            'Referer': 'https://www.mangagoku.com/',
          },
        ),
    ];

List<PageImage> _pillPages(int n, String chap) => [
      for (var i = 1; i <= n; i++)
        PageImage(
          url: WebUrl(
              'https://cdn.readdetectiveconan.com/file/mangap/1/$chap/$i.jpg'),
          headers: const {
            'User-Agent':
                'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
                    '(KHTML, like Gecko) Chrome/131.0 Safari/537.36',
            'Referer': 'https://mangapill.com/',
          },
        ),
    ];

List<PageImage> _sushiPages(int n, String hash) => [
      for (var i = 0; i < n; i++)
        PageImage(
          url: WebUrl(
              'https://mangasushi.org/wp-content/uploads/WP-manga/data/manga_61d579c30b602/$hash/$i.jpg'),
          headers: const {
            'User-Agent':
                'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
                    '(KHTML, like Gecko) Chrome/131.0 Safari/537.36',
            'Referer': 'https://mangasushi.org/',
          },
        ),
    ];

List<PageImage> _readPages(int n, String hash, int chapter) => [
      for (var i = 1; i <= n; i++)
        PageImage(
          url: WebUrl(
              'https://www.mangaread.org/wp-content/uploads/WP-manga/data/manga_5db9315acf069/$hash/one_piece_${chapter}_$i.jpg'),
          headers: const {
            'User-Agent':
                'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
                    '(KHTML, like Gecko) Chrome/131.0 Safari/537.36',
            'Referer': 'https://www.mangaread.org/',
          },
        ),
    ];

List<PageImage> _freakPages(int n, int chapter) => [
      for (var i = 1; i <= n; i++)
        PageImage(
          url: WebUrl(
              'https://images.mangafreak.me/mangas/one_piece/one_piece_$chapter/one_piece_${chapter}_$i.jpg'),
          headers: const {
            'User-Agent':
                'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
                    '(KHTML, like Gecko) Chrome/131.0 Safari/537.36',
            'Referer': 'https://ww3.mangafreak.me/',
          },
        ),
    ];

List<PageImage> _mgekoPages(int n, int chapter) => [
      for (var i = 0; i < n; i++)
        PageImage(
          url: WebUrl(
              'https://imgsrv5.com/mg2/cdn_mangaraw/ral-pet-store/chapter-$chapter/$i.jpg'),
          headers: const {
            'User-Agent':
                'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
                    '(KHTML, like Gecko) Chrome/131.0 Safari/537.36',
            'Referer': 'https://www.mgeko.cc/',
          },
        ),
    ];

List<PageImage> _comizyPages(int n, int chapter) => [
      for (var i = 0; i < n; i++)
        PageImage(
          url: WebUrl(
              'https://ex.cmzcdna.site/e/E0BUDwcaBA5SB00DUQpQBlMAVBkEBAALUVYFUVEDB${chapter}M$i.webp'),
          headers: const {
            'User-Agent':
                'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 '
                    '(KHTML, like Gecko) Chrome/131.0 Safari/537.36',
            'Referer': 'https://comizy.io/',
          },
        ),
    ];

class _FakeReadingProvider implements BaseProvider, ReadingProvider {
  _FakeReadingProvider(this.pagesByUrl);
  final Map<String, List<PageImage>> pagesByUrl;
  @override
  SourceId get sourceId => SourceId(_src);
  @override
  String get displayName => _src;
  @override
  Future<ProviderInfo> getInfo() => throw UnimplementedError();
  @override
  Future<List<HomeSection>?> getHome({String category = 'sub'}) =>
      throw UnimplementedError();
  @override
  Future<List<MediaItem>> popular(
          {String category = 'sub', int dateRange = 7, int page = 1}) =>
      throw UnimplementedError();
  @override
  Future<List<MediaItem>> search(String q, int page,
          {String category = ''}) =>
      throw UnimplementedError();
  @override
  Future<MediaDetail> getDetail(WebUrl url, {String category = 'sub'}) =>
      throw UnimplementedError();
  @override
  Future<List<Episode>> getEpisodes(WebUrl url, {String category = 'sub'}) =>
      throw UnimplementedError();
  @override
  Future<List<VideoSource>> getVideoSources(EpisodeUrl url,
          {bool fast = false}) =>
      throw UnimplementedError();
  @override
  Future<List<PageImage>> getPages(ChapterUrl url) async =>
      pagesByUrl[url] ?? const [];
  @override
  Future<ChapterText> getText(ChapterUrl url) => throw UnimplementedError();
}

Episode _chapter(String id, String url, double number) =>
    Episode(
        id: EntityId(id),
        title:
            'Chapter ${number == number.toInt() ? number.toInt() : number}',
        url: WebUrl(url), number: number);

Widget _readerGoku() => MaterialApp(
      home: MangaReaderScreen(
        sourceId: SourceId(_src),
        showId: ShowId(_gokuShow),
        showTitle: 'A Match with Me',
        cover: null,
        chapters: [
          _chapter(_gokuCh1, _gokuCh1, 1),
          _chapter(_gokuCh2, _gokuCh2, 1.1),
        ],
        startIndex: 0,
      ),
    );

Widget _readerPill() => MaterialApp(
      home: MangaReaderScreen(
        sourceId: SourceId(_src),
        showId: ShowId(_pillShow),
        showTitle: 'Berserk',
        cover: null,
        chapters: [
          _chapter(_pillCh1, _pillCh1, 1),
          _chapter(_pillCh2, _pillCh2, 2),
        ],
        startIndex: 0,
      ),
    );

Widget _readerSushi() => MaterialApp(
      home: MangaReaderScreen(
        sourceId: SourceId(_src),
        showId: ShowId(_sushiShow),
        showTitle: 'Game of Familia: Kazoku Senki',
        cover: null,
        chapters: [
          _chapter(_sushiCh1, _sushiCh1, 1),
          _chapter(_sushiCh2, _sushiCh2, 2),
        ],
        startIndex: 0,
      ),
    );

Widget _readerRead() => MaterialApp(
      home: MangaReaderScreen(
        sourceId: SourceId(_src),
        showId: ShowId(_readShow),
        showTitle: 'One Piece',
        cover: null,
        chapters: [
          _chapter(_readCh1, _readCh1, 1),
          _chapter(_readCh2, _readCh2, 2),
        ],
        startIndex: 0,
      ),
    );

Widget _readerFreak() => MaterialApp(
      home: MangaReaderScreen(
        sourceId: SourceId(_src),
        showId: ShowId(_freakShow),
        showTitle: 'One Piece',
        cover: null,
        chapters: [
          _chapter(_freakCh1, _freakCh1, 1),
          _chapter(_freakCh2, _freakCh2, 2),
        ],
        startIndex: 0,
      ),
    );

Widget _readerMgeko() => MaterialApp(
      home: MangaReaderScreen(
        sourceId: SourceId(_src),
        showId: ShowId(_mgekoShow),
        showTitle: 'Astral Pet Store',
        cover: null,
        chapters: [
          _chapter(_mgekoCh1, _mgekoCh1, 1),
          _chapter(_mgekoCh2, _mgekoCh2, 2),
        ],
        startIndex: 0,
      ),
    );

Widget _readerComizy() => MaterialApp(
      home: MangaReaderScreen(
        sourceId: SourceId(_src),
        showId: ShowId(_comizyShow),
        showTitle: 'Astral Pet Store',
        cover: null,
        chapters: [
          _chapter(_comizyCh1, _comizyCh1, 1),
          _chapter(_comizyCh2, _comizyCh2, 2),
        ],
        startIndex: 0,
      ),
    );

Widget _reader() => MaterialApp(
      home: MangaReaderScreen(
        sourceId: SourceId(_src),
        showId: ShowId(_show),
        showTitle: 'After God',
        cover: null,
        chapters: [_chapter('c1', _ch1, 1), _chapter('c2', _ch2, 2)],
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

  setUp(() async {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    dir = await Directory.systemTemp.createTemp('rb3_chain');
    Hive.init(dir.path);
    IncognitoMode.notifier.value = false;
    await ReadStore.init();
    await ReadHistory.init();
    await ReaderPrefs.init();
    await ViewerProfileStore.init();
    await MyListStore.init();
    sl.registerSingleton<ReadStore>(ReadStore());
    sl.registerSingleton<ReadHistory>(
        ReadHistory(SupabaseService(), () => null));
    sl.registerSingleton<ReaderPrefs>(ReaderPrefs());
    final profiles = ViewerProfileStore();
    await profiles.loadForUser(displayName: 'Guest');
    sl.registerSingleton<ViewerProfileStore>(profiles);
    final ani = AniyomiManager();
    ani.register(_FakeReadingProvider({
      _ch1: _katanaPages(5, 'tok1'),
      _ch2: _katanaPages(4, 'tok2'),
      _gokuCh1: _gokuPages(6, '1'),
      _gokuCh2: _gokuPages(5, '1-1'),
      _pillCh1: _pillPages(6, '20001000'),
      _pillCh2: _pillPages(5, '20002000'),
      _sushiCh1: _sushiPages(6, 'd2de6c17f60492e42f5414312a3a5b7a'),
      _sushiCh2: _sushiPages(5, 'e3d6c61feaecbb54578b3d504fc5cf9d'),
      _readCh1: _readPages(6, 'e828459eb025e52d420b460c4d3a8f79', 1),
      _readCh2: _readPages(5, '37b4701a5318431a539b650ce77217b4', 2),
      _freakCh1: _freakPages(6, 1),
      _freakCh2: _freakPages(5, 2),
      _mgekoCh1: _mgekoPages(6, 1),
      _mgekoCh2: _mgekoPages(5, 2),
      _comizyCh1: _comizyPages(6, 1),
      _comizyCh2: _comizyPages(5, 2),
    }));
    sl.registerSingleton<SourceRepository>(SourceRepository(
      manager: ProviderManager(dio: Dio()),
      csManager: CloudStreamManager(),
      aniManager: ani,
      activeSource: ActiveSourceCubit(),
      prefs: PlaybackPrefs(),
    ));
  });

  tearDown(() async {
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'), null);
    await sl.reset();
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  testWidgets(
      'bookmark tap persists, resume is exact, next chapter opens, '
      'title shows in Library', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => sl<ReaderPrefs>().setDirection('ltr'));

    // Open chapter 1, go to page 3 (index 2), reveal chrome.
    await tester.pumpWidget(_reader());
    await _settle(tester);
    final pv = tester.widget<PageView>(find.byType(PageView));
    pv.controller!.jumpToPage(2);
    await _settle(tester);
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    expect(find.textContaining('pg 3/5'), findsWidgets);

    // Tap the page-bookmark toggle in the scrubber chrome.
    final toggle = find.byKey(const ValueKey('page-bookmark-toggle'));
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await _settle(tester);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    final marks = PageMarkStore().marksFor(
        SourceId(_src), ShowId(_show), ChapterId('c1'));
    expect(marks.map((m) => m.page), [2]);
    expect(marks.single.bookmarked, isTrue);

    // Screenshot: reader chrome with the bookmarked page.
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_reader_bookmark.png'));

    // Leave and reopen: resume lands exactly on page index 2.
    await _dispose(tester);
    await tester.pumpWidget(_reader());
    await _settle(tester);
    final pv2 = tester.widget<PageView>(find.byType(PageView));
    expect(pv2.controller!.page, closeTo(2, 0.01));

    // Continue to the next chapter from the chrome.
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    await tester.tap(
        find.widgetWithIcon(IconButton, Icons.skip_next_rounded));
    await _settle(tester);
    expect(find.textContaining('pg 1/4'), findsWidgets);
    await _dispose(tester);

    // Bookmark the title (the call Detail makes) and prove the
    // Library store surfaces it; render the Library scene.
    final item = MediaItem.fromJson({
      'id': _show,
      'title': 'After God',
      'cover': 'https://mangakatana.com/imgs/cover/09c/22/a71bc.jpg',
      'url': _show,
      'type': 'manga',
      'sourceId': 'mangakatana',
    });
    final library = MyListStore(SupabaseService(), () => null);
    await tester.runAsync(() => library.add(item));
    expect(library.contains(item), isTrue);
    expect(library.all().map((e) => e.title), contains('After God'));

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: const Text('Library')),
        body: ListView(children: [
          for (final e in library.all())
            ListTile(
              leading: const Icon(Icons.bookmark_rounded),
              title: Text(e.title),
              subtitle: Text('${e.sourceId} · manga · Chapter 2'),
            ),
        ]),
      ),
    ));
    await tester.pump();
    expect(find.text('After God'), findsOneWidget);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_library_bookmark.png'));
  });

  testWidgets(
      'MangaGoku: bookmark tap persists, history records chapter, '
      'resume exact, next chapter, Library, then removal cleans up',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => sl<ReaderPrefs>().setDirection('ltr'));

    // Open MangaGoku chapter 1, go to page 4 (index 3), bookmark it.
    await tester.pumpWidget(_readerGoku());
    await _settle(tester);
    final pv = tester.widget<PageView>(find.byType(PageView));
    pv.controller!.jumpToPage(3);
    await _settle(tester);
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    expect(find.textContaining('pg 4/6'), findsWidgets);
    final toggle = find.byKey(const ValueKey('page-bookmark-toggle'));
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await _settle(tester);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    final marks = PageMarkStore()
        .marksFor(SourceId(_src), ShowId(_gokuShow), ChapterId(_gokuCh1));
    expect(marks.map((m) => m.page), [3]);
    expect(marks.single.bookmarked, isTrue);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_reader_bookmark_goku.png'));

    // Leave: history (Continue Reading source) records the title at
    // chapter 1, page index 3 of 6, typed manga.
    await _dispose(tester);
    final history = sl<ReadHistory>().recent(type: ProviderType.manga);
    expect(history.map((e) => e.title), contains('A Match with Me'));
    final entry =
        history.firstWhere((e) => e.title == 'A Match with Me');
    expect(entry.chapterNumber, 1);
    expect(entry.pos, 3);
    expect(entry.total, 6);
    expect(entry.type, ProviderType.manga);

    // Reopen: resume lands exactly on page index 3; next chapter
    // (live shape chapter-1-1) opens at its first page.
    await tester.pumpWidget(_readerGoku());
    await _settle(tester);
    final pv2 = tester.widget<PageView>(find.byType(PageView));
    expect(pv2.controller!.page, closeTo(3, 0.01));
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    await tester.tap(
        find.widgetWithIcon(IconButton, Icons.skip_next_rounded));
    await _settle(tester);
    expect(find.textContaining('pg 1/5'), findsWidgets);
    await _dispose(tester);
    final afterNext = sl<ReadHistory>()
        .recent(type: ProviderType.manga)
        .firstWhere((e) => e.title == 'A Match with Me');
    expect(afterNext.chapterNumber, 1.1);

    // Bookmark the title into Library, render it, then remove both
    // Library row and history entry and prove they are gone.
    final item = MediaItem.fromJson({
      'id': _gokuShow,
      'title': 'A Match with Me',
      'cover': 'https://img-r2.2xstorage.com/thumb/a-match-with-me.webp',
      'url': _gokuShow,
      'type': 'manga',
      'sourceId': 'mangagoku',
    });
    final library = MyListStore(SupabaseService(), () => null);
    await tester.runAsync(() => library.add(item));
    expect(library.contains(item), isTrue);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: const Text('Library')),
        body: ListView(children: [
          for (final e in library.all())
            ListTile(
              leading: const Icon(Icons.bookmark_rounded),
              title: Text(e.title),
              subtitle: Text('${e.sourceId} · manga · Chapter 1.1'),
            ),
        ]),
      ),
    ));
    await tester.pump();
    expect(find.text('A Match with Me'), findsOneWidget);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_library_bookmark_goku.png'));

    await tester.runAsync(() async {
      await library.remove(item);
      await sl<ReadHistory>().remove(SourceId(_src), ShowId(_gokuShow));
    });
    expect(library.contains(item), isFalse);
    expect(
        sl<ReadHistory>()
            .recent(type: ProviderType.manga)
            .map((e) => e.title),
        isNot(contains('A Match with Me')));
  });

  testWidgets(
      'MangaPill: bookmark tap persists, history records chapter, '
      'resume exact, next chapter, Library, then removal cleans up',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => sl<ReaderPrefs>().setDirection('ltr'));

    // Open Berserk chapter 1, go to page 4 (index 3), bookmark it.
    await tester.pumpWidget(_readerPill());
    await _settle(tester);
    final pv = tester.widget<PageView>(find.byType(PageView));
    pv.controller!.jumpToPage(3);
    await _settle(tester);
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    expect(find.textContaining('pg 4/6'), findsWidgets);
    final toggle = find.byKey(const ValueKey('page-bookmark-toggle'));
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await _settle(tester);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    final marks = PageMarkStore()
        .marksFor(SourceId(_src), ShowId(_pillShow), ChapterId(_pillCh1));
    expect(marks.map((m) => m.page), [3]);
    expect(marks.single.bookmarked, isTrue);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_reader_bookmark_pill.png'));

    // Leave: history records Berserk at chapter 1, page 3 of 6.
    await _dispose(tester);
    final history = sl<ReadHistory>().recent(type: ProviderType.manga);
    expect(history.map((e) => e.title), contains('Berserk'));
    final entry = history.firstWhere((e) => e.title == 'Berserk');
    expect(entry.chapterNumber, 1);
    expect(entry.pos, 3);
    expect(entry.total, 6);
    expect(entry.type, ProviderType.manga);

    // Reopen: resume exact; next chapter (live id shape
    // 1-20002000/berserk-chapter-2) opens at its first page.
    await tester.pumpWidget(_readerPill());
    await _settle(tester);
    final pv2 = tester.widget<PageView>(find.byType(PageView));
    expect(pv2.controller!.page, closeTo(3, 0.01));
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    await tester.tap(
        find.widgetWithIcon(IconButton, Icons.skip_next_rounded));
    await _settle(tester);
    expect(find.textContaining('pg 1/5'), findsWidgets);
    await _dispose(tester);
    final afterNext = sl<ReadHistory>()
        .recent(type: ProviderType.manga)
        .firstWhere((e) => e.title == 'Berserk');
    expect(afterNext.chapterNumber, 2);

    // Library add/render, then remove Library + history cleanly.
    final item = MediaItem.fromJson({
      'id': _pillShow,
      'title': 'Berserk',
      'cover':
          'https://cdn.readdetectiveconan.com/file/mangapill/i/1.jpeg',
      'url': _pillShow,
      'type': 'manga',
      'sourceId': 'mangapill',
    });
    final library = MyListStore(SupabaseService(), () => null);
    await tester.runAsync(() => library.add(item));
    expect(library.contains(item), isTrue);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: const Text('Library')),
        body: ListView(children: [
          for (final e in library.all())
            ListTile(
              leading: const Icon(Icons.bookmark_rounded),
              title: Text(e.title),
              subtitle: Text('${e.sourceId} · manga · Chapter 2'),
            ),
        ]),
      ),
    ));
    await tester.pump();
    expect(find.text('Berserk'), findsOneWidget);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_library_bookmark_pill.png'));

    await tester.runAsync(() async {
      await library.remove(item);
      await sl<ReadHistory>().remove(SourceId(_src), ShowId(_pillShow));
    });
    expect(library.contains(item), isFalse);
    expect(
        sl<ReadHistory>()
            .recent(type: ProviderType.manga)
            .map((e) => e.title),
        isNot(contains('Berserk')));
  });

  testWidgets(
      'MangaSushi: bookmark tap persists, history records chapter, '
      'resume exact, next chapter, Library, then removal cleans up',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => sl<ReaderPrefs>().setDirection('ltr'));

    // Open Game of Familia chapter 1, go to page 4 (index 3), bookmark it.
    await tester.pumpWidget(_readerSushi());
    await _settle(tester);
    final pv = tester.widget<PageView>(find.byType(PageView));
    pv.controller!.jumpToPage(3);
    await _settle(tester);
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    expect(find.textContaining('pg 4/6'), findsWidgets);
    final toggle = find.byKey(const ValueKey('page-bookmark-toggle'));
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await _settle(tester);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    final marks = PageMarkStore()
        .marksFor(SourceId(_src), ShowId(_sushiShow), ChapterId(_sushiCh1));
    expect(marks.map((m) => m.page), [3]);
    expect(marks.single.bookmarked, isTrue);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_reader_bookmark_sushi.png'));

    // Leave: history records Game of Familia at chapter 1, page 3 of 6.
    await _dispose(tester);
    final history = sl<ReadHistory>().recent(type: ProviderType.manga);
    expect(history.map((e) => e.title), contains('Game of Familia: Kazoku Senki'));
    final entry = history.firstWhere((e) => e.title == 'Game of Familia: Kazoku Senki');
    expect(entry.chapterNumber, 1);
    expect(entry.pos, 3);
    expect(entry.total, 6);
    expect(entry.type, ProviderType.manga);

    // Reopen: resume exact; next chapter (live id shape
    // game-of-familia-kazoku-senki/chapter-2) opens at its first page.
    await tester.pumpWidget(_readerSushi());
    await _settle(tester);
    final pv2 = tester.widget<PageView>(find.byType(PageView));
    expect(pv2.controller!.page, closeTo(3, 0.01));
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    await tester.tap(
        find.widgetWithIcon(IconButton, Icons.skip_next_rounded));
    await _settle(tester);
    expect(find.textContaining('pg 1/5'), findsWidgets);
    await _dispose(tester);
    final afterNext = sl<ReadHistory>()
        .recent(type: ProviderType.manga)
        .firstWhere((e) => e.title == 'Game of Familia: Kazoku Senki');
    expect(afterNext.chapterNumber, 2);

    // Library add/render, then remove Library + history cleanly.
    final item = MediaItem.fromJson({
      'id': _sushiShow,
      'title': 'Game of Familia: Kazoku Senki',
      'cover':
          'https://mangasushi.org/wp-content/uploads/2022/01/game-obu.jpg',
      'url': _sushiShow,
      'type': 'manga',
      'sourceId': 'mangasushi',
    });
    final library = MyListStore(SupabaseService(), () => null);
    await tester.runAsync(() => library.add(item));
    expect(library.contains(item), isTrue);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: const Text('Library')),
        body: ListView(children: [
          for (final e in library.all())
            ListTile(
              leading: const Icon(Icons.bookmark_rounded),
              title: Text(e.title),
              subtitle: Text('${e.sourceId} · manga · Chapter 2'),
            ),
        ]),
      ),
    ));
    await tester.pump();
    expect(find.text('Game of Familia: Kazoku Senki'), findsOneWidget);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_library_bookmark_sushi.png'));

    await tester.runAsync(() async {
      await library.remove(item);
      await sl<ReadHistory>().remove(SourceId(_src), ShowId(_sushiShow));
    });
    expect(library.contains(item), isFalse);
    expect(
        sl<ReadHistory>()
            .recent(type: ProviderType.manga)
            .map((e) => e.title),
        isNot(contains('Game of Familia: Kazoku Senki')));
  });

  testWidgets(
      'MangaRead: bookmark tap persists, history records chapter, '
      'resume exact, next chapter, Library, then removal cleans up',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => sl<ReaderPrefs>().setDirection('ltr'));

    // Open One Piece chapter 1 (live title-suffixed id), page 4, bookmark.
    await tester.pumpWidget(_readerRead());
    await _settle(tester);
    final pv = tester.widget<PageView>(find.byType(PageView));
    pv.controller!.jumpToPage(3);
    await _settle(tester);
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    expect(find.textContaining('pg 4/6'), findsWidgets);
    final toggle = find.byKey(const ValueKey('page-bookmark-toggle'));
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await _settle(tester);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    final marks = PageMarkStore()
        .marksFor(SourceId(_src), ShowId(_readShow), ChapterId(_readCh1));
    expect(marks.map((m) => m.page), [3]);
    expect(marks.single.bookmarked, isTrue);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_reader_bookmark_read.png'));

    // Leave: history records One Piece at chapter 1, page 3 of 6.
    await _dispose(tester);
    final history = sl<ReadHistory>().recent(type: ProviderType.manga);
    expect(history.map((e) => e.title), contains('One Piece'));
    final entry = history.firstWhere((e) => e.title == 'One Piece');
    expect(entry.chapterNumber, 1);
    expect(entry.pos, 3);
    expect(entry.total, 6);
    expect(entry.type, ProviderType.manga);

    // Reopen: resume exact; next chapter (live id shape
    // one-piece/chapter-2-they-call-him-strawhat-luffy) first page.
    await tester.pumpWidget(_readerRead());
    await _settle(tester);
    final pv2 = tester.widget<PageView>(find.byType(PageView));
    expect(pv2.controller!.page, closeTo(3, 0.01));
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    await tester.tap(
        find.widgetWithIcon(IconButton, Icons.skip_next_rounded));
    await _settle(tester);
    expect(find.textContaining('pg 1/5'), findsWidgets);
    await _dispose(tester);
    final afterNext = sl<ReadHistory>()
        .recent(type: ProviderType.manga)
        .firstWhere((e) => e.title == 'One Piece');
    expect(afterNext.chapterNumber, 2);

    // Library add/render, then remove Library + history cleanly.
    final item = MediaItem.fromJson({
      'id': _readShow,
      'title': 'One Piece',
      'cover':
          'https://www.mangaread.org/wp-content/uploads/2019/10/444.gif',
      'url': _readShow,
      'type': 'manga',
      'sourceId': 'mangaread',
    });
    final library = MyListStore(SupabaseService(), () => null);
    await tester.runAsync(() => library.add(item));
    expect(library.contains(item), isTrue);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: const Text('Library')),
        body: ListView(children: [
          for (final e in library.all())
            ListTile(
              leading: const Icon(Icons.bookmark_rounded),
              title: Text(e.title),
              subtitle: Text('${e.sourceId} · manga · Chapter 2'),
            ),
        ]),
      ),
    ));
    await tester.pump();
    expect(find.text('One Piece'), findsOneWidget);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_library_bookmark_read.png'));

    await tester.runAsync(() async {
      await library.remove(item);
      await sl<ReadHistory>().remove(SourceId(_src), ShowId(_readShow));
    });
    expect(library.contains(item), isFalse);
    expect(
        sl<ReadHistory>()
            .recent(type: ProviderType.manga)
            .map((e) => e.title),
        isNot(contains('One Piece')));
  });

  testWidgets(
      'MangaFreak: bookmark tap persists, history records chapter, '
      'resume exact, next chapter, Library, then removal cleans up',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => sl<ReaderPrefs>().setDirection('ltr'));

    // Open One Piece chapter 1 (live Read1_One_Piece_1 id), page 4, bookmark.
    await tester.pumpWidget(_readerFreak());
    await _settle(tester);
    final pv = tester.widget<PageView>(find.byType(PageView));
    pv.controller!.jumpToPage(3);
    await _settle(tester);
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    expect(find.textContaining('pg 4/6'), findsWidgets);
    final toggle = find.byKey(const ValueKey('page-bookmark-toggle'));
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await _settle(tester);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    final marks = PageMarkStore()
        .marksFor(SourceId(_src), ShowId(_freakShow), ChapterId(_freakCh1));
    expect(marks.map((m) => m.page), [3]);
    expect(marks.single.bookmarked, isTrue);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_reader_bookmark_freak.png'));

    // Leave: history records One Piece at chapter 1, page 3 of 6.
    await _dispose(tester);
    final history = sl<ReadHistory>().recent(type: ProviderType.manga);
    expect(history.map((e) => e.title), contains('One Piece'));
    final entry = history.firstWhere((e) => e.title == 'One Piece');
    expect(entry.chapterNumber, 1);
    expect(entry.pos, 3);
    expect(entry.total, 6);
    expect(entry.type, ProviderType.manga);

    // Reopen: resume exact; next chapter (live id shape
    // Read1_One_Piece_2) first page.
    await tester.pumpWidget(_readerFreak());
    await _settle(tester);
    final pv2 = tester.widget<PageView>(find.byType(PageView));
    expect(pv2.controller!.page, closeTo(3, 0.01));
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    await tester.tap(
        find.widgetWithIcon(IconButton, Icons.skip_next_rounded));
    await _settle(tester);
    expect(find.textContaining('pg 1/5'), findsWidgets);
    await _dispose(tester);
    final afterNext = sl<ReadHistory>()
        .recent(type: ProviderType.manga)
        .firstWhere((e) => e.title == 'One Piece');
    expect(afterNext.chapterNumber, 2);

    // Library add/render, then remove Library + history cleanly.
    final item = MediaItem.fromJson({
      'id': _freakShow,
      'title': 'One Piece',
      'cover':
          'https://images.mangafreak.me/manga_images/one_piece.jpg',
      'url': _freakShow,
      'type': 'manga',
      'sourceId': 'mangafreak',
    });
    final library = MyListStore(SupabaseService(), () => null);
    await tester.runAsync(() => library.add(item));
    expect(library.contains(item), isTrue);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: const Text('Library')),
        body: ListView(children: [
          for (final e in library.all())
            ListTile(
              leading: const Icon(Icons.bookmark_rounded),
              title: Text(e.title),
              subtitle: Text('${e.sourceId} · manga · Chapter 2'),
            ),
        ]),
      ),
    ));
    await tester.pump();
    expect(find.text('One Piece'), findsOneWidget);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_library_bookmark_freak.png'));

    await tester.runAsync(() async {
      await library.remove(item);
      await sl<ReadHistory>().remove(SourceId(_src), ShowId(_freakShow));
    });
    expect(library.contains(item), isFalse);
    expect(
        sl<ReadHistory>()
            .recent(type: ProviderType.manga)
            .map((e) => e.title),
        isNot(contains('One Piece')));
  });

  testWidgets(
      'Mgeko: bookmark tap persists, history records chapter, '
      'resume exact, next chapter, Library, then removal cleans up',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => sl<ReaderPrefs>().setDirection('ltr'));

    // Open Astral Pet Store chapter 1 (live chapter-1 id), page 4,
    // bookmark it.
    await tester.pumpWidget(_readerMgeko());
    await _settle(tester);
    final pv = tester.widget<PageView>(find.byType(PageView));
    pv.controller!.jumpToPage(3);
    await _settle(tester);
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    expect(find.textContaining('pg 4/6'), findsWidgets);
    final toggle = find.byKey(const ValueKey('page-bookmark-toggle'));
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await _settle(tester);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    final marks = PageMarkStore()
        .marksFor(SourceId(_src), ShowId(_mgekoShow), ChapterId(_mgekoCh1));
    expect(marks.map((m) => m.page), [3]);
    expect(marks.single.bookmarked, isTrue);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_reader_bookmark_mgeko.png'));

    // Leave: history records Astral Pet Store at chapter 1, page 3 of 6.
    await _dispose(tester);
    final history = sl<ReadHistory>().recent(type: ProviderType.manga);
    expect(history.map((e) => e.title), contains('Astral Pet Store'));
    final entry = history.firstWhere((e) => e.title == 'Astral Pet Store');
    expect(entry.chapterNumber, 1);
    expect(entry.pos, 3);
    expect(entry.total, 6);
    expect(entry.type, ProviderType.manga);

    // Reopen: resume exact; next chapter (live id shape
    // astral-pet-store-chapter-2-eng-li) first page.
    await tester.pumpWidget(_readerMgeko());
    await _settle(tester);
    final pv2 = tester.widget<PageView>(find.byType(PageView));
    expect(pv2.controller!.page, closeTo(3, 0.01));
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    await tester.tap(
        find.widgetWithIcon(IconButton, Icons.skip_next_rounded));
    await _settle(tester);
    expect(find.textContaining('pg 1/5'), findsWidgets);
    await _dispose(tester);
    final afterNext = sl<ReadHistory>()
        .recent(type: ProviderType.manga)
        .firstWhere((e) => e.title == 'Astral Pet Store');
    expect(afterNext.chapterNumber, 2);

    // Library add/render, then remove Library + history cleanly.
    final item = MediaItem.fromJson({
      'id': _mgekoShow,
      'title': 'Astral Pet Store',
      'cover':
          'https://imgsrv5.com/avatar/288x412/media/manga_covers/astral-pet-store.jpeg',
      'url': _mgekoShow,
      'type': 'manga',
      'sourceId': 'mgeko',
    });
    final library = MyListStore(SupabaseService(), () => null);
    await tester.runAsync(() => library.add(item));
    expect(library.contains(item), isTrue);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: const Text('Library')),
        body: ListView(children: [
          for (final e in library.all())
            ListTile(
              leading: const Icon(Icons.bookmark_rounded),
              title: Text(e.title),
              subtitle: Text('${e.sourceId} · manga · Chapter 2'),
            ),
        ]),
      ),
    ));
    await tester.pump();
    expect(find.text('Astral Pet Store'), findsOneWidget);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_library_bookmark_mgeko.png'));

    await tester.runAsync(() async {
      await library.remove(item);
      await sl<ReadHistory>().remove(SourceId(_src), ShowId(_mgekoShow));
    });
    expect(library.contains(item), isFalse);
    expect(
        sl<ReadHistory>()
            .recent(type: ProviderType.manga)
            .map((e) => e.title),
        isNot(contains('Astral Pet Store')));
  });

  testWidgets(
      'Comizy: bookmark tap persists, history records chapter, '
      'resume exact, next chapter, Library, then removal cleans up',
      (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() => sl<ReaderPrefs>().setDirection('ltr'));

    // Open Astral Pet Store chapter 1 (live chapter-1 id), page 4,
    // bookmark it.
    await tester.pumpWidget(_readerComizy());
    await _settle(tester);
    final pv = tester.widget<PageView>(find.byType(PageView));
    pv.controller!.jumpToPage(3);
    await _settle(tester);
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    expect(find.textContaining('pg 4/6'), findsWidgets);
    final toggle = find.byKey(const ValueKey('page-bookmark-toggle'));
    expect(toggle, findsOneWidget);
    await tester.tap(toggle);
    await _settle(tester);
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)));
    final marks = PageMarkStore()
        .marksFor(SourceId(_src), ShowId(_comizyShow), ChapterId(_comizyCh1));
    expect(marks.map((m) => m.page), [3]);
    expect(marks.single.bookmarked, isTrue);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_reader_bookmark_comizy.png'));

    // Leave: history records Astral Pet Store at chapter 1, page 3 of 6.
    await _dispose(tester);
    final history = sl<ReadHistory>().recent(type: ProviderType.manga);
    expect(history.map((e) => e.title), contains('Astral Pet Store'));
    final entry = history.firstWhere((e) => e.title == 'Astral Pet Store');
    expect(entry.chapterNumber, 1);
    expect(entry.pos, 3);
    expect(entry.total, 6);
    expect(entry.type, ProviderType.manga);

    // Reopen: resume exact; next chapter (live id shape
    // astral-pet-store/chapter-2) first page.
    await tester.pumpWidget(_readerComizy());
    await _settle(tester);
    final pv2 = tester.widget<PageView>(find.byType(PageView));
    expect(pv2.controller!.page, closeTo(3, 0.01));
    await tester.tapAt(const Offset(400, 600));
    await _settle(tester);
    await tester.tap(
        find.widgetWithIcon(IconButton, Icons.skip_next_rounded));
    await _settle(tester);
    expect(find.textContaining('pg 1/5'), findsWidgets);
    await _dispose(tester);
    final afterNext = sl<ReadHistory>()
        .recent(type: ProviderType.manga)
        .firstWhere((e) => e.title == 'Astral Pet Store');
    expect(afterNext.chapterNumber, 2);

    // Library add/render, then remove Library + history cleanly.
    final item = MediaItem.fromJson({
      'id': _comizyShow,
      'title': 'Astral Pet Store',
      'cover':
          'https://rx.comizy.io/covers/9ca7f03df376.webp',
      'url': _comizyShow,
      'type': 'manga',
      'sourceId': 'comizy',
    });
    final library = MyListStore(SupabaseService(), () => null);
    await tester.runAsync(() => library.add(item));
    expect(library.contains(item), isTrue);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        backgroundColor: AppColors.bg,
        appBar: AppBar(title: const Text('Library')),
        body: ListView(children: [
          for (final e in library.all())
            ListTile(
              leading: const Icon(Icons.bookmark_rounded),
              title: Text(e.title),
              subtitle: Text('${e.sourceId} · manga · Chapter 2'),
            ),
        ]),
      ),
    ));
    await tester.pump();
    expect(find.text('Astral Pet Store'), findsOneWidget);
    await expectLater(find.byType(MaterialApp),
        matchesGoldenFile('goldens/manga_library_bookmark_comizy.png'));

    await tester.runAsync(() async {
      await library.remove(item);
      await sl<ReadHistory>().remove(SourceId(_src), ShowId(_comizyShow));
    });
    expect(library.contains(item), isFalse);
    expect(
        sl<ReadHistory>()
            .recent(type: ProviderType.manga)
            .map((e) => e.title),
        isNot(contains('Astral Pet Store')));
  });
}
