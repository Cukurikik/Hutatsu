import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// P0 RB2 isi ulang 14: daftar urut novel bawaan.
/// Bentuk HTML meniru halaman urut NovelBin asli yang
/// di-probe 21 Des 2026 dari lime: menu situs menautkan
/// `/sort/latest`, `/sort/top-hot-novel`, `/sort/completed`,
/// `/sort/top-view-novel`; tiap halaman 20 judul asli
/// (baris `.row`: cover `img.cover` di kolom sebelah
/// `h3.novel-title`) + 10 sidebar `.row.hot-item` +
/// `.pagination` ke `?page=2`; slug tak dikenal 404.
/// Fixture hanya untuk parser/UI; bukti data nyata di
/// laporan P0-RB2-ISIULANG14-21DES.md.
String _sortPage(List<String> slugs, {bool hasNext = false}) {
  final rows = slugs
      .map(
        (s) =>
            '<div class="row"><div class="col-xs-3"><div>'
            '<img src="https://images.novelbin.com/novel_80_113/$s.jpg" '
            'class="cover novel-cover-loading" alt="Judul $s">'
            '</div></div>'
            '<div class="col-xs-7"><h3 class="novel-title">'
            '<a href="https://novelbin.com/b/$s" title="Judul $s">'
            'Judul $s</a></h3></div></div>',
      )
      .join();
  const sidebar =
      '<div class="row hot-item"><h3 class="novel-title">'
      '<a href="https://novelbin.com/b/buku-sidebar" '
      'title="Buku Sidebar">Buku Sidebar</a></h3></div>';
  final pagination = hasNext
      ? '<ul class="pagination"><li>'
            '<a href="https://novelbin.com/sort/completed?page=2">'
            '<span>2</span></a></li></ul>'
      : '';
  return '<html><body>$rows$sidebar$pagination</body></html>';
}

void main() {
  final site = hutatsuNovelSites.single;

  test('sort(): empat daftar urut situs, sidebar dibuang, '
      'cover baris terbaca, slug asing tanpa fetch', () async {
    expect(
      hutatsuNovelSorts.map((g) => g.slug),
      ['latest', 'top-hot-novel', 'completed', 'top-view-novel'],
    );
    final seen = <Uri>[];
    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        seen.add(url);
        final page = url.queryParameters['page'];
        final body = page == '2'
            ? _sortPage(['buku-c'])
            : _sortPage(['buku-a', 'buku-b'], hasNext: true);
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: body,
          finalUrl: url,
        );
      },
    );

    final completed = hutatsuNovelSorts[2];
    final result = await client.sort(site, completed);
    expect(result.error, isNull);
    expect(result.items.map((i) => i.slug), ['buku-a', 'buku-b']);
    expect(
      result.items.first.coverUrl.toString(),
      'https://images.novelbin.com/novel_80_113/buku-a.jpg',
    );
    expect(result.hasNext, isTrue);
    expect(seen.single.path, '/sort/completed');

    final page2 = await client.sort(site, completed, page: 2);
    expect(page2.items.map((i) => i.slug), ['buku-c']);
    expect(page2.page, 2);
    expect(seen.last.queryParameters['page'], '2');

    final before = seen.length;
    final unknown = await client.sort(
      site,
      const HutatsuNovelSort(slug: 'tidak-ada', name: 'Tidak Ada'),
    );
    expect(unknown.items, isEmpty);
    expect(unknown.error, contains('tidak ada'));
    expect(seen.length, before, reason: 'slug asing tanpa fetch');
  });

  testWidgets('chip Tamat membuka daftar urut tamat dan '
      'muat halaman berikutnya', (tester) async {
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
          '/' => _sortPage(['buku-awal']),
          '/sort/completed' => url.queryParameters['page'] == '2'
              ? _sortPage(['buku-c'])
              : _sortPage(['buku-a', 'buku-b'], hasNext: true),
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
      MaterialApp(home: NovelCatalogScreen(site: site, client: client)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Judul buku-awal'), findsOneWidget);

    await tester.ensureVisible(find.text('Tamat'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamat'));
    await tester.pumpAndSettle();
    expect(find.text('Judul buku-a'), findsOneWidget);
    expect(find.text('Judul buku-b'), findsOneWidget);
    expect(find.text('Buku Sidebar'), findsNothing);
    expect(find.text('Muat hasil berikutnya (halaman 2)'), findsOneWidget);

    await tester.tap(find.text('Muat hasil berikutnya (halaman 2)'));
    await tester.pumpAndSettle();
    expect(find.text('Judul buku-c'), findsOneWidget);
    await expectLater(
      find.byType(Scaffold).last,
      matchesGoldenFile('goldens/novel_sort_p0_rb2.png'),
    );
  });
}
