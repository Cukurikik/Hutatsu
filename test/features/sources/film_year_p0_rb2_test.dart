import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/film_catalog_screen.dart';

/// P0 RB2 isi ulang 20: jelajah tahun rilis film bawaan.
/// Bentuk HTML meniru probe nyata 21 Des 2026 dari lime:
/// `/year/<tahun>/` 200 + `.page-numbers` di lk21,
/// klikxxi.app, idlix (2026 kosong `.no-results`, tanpa
/// chip), klikxxi.cc, indoxxidlix; kitanonton2 memakai
/// `/release-year/<tahun>/`; bioskopkeren 403 dan
/// drakorid 404 untuk semua tahun (tanpa chip, tanpa
/// fetch).
String _card(String host, String slug, String title) =>
    '<article class="gmr-box-content gmr-box-archive text-center">'
    '<a href="https://$host/trending/$slug/" '
    'title="Permalink to: $title">'
    '<img src="/$slug.jpg" alt="$title"></a></article>';

void main() {
  HutatsuExtCatalogEntry byId(String id) =>
      hutatsuExtClusterCCatalog.firstWhere((e) => e.id == id);

  test('path tahun per situs terbukti, pengecualian jujur null', () {
    expect(hutatsuFilmYearPath(byId('lk21layarkacafilm'), 2026),
        '/year/2026/');
    expect(hutatsuFilmYearPath(byId('idlix'), 2025, page: 2),
        '/year/2025/page/2/');
    expect(hutatsuFilmYearPath(byId('klikxxi-app'), 2017), '/year/2017/');
    expect(hutatsuFilmYearPath(byId('klikxxi-cc'), 2026), '/year/2026/');
    expect(hutatsuFilmYearPath(byId('indoxxidlix'), 2017), '/year/2017/');
    expect(hutatsuFilmYearPath(byId('kitanonton2'), 2026),
        '/release-year/2026/');
    expect(hutatsuFilmYearPath(byId('kitanonton2'), 2017, page: 2),
        '/release-year/2017/page/2/');
    // Probe: /year/2026/ kosong .no-results di idlix.
    expect(hutatsuFilmYearPath(byId('idlix'), 2026), isNull);
    expect(hutatsuFilmYearPath(byId('bioskopkeren'), 2026), isNull);
    expect(hutatsuFilmYearPath(byId('drakorid'), 2026), isNull);
    expect(hutatsuFilmYearPath(byId('idlix'), 1999), isNull);
    expect(hutatsuFilmYearsFor(byId('bioskopkeren')), isEmpty);
    expect(hutatsuFilmYearsFor(byId('drakorid')), isEmpty);
    expect(hutatsuFilmYearsFor(byId('idlix')).length, 9);
    expect(hutatsuFilmYearsFor(byId('idlix')).first, 2025);
    expect(hutatsuFilmYearsFor(byId('lk21layarkacafilm')).length, 10);
  });

  test('tahun MuviPro: hanya kartu archive, sidebar dibuang, '
      'hasNext page-numbers', () async {
    Uri? asked;
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        asked = url;
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: '<html><body>'
              '${_card('lk21layarkacafilm.net', 'film-baru', 'Film Baru')}'
              '<aside><article><a href="https://lk21layarkacafilm.net/'
              'trending/sidebar-film/" title="Sidebar Film">'
              '<img src="/s.jpg" alt="Sidebar Film"></a></article></aside>'
              '<span class="page-numbers current">1</span>'
              '<a class="page-numbers" href="/year/2026/page/2/">2</a>'
              '</body></html>',
          finalUrl: url,
        );
      },
    );
    final result = await client.year(byId('lk21layarkacafilm'), 2026);
    expect(asked.toString(), 'https://lk21layarkacafilm.net/year/2026/');
    expect(result.error, isNull);
    expect(result.items.map((i) => i.title), ['Film Baru']);
    expect(result.hasNext, isTrue);
  });

  test('tahun tanpa halaman terbukti tanpa fetch, HTTP gagal jujur',
      () async {
    var fetches = 0;
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        fetches++;
        return HutatsuExtHttpResponse(
            statusCode: 403, body: '', finalUrl: url);
      },
    );
    final bk = await client.year(byId('bioskopkeren'), 2026);
    expect(fetches, 0);
    expect(bk.error, contains('tidak menyediakan jelajah tahun'));
    expect(bk.error, contains('2026'));
    final idlix = await client.year(byId('idlix'), 2026);
    expect(fetches, 0);
    expect(idlix.error, contains('2026'));
    final gagal = await client.year(byId('idlix'), 2025);
    expect(fetches, 1);
    expect(gagal.items, isEmpty);
    expect(gagal.error, contains('HTTP 403'));
    expect(gagal.error, contains('2025'));
  });

  testWidgets('katalog film: chip tahun -> isi tahun -> muat '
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
        if (url.path == '/year/2025/page/2/') {
          body = '<html><body>'
              '${_card('lk21layarkacafilm.net', 'seoul', 'Seoul')}'
              '<span class="page-numbers current">2</span>'
              '</body></html>';
        } else if (url.path == '/year/2025/') {
          body = '<html><body>'
              '${_card('lk21layarkacafilm.net', 'film-tahun', 'Film Tahun')}'
              '<a class="page-numbers" '
              'href="/year/2025/page/2/">2</a>'
              '</body></html>';
        } else {
          body = '<html><body>'
              '${_card('lk21layarkacafilm.net', 'katalog', 'Katalog Film')}'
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
    expect(find.text('Katalog Film'), findsOneWidget);
    expect(find.text('2026'), findsOneWidget);
    expect(find.text('2025'), findsOneWidget);

    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(find.text('Film Tahun'), findsOneWidget);
    expect(find.text('Katalog Film'), findsNothing);
    expect(
      find.text('Muat hasil berikutnya (halaman 2)'),
      findsOneWidget,
    );
    await expectLater(
      find.byType(FilmCatalogScreen),
      matchesGoldenFile('goldens/film_year_p0_rb2.png'),
    );

    await tester.tap(find.text('Muat hasil berikutnya (halaman 2)'));
    await tester.pumpAndSettle();
    expect(find.text('Film Tahun'), findsOneWidget);
    expect(find.text('Seoul'), findsOneWidget);
    expect(asked, [
      '/',
      '/year/2025/',
      '/year/2025/page/2/',
    ]);

    await tester.tap(find.text('2025'));
    await tester.pumpAndSettle();
    expect(find.text('Katalog Film'), findsOneWidget);
  });
}
