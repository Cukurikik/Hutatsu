import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// Alur novel bawaan P0 RB2: katalog → detail chapter → teks.
/// HTML fixture meniru bentuk NovelBin asli (inspeksi 21 Des 2026);
/// bukti data nyata di laporan, bukan di fixture ini.
void main() {
  testWidgets('katalog novel → detail → chapter teks + golden', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        final body = switch (url.path) {
          '/' =>
            '<html><body>'
                '<a href="https://novelbin.com/b/buku-a" title="Buku A">'
                '<img src="https://images.novelbin.com/novel_150_223/buku-a.jpg" alt="Buku A"></a>'
                '<a href="https://novelbin.com/b/buku-b" title="Buku B"></a>'
                '</body></html>',
          '/b/buku-a' =>
            '<html><body><h1>Buku A</h1>'
                '<div data-novel-id="buku-a"></div>'
                '<div class="desc-text">Sinopsis buku A.</div>'
                '</body></html>',
          '/ajax/chapter-archive' =>
            '<html><body>'
                '<a href="https://novelbin.com/b/buku-a/chapter-1-awal">'
                '<span class="chapter-title">Chapter 1: Awal</span></a>'
                '<a href="https://novelbin.com/b/buku-a/chapter-2-lanjut">'
                '<span class="chapter-title">Chapter 2: Lanjut</span></a>'
                '</body></html>',
          '/b/buku-a/chapter-1-awal' =>
            '<html><head><title>Chapter 1</title></head><body>'
                '<div id="chr-content"><p>Paragraf pertama buku A.</p>'
                '<p>Paragraf kedua.</p></div></body></html>',
          '/b/buku-a/chapter-2-lanjut' =>
            '<html><head><title>Chapter 2</title></head><body>'
                '<div id="chr-content"><p>Isi chapter dua.</p></div>'
                '</body></html>',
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
    expect(find.text('Buku A'), findsOneWidget);
    expect(find.text('Buku B'), findsOneWidget);
    await expectLater(
      find.byType(NovelCatalogScreen),
      matchesGoldenFile('goldens/novel_catalog_p0_rb2.png'),
    );

    await tester.tap(find.text('Buku A'));
    await tester.pumpAndSettle();
    expect(find.text('Sinopsis buku A.'), findsOneWidget);
    expect(find.text('Chapter (2)'), findsOneWidget);
    expect(find.text('Chapter 1: Awal'), findsOneWidget);

    await tester.tap(find.text('Chapter 1: Awal'));
    await tester.pumpAndSettle();
    expect(find.text('Paragraf pertama buku A.'), findsOneWidget);
    expect(find.text('Paragraf kedua.'), findsOneWidget);

    await tester.tap(find.text('Berikutnya'));
    await tester.pumpAndSettle();
    expect(find.text('Isi chapter dua.'), findsOneWidget);
  });
}
