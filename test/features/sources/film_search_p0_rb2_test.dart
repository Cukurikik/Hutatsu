import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/film_catalog_screen.dart';

/// P0 RB2 isi ulang 10: cari film bawaan jujur + pagination
/// hasil cari. Bentuk HTML meniru probe nyata 21 Des 2026
/// dari lime: kartu hasil MuviPro `.gmr-box-archive`,
/// sidebar di luar kartu, `.no-results` saat kosong,
/// `.page-numbers` pagination, situs non-archive yang
/// mengabaikan query (drakorid).
String _card(String slug, String title) =>
    '<article class="gmr-box-content gmr-box-archive text-center">'
    '<a href="https://indoxxidlix.tech/trending/$slug/" '
    'title="Permalink to: $title">'
    '<img src="/$slug.jpg" alt="$title"></a></article>';

const _sidebar =
    '<aside><article><a href="https://indoxxidlix.tech/trending/'
    'sidebar-film-2026/" title="Sidebar Film (2026)">'
    '<img src="/s.jpg" alt="Sidebar Film"></a></article></aside>';

void main() {
  final entry = hutatsuExtClusterCCatalog
      .firstWhere((e) => e.id == 'indoxxidlix');

  test('cari: hanya kartu archive, sidebar bukan hasil, hasNext', () async {
    Uri? asked;
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        asked = url;
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: '<html><body class="search search-results">'
              '${_card('avengers-endgame-2019', 'Avengers: Endgame (2019)')}'
              '${_card('captain-america-2016', 'Captain America: Civil War (2016)')}'
              '$_sidebar'
              '<ul class="pagination"><li><span class="page-numbers '
              'current">1</span></li><li><a class="page-numbers" '
              'href="/page/2/?s=avengers">2</a></li></ul>'
              '</body></html>',
          finalUrl: url,
        );
      },
    );
    final result = await client.search(entry, 'avengers');
    expect(asked.toString(), 'https://indoxxidlix.tech/?s=avengers');
    expect(result.error, isNull);
    expect(result.items.map((i) => i.title), [
      'Avengers: Endgame (2019)',
      'Captain America: Civil War (2016)',
    ]);
    expect(result.hasNext, isTrue);
    expect(result.page, 1);
  });

  test('cari kosong: no-results jujur, sidebar tidak bocor; '
      'halaman 2 URL WP; kata kosong tanpa fetch', () async {
    var fetches = 0;
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        fetches++;
        if (url.path.contains('/page/2/')) {
          return HutatsuExtHttpResponse(
            statusCode: 200,
            body: '<html><body class="search search-results paged">'
                '${_card('avengers-doomsday-2026', 'Avengers: Doomsday (2026)')}'
                '$_sidebar'
                '<span class="page-numbers current">2</span>'
                '</body></html>',
            finalUrl: url,
          );
        }
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: '<html><body class="search search-no-results">'
              '<section class="no-results not-found">'
              '<h1>Nothing Found</h1></section>$_sidebar'
              '</body></html>',
          finalUrl: url,
        );
      },
    );
    final empty = await client.search(entry, 'zzzzqqqxx');
    expect(empty.items, isEmpty);
    expect(empty.error, contains('Tidak ada film yang cocok'));
    expect(empty.hasNext, isFalse);

    final page2 = await client.search(entry, 'avengers', page: 2);
    expect(page2.items.single.title, 'Avengers: Doomsday (2026)');
    expect(page2.page, 2);
    expect(page2.hasNext, isFalse);

    final before = fetches;
    final blank = await client.search(entry, '   ');
    expect(blank.error, contains('kosong'));
    expect(fetches, before);
  });

  test('situs non-archive abaikan query: filter token judul; '
      'HTTP 403 jujur', () async {
    final drakor = hutatsuExtClusterCCatalog
        .firstWhere((e) => e.id == 'drakorid');
    String item(String slug, String title) =>
        '<article><a href="https://drakorid.to/nonton/$slug/" '
        'title="$title"><img src="/$slug.jpg" alt="$title"></a></article>';
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async => HutatsuExtHttpResponse(
        statusCode: 200,
        body: '<html><body>'
            '${item('tantara-2026', 'Tantara (2026)')}'
            '${item('good-partner-2026', 'Good Partner (2026)')}'
            '</body></html>',
        finalUrl: url,
      ),
    );
    final hit = await client.search(drakor, 'tantara');
    expect(hit.items.single.title, 'Tantara (2026)');
    final miss = await client.search(drakor, 'zzzzqqqxx');
    expect(miss.items, isEmpty);
    expect(miss.error, contains('Tidak ada film yang cocok'));

    final bioskop = hutatsuExtClusterCCatalog
        .firstWhere((e) => e.id == 'bioskopkeren');
    final blocked = await HutatsuExtClient(
      fetch: (url, {formBody, referer}) async => HutatsuExtHttpResponse(
        statusCode: 403,
        body: '',
        finalUrl: url,
      ),
    ).search(bioskop, 'avengers');
    expect(blocked.items, isEmpty);
    expect(blocked.error, contains('HTTP 403'));
  });

  testWidgets('widget: katalog → cari → muat berikutnya gabung → '
      'kosong kembali katalog + golden', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        final String body;
        if (url.path.contains('/page/2/')) {
          body = '<html><body class="search search-results paged">'
              '${_card('avengers-endgame-2019', 'Avengers: Endgame (2019)')}'
              '${_card('avengers-doomsday-2026', 'Avengers: Doomsday (2026)')}'
              '<span class="page-numbers current">2</span>'
              '</body></html>';
        } else if (url.queryParameters['s'] == 'avengers') {
          body = '<html><body class="search search-results">'
              '${_card('avengers-endgame-2019', 'Avengers: Endgame (2019)')}'
              '$_sidebar'
              '<a class="page-numbers" href="/page/2/?s=avengers">2</a>'
              '</body></html>';
        } else {
          body = '<html><body>'
              '${_card('katalog-film-2026', 'Katalog Film (2026)')}'
              '</body></html>';
        }
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: body,
          finalUrl: url,
        );
      },
    );
    await tester.pumpWidget(
      MaterialApp(home: FilmCatalogScreen(entry: entry, client: client)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Katalog Film (2026)'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'avengers');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Avengers: Endgame (2019)'), findsOneWidget);
    expect(find.text('Sidebar Film (2026)'), findsNothing);
    expect(find.text('Muat hasil berikutnya (halaman 2)'), findsOneWidget);
    await expectLater(
      find.byType(FilmCatalogScreen),
      matchesGoldenFile('goldens/film_search_p0_rb2.png'),
    );

    await tester.tap(find.text('Muat hasil berikutnya (halaman 2)'));
    await tester.pumpAndSettle();
    expect(find.text('Avengers: Endgame (2019)'), findsOneWidget);
    expect(find.text('Avengers: Doomsday (2026)'), findsOneWidget);
    expect(find.textContaining('Muat hasil berikutnya'), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Katalog Film (2026)'), findsOneWidget);
  });
}
