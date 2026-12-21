import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/film_catalog_screen.dart';

/// P0 RB2 isi ulang 22: metadata sutradara/pemeran/durasi/
/// negara di detail film bawaan. Bentuk HTML meniru probe
/// nyata 21 Des 2026 dari lime (katalog -> detail 8 situs):
/// MuviPro `.gmr-moviedata` Director/Cast/Duration/Country
/// (lk21 Warak/Ultraman, idlix Direksi/Pemain/Durasi/Negara),
/// kitanonton2 `<p><strong>Actors:/Directors:/Duration:</strong>`
/// + Countries sampah "BioskopKeren Cinema21", drakorid
/// `<p>Director:/Duration:/Country:</p>` tanpa label pemeran,
/// bioskopkeren `.bk-info` Sutradara/Aktor pemeran/Durasi
/// Film/Negara asal. Tautan /director/ sidebar tidak ikut.
void main() {
  HutatsuExtCatalogEntry byId(String id) =>
      hutatsuExtClusterCCatalog.firstWhere((e) => e.id == id);

  test('MuviPro: baris gmr-moviedata terbaca, director sidebar '
      'global tidak mencemari', () {
    final detail = parseHutatsuExtDetailPage(
      '<html><head><meta property="og:title" content="Warak 2026">'
      '</head><body><h1>Warak 2026</h1>'
      '<div class="gmr-moviedata">Genre: Action , Crime</div>'
      '<div class="gmr-moviedata">Quality: HD</div>'
      '<div class="gmr-moviedata">Duration: 75 Min</div>'
      '<div class="gmr-moviedata">Country: '
      '<a href="https://klikxxi.app/country/philippines/">'
      'Philippines</a></div>'
      '<div class="gmr-moviedata">Director: '
      '<span itemprop="director"><a '
      'href="https://klikxxi.app/director/king-abalos/">'
      'King Abalos</a></span></div>'
      '<div class="gmr-moviedata">Cast: '
      '<span itemprop="actors"><a '
      'href="https://klikxxi.app/cast/jehramae-trangia/">'
      'Jehramae Trangia</a> , <a '
      'href="https://klikxxi.app/cast/paolo-gumabao/">'
      'Paolo Gumabao</a></span></div>'
      // Sidebar/terkait: tautan director film lain.
      '<aside><a href="https://klikxxi.app/director/giddens-ko/">'
      'Giddens Ko</a></aside>'
      '</body></html>',
      Uri.parse('https://klikxxi.app/warak-2026/'),
    );
    expect(detail.directors, ['King Abalos']);
    expect(detail.cast, ['Jehramae Trangia', 'Paolo Gumabao']);
    expect(detail.duration, '75 Min');
    expect(detail.country, 'Philippines');
  });

  test('idlix Direksi/Pemain + bioskopkeren bk-info + '
      'kitanonton2 strong + sampah negara/durasi dibuang', () {
    final idlix = parseHutatsuExtDetailPage(
      '<html><body><h1>Sekawan Limo</h1>'
      '<div class="gmr-moviedata">Durasi: 112 Min</div>'
      '<div class="gmr-moviedata">Negara: Indonesia</div>'
      '<div class="gmr-moviedata">Direksi: Bayu Skak</div>'
      '<div class="gmr-moviedata">Pemain: Bayu Skak , '
      'Keisya Levronka , Nadya Arina</div>'
      '</body></html>',
      Uri.parse('https://idlix.casa/sekawan-limo/'),
    );
    expect(idlix.directors, ['Bayu Skak']);
    expect(idlix.cast, hasLength(3));
    expect(idlix.duration, '112 Min');
    expect(idlix.country, 'Indonesia');

    final bk = parseHutatsuExtDetailPage(
      '<html><body><h1>The Invisible Half (2026)</h1>'
      '<div class="bk-info">'
      '<div>Sutradara: Masaki Nishiyama</div>'
      '<div>Aktor pemeran: Lisa Siera, Miyu Okuno</div>'
      '<div>Durasi Film: 106 menit</div>'
      '<div>Negara asal: Japan</div>'
      '</div></body></html>',
      Uri.parse('https://bioskopkeren.top/the-invisible-half/'),
    );
    expect(bk.directors, ['Masaki Nishiyama']);
    expect(bk.cast, ['Lisa Siera', 'Miyu Okuno']);
    expect(bk.duration, '106 menit');
    expect(bk.country, 'Japan');

    final kita = parseHutatsuExtDetailPage(
      '<html><body><h1>Crash Land (2026)</h1>'
      '<p><strong>Actors:</strong> Finn Wolfhard, Greg Bryk</p>'
      '<p><strong>Directors:</strong> Cowin Poon, Dempsey Bryk</p>'
      '<div class="mvici-right">'
      '<p><strong>Duration:</strong> 90 Min</p>'
      '<p><strong>Countries:</strong> BioskopKeren Cinema21</p>'
      '</div></body></html>',
      Uri.parse('https://kitanonton2.living/crash-land-2026/'),
    );
    expect(kita.directors, ['Cowin Poon', 'Dempsey Bryk']);
    expect(kita.cast, ['Finn Wolfhard', 'Greg Bryk']);
    expect(kita.duration, '90 Min');
    expect(kita.country, isNull, reason: 'negara sampah dibuang');

    final drakor = parseHutatsuExtDetailPage(
      '<html><body><h1>Tantara (2026)</h1>'
      '<p>Director: Lee Yoon-Jung</p>'
      '<p>Duration: 50 min.</p>'
      '<p>Country: South Korea</p>'
      '<p>Daftar Pemeran Song Hye-Kyo Gong Yoo</p>'
      '<p><strong>Duration:</strong> Min</p>'
      '</body></html>',
      Uri.parse('https://drakorid.to/nonton/tantara-2026/'),
    );
    expect(drakor.directors, ['Lee Yoon-Jung']);
    expect(drakor.cast, isEmpty,
        reason: 'tanpa label baris pemeran = kosong jujur');
    expect(drakor.duration, '50 min.');
    expect(drakor.country, 'South Korea');
  });

  testWidgets('detail film: metadata tampil di atas Server '
      'putar + golden', (tester) async {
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
                '<div class="gmr-moviedata">Duration: 75 Min</div>'
                '<div class="gmr-moviedata">Country: Philippines</div>'
                '<div class="gmr-moviedata">Director: King Abalos</div>'
                '<div class="gmr-moviedata">Cast: Jehramae Trangia , '
                'Paolo Gumabao</div>'
                '<iframe src="https://embed.example/warak"></iframe>'
                '</body></html>'
            : '<html><body>'
                '<article class="gmr-box-content gmr-box-archive">'
                '<a href="https://klikxxi.app/warak-2026/" '
                'title="Permalink to: Warak 2026">'
                '<img src="/warak.jpg" alt="Warak 2026">'
                '</a></article></body></html>';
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
    await tester.tap(find.text('Warak 2026'));
    await tester.pumpAndSettle();
    expect(find.text('Sutradara: King Abalos'), findsOneWidget);
    expect(
      find.text('Pemeran: Jehramae Trangia, Paolo Gumabao'),
      findsOneWidget,
    );
    expect(find.text('Durasi: 75 Min · Negara: Philippines'),
        findsOneWidget);
    expect(find.text('Server putar'), findsOneWidget);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/film_metadata_p0_rb2.png'),
    );
  });
}
