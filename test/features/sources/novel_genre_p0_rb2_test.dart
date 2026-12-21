import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// P0 RB2 isi ulang 8: jelajah genre novel bawaan. Bentuk HTML
/// meniru halaman genre NovelBin asli yang di-probe ulang
/// 21 Des 2026 dari lime — menu situs 50 genre, `/genre/fantasy`
/// 20 `.novel-title` + 10 sidebar `.hot-item` + `.pagination`,
/// `?page=2` 20 judul berbeda, halaman jauh/genre tak dikenal
/// 404. Fixture hanya untuk klien/UI; bukti data nyata di
/// laporan P0-RB2-ISIULANG8-21DES.md.
String _page(List<String> slugs, {required int current, int? last}) {
  final books = slugs
      .map(
        (s) =>
            '<h3 class="novel-title">'
            '<a href="https://novelbin.com/b/$s" title="Judul $s">'
            'Judul $s</a></h3>',
      )
      .join();
  final sidebar =
      '<div class="row hot-item"><h3 class="s-title">'
      '<a href="https://novelbin.com/b/buku-sidebar" '
      'title="Buku Sidebar">Buku Sidebar</a></h3></div>';
  final links = StringBuffer();
  if (last != null) {
    for (var n = 1; n <= last; n++) {
      links.write(
        '<li${n == current ? ' class="active"' : ''}>'
        '<a href="https://novelbin.com/genre/fantasy?page=$n">'
        '<span> $n</span></a></li>',
      );
    }
  }
  return '<html><body>$books$sidebar'
      '<ul class="pagination pagination-sm">$links</ul>'
      '</body></html>';
}

void main() {
  final site = hutatsuNovelSites.single;
  final fantasy = hutatsuNovelGenres.firstWhere((g) => g.slug == 'fantasy');

  test('daftar genre = 50 genre menu situs, slug unik', () {
    expect(hutatsuNovelGenres, hasLength(50));
    expect(
      hutatsuNovelGenres.map((g) => g.slug).toSet(),
      hasLength(50),
    );
    expect(fantasy.name, 'Fantasy');
  });

  test('klien genre: halaman 1/2 + hasNext, sidebar dibuang, '
      'slug asing tanpa fetch, 404 jujur', () async {
    final urls = <Uri>[];
    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        urls.add(url);
        final page = url.queryParameters['page'];
        if (page == '99') {
          return HutatsuExtHttpResponse(
            statusCode: 404,
            body: '',
            finalUrl: url,
          );
        }
        final body = page == '2'
            ? _page(['tiga'], current: 2, last: 2)
            : _page(['satu', 'dua'], current: 1, last: 2);
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: body,
          finalUrl: url,
        );
      },
    );

    final first = await client.genre(site, fantasy);
    expect(urls.last.path, '/genre/fantasy');
    expect(first.items.map((i) => i.slug), ['satu', 'dua']);
    expect(first.hasNext, isTrue);

    final second = await client.genre(site, fantasy, page: 2);
    expect(urls.last.queryParameters['page'], '2');
    expect(second.items.map((i) => i.slug), ['tiga']);
    expect(second.hasNext, isFalse);

    final beyond = await client.genre(site, fantasy, page: 99);
    expect(beyond.items, isEmpty);
    expect(beyond.error, contains('HTTP 404'));

    final fetches = urls.length;
    final unknown = await client.genre(
      site,
      const HutatsuNovelGenre(slug: 'tidak-ada', name: 'Tidak Ada'),
    );
    expect(unknown.items, isEmpty);
    expect(unknown.error, contains('tidak ada di NovelBin'));
    expect(urls, hasLength(fetches), reason: 'slug asing tanpa fetch');
  });

  testWidgets('chip Fantasy → judul genre → muat berikutnya '
      'menggabung, chip Semua kembali katalog', (tester) async {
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
          '/' => _page(['katalog-a'], current: 1),
          '/genre/fantasy' => url.queryParameters['page'] == '2'
              ? _page(['dua', 'tiga'], current: 2, last: 2)
              : _page(['satu', 'dua'], current: 1, last: 2),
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
    expect(find.text('Judul katalog-a'), findsOneWidget);
    expect(find.text('Semua'), findsOneWidget);

    await tester.ensureVisible(find.text('Fantasy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fantasy'));
    await tester.pumpAndSettle();
    expect(find.text('Judul satu'), findsOneWidget);
    expect(find.text('Judul dua'), findsOneWidget);
    expect(find.text('Judul katalog-a'), findsNothing);
    expect(
      find.text('Muat hasil berikutnya (halaman 2)'),
      findsOneWidget,
    );
    await expectLater(
      find.byType(NovelCatalogScreen),
      matchesGoldenFile('goldens/novel_genre_p0_rb2.png'),
    );

    await tester.tap(find.text('Muat hasil berikutnya (halaman 2)'));
    await tester.pumpAndSettle();
    expect(find.text('Judul satu'), findsOneWidget);
    expect(find.text('Judul tiga'), findsOneWidget);
    expect(find.textContaining('Muat hasil berikutnya'), findsNothing);

    await tester.ensureVisible(find.text('Semua'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Semua'));
    await tester.pumpAndSettle();
    expect(find.text('Judul katalog-a'), findsOneWidget);
  });
}
