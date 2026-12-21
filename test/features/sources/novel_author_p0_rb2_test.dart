import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// P0 RB2 isi ulang 13: buku penulis novel bawaan.
/// Bentuk HTML meniru halaman penulis NovelBin asli yang
/// di-probe 21 Des 2026 dari lime: `/a/Guiltythree` 200 berisi
/// 2 buku asli (baris `.row`: cover `img.cover` di kolom
/// sebelah `h3.novel-title`) + 10 sidebar `.row.hot-item`;
/// penulis tak dikenal 200 nol buku asli, hanya sidebar.
/// Fixture hanya untuk parser/UI; bukti data nyata di laporan
/// P0-RB2-ISIULANG13-21DES.md.
String _authorPage(List<String> slugs) {
  final rows = slugs
      .map(
        (s) =>
            '<div class="row"><div class="col-xs-3"><div>'
            '<img src="https://images.novelbin.com/novel_80_113/$s.jpg" '
            'class="cover custom" alt="Judul $s"></div></div>'
            '<div class="col-xs-7"><h3 class="novel-title">'
            '<a href="https://novelbin.com/b/$s" title="Judul $s">'
            'Judul $s</a></h3></div></div>',
      )
      .join();
  const sidebar =
      '<div class="row hot-item"><h3 class="novel-title">'
      '<a href="https://novelbin.com/b/buku-sidebar" '
      'title="Buku Sidebar">Buku Sidebar</a></h3></div>';
  return '<html><body>$rows$sidebar</body></html>';
}

const _detailHtml = '''
<html><head><meta property="og:image" content="https://images.novelbin.com/novel/buku-a.jpg"></head>
<body><h1>Buku A</h1><div data-novel-id="buku-a"></div>
<ul class="info info-meta">
<li><h3>Author:</h3> <a href="https://novelbin.com/a/Penulis%20A">Penulis A</a></li>
<li><h3>Status:</h3> Ongoing</li>
</ul>
<div class="desc-text">Sinopsis buku A.</div>
</body></html>''';

const _archiveHtml = '''
<html><body>
<a href="https://novelbin.com/b/buku-a/chapter-1"><span class="chapter-title">Chapter 1: Awal</span></a>
</body></html>''';

void main() {
  final site = hutatsuNovelSites.single;

  test('author(): buku penulis saja, sidebar dibuang, cover '
      'baris terbaca, penulis tak dikenal jujur kosong', () async {
    final seen = <Uri>[];
    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        seen.add(url);
        final body = url.path == '/a/Penulis%20A'
            ? _authorPage(['buku-a', 'buku-b'])
            : _authorPage(const []);
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: body,
          finalUrl: url,
        );
      },
    );

    final result = await client.author(site, 'Penulis A');
    expect(result.error, isNull);
    expect(result.items.map((i) => i.slug), ['buku-a', 'buku-b']);
    expect(
      result.items.first.coverUrl.toString(),
      'https://images.novelbin.com/novel_80_113/buku-a.jpg',
    );
    expect(seen.single.path, '/a/Penulis%20A');

    final unknown = await client.author(site, 'Tidak Ada');
    expect(unknown.items, isEmpty);
    expect(unknown.error, contains('Tidak ada buku oleh "Tidak Ada"'));

    final before = seen.length;
    final empty = await client.author(site, '  ');
    expect(empty.items, isEmpty);
    expect(seen.length, before, reason: 'nama kosong tanpa fetch');
  });

  testWidgets('chip penulis di detail menavigasi ke buku '
      'penulis itu, bukan teks mati', (tester) async {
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
          '/' => _authorPage(['buku-a']),
          '/b/buku-a' => _detailHtml,
          '/ajax/chapter-archive' => _archiveHtml,
          '/a/Penulis%20A' => _authorPage(['buku-a', 'buku-b']),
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
      MaterialApp(home: NovelCatalogScreen(site: site, client: client)),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Judul buku-a'));
    await tester.pumpAndSettle();
    expect(find.text('Penulis: Penulis A'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('novel-detail-author')));
    await tester.pumpAndSettle();
    expect(find.text('Buku oleh Penulis A'), findsOneWidget);
    expect(find.text('Judul buku-a'), findsOneWidget);
    expect(find.text('Judul buku-b'), findsOneWidget);
    expect(find.text('Buku Sidebar'), findsNothing);
    await expectLater(
      find.byType(Scaffold).last,
      matchesGoldenFile('goldens/novel_author_p0_rb2.png'),
    );
  });
}
