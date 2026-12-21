import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/film_catalog_screen.dart';

/// P0 RB2 isi ulang 11: jelajah genre film bawaan. Bentuk
/// HTML meniru probe nyata 21 Des 2026 dari lime: MuviPro
/// `/category/<slug>/` kartu `.gmr-box-archive` + sidebar,
/// idlix `/<slug>/`, kitanonton2 `/genre/<slug>/` pagination
/// `#pagination .pagination a`, bioskopkeren slug Indonesia
/// + 403 sebagian genre, drakorid tanpa genre (tanpa fetch).
String _card(String host, String slug, String title) =>
    '<article class="gmr-box-content gmr-box-archive text-center">'
    '<a href="https://$host/trending/$slug/" '
    'title="Permalink to: $title">'
    '<img src="/$slug.jpg" alt="$title"></a></article>';

void main() {
  HutatsuExtCatalogEntry byId(String id) =>
      hutatsuExtClusterCCatalog.firstWhere((e) => e.id == id);

  test('path genre per situs terbukti, drakorid/slug asing null', () {
    expect(hutatsuFilmGenrePath(byId('lk21layarkacafilm'), 'action'),
        '/category/action/');
    expect(hutatsuFilmGenrePath(byId('klikxxi-app'), 'horror', page: 3),
        '/category/horror/page/3/');
    expect(hutatsuFilmGenrePath(byId('idlix'), 'comedy'), '/comedy/');
    expect(hutatsuFilmGenrePath(byId('kitanonton2'), 'thriller'),
        '/genre/thriller/');
    expect(hutatsuFilmGenrePath(byId('bioskopkeren'), 'horror'),
        '/genre/kengerian/');
    expect(hutatsuFilmGenrePath(byId('bioskopkeren'), 'science-fiction'),
        '/genre/cerita-fiksi/');
    expect(hutatsuFilmGenrePath(byId('drakorid'), 'action'), isNull);
    expect(hutatsuFilmGenrePath(byId('idlix'), 'zzzqqq'), isNull);
    expect(hutatsuFilmGenresFor(byId('drakorid')), isEmpty);
    expect(hutatsuFilmGenresFor(byId('idlix')).length, 12);
  });

  test('genre MuviPro: hanya kartu archive, sidebar dibuang, '
      'hasNext page-numbers', () async {
    Uri? asked;
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        asked = url;
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: '<html><body>'
              '${_card('indoxxidlix.tech', 'mastermind-2026', 'Mastermind (2026)')}'
              '<aside><article><a href="https://indoxxidlix.tech/'
              'trending/sidebar-film-2026/" title="Sidebar Film (2026)">'
              '<img src="/s.jpg" alt="Sidebar Film"></a></article></aside>'
              '<span class="page-numbers current">1</span>'
              '<a class="page-numbers" href="/category/action/page/2/">2</a>'
              '</body></html>',
          finalUrl: url,
        );
      },
    );
    final result = await client.genre(byId('indoxxidlix'), 'action');
    expect(asked.toString(),
        'https://indoxxidlix.tech/category/action/');
    expect(result.error, isNull);
    expect(result.items.map((i) => i.title), ['Mastermind (2026)']);
    expect(result.hasNext, isTrue);
  });

  test('genre kitanonton2: pagination #pagination, bioskopkeren '
      '403 jujur, drakorid tanpa fetch', () async {
    var fetches = 0;
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        fetches++;
        if (url.host.contains('bioskopkeren')) {
          return HutatsuExtHttpResponse(
              statusCode: 403, body: '', finalUrl: url);
        }
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: '<html><body>'
              '<div class="ml-item"><a href="https://kitanonton2.living/'
              'self-custody-2026/" title="Self Custody (2026)">'
              '<img src="/sc.jpg" alt="Self Custody"></a></div>'
              "<div id='pagination'><nav><ul class='pagination'>"
              "<li class='active'><a>1</a></li>"
              "<li><a href='https://kitanonton2.living/genre/action/"
              "page/2/'>2</a></li>"
              "<li><a href='https://kitanonton2.living/genre/action/"
              "page/193/'>Last</a></li></ul></nav></div>"
              '</body></html>',
          finalUrl: url,
        );
      },
    );
    final kita = await client.genre(byId('kitanonton2'), 'action');
    expect(kita.items.map((i) => i.title), ['Self Custody (2026)']);
    expect(kita.hasNext, isTrue);
    final bk = await client.genre(byId('bioskopkeren'), 'comedy');
    expect(bk.items, isEmpty);
    expect(bk.error, contains('HTTP 403'));
    expect(bk.error, contains('Komedi'));
    final before = fetches;
    final drakor = await client.genre(byId('drakorid'), 'action');
    expect(fetches, before);
    expect(drakor.error, contains('tidak menyediakan jelajah genre'));
  });

  testWidgets('katalog film: chip genre -> isi genre -> muat '
      'berikutnya gabung -> Semua kembali katalog + golden',
      (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final entry = byId('indoxxidlix');
    final asked = <String>[];
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        asked.add(url.path);
        String body;
        if (url.path == '/category/action/page/2/') {
          body = '<html><body>'
              '${_card('indoxxidlix.tech', 'scene-2026', 'Scene (2026)')}'
              '<span class="page-numbers current">2</span>'
              '</body></html>';
        } else if (url.path == '/category/action/') {
          body = '<html><body>'
              '${_card('indoxxidlix.tech', 'mastermind-2026', 'Mastermind (2026)')}'
              '<a class="page-numbers" '
              'href="/category/action/page/2/">2</a>'
              '</body></html>';
        } else {
          body = '<html><body>'
              '${_card('indoxxidlix.tech', 'katalog-2026', 'Katalog Film (2026)')}'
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
    expect(find.text('Semua'), findsOneWidget);
    expect(find.text('Aksi'), findsOneWidget);

    await tester.tap(find.text('Aksi'));
    await tester.pumpAndSettle();
    expect(find.text('Mastermind (2026)'), findsOneWidget);
    expect(find.text('Katalog Film (2026)'), findsNothing);
    expect(
      find.text('Muat hasil berikutnya (halaman 2)'),
      findsOneWidget,
    );
    await expectLater(
      find.byType(FilmCatalogScreen),
      matchesGoldenFile('goldens/film_genre_p0_rb2.png'),
    );

    await tester.tap(find.text('Muat hasil berikutnya (halaman 2)'));
    await tester.pumpAndSettle();
    expect(find.text('Mastermind (2026)'), findsOneWidget);
    expect(find.text('Scene (2026)'), findsOneWidget);
    expect(asked, [
      '/',
      '/category/action/',
      '/category/action/page/2/',
    ]);

    await tester.tap(find.text('Semua'));
    await tester.pumpAndSettle();
    expect(find.text('Katalog Film (2026)'), findsOneWidget);
  });
}
