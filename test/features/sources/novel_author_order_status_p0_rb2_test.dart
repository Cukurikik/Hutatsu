import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// P0 RB2 isi ulang 17: urutan + filter status halaman
/// penulis novel bawaan. Bentuk HTML meniru halaman penulis
/// NovelBin asli yang di-probe 21 Des 2026 dari lime: dua
/// `select.list-filter-select` yang sama dengan genre —
/// "Sort novels" (`?sort=LASTEST|NEW|ALL_TIME|RATING|
/// CHAPTERS`, bawaan tanpa parameter) dan "Filter by
/// status" (`/a/<nama>/ongoing|completed`); Guiltythree
/// ongoing hanya Shadow Slave, completed hanya Free Fall,
/// RATING membalik urutan. Fixture hanya untuk parser/UI;
/// bukti data nyata di laporan P0-RB2-ISIULANG17-21DES.md.
String _authorPage(List<String> slugs, {bool hasNext = false}) {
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
            '<a href="https://novelbin.com/a/Guiltythree/completed'
            '?sort=RATING&page=2">'
            '<span>2</span></a></li></ul>'
      : '';
  return '<html><body>$rows$sidebar$pagination</body></html>';
}

void main() {
  final site = hutatsuNovelSites.single;

  test('author() urutan+status: path status, ?sort= situs, '
      'bawaan tanpa parameter, sidebar dibuang', () async {
    final seen = <Uri>[];
    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        seen.add(url);
        final body = url.queryParameters['page'] == '2'
            ? _authorPage(['buku-c'])
            : _authorPage(['buku-a', 'buku-b'], hasNext: true);
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: body,
          finalUrl: url,
        );
      },
    );

    final rated = await client.author(
      site,
      'Gu Zhen Ren',
      order: HutatsuNovelGenreOrder.topRated,
      status: HutatsuNovelSortStatus.completed,
    );
    expect(rated.error, isNull);
    expect(rated.items.map((i) => i.slug), ['buku-a', 'buku-b']);
    expect(seen.last.path, '/a/Gu%20Zhen%20Ren/completed');
    expect(seen.last.queryParameters['sort'], 'RATING');

    final page2 = await client.author(
      site,
      'Gu Zhen Ren',
      page: 2,
      order: HutatsuNovelGenreOrder.topRated,
      status: HutatsuNovelSortStatus.completed,
    );
    expect(page2.items.map((i) => i.slug), ['buku-c']);
    expect(seen.last.path, '/a/Gu%20Zhen%20Ren/completed');
    expect(seen.last.queryParameters['sort'], 'RATING');
    expect(seen.last.queryParameters['page'], '2');

    final latest = await client.author(
      site,
      'Guiltythree',
      order: HutatsuNovelGenreOrder.lastUpdated,
      status: HutatsuNovelSortStatus.ongoing,
    );
    expect(latest.items, isNotEmpty);
    expect(seen.last.path, '/a/Guiltythree/ongoing');
    expect(seen.last.queryParameters['sort'], 'LASTEST');

    final plain = await client.author(site, 'Guiltythree');
    expect(plain.items, isNotEmpty);
    expect(seen.last.path, '/a/Guiltythree');
    expect(seen.last.queryParameters, isEmpty);

    final empty = await client.author(
      site,
      '  ',
      order: HutatsuNovelGenreOrder.topRated,
      status: HutatsuNovelSortStatus.completed,
    );
    expect(empty.items, isEmpty);
    expect(empty.error, 'Nama penulis kosong.');
  });

  testWidgets('halaman penulis: chip Rating tertinggi lalu '
      'Tamat saja membuka penulis tamat rating dan muat '
      'halaman berikutnya', (tester) async {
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
          '/a/Guiltythree' => url.queryParameters['sort'] == 'RATING'
              ? _authorPage(['buku-rating'])
              : _authorPage(['buku-penulis']),
          '/a/Guiltythree/completed' =>
            url.queryParameters['page'] == '2'
                ? _authorPage(['buku-c'])
                : _authorPage(['buku-a', 'buku-b'], hasNext: true),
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
        home: NovelCatalogScreen(
          site: site,
          client: client,
          initialAuthor: 'Guiltythree',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Buku oleh Guiltythree'), findsOneWidget);
    expect(find.text('Judul buku-penulis'), findsOneWidget);
    expect(find.text('Populer minggu ini'), findsOneWidget);
    expect(find.text('Semua status'), findsOneWidget);
    expect(find.text('Buku Sidebar'), findsNothing);

    await tester.ensureVisible(find.text('Rating tertinggi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rating tertinggi'));
    await tester.pumpAndSettle();
    expect(find.text('Judul buku-rating'), findsOneWidget);
    expect(seen.last.path, '/a/Guiltythree');
    expect(seen.last.queryParameters['sort'], 'RATING');

    await tester.ensureVisible(find.text('Tamat saja'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamat saja'));
    await tester.pumpAndSettle();
    expect(find.text('Judul buku-a'), findsOneWidget);
    expect(find.text('Judul buku-b'), findsOneWidget);
    expect(find.text('Buku Sidebar'), findsNothing);
    expect(seen.last.path, '/a/Guiltythree/completed');
    expect(seen.last.queryParameters['sort'], 'RATING');

    await tester.tap(find.text('Muat hasil berikutnya (halaman 2)'));
    await tester.pumpAndSettle();
    expect(find.text('Judul buku-c'), findsOneWidget);
    expect(seen.last.path, '/a/Guiltythree/completed');
    expect(seen.last.queryParameters['sort'], 'RATING');
    expect(seen.last.queryParameters['page'], '2');
    await expectLater(
      find.byType(Scaffold).last,
      matchesGoldenFile('goldens/novel_author_order_status_p0_rb2.png'),
    );
  });
}
