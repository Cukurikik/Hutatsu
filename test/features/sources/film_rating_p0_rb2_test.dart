import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/film_catalog_screen.dart';

/// P0 RB2 isi ulang 25: rating kartu film bawaan. Bentuk
/// HTML meniru probe nyata 21 Des 2026 dari lime (katalog
/// 8 situs + detail lk21/klikxxi.app): MuviPro kartu
/// `.gmr-box-archive` memuat `.gmr-rating-item` numerik
/// (lk21 6.5/6.242/1, klikxxi.app 8, idlix 8.3/8.639,
/// klikxxi.cc 6.8, indoxxidlix sama lk21); halaman detail
/// sendiri TIDAK punya rating (semua gmr-rating-item di
/// detail ada sesudah `.gmr-related-title`, milik kartu
/// terkait); kitanonton2/drakorid/bioskopkeren tanpa
/// rating numerik = kosong jujur.
void main() {
  HutatsuExtCatalogEntry byId(String id) =>
      hutatsuExtClusterCCatalog.firstWhere((e) => e.id == id);

  String card(String slug, String title, String? rating) =>
      '<article class="gmr-box-content gmr-box-archive">'
      '<a href="https://lk21layarkaca21film.com/$slug/" '
      'title="Permalink to: $title">'
      '<img src="/$slug.jpg" alt="$title"></a>'
      '<header><h2><a href="https://lk21layarkaca21film.com/$slug/" '
      'title="Permalink to: $title">$title</a></h2></header>'
      '${rating == null ? '' : '<div class="gmr-rating-item">'
          '<span class="icon_star"></span> $rating</div>'}'
      '</article>';

  test('rating hanya dari kartu archive sendiri; nilai '
      'mustahil/non-kartu kosong jujur', () {
    final items = parseHutatsuExtListPage(
      '<html><body>'
      '${card('ultraman-2026', 'THE ORIGIN OF ULTRAMAN (2026)', '6.5')}'
      '${card('manbag-2026', 'The Man with the Bag (2026)', '6.242')}'
      '${card('nol-2026', 'Film Nol (2026)', '0')}'
      '${card('sebelas-2026', 'Film Sebelas (2026)', '11')}'
      '${card('tanpa-2026', 'Film Tanpa Rating (2026)', null)}'
      // Kartu katalog beranda MuviPro: gmr-item-modulepost.
      '<div class="gmr-item-modulepost">'
      '<a href="https://lk21layarkaca21film.com/modul-2026/" '
      'title="Permalink to: Modul (2026)">'
      '<img src="/modul.jpg" alt="Modul (2026)"></a>'
      '<div class="gmr-rating-item">'
      '<span class="icon_star"></span> 8.3</div></div>'
      // Bukan kartu archive: rating di luar kartu tidak ikut.
      '<div><a href="https://lk21layarkaca21film.com/sidebar-2026/" '
      'title="Permalink to: Sidebar (2026)">'
      '<img src="/sidebar.jpg" alt="Sidebar (2026)"></a>'
      '<div class="gmr-rating-item">9.9</div></div>'
      '</body></html>',
      Uri.parse('https://lk21layarkaca21film.com/'),
    );
    final byTitle = {for (final i in items) i.title: i.rating};
    expect(byTitle['THE ORIGIN OF ULTRAMAN (2026)'], 6.5);
    expect(byTitle['The Man with the Bag (2026)'], 6.242);
    expect(byTitle['Film Nol (2026)'], isNull);
    expect(byTitle['Film Sebelas (2026)'], isNull);
    expect(byTitle['Film Tanpa Rating (2026)'], isNull);
    expect(byTitle['Modul (2026)'], 8.3);
    expect(byTitle['Sidebar (2026)'], isNull,
        reason: 'rating di luar kartu archive tidak bocor');
  });

  test('kartu Film terkait membawa ratingnya sendiri', () {
    final detail = parseHutatsuExtDetailPage(
      '<html><head><meta property="og:title" content="Warak 2026">'
      '</head><body><h1>Warak 2026</h1>'
      '<div class="gmr-grid"><h3 class="widget-title '
      'gmr-related-title">Film Terkait</h3>'
      '<article class="gmr-box-content gmr-box-archive">'
      '<a href="https://klikxxi.app/kung-fu-2026/" '
      'title="Permalink to: Kung Fu 2026">'
      '<img src="/kungfu.jpg" alt="Kung Fu 2026"></a>'
      '<div class="gmr-rating-item">'
      '<span class="icon_star"></span> 7</div></article>'
      '</div></body></html>',
      Uri.parse('https://klikxxi.app/warak-2026/'),
    );
    expect(detail.related, hasLength(1));
    expect(detail.related.single.title, 'Kung Fu 2026');
    expect(detail.related.single.rating, 7);
  });

  testWidgets('katalog + Film terkait menampilkan rating '
      'kartu + golden', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        final body = url.path == '/warak-2026/'
            ? '<html><head>'
                '<meta property="og:title" content="Warak 2026">'
                '<meta property="og:description" '
                'content="Sinopsis Warak">'
                '</head><body><h1>Warak 2026</h1>'
                '<iframe src="https://embed.example/warak"></iframe>'
                '<div class="gmr-grid"><h3 class="widget-title '
                'gmr-related-title">Film Terkait</h3>'
                '<article class="gmr-box-content gmr-box-archive">'
                '<a href="https://klikxxi.app/kung-fu-2026/" '
                'title="Permalink to: Kung Fu 2026">'
                '<img src="/kungfu.jpg" alt="Kung Fu 2026"></a>'
                '<div class="gmr-rating-item">'
                '<span class="icon_star"></span> 7</div></article>'
                '</div></body></html>'
            : '<html><body>'
                '<article class="gmr-box-content gmr-box-archive">'
                '<a href="https://klikxxi.app/warak-2026/" '
                'title="Permalink to: Warak 2026">'
                '<img src="/warak.jpg" alt="Warak 2026"></a>'
                '<div class="gmr-rating-item">'
                '<span class="icon_star"></span> 8</div></article>'
                '<article class="gmr-box-content gmr-box-archive">'
                '<a href="https://klikxxi.app/tanpa-2026/" '
                'title="Permalink to: Tanpa Rating 2026">'
                '<img src="/tanpa.jpg" alt="Tanpa Rating 2026"></a>'
                '</article>'
                '</body></html>';
        return HutatsuExtHttpResponse(
            statusCode: 200, body: body, finalUrl: url);
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: FilmCatalogScreen(
          entry: byId('klikxxi-app'),
          client: client,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Warak 2026'), findsOneWidget);
    expect(find.text('★ 8.0'), findsOneWidget);
    expect(find.text('Tanpa Rating 2026'), findsOneWidget);
    await tester.tap(find.text('Warak 2026'));
    await tester.pumpAndSettle();
    expect(find.text('Film terkait'), findsOneWidget);
    expect(find.text('Kung Fu 2026'), findsOneWidget);
    expect(find.text('★ 7.0'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/film_rating_p0_rb2.png'),
    );
  });
}
