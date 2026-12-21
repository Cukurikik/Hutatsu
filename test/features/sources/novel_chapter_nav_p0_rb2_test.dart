import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// P0 RB2 isi ulang 9: chapter slug typo situs tidak hilang +
/// navigasi daftar chapter detail (filter/urutan/lompat terbaru).
/// Fixture meniru arsip NovelBin asli (probe live 21 Des 2026:
/// Shadow Slave 3.276 chapter, slug `chatper-276`,
/// `chaoter-2843`, `translate` = Chapter 2244); bukti data
/// nyata di laporan, bukan di fixture ini.
void main() {
  test('parser chapter menerima slug typo berlabel Chapter', () {
    final chapters = parseNovelBinChapters(
      '<html><body>'
      '<a href="https://novelbin.com/b/buku-a/chapter-1-awal">'
      '<span class="chapter-title">Chapter 1 Awal</span></a>'
      '<a href="https://novelbin.com/b/buku-a/chatper-2-dua">'
      '<span class="chapter-title">Chapter 2 Dua</span></a>'
      '<a href="https://novelbin.com/b/buku-a/translate">'
      '<span class="chapter-title">Chapter 3 Tiga</span></a>'
      '<a href="https://novelbin.com/b/buku-a/translate">'
      '<span class="chapter-title">Chapter 3 Tiga</span></a>'
      '<a href="https://novelbin.com/b/buku-a/ulasan">Ulasan</a>'
      '<a href="https://novelbin.com/b/buku-a">Buku A</a>'
      '</body></html>',
      Uri.parse('https://novelbin.com/'),
    );
    expect(chapters.map((c) => c.title), [
      'Chapter 1 Awal',
      'Chapter 2 Dua',
      'Chapter 3 Tiga',
    ]);
  });

  testWidgets('detail: filter chapter, urutan terbaru, lompat terbaru',
      (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final archive = StringBuffer('<html><body>');
    for (var i = 1; i <= 30; i++) {
      archive.write(
        '<a href="https://novelbin.com/b/buku-a/chapter-$i-judul-$i">'
        '<span class="chapter-title">Chapter $i: Judul $i</span></a>',
      );
    }
    archive.write('</body></html>');

    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        final chapterMatch =
            RegExp(r'^/b/buku-a/chapter-(\d+)-').firstMatch(url.path);
        final body = switch (url.path) {
          '/' =>
            '<html><body>'
                '<a href="https://novelbin.com/b/buku-a" title="Buku A">'
                '</a></body></html>',
          '/b/buku-a' =>
            '<html><body><h1>Buku A</h1>'
                '<div data-novel-id="buku-a"></div>'
                '<div class="desc-text">Sinopsis buku A.</div>'
                '</body></html>',
          '/ajax/chapter-archive' => archive.toString(),
          _ when chapterMatch != null =>
            '<html><head><title>Chapter ${chapterMatch.group(1)}</title>'
                '</head><body><div id="chr-content">'
                '<p>Isi chapter ${chapterMatch.group(1)}.</p>'
                '</div></body></html>',
          _ => '',
        };
        return HutatsuExtHttpResponse(
          statusCode: body.isEmpty ? 404 : 200,
          body: body,
          finalUrl: url,
        );
      },
    );

    await tester.pumpWidget(
      MaterialApp(
        home: NovelCatalogScreen(site: hutatsuNovelSites.single, client: client),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buku A'));
    await tester.pumpAndSettle();
    expect(find.text('Chapter (30)'), findsOneWidget);
    expect(find.text('Chapter 1: Judul 1'), findsOneWidget);

    // Filter nomor: hanya chapter yang cocok tampil.
    await tester.enterText(
      find.byKey(const ValueKey('novel-chapter-filter')),
      '27',
    );
    await tester.pumpAndSettle();
    expect(find.text('Chapter 27: Judul 27'), findsOneWidget);
    expect(find.text('Chapter 26: Judul 26'), findsNothing);
    expect(find.text('Menampilkan 1 dari 30 chapter'), findsOneWidget);

    // Filter tanpa hasil jujur, bukan daftar kosong diam.
    await tester.enterText(
      find.byKey(const ValueKey('novel-chapter-filter')),
      'zzzqqq',
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Tidak ada chapter yang cocok dengan "zzzqqq".'),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('novel-chapter-filter')),
      '',
    );
    await tester.pumpAndSettle();

    // Urutan terbaru dulu: chapter 30 di baris pertama.
    await tester.tap(find.byKey(const ValueKey('novel-chapter-order')));
    await tester.pumpAndSettle();
    expect(find.text('Chapter 30: Judul 30'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/novel_chapter_nav_p0_rb2.png'),
    );

    // Lompat chapter terbaru membuka indeks asli terakhir;
    // Sebelumnya dari sana = chapter 29 (bukan tebakan URL).
    await tester.tap(find.byKey(const ValueKey('novel-chapter-latest')));
    await tester.pumpAndSettle();
    expect(find.text('Isi chapter 30.'), findsOneWidget);
    await tester.tap(find.text('Sebelumnya'));
    await tester.pumpAndSettle();
    expect(find.text('Isi chapter 29.'), findsOneWidget);
  });
}
