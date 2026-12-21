import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/film_catalog_screen.dart';

/// P0 RB2 isi ulang 18: pagination katalog utama film bawaan.
/// Bentuk HTML meniru probe nyata 21 Des 2026 dari lime:
/// lk21/idlix/klikxxi-cc/indoxxidlix/bioskopkeren pagination
/// `.page-numbers` (bioskopkeren total "1,363") + `/page/2/`
/// berisi judul baru di luar overlap sidebar/trending;
/// klikxxi.app/kitanonton2 hanya `rel=next` dan `/page/2/`
/// identik (tanpa hasNext), drakorid `/page/2/` 404 jujur.
/// Sebelumnya katalog utama selalu page 1/hasNext false dan
/// tombol muat berikutnya menolak mode katalog.
String _card(String host, String slug, String title) =>
    '<article><a href="https://$host/trending/$slug/" '
    'title="Permalink to: $title">'
    '<img src="/$slug.jpg" alt="$title"></a></article>';

String _pageNumbers(int current, List<String> labels) =>
    '<nav><span class="page-numbers current">$current</span>'
    '${labels.map((l) => '<a class="page-numbers" '
        'href="/page/${l.replaceAll(',', '')}/">$l</a>').join()}'
    '</nav>';

void main() {
  HutatsuExtCatalogEntry byId(String id) =>
      hutatsuExtClusterCCatalog.firstWhere((e) => e.id == id);

  test('katalog: page/hasNext page-numbers termasuk total 1,363, '
      'halaman 2 diminta /page/2/', () async {
    final asked = <String>[];
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        asked.add(url.path);
        final body = url.path == '/page/2/'
            ? '<html><body>'
                '${_card('bioskopkeren.top', 'film-c-2026', 'Film C (2026)')}'
                '${_pageNumbers(2, ['3', '1,363'])}'
                '</body></html>'
            : '<html><body>'
                '${_card('bioskopkeren.top', 'film-a-2026', 'Film A (2026)')}'
                '${_pageNumbers(1, ['2', '3', '1,363'])}'
                '</body></html>';
        return HutatsuExtHttpResponse(
            statusCode: 200, body: body, finalUrl: url);
      },
    );
    final entry = byId('bioskopkeren');
    final first = await client.catalog(entry);
    expect(first.page, 1);
    expect(first.hasNext, isTrue);
    expect(first.items.map((i) => i.title), ['Film A (2026)']);
    final second = await client.catalog(entry, page: 2);
    expect(second.page, 2);
    expect(second.hasNext, isTrue,
        reason: 'total 1,363 harus terbaca lebih besar dari 2');
    expect(second.items.map((i) => i.title), ['Film C (2026)']);
    expect(asked, ['/', '/page/2/']);
  });

  test('katalog tanpa pagination terlihat: rel=next saja tidak '
      'jadi hasNext, 404 halaman 2 jujur', () async {
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        if (url.path == '/page/2/') {
          return HutatsuExtHttpResponse(
              statusCode: 404, body: '', finalUrl: url);
        }
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: '<html><head>'
              '<link rel="next" href="/page/2/">'
              '</head><body>'
              '${_card('drakorid.to', 'film-a-2026', 'Film A (2026)')}'
              '</body></html>',
          finalUrl: url,
        );
      },
    );
    final entry = byId('drakorid');
    final first = await client.catalog(entry);
    expect(first.items, hasLength(1));
    expect(first.hasNext, isFalse);
    final second = await client.catalog(entry, page: 2);
    expect(second.page, 2);
    expect(second.items, isEmpty);
    expect(second.hasNext, isFalse);
    expect(second.error, contains('HTTP 404'));
  });

  testWidgets('katalog utama: muat halaman 2 gabung tanpa '
      'duplikat overlap + golden', (tester) async {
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
        final body = url.path == '/page/2/'
            ? '<html><body>'
                // Overlap sidebar/trending: Film A muncul lagi.
                '${_card('lk21layarkacafilm.net', 'film-a-2026', 'Film A (2026)')}'
                '${_card('lk21layarkacafilm.net', 'film-c-2026', 'Film C (2026)')}'
                '<span class="page-numbers current">2</span>'
                '</body></html>'
            : '<html><body>'
                '${_card('lk21layarkacafilm.net', 'film-a-2026', 'Film A (2026)')}'
                '${_card('lk21layarkacafilm.net', 'film-b-2026', 'Film B (2026)')}'
                '${_pageNumbers(1, ['2'])}'
                '</body></html>';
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
    expect(find.text('Film A (2026)'), findsOneWidget);
    expect(
      find.text('Muat hasil berikutnya (halaman 2)'),
      findsOneWidget,
    );
    await expectLater(
      find.byType(FilmCatalogScreen),
      matchesGoldenFile('goldens/film_catalog_pagination_p0_rb2.png'),
    );

    await tester.tap(find.text('Muat hasil berikutnya (halaman 2)'));
    await tester.pumpAndSettle();
    expect(find.text('Film A (2026)'), findsOneWidget);
    expect(find.text('Film B (2026)'), findsOneWidget);
    expect(find.text('Film C (2026)'), findsOneWidget);
    expect(find.textContaining('Muat hasil berikutnya'), findsNothing);
    expect(asked, ['/', '/page/2/']);
  });

  testWidgets('katalog utama: halaman 2 semua duplikat '
      'menghentikan pagination jujur', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        final body = '<html><body>'
            '${_card('lk21layarkacafilm.net', 'film-a-2026', 'Film A (2026)')}'
            '${url.path == '/page/2/' ? _pageNumbers(2, ['3']) : _pageNumbers(1, ['2'])}'
            '</body></html>';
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
    await tester.tap(find.text('Muat hasil berikutnya (halaman 2)'));
    await tester.pumpAndSettle();
    expect(find.text('Film A (2026)'), findsOneWidget);
    expect(find.textContaining('isinya sama'), findsOneWidget);
    expect(find.textContaining('Muat hasil berikutnya'), findsNothing);
  });
}
