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
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/provider/cloudstream_manager.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/routing/app_routes.dart';
import 'package:hutatsu/core/state/active_source_cubit.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/downloads/chapter_downloads_screen.dart';
import 'package:hutatsu/features/reader/manga_reader_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// Rantai komik P0 RB2 isi ulang 3 (Helium): unduh chapter →
/// layar unduhan → ketuk chapter → reader membuka halaman OFFLINE
/// dari disk → history tercatat → kembali → hapus bersih.
///
/// Repository reader sengaja TANPA provider terdaftar untuk sumber
/// ini: kalau jalur offline tidak menang, reader gagal membuka
/// chapter — jadi hijau di sini membuktikan offline, bukan jaringan.
/// Jujur cakupan: egress Helium ke api.mangadex.org/novelbin 000
/// (Daytona offline), halaman dari adapter fake berbentuk MangaDex;
/// unduh MangaDex nyata = gerbang merge RB3 + perangkat.
class _FakeMangaRepo implements SourceRepository {
  @override
  noSuchMethod(Invocation i) => super.noSuchMethod(i);

  @override
  Future<bool> ensureSourceLoaded(SourceId sourceId) async => true;

  @override
  Future<List<PageImage>> pages(
    ChapterUrl chapterUrl, {
    SourceId? sourceId,
  }) async => [
    for (var i = 1; i <= 3; i++)
      PageImage(
        url: WebUrl('https://uploads.mangadex.org/data/hash/page$i.png'),
        headers: const {'Referer': 'https://mangadex.org/'},
      ),
  ];
}

class _PngAdapter implements HttpClientAdapter {
  static final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8Xw8AAwMCAO+ip1sAAAAASUVORK5CYII=',
  );

  @override
  Future<ResponseBody> fetch(RequestOptions o, _, _) async =>
      ResponseBody.fromBytes(Uint8List.fromList(_png), 200);

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late ChapterDownloadStore store;
  late ChapterDownloader downloader;
  late ReadHistory history;

  const sourceId = SourceId('mangadex');
  const chapterUrl = 'https://mangadex.org/chapter/abc-123';

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('komik_reader_p0_rb2');
    TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => dir.path,
        );
    Hive.init(dir.path);
    await ChapterDownloadStore.init();
    await DownloadPrefs.init();
    await ReadStore.init();
    await ReadHistory.init();
    await ReaderPrefs.init();
    store = ChapterDownloadStore();
    history = ReadHistory(SupabaseService(), () => null);
    final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 2)));
    dio.httpClientAdapter = _PngAdapter();
    downloader = ChapterDownloader(_FakeMangaRepo(), store, dio: dio);
    sl.registerSingleton<ChapterDownloadStore>(store);
    sl.registerSingleton<ChapterDownloader>(downloader);
    sl.registerSingleton<ReadStore>(ReadStore());
    sl.registerSingleton<ReadHistory>(history);
    sl.registerSingleton<ReaderPrefs>(ReaderPrefs());
    // Repository reader produksi tanpa provider apa pun terdaftar.
    sl.registerSingleton<SourceRepository>(
      SourceRepository(
        manager: ProviderManager(dio: Dio()),
        csManager: CloudStreamManager(),
        aniManager: AniyomiManager(),
        activeSource: ActiveSourceCubit(),
        prefs: PlaybackPrefs(),
      ),
    );
  });

  tearDown(() async {
    await sl.reset();
    for (final box in [
      ChapterDownloadStore.boxName,
      DownloadPrefs.boxName,
      ReadStore.boxName,
      ReadHistory.boxName,
      ReadHistory.syncMetaBox,
    ]) {
      if (Hive.isBoxOpen(box)) await Hive.deleteBoxFromDisk(box);
    }
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  testWidgets(
    'unduhan komik → ketuk chapter → reader offline → history → hapus',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      final rec = await tester.runAsync(() async {
        final id = ChapterDownload.idFor(sourceId, ChapterUrl(chapterUrl));
        await downloader.enqueue(
          chapter: Episode(
            id: EntityId('ch1'),
            title: 'Chapter 1',
            url: WebUrl(chapterUrl),
            number: 1,
          ),
          sourceId: sourceId,
          showId: ShowId('show-1'),
          showTitle: 'Komik Uji',
          mode: ContentMode.manga,
        );
        for (var i = 0; i < 400; i++) {
          if (!downloader.isBusy(EntityId(id))) break;
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
        return store.get(EntityId(id))!;
      });
      expect(rec!.status, ChapterDownloadStatus.done);
      final dbg = await tester.runAsync(() => sl<SourceRepository>().pages(ChapterUrl(chapterUrl), sourceId: sourceId)); expect(dbg, hasLength(3), reason: "repository offline menang tanpa provider");

      await tester.pumpWidget(
        MaterialApp(
          onGenerateRoute: AppRoutes.onGenerateRoute,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const ChapterDownloadsScreen(mode: ContentMode.manga),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 1500));
      expect(find.textContaining('Komik Uji'), findsWidgets);

      // Perluas grup judul bila chapter belum tampil, lalu ketuk chapter.
      if (find.text('Chapter 1').evaluate().isEmpty) {
        await tester.tap(find.textContaining('Komik Uji').first);
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 1500));
      }
      expect(find.text('Chapter 1'), findsWidgets);
      await tester.tap(find.text('Chapter 1').first);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      // Reader terbuka dari unduhan (offline; repo tanpa provider).
      expect(find.byType(MangaReaderScreen), findsOneWidget);
      for (var i = 0; i < 20; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
        await tester.pump(const Duration(milliseconds: 50));
      }

      // Kembali: history baca komik tercatat dari sesi reader.
      await tester.runAsync(() async {
        await tester.pumpWidget(const SizedBox());
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      final recent = history.recent(type: ProviderType.manga);
      expect(recent, isNotEmpty);
      expect(recent.first.title, 'Komik Uji');

      // Hapus dari store (tombol hapus tile = jalur yang sama):
      // record + berkas bersih.
      final paths = await tester.runAsync(() => store.localPages(rec));
      expect(paths, hasLength(3));
      final removed = await tester.runAsync(() => store.remove(rec.id));
      expect(removed, isTrue);
      expect(store.get(rec.id), isNull);
      for (final p in paths!) {
        expect(await tester.runAsync(() => File(p).exists()), isFalse);
      }
    },
  );
}
