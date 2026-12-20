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
import 'package:hutatsu/core/reading/page_mark_store.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/repository/source_repository.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/downloads/chapter_downloads_screen.dart';
import 'package:hutatsu/l10n/app_localizations.dart';

/// Rantai komik P0 RB2 isi ulang 2 (Helium): unduh chapter manga
/// → halaman offline terbaca dari disk → hapus bersih, plus
/// bookmark halaman + history baca komik.
///
/// Jujur cakupan: provider MangaDex bawaan ada di branch RB3
/// plantain, belum di branch Helium ini, dan jaringan Helium ke
/// api.mangadex.org reset (laporan RB2 sebelumnya) — jadi halaman
/// di sini dari fake repo/adapter berbentuk PageImage MangaDex
/// (URL gambar + header), bukan klaim unduh MangaDex nyata.
/// Yang dibuktikan: mesin unduh/offline/hapus/bookmark/history
/// aplikasi sendiri bekerja ujung-ke-ujung.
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
        url: WebUrl('https://uploads.mangadex.org/data/hash/page$i.jpg'),
        headers: const {'Referer': 'https://mangadex.org/'},
      ),
  ];
}

class _PageAdapter implements HttpClientAdapter {
  final requested = <String>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, _, _) async {
    requested.add(o.uri.toString());
    final n = int.parse(o.uri.pathSegments.last[4]);
    return ResponseBody.fromBytes(
      Uint8List.fromList(List<int>.filled(n * 10, n)),
      200,
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late ChapterDownloadStore store;
  late _PageAdapter adapter;
  late ChapterDownloader downloader;

  const sourceId = SourceId('mangadex');
  const chapterUrl = 'https://mangadex.org/chapter/abc-123';

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('komik_offline_p0_rb2');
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
    store = ChapterDownloadStore();
    adapter = _PageAdapter();
    final dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 2)));
    dio.httpClientAdapter = adapter;
    downloader = ChapterDownloader(_FakeMangaRepo(), store, dio: dio);
  });

  tearDown(() async {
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

  Future<ChapterDownload> downloadChapter() async {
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
  }

  test('unduh chapter manga → offline terbaca → hapus bersih', () async {
    final rec = await downloadChapter();
    expect(rec.status, ChapterDownloadStatus.done);
    expect(store.isDownloaded(sourceId, ChapterUrl(chapterUrl)), isTrue);
    expect(adapter.requested, hasLength(3));

    // Offline: halaman dari disk, urut, isi utuh — tanpa jaringan.
    final paths = await store.localPages(rec);
    expect(paths, hasLength(3));
    for (var i = 0; i < 3; i++) {
      final bytes = await File(paths[i]).readAsBytes();
      expect(bytes, hasLength((i + 1) * 10));
      expect(bytes.every((b) => b == i + 1), isTrue);
    }

    // Satu halaman hilang dari disk: chapter berlubang tidak
    // disajikan sebagai offline (repository jatuh ke jaringan).
    await File(paths[1]).delete();
    expect(await store.localPages(rec), isEmpty);

    // Hapus: record + berkas sisa bersih.
    expect(await store.remove(rec.id), isTrue);
    expect(store.get(rec.id), isNull);
    expect(store.isDownloaded(sourceId, ChapterUrl(chapterUrl)), isFalse);
    expect(await File(paths[0]).exists(), isFalse);
    expect(await File(paths[2]).exists(), isFalse);
  });

  test('bookmark halaman + history baca komik tersimpan & terbaca', () async {
    final marks = PageMarkStore();
    expect(
      await marks.toggleBookmark(
        sourceId,
        ShowId('show-1'),
        ChapterId('ch1'),
        2,
        nowMs: 1000,
      ),
      isTrue,
    );
    var saved = marks.marksFor(sourceId, ShowId('show-1'), ChapterId('ch1'));
    expect(saved, hasLength(1));
    expect(saved.single.page, 2);
    expect(saved.single.bookmarked, isTrue);

    final history = ReadHistory(SupabaseService(), () => null);
    await history.save(
      ReadEntry(
        sourceId: sourceId,
        showId: ShowId('show-1'),
        title: 'Komik Uji',
        chapterId: ChapterId('ch1'),
        chapterNumber: 1,
        chapterUrl: ChapterUrl(chapterUrl),
        pos: 1,
        total: 3,
        updatedMs: 2000,
        type: ProviderType.manga,
      ),
      flush: true,
    );
    final recent = history.recent(type: ProviderType.manga);
    expect(recent, hasLength(1));
    expect(recent.single.title, 'Komik Uji');
    expect(recent.single.pos, 1);
    // History novel tidak tercampur komik.
    expect(history.recent(type: ProviderType.novel), isEmpty);

    // Bookmark dilepas lagi: bersih.
    await marks.toggleBookmark(sourceId, ShowId('show-1'), ChapterId('ch1'), 2);
    saved = marks.marksFor(sourceId, ShowId('show-1'), ChapterId('ch1'));
    expect(saved, isEmpty);
  });

  testWidgets('layar unduhan komik tampil + golden', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final rec = await tester.runAsync(downloadChapter);
    expect(rec!.status, ChapterDownloadStatus.done);
    if (!sl.isRegistered<ChapterDownloadStore>()) {
      sl.registerSingleton<ChapterDownloadStore>(store);
      addTearDown(() => sl.unregister<ChapterDownloadStore>());
    }
    if (!sl.isRegistered<ChapterDownloader>()) {
      sl.registerSingleton<ChapterDownloader>(downloader);
      addTearDown(() => sl.unregister<ChapterDownloader>());
    }
    await tester.pumpWidget(
      const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ChapterDownloadsScreen(mode: ContentMode.manga),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Komik Uji'), findsWidgets);
    await expectLater(
      find.byType(ChapterDownloadsScreen),
      matchesGoldenFile('goldens/komik_unduhan_p0_rb2.png'),
    );
  });
}
