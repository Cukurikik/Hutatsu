import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/film_catalog_screen.dart';

/// P0 RB2 isi ulang 26: kualitas kartu film bawaan.
/// Bentuk HTML meniru probe live 21 Des 2026 dari lime
/// (katalog 8 situs): MuviPro `.gmr-quality-item` lk21
/// HD 67/HDTS 2/HDCAM 1, klikxxi.app HD 32, idlix HD 6,
/// klikxxi.cc HD 69 + "17+" 3 di elemen sama,
/// indoxxidlix HD 89/HDTS 3/HDCAM 1; bioskopkeren
/// `.bk-lencana` HD/CAM (juga "8 Eps" serial);
/// kitanonton2 `.mli-quality` HD di dalam tautan
/// `.ml-mask` kartu `.ml-item`; drakorid tanpa lencana
/// kualitas = kosong jujur.
void main() {
  HutatsuExtCatalogEntry byId(String id) =>
      hutatsuExtClusterCCatalog.firstWhere((e) => e.id == id);

  test('kualitas hanya lencana kartu sendiri; umur/episode/'
      'sidebar kosong jujur', () {
    final items = parseHutatsuExtListPage(
      '<html><body>'
      // MuviPro archive: HD + rating.
      '<article class="gmr-box-content gmr-box-archive">'
      '<a href="https://lk21layarkaca21film.com/hd-2026/" '
      'title="Permalink to: Film HD (2026)">'
      '<img src="/hd.jpg" alt="Film HD (2026)"></a>'
      '<div class="gmr-rating-item">6.5</div>'
      '<div class="gmr-quality-item hd"><a href="/quality/hd/">HD</a></div>'
      '</article>'
      // MuviPro modulepost: HDCAM.
      '<div class="gmr-item-modulepost">'
      '<a href="https://lk21layarkaca21film.com/cam-2026/" '
      'title="Permalink to: Film CAM (2026)">'
      '<img src="/cam.jpg" alt="Film CAM (2026)"></a>'
      '<div class="gmr-quality-item">HDCAM</div></div>'
      // klikxxi.cc: elemen kualitas berisi umur, bukan kualitas.
      '<article class="gmr-box-content gmr-box-archive">'
      '<a href="https://lk21layarkaca21film.com/umur-2026/" '
      'title="Permalink to: Film Umur (2026)">'
      '<img src="/umur.jpg" alt="Film Umur (2026)"></a>'
      '<div class="gmr-quality-item">17+</div></article>'
      // Bukan kartu: lencana di luar kartu tidak ikut.
      '<div><a href="https://lk21layarkaca21film.com/sidebar-2026/" '
      'title="Permalink to: Sidebar (2026)">'
      '<img src="/sidebar.jpg" alt="Sidebar (2026)"></a>'
      '<div class="gmr-quality-item">HD</div></div>'
      '</body></html>',
      Uri.parse('https://lk21layarkaca21film.com/'),
    );
    final byTitle = {for (final i in items) i.title: i};
    expect(byTitle['Film HD (2026)']!.quality, 'HD');
    expect(byTitle['Film HD (2026)']!.rating, 6.5);
    expect(byTitle['Film CAM (2026)']!.quality, 'HDCAM');
    expect(byTitle['Film Umur (2026)']!.quality, isNull,
        reason: '17+ bukan kualitas');
    expect(byTitle['Sidebar (2026)']!.quality, isNull,
        reason: 'lencana di luar kartu tidak bocor');
  });

  test('bioskopkeren bk-lencana + kitanonton2 mli-quality; '
      'lencana episode bukan kualitas', () {
    final bk = parseHutatsuExtListPage(
      '<html><body>'
      '<article class="bk-kartu">'
      '<a class="bk-kartu-tautan" href="https://bioskopkeren.top/cam-film/" '
      'title="Film CAM Bioskop (2026)">'
      '<span class="bk-kartu-gambar"><img src="/cam.jpg" '
      'alt="Film CAM Bioskop (2026)">'
      '<span class="bk-lencana">CAM</span></span>'
      '<span class="bk-kartu-judul">Film CAM Bioskop (2026)</span></a>'
      '</article>'
      '<article class="bk-kartu">'
      '<a class="bk-kartu-tautan" href="https://bioskopkeren.top/serial/" '
      'title="Serial Bioskop (2026)">'
      '<span class="bk-kartu-gambar"><img src="/serial.jpg" '
      'alt="Serial Bioskop (2026)">'
      '<span class="bk-lencana bk-lencana-serial">8 Eps</span></span>'
      '<span class="bk-kartu-judul">Serial Bioskop (2026)</span></a>'
      '</article>'
      '</body></html>',
      Uri.parse('https://bioskopkeren.top/'),
    );
    final bkByTitle = {for (final i in bk) i.title: i.quality};
    expect(bkByTitle['Film CAM Bioskop (2026)'], 'CAM');
    expect(bkByTitle['Serial Bioskop (2026)'], isNull,
        reason: '8 Eps bukan kualitas');

    final kn = parseHutatsuExtListPage(
      '<html><body><div class="ml-item">'
      '<a href="https://kitanonton2.living/film-hd-2026/" '
      "class='ml-mask jt' title='Film HD Kita (2026)'>"
      "<span class='mli-quality hd'>HD</span>"
      '<img src="/hd.jpg" alt="Film HD Kita (2026)"></a>'
      '</div></body></html>',
      Uri.parse('https://kitanonton2.living/'),
    );
    expect(kn.single.title, 'Film HD Kita (2026)');
    expect(kn.single.quality, 'HD');
  });

  testWidgets('katalog + Film terkait menampilkan kualitas '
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
                '<div class="gmr-quality-item">HDCAM</div>'
                '</article>'
                '</div></body></html>'
            : '<html><body>'
                '<article class="gmr-box-content gmr-box-archive">'
                '<a href="https://klikxxi.app/warak-2026/" '
                'title="Permalink to: Warak 2026">'
                '<img src="/warak.jpg" alt="Warak 2026"></a>'
                '<div class="gmr-rating-item">'
                '<span class="icon_star"></span> 8</div>'
                '<div class="gmr-quality-item">HD</div></article>'
                '<article class="gmr-box-content gmr-box-archive">'
                '<a href="https://klikxxi.app/tanpa-2026/" '
                'title="Permalink to: Tanpa Meta 2026">'
                '<img src="/tanpa.jpg" alt="Tanpa Meta 2026"></a>'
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
    expect(find.text('★ 8.0 · HD'), findsOneWidget);
    expect(find.text('Tanpa Meta 2026'), findsOneWidget);
    await tester.tap(find.text('Warak 2026'));
    await tester.pumpAndSettle();
    expect(find.text('Film terkait'), findsOneWidget);
    expect(find.text('Kung Fu 2026'), findsOneWidget);
    expect(find.text('HDCAM'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/film_quality_p0_rb2.png'),
    );
  });
}
