import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// P0 RB2 isi ulang 12: metadata detail novel bawaan.
/// Bentuk HTML meniru detail NovelBin asli yang di-probe
/// 21 Des 2026 dari lime (Shadow Slave: `ul.info.info-meta`
/// Author Guiltythree, Genre Action/Adventure/Fantasy/
/// Romance/Supernatural, Status Ongoing, rating 8.8 dari
/// 152511; menu genre global situs 50 tautan di luar blok
/// info). Fixture hanya untuk parser/UI; bukti data nyata
/// di laporan P0-RB2-ISIULANG12-21DES.md.
const _detailHtml = '''
<html><head><meta property="og:image" content="https://images.novelbin.com/novel/buku-a.jpg"></head>
<body>
<nav><a href="https://novelbin.com/genre/horror">Horror</a>
<a href="https://novelbin.com/genre/wuxia">Wuxia</a></nav>
<h1>Buku A</h1>
<div id="rating" data-novel-id="buku-a"></div>
<div class="small" itemprop="aggregateRating" itemscope>
<em>Rating: <strong><span itemprop="ratingValue">8.8</span></strong> /
<span itemprop="bestRating">10</span> from
<strong><span itemprop="reviewCount">152511</span> ratings</strong></em></div>
<ul class="info info-meta">
<li><h3>Alternative names:</h3> Nama Lain A, Alt A</li>
<li><h3>Author:</h3> <a href="https://novelbin.com/a/PenulisA">Penulis A</a></li>
<li class="meta-chip-row"><h3>Genre:</h3>
<a class="btn btn-default btn-xs meta-chip" href="https://novelbin.com/genre/action">Action</a>
<a class="btn btn-default btn-xs meta-chip" href="https://novelbin.com/genre/fantasy">Fantasy</a>
<a class="btn btn-default btn-xs meta-chip" href="https://novelbin.com/genre/fantasy">Fantasy</a>
</li>
<li><h3>Status:</h3> Ongoing</li>
</ul>
<div class="desc-text">Sinopsis buku A.</div>
</body></html>''';

const _archiveHtml = '''
<html><body>
<a href="https://novelbin.com/b/buku-a/chapter-1"><span class="chapter-title">Chapter 1: Awal</span></a>
<a href="https://novelbin.com/b/buku-a/chapter-2"><span class="chapter-title">Chapter 2: Lanjut</span></a>
</body></html>''';

String _catalogPage(List<String> slugs) {
  final books = slugs
      .map(
        (s) =>
            '<h3 class="novel-title">'
            '<a href="https://novelbin.com/b/$s" title="Judul $s">'
            'Judul $s</a></h3>',
      )
      .join();
  return '<html><body>$books</body></html>';
}

void main() {
  final site = hutatsuNovelSites.single;

  test('parser metadata detail: blok info saja, menu genre '
      'global tidak bocor, rating terbaca', () {
    final meta = parseNovelBinDetailMeta(
      _detailHtml,
      Uri.parse('https://novelbin.com/b/buku-a'),
    );
    expect(meta.author, 'Penulis A');
    expect(meta.status, 'Ongoing');
    expect(meta.alternativeNames, 'Nama Lain A, Alt A');
    // Horror/Wuxia hanya di menu global: tidak boleh masuk.
    expect(meta.genres.map((g) => g.slug), ['action', 'fantasy']);
    expect(meta.rating, 8.8);
    expect(meta.ratingCount, 152511);
    expect(meta.synopsis, 'Sinopsis buku A.');

    // Detail tanpa blok info: metadata kosong jujur, bukan karangan.
    final bare = parseNovelBinDetailMeta(
      '<html><body><h1>Polos</h1></body></html>',
      Uri.parse('https://novelbin.com/b/polos'),
    );
    expect(bare.author, isNull);
    expect(bare.status, isNull);
    expect(bare.genres, isEmpty);
    expect(bare.rating, isNull);
  });

  testWidgets('detail menampilkan metadata, chip genre '
      'menavigasi ke jelajah genre katalog', (tester) async {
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
          '/' => _catalogPage(['buku-a']),
          '/b/buku-a' => _detailHtml,
          '/ajax/chapter-archive' => _archiveHtml,
          '/genre/fantasy' => _catalogPage(['fantasi-satu']),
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
        home: NovelCatalogScreen(site: site, client: client),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Judul buku-a'));
    await tester.pumpAndSettle();

    expect(find.text('Penulis: Penulis A'), findsOneWidget);
    expect(find.text('Status: Berlangsung'), findsOneWidget);
    expect(
      find.text('Rating: 8,8/10 dari 152.511 penilaian'),
      findsOneWidget,
    );
    expect(find.text('Nama lain: Nama Lain A, Alt A'), findsOneWidget);
    expect(find.text('Sinopsis buku A.'), findsOneWidget);
    expect(find.text('Chapter (2)'), findsOneWidget);
    await expectLater(
      find.byType(Scaffold).last,
      matchesGoldenFile('goldens/novel_detail_metadata_p0_rb2.png'),
    );

    await tester.tap(
      find.byKey(const ValueKey('novel-detail-genre-fantasy')),
    );
    await tester.pumpAndSettle();
    expect(find.text('Judul fantasi-satu'), findsOneWidget);
    expect(find.text('Judul buku-a'), findsNothing);
  });

  test('parser metadata label kosong whitespace tidak lolos string', () {
    // Siklus 33 jarum #3: elemen ada tapi teks kosong/whitespace
    // tidak boleh jadi author/status '' (hasMetadata lolos ->
    // 'Penulis: ' / 'Status: '), termasuk label status casing
    // beda dari 'Status:' persis.
    final meta = parseNovelBinDetailMeta(
      '<html><body><h1>Buku D</h1>'
      '<ul class="info info-meta">'
      '<li><h3>Author:</h3> <a href="https://novelbin.com/a/x">   </a></li>'
      '<li><h3>Genre:</h3> '
      '<a class="meta-chip" href="https://novelbin.com/genre/x">  </a></li>'
      '<li><h3>status:</h3>   </li>'
      '</ul>'
      '<span itemprop="ratingValue">  </span>'
      '<div class="desc-text">   </div>'
      '</body></html>',
      Uri.parse('https://novelbin.com/b/buku-d'),
    );
    expect(meta.author, isNull);
    expect(meta.status, isNull);
    expect(meta.genres, isEmpty);
    expect(meta.rating, isNull);
    expect(meta.synopsis, isNull);

    final exactCase = parseNovelBinDetailMeta(
      '<html><body><h1>Buku E</h1>'
      '<ul class="info info-meta">'
      '<li><h3>Status:</h3>   </li>'
      '</ul></body></html>',
      Uri.parse('https://novelbin.com/b/buku-e'),
    );
    expect(exactCase.status, isNull);

    final lowerValue = parseNovelBinDetailMeta(
      '<html><body><h1>Buku F</h1>'
      '<ul class="info info-meta">'
      '<li><h3>status:</h3> Completed</li>'
      '</ul></body></html>',
      Uri.parse('https://novelbin.com/b/buku-f'),
    );
    expect(lowerValue.status, 'Completed');
  });
}
