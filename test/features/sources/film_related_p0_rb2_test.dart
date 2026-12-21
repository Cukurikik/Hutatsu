import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/film_catalog_screen.dart';

/// P0 RB2 isi ulang 21: film terkait di detail film bawaan.
/// Bentuk HTML meniru probe nyata 21 Des 2026 dari lime:
/// MuviPro lk21/klikxxi.app/idlix/klikxxi.cc/indoxxidlix
/// memuat `.gmr-grid > h3.gmr-related-title` ("Related
/// Movies"/"Film Terkait") + kartu `.gmr-box-archive`
/// ber-cover (15/5/5/10/15); kartu memuat tautan kualitas/
/// kategori/sutradara/trailer/Watch di samping judul.
/// kitanonton2 + drakorid tidak punya bagian terkait dan
/// bioskopkeren detailnya 403: kosong jujur, sidebar tidak
/// menyamar jadi terkait.
String _relatedCard(String slug, String title) =>
    '<article class="item col-md-20">'
    '<div class="gmr-box-content gmr-box-archive text-center">'
    '<div class="content-thumbnail text-center">'
    '<a href="https://lk21layarkacafilm.net/trending/$slug/" '
    'title="Permalink to: $title">'
    '<img src="/$slug.jpg" alt=""></a>'
    '<a href="https://lk21layarkacafilm.net/quality/hd/">HD</a></div>'
    '<h2 class="entry-title">'
    '<a href="https://lk21layarkacafilm.net/trending/$slug/">'
    '$title</a></h2>'
    '<a href="https://lk21layarkacafilm.net/category/action/">Action</a>'
    '<a href="https://www.youtube.com/watch?v=abc">Trailer</a>'
    '<a href="https://lk21layarkacafilm.net/trending/$slug/">Watch</a>'
    '</div></article>';

String _detail(String title, String relatedCards) =>
    '<html><head><meta property="og:title" content="$title">'
    '<meta property="og:description" content="Sinopsis $title">'
    '</head><body><h1>$title</h1>'
    '<iframe src="https://embed.example/watch/$title"></iframe>'
    '<div class="gmr-grid idmuvi-core">'
    '<h3 class="widget-title gmr-related-title">Related Movies</h3>'
    '<div class="row grid-container">$relatedCards</div></div>'
    // Sidebar archive di luar wadah terkait: bukan terkait.
    '<aside><div class="gmr-box-archive">'
    '<a href="https://lk21layarkacafilm.net/trending/sidebar-film/" '
    'title="Permalink to: Sidebar Film">'
    '<img src="/s.jpg" alt="Sidebar Film"></a></div></aside>'
    '</body></html>';

void main() {
  HutatsuExtCatalogEntry byId(String id) =>
      hutatsuExtClusterCCatalog.firstWhere((e) => e.id == id);

  test('detail MuviPro: terkait hanya kartu wadah related-title, '
      'diri sendiri + sidebar + trailer/kualitas dibuang', () {
    final detail = parseHutatsuExtDetailPage(
      _detail(
        'Film Utama (2026)',
        _relatedCard('film-utama-2026', 'Film Utama (2026)') +
            _relatedCard('wright-of-passage-2026', 'Wright of Passage (2026)') +
            _relatedCard('man-bag-2026', 'The Man with the Bag (2026)'),
      ),
      Uri.parse(
          'https://lk21layarkacafilm.net/trending/film-utama-2026/'),
    );
    expect(detail.related.map((i) => i.title), [
      'Wright of Passage (2026)',
      'The Man with the Bag (2026)',
    ]);
    expect(
      detail.related.first.detailUrl.toString(),
      'https://lk21layarkacafilm.net/trending/wright-of-passage-2026/',
    );
    expect(detail.related.first.coverUrl, isNotNull);
  });

  test('detail tanpa bagian terkait: kosong jujur, '
      'sidebar/populer tidak menyamar', () {
    final detail = parseHutatsuExtDetailPage(
      '<html><body><h1>Crash Land (2026)</h1>'
      '<h3>Populer Minggu Ini</h3>'
      '<div class="gmr-box-archive">'
      '<a href="https://kitanonton2.living/film-lain/" '
      'title="Permalink to: Film Lain">'
      '<img src="/x.jpg" alt="Film Lain"></a></div>'
      '</body></html>',
      Uri.parse('https://kitanonton2.living/crash-land-2026/'),
    );
    expect(detail.related, isEmpty);
  });

  testWidgets('detail film: Film terkait tampil, ketuk membuka '
      'detail terkait + golden', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final asked = <String>[];
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        asked.add(url.path);
        final String body;
        if (url.path == '/trending/film-utama-2026/') {
          body = _detail(
            'Film Utama (2026)',
            _relatedCard('wright-2026', 'Wright of Passage (2026)'),
          );
        } else if (url.path == '/trending/wright-2026/') {
          body = _detail('Wright of Passage (2026)', '');
        } else {
          body = '<html><body>'
              '<article class="gmr-box-content gmr-box-archive">'
              '<a href="https://lk21layarkacafilm.net/trending/'
              'film-utama-2026/" '
              'title="Permalink to: Film Utama (2026)">'
              '<img src="/utama.jpg" alt="Film Utama (2026)">'
              '</a></article></body></html>';
        }
        return HutatsuExtHttpResponse(
            statusCode: 200, body: body, finalUrl: url);
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FilmCatalogScreen(
          entry: byId('lk21layarkacafilm'),
          client: client,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Film Utama (2026)'));
    await tester.pumpAndSettle();
    expect(find.text('Server putar'), findsOneWidget);
    expect(find.text('Film terkait'), findsOneWidget);
    expect(find.text('Wright of Passage (2026)'), findsOneWidget);
    expect(find.text('Sidebar Film'), findsNothing);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/film_related_p0_rb2.png'),
    );

    await tester.tap(find.text('Wright of Passage (2026)'));
    await tester.pumpAndSettle();
    expect(find.text('Sinopsis Wright of Passage (2026)'),
        findsOneWidget);
    expect(asked, [
      '/',
      '/trending/film-utama-2026/',
      '/trending/wright-2026/',
    ]);
  });
}
