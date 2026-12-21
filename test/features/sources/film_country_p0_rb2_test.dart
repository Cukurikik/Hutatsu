import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/film_catalog_screen.dart';

/// P0 RB2 isi ulang 19: jelajah negara asal film bawaan.
/// Bentuk HTML meniru probe nyata 21 Des 2026 dari lime:
/// `/country/<slug>/` 200 + `.page-numbers` di lk21,
/// klikxxi.app (Indonesia 404), kitanonton2 (Korea =
/// `south-korea`, `#pagination`), idlix, klikxxi.cc,
/// indoxxidlix; bioskopkeren 403 dan drakorid 404 untuk
/// semua negara (tanpa chip, tanpa fetch).
String _card(String host, String slug, String title) =>
    '<article class="gmr-box-content gmr-box-archive text-center">'
    '<a href="https://$host/trending/$slug/" '
    'title="Permalink to: $title">'
    '<img src="/$slug.jpg" alt="$title"></a></article>';

void main() {
  HutatsuExtCatalogEntry byId(String id) =>
      hutatsuExtClusterCCatalog.firstWhere((e) => e.id == id);

  test('path negara per situs terbukti, pengecualian jujur null', () {
    expect(hutatsuFilmCountryPath(byId('lk21layarkacafilm'), 'indonesia'),
        '/country/indonesia/');
    expect(hutatsuFilmCountryPath(byId('idlix'), 'korea', page: 2),
        '/country/korea/page/2/');
    expect(hutatsuFilmCountryPath(byId('klikxxi-cc'), 'japan'),
        '/country/japan/');
    expect(hutatsuFilmCountryPath(byId('indoxxidlix'), 'usa'),
        '/country/usa/');
    expect(hutatsuFilmCountryPath(byId('kitanonton2'), 'korea'),
        '/country/south-korea/');
    expect(hutatsuFilmCountryPath(byId('kitanonton2'), 'indonesia'),
        '/country/indonesia/');
    // Probe: Indonesia 404 di klikxxi.app, negara lain 200.
    expect(hutatsuFilmCountryPath(byId('klikxxi-app'), 'indonesia'),
        isNull);
    expect(hutatsuFilmCountryPath(byId('klikxxi-app'), 'korea'),
        '/country/korea/');
    expect(hutatsuFilmCountryPath(byId('bioskopkeren'), 'korea'), isNull);
    expect(hutatsuFilmCountryPath(byId('drakorid'), 'korea'), isNull);
    expect(hutatsuFilmCountryPath(byId('idlix'), 'zzzqqq'), isNull);
    expect(hutatsuFilmCountriesFor(byId('bioskopkeren')), isEmpty);
    expect(hutatsuFilmCountriesFor(byId('drakorid')), isEmpty);
    expect(hutatsuFilmCountriesFor(byId('klikxxi-app')).length, 7);
    expect(hutatsuFilmCountriesFor(byId('idlix')).length, 8);
  });

  test('negara MuviPro: hanya kartu archive, sidebar dibuang, '
      'hasNext page-numbers', () async {
    Uri? asked;
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        asked = url;
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: '<html><body>'
              '${_card('lk21layarkacafilm.net', 'film-korea-2026', 'Film Korea (2026)')}'
              '<aside><article><a href="https://lk21layarkacafilm.net/'
              'trending/sidebar-film-2026/" title="Sidebar Film (2026)">'
              '<img src="/s.jpg" alt="Sidebar Film"></a></article></aside>'
              '<span class="page-numbers current">1</span>'
              '<a class="page-numbers" href="/country/korea/page/2/">2</a>'
              '</body></html>',
          finalUrl: url,
        );
      },
    );
    final result = await client.country(byId('lk21layarkacafilm'), 'korea');
    expect(asked.toString(),
        'https://lk21layarkacafilm.net/country/korea/');
    expect(result.error, isNull);
    expect(result.items.map((i) => i.title), ['Film Korea (2026)']);
    expect(result.hasNext, isTrue);
  });

  test('negara tanpa halaman terbukti tanpa fetch, HTTP gagal jujur',
      () async {
    var fetches = 0;
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        fetches++;
        return HutatsuExtHttpResponse(
            statusCode: 403, body: '', finalUrl: url);
      },
    );
    final bk = await client.country(byId('bioskopkeren'), 'korea');
    expect(fetches, 0);
    expect(bk.error, contains('tidak menyediakan jelajah negara'));
    expect(bk.error, contains('Korea'));
    final indo = await client.country(byId('klikxxi-app'), 'indonesia');
    expect(fetches, 0);
    expect(indo.error, contains('Indonesia'));
    final gagal = await client.country(byId('idlix'), 'japan');
    expect(fetches, 1);
    expect(gagal.items, isEmpty);
    expect(gagal.error, contains('HTTP 403'));
    expect(gagal.error, contains('Jepang'));
  });

  testWidgets('katalog film: chip negara -> isi negara -> muat '
      'berikutnya gabung -> chip aktif lagi kembali katalog + golden',
      (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final entry = byId('lk21layarkacafilm');
    final asked = <String>[];
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        asked.add(url.path);
        String body;
        if (url.path == '/country/korea/page/2/') {
          body = '<html><body>'
              '${_card('lk21layarkacafilm.net', 'seoul-2026', 'Seoul (2026)')}'
              '<span class="page-numbers current">2</span>'
              '</body></html>';
        } else if (url.path == '/country/korea/') {
          body = '<html><body>'
              '${_card('lk21layarkacafilm.net', 'film-korea-2026', 'Film Korea (2026)')}'
              '<a class="page-numbers" '
              'href="/country/korea/page/2/">2</a>'
              '</body></html>';
        } else {
          body = '<html><body>'
              '${_card('lk21layarkacafilm.net', 'katalog-2026', 'Katalog Film (2026)')}'
              '</body></html>';
        }
        return HutatsuExtHttpResponse(
            statusCode: 200, body: body, finalUrl: url);
      },
    );
    await tester.pumpWidget(
      MaterialApp(home: FilmCatalogScreen(entry: entry, client: client)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Katalog Film (2026)'), findsOneWidget);
    expect(find.text('Indonesia'), findsOneWidget);
    expect(find.text('Korea'), findsOneWidget);

    await tester.tap(find.text('Korea'));
    await tester.pumpAndSettle();
    expect(find.text('Film Korea (2026)'), findsOneWidget);
    expect(find.text('Katalog Film (2026)'), findsNothing);
    expect(
      find.text('Muat hasil berikutnya (halaman 2)'),
      findsOneWidget,
    );
    await expectLater(
      find.byType(FilmCatalogScreen),
      matchesGoldenFile('goldens/film_country_p0_rb2.png'),
    );

    await tester.tap(find.text('Muat hasil berikutnya (halaman 2)'));
    await tester.pumpAndSettle();
    expect(find.text('Film Korea (2026)'), findsOneWidget);
    expect(find.text('Seoul (2026)'), findsOneWidget);
    expect(asked, [
      '/',
      '/country/korea/',
      '/country/korea/page/2/',
    ]);

    await tester.tap(find.text('Korea'));
    await tester.pumpAndSettle();
    expect(find.text('Katalog Film (2026)'), findsOneWidget);
  });
}
