import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:hutatsu/core/download/chapter_download_store.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/reading/read_history.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/supabase/supabase_service.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';
import 'package:hutatsu/features/sources/novel_chapter_offline.dart';

/// P0 RB2 isi ulang 5: unduh chapter NovelBin -> baca offline ->
/// bookmark/history -> hapus. HTML fixture meniru NovelBin asli;
/// bukti teks nyata dari website di laporan, bukan fixture ini.
void main() {
  testWidgets('unduh chapter novel -> offline -> bookmark/history -> hapus',
      (tester) async {
    late Directory dir;
    await tester.runAsync(() async {
      dir = await Directory.systemTemp.createTemp('novel-offline-rb2');
      Hive.init(dir.path);
      await ChapterDownloadStore.init();
      await ReadStore.init();
      await ReadHistory.init();
    });
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => dir.path,
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var chapterFetches = 0;
    var networkDown = false;
    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        if (networkDown) {
          return HutatsuExtHttpResponse(
            statusCode: 404,
            body: '',
            finalUrl: url,
          );
        }
        final body = switch (url.path) {
          '/' =>
            '<html><body><a href="https://novelbin.com/b/buku-a" '
                'title="Buku A"></a></body></html>',
          '/b/buku-a' =>
            '<html><body><h1>Buku A</h1>'
                '<div data-novel-id="buku-a"></div>'
                '<div class="desc-text">Sinopsis buku A.</div>'
                '</body></html>',
          '/ajax/chapter-archive' =>
            '<html><body>'
                '<a href="https://novelbin.com/b/buku-a/chapter-1-awal">'
                '<span class="chapter-title">Chapter 1: Awal</span></a>'
                '</body></html>',
          '/b/buku-a/chapter-1-awal' => () {
              chapterFetches++;
              return '<html><head><title>Chapter 1</title></head><body>'
                  '<div id="chr-content"><p>Paragraf offline pertama.</p>'
                  '<p>Paragraf &amp; kedua &lt;uji&gt;.</p></div>'
                  '</body></html>';
            }(),
          _ => '',
        };
        return HutatsuExtHttpResponse(
          statusCode: body.isEmpty ? 404 : 200,
          body: body,
          finalUrl: url,
        );
      },
    );
    final store = ChapterDownloadStore();
    final readStore = ReadStore();
    final history = ReadHistory(SupabaseService(), () => null);
    final offline = NovelChapterOffline(
      store: store,
      readStore: readStore,
      readHistory: history,
    );
    final site = hutatsuNovelSites.single;
    final chapter = HutatsuNovelChapter(
      title: 'Chapter 1: Awal',
      url: Uri.parse('https://novelbin.com/b/buku-a/chapter-1-awal'),
    );

    Future<void> settleReal() async {
      for (var i = 0; i < 30; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    await tester.pumpWidget(
      MaterialApp(
        home: NovelCatalogScreen(site: site, client: client, offline: offline),
      ),
    );
    await settleReal();
    await tester.tap(find.text('Buku A'));
    await settleReal();
    expect(find.text('Chapter 1: Awal'), findsOneWidget);
    expect(offline.isDownloaded(site, chapter), isFalse);

    // Unduh dari daftar chapter.
    await tester.tap(
      find.byKey(const ValueKey(
        'novel-dl-https://novelbin.com/b/buku-a/chapter-1-awal',
      )),
    );
    await settleReal();
    expect(chapterFetches, 1);
    expect(offline.isDownloaded(site, chapter), isTrue);
    expect(find.byIcon(Icons.download_done_rounded), findsOneWidget);

    // Jaringan mati: reader harus membaca dari unduhan, nol fetch baru.
    networkDown = true;
    await tester.tap(find.text('Chapter 1: Awal'));
    await settleReal();
    expect(chapterFetches, 1);
    expect(find.text('Paragraf offline pertama.'), findsOneWidget);
    expect(find.text('Paragraf & kedua <uji>.'), findsOneWidget);
    expect(find.textContaining('Offline — dari unduhan'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/novel_offline_reader_p0_rb2.png'),
    );

    // Bookmark di-tap di reader + history novel tercatat.
    await tester.tap(find.byKey(const ValueKey('novel-bookmark')));
    await settleReal();
    final item = HutatsuNovelItem(
      title: 'Buku A',
      slug: 'buku-a',
      detailUrl: Uri.parse('https://novelbin.com/b/buku-a'),
      coverUrl: null,
    );
    expect(offline.isBookmarked(site, item, chapter), isTrue);
    final recent = history.recent(type: ProviderType.novel);
    expect(recent, isNotEmpty);
    expect(recent.first.title, 'Buku A');
    expect(recent.first.chapterUrl, chapter.url.toString());

    // Hapus unduhan dari reader; record + berkas hilang.
    await tester.tap(find.byKey(const ValueKey('novel-reader-dl')));
    await settleReal();
    expect(offline.isDownloaded(site, chapter), isFalse);
    expect(store.all(), isEmpty);
    expect(
      await tester.runAsync(() => offline.offlineParagraphs(site, chapter)),
      isNull,
    );
  });

  test('paragraf html round-trip escape', () {
    const paragraphs = ['A & B <c>', 'Baris "kutip"'];
    expect(
      novelParagraphsFromHtml(novelParagraphsToHtml(paragraphs)),
      paragraphs,
    );
  });
}
