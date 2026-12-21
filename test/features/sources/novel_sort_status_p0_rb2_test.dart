import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// P0 RB2 isi ulang 15: filter status daftar urut novel
/// bawaan. Bentuk HTML meniru halaman urut NovelBin asli
/// yang di-probe 21 Des 2026 dari lime: tiap halaman urut
/// punya `select.list-filter-select` "Filter by status"
/// (All novels / Ongoing only / Completed only) menautkan
/// `/sort/<slug>`, `/sort/<slug>/ongoing`,
/// `/sort/<slug>/completed`; Hot+Tamat overlap 1/20 dengan
/// Hot, Terpopuler+Tamat 5/20. Fixture hanya untuk
/// parser/UI; bukti data nyata di laporan
/// P0-RB2-ISIULANG15-21DES.md.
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
            '<a href="https://novelbin.com/sort/top-hot-novel/completed?page=2">'
            '<span>2</span></a></li></ul>'
      : '';
  return '<html><body>$rows$sidebar$pagination</body></html>';
}

void main() {
  final site = hutatsuNovelSites.single;
  HutatsuNovelSort bySlug(String slug) =>
      hutatsuNovelSorts.singleWhere((s) => s.slug == slug);

  test('sort() filter status: path ongoing/completed, '
      'semua tanpa sufiks, sidebar dibuang', () async {
    final seen = <Uri>[];
    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        seen.add(url);
        final body = url.queryParameters['page'] == '2'
            ? _sortPage(['buku-c'])
            : _sortPage(['buku-a', 'buku-b'], hasNext: true);
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: body,
          finalUrl: url,
        );
      },
    );

    final hotCompleted = await client.sort(
      site,
      bySlug('top-hot-novel'),
      status: HutatsuNovelSortStatus.completed,
    );
    expect(hotCompleted.error, isNull);
    expect(hotCompleted.items.map((i) => i.slug), ['buku-a', 'buku-b']);
    expect(seen.last.path, '/sort/top-hot-novel/completed');

    final page2 = await client.sort(
      site,
      bySlug('top-hot-novel'),
      page: 2,
      status: HutatsuNovelSortStatus.completed,
    );
    expect(page2.items.map((i) => i.slug), ['buku-c']);
    expect(seen.last.path, '/sort/top-hot-novel/completed');
    expect(seen.last.queryParameters['page'], '2');

    final latestOngoing = await client.sort(
      site,
      bySlug('latest'),
      status: HutatsuNovelSortStatus.ongoing,
    );
    expect(latestOngoing.items, isNotEmpty);
    expect(seen.last.path, '/sort/latest/ongoing');

    final hotAll = await client.sort(site, bySlug('top-hot-novel'));
    expect(hotAll.items, isNotEmpty);
    expect(seen.last.path, '/sort/top-hot-novel');
  });

  testWidgets('chip Hot lalu Tamat saja membuka daftar '
      'hot tamat dan muat halaman berikutnya', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => '/tmp',
    );
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final seen = <Uri>[];
    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        seen.add(url);
        final body = switch (url.path) {
          '/' => _sortPage(['buku-awal']),
          '/sort/top-hot-novel' => _sortPage(['buku-hot']),
          '/sort/top-hot-novel/completed' =>
            url.queryParameters['page'] == '2'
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
    expect(find.text('Tamat saja'), findsNothing);

    await tester.ensureVisible(find.text('Hot'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Hot'));
    await tester.pumpAndSettle();
    expect(find.text('Judul buku-hot'), findsOneWidget);
    expect(find.text('Semua status'), findsOneWidget);
    expect(find.text('Berjalan'), findsOneWidget);

    await tester.ensureVisible(find.text('Tamat saja'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamat saja'));
    await tester.pumpAndSettle();
    expect(find.text('Judul buku-a'), findsOneWidget);
    expect(find.text('Judul buku-b'), findsOneWidget);
    expect(find.text('Buku Sidebar'), findsNothing);
    expect(seen.last.path, '/sort/top-hot-novel/completed');

    await tester.tap(find.text('Muat hasil berikutnya (halaman 2)'));
    await tester.pumpAndSettle();
    expect(find.text('Judul buku-c'), findsOneWidget);
    expect(seen.last.queryParameters['page'], '2');
    await expectLater(
      find.byType(Scaffold).last,
      matchesGoldenFile('goldens/novel_sort_status_p0_rb2.png'),
    );
  });
}
