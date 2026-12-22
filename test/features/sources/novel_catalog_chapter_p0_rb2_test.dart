import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// Chapter terakhir kartu katalog novel P0 RB2 isi ulang 28:
/// baris `list-new .row .col-chap a span.chr-text` NovelBin
/// menyatakan chapter terakhir (probe live 21 Des 2026 dari
/// lime: "Chapter 150: New Characters." 4 minutes ago); seksi
/// top `.item` hanya cover+judul. Fixture meniru bentuk
/// aslinya; bukti data nyata di laporan, bukan di fixture.
const _catalogHtml = '''
<html><body>
<div class="index-novel">
  <div class="item top-1"><a href="https://novelbin.com/b/buku-a"
      title="Buku A"><img src="https://images.novelbin.com/novel_150_223/buku-a.jpg"
      alt="Buku A"><div class="title"><h3>Buku A</h3></div></a></div>
  <div class="item top-2"><a href="https://novelbin.com/b/buku-b"
      title="Buku B"><img src="https://images.novelbin.com/novel_150_223/buku-b.jpg"
      alt="Buku B"><div class="title"><h3>Buku B</h3></div></a></div>
</div>
<div class="list list-novel list-new"><div class="list index-novel">
  <div class="row" itemscope="">
    <div class="col-xs-9 col-sm-6 col-md-5 col-title"><h3>
      <a href="https://novelbin.com/b/buku-a" title="Buku A">Buku A</a></h3></div>
    <div class="hidden-xs col-sm-3 col-md-3 col-genre text-ccc">
      <a href="https://novelbin.com/genre/action">Action</a></div>
    <div class="col-xs-3 col-sm-3 col-md-2 col-chap text-info">
      <a href="https://novelbin.com/b/buku-a/chapter-150-baru"
          title="Chapter 150: Baru."><span class="chr-text chapter-title">
          Chapter 150: Baru.</span></a></div>
    <div class="hidden-xs hidden-sm col-md-2 col-time text-ccc">4 minutes ago</div>
  </div>
  <div class="row" itemscope="">
    <div class="col-xs-9 col-sm-6 col-md-5 col-title"><h3>
      <a href="https://novelbin.com/b/buku-c" title="Buku C">Buku C</a></h3></div>
    <div class="col-xs-3 col-sm-3 col-md-2 col-chap text-info">
      <a href="https://novelbin.com/b/buku-c/chapter-7-tujuh"
          title="Chapter 7: Tujuh"><span class="chr-text chapter-title">
          Chapter 7: Tujuh</span></a></div>
  </div>
</div></div>
</body></html>''';

void main() {
  test('parser katalog: chapter terakhir baris digabung, top kosong jujur', () {
    final items = parseNovelBinCatalog(
      _catalogHtml,
      Uri.parse('https://novelbin.com/'),
    );
    expect(items.map((e) => e.slug), ['buku-a', 'buku-b', 'buku-c']);
    expect(items[0].latestChapter, 'Chapter 150: Baru.');
    expect(items[0].coverUrl, isNotNull);
    expect(items[1].latestChapter, isNull);
    expect(items[2].latestChapter, 'Chapter 7: Tujuh');    // Baris tanpa <img> cover tetap null jujur (isi 28).
    expect(items[2].coverUrl, isNull);
  });

  testWidgets('kartu katalog tampil chapter terakhir + golden', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async => HutatsuExtHttpResponse(
        statusCode: 200,
        body: _catalogHtml,
        finalUrl: url,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: NovelCatalogScreen(site: hutatsuNovelSites.single, client: client),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Buku A'), findsOneWidget);
    expect(find.text('Chapter 150: Baru.'), findsOneWidget);
    expect(find.text('Chapter 7: Tujuh'), findsOneWidget);
    await expectLater(
      find.byType(Scaffold).last,
      matchesGoldenFile('goldens/novel_catalog_chapter_p0_rb2.png'),
    );
  });
}
