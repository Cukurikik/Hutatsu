import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// P0 RB2 isi ulang 16: urutan + filter status daftar
/// genre novel bawaan. Bentuk HTML meniru halaman genre
/// NovelBin asli yang di-probe 21 Des 2026 dari lime: tiap
/// halaman genre punya dua `select.list-filter-select` —
/// "Sort novels" (Popular this week tanpa parameter, Last
/// updated `?sort=LASTEST`, Recently added `?sort=NEW`,
/// Top (most viewed) `?sort=ALL_TIME`, Top rated
/// `?sort=RATING`, Most chapters `?sort=CHAPTERS`) dan
/// "Filter by status" (`/genre/<slug>[/ongoing|completed]`);
/// Fantasy Rating/Terakhir/Berbaru overlap 0/20 dengan
/// bawaan, Tamat saja 5/20, pagination kombinasi overlap
/// 0. Fixture hanya untuk parser/UI; bukti data nyata di
/// laporan P0-RB2-ISIULANG16-21DES.md.
String _genrePage(List<String> slugs, {bool hasNext = false}) {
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
            '<a href="https://novelbin.com/genre/fantasy/completed'
            '?sort=RATING&page=2">'
            '<span>2</span></a></li></ul>'
      : '';
  return '<html><body>$rows$sidebar$pagination</body></html>';
}

void main() {
  final site = hutatsuNovelSites.single;
  HutatsuNovelGenre bySlug(String slug) =>
      hutatsuNovelGenres.singleWhere((g) => g.slug == slug);

  test('genre() urutan+status: path status, ?sort= situs, '
      'bawaan tanpa parameter, sidebar dibuang', () async {
    final seen = <Uri>[];
    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        seen.add(url);
        final body = url.queryParameters['page'] == '2'
            ? _genrePage(['buku-c'])
            : _genrePage(['buku-a', 'buku-b'], hasNext: true);
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: body,
          finalUrl: url,
        );
      },
    );

    final rated = await client.genre(
      site,
      bySlug('fantasy'),
      order: HutatsuNovelGenreOrder.topRated,
      status: HutatsuNovelSortStatus.completed,
    );
    expect(rated.error, isNull);
    expect(rated.items.map((i) => i.slug), ['buku-a', 'buku-b']);
    expect(seen.last.path, '/genre/fantasy/completed');
    expect(seen.last.queryParameters['sort'], 'RATING');

    final page2 = await client.genre(
      site,
      bySlug('fantasy'),
      page: 2,
      order: HutatsuNovelGenreOrder.topRated,
      status: HutatsuNovelSortStatus.completed,
    );
    expect(page2.items.map((i) => i.slug), ['buku-c']);
    expect(seen.last.path, '/genre/fantasy/completed');
    expect(seen.last.queryParameters['sort'], 'RATING');
    expect(seen.last.queryParameters['page'], '2');

    final latest = await client.genre(
      site,
      bySlug('fantasy'),
      order: HutatsuNovelGenreOrder.lastUpdated,
      status: HutatsuNovelSortStatus.ongoing,
    );
    expect(latest.items, isNotEmpty);
    expect(seen.last.path, '/genre/fantasy/ongoing');
    expect(seen.last.queryParameters['sort'], 'LASTEST');

    final plain = await client.genre(site, bySlug('fantasy'));
    expect(plain.items, isNotEmpty);
    expect(seen.last.path, '/genre/fantasy');
    expect(seen.last.queryParameters, isEmpty);
  });

  testWidgets('chip Fantasy lalu Rating tertinggi dan '
      'Tamat saja membuka genre tamat rating dan muat '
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
          '/' => _genrePage(['buku-awal']),
          '/genre/fantasy' => url.queryParameters['sort'] == 'RATING'
              ? _genrePage(['buku-rating'])
              : _genrePage(['buku-fantasy']),
          '/genre/fantasy/completed' =>
            url.queryParameters['page'] == '2'
                ? _genrePage(['buku-c'])
                : _genrePage(['buku-a', 'buku-b'], hasNext: true),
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
    expect(find.text('Rating tertinggi'), findsNothing);
    expect(find.text('Tamat saja'), findsNothing);

    await tester.ensureVisible(find.text('Fantasy'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fantasy'));
    await tester.pumpAndSettle();
    expect(find.text('Judul buku-fantasy'), findsOneWidget);
    expect(find.text('Populer minggu ini'), findsOneWidget);
    expect(find.text('Semua status'), findsOneWidget);

    await tester.ensureVisible(find.text('Rating tertinggi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rating tertinggi'));
    await tester.pumpAndSettle();
    expect(find.text('Judul buku-rating'), findsOneWidget);
    expect(seen.last.queryParameters['sort'], 'RATING');

    await tester.ensureVisible(find.text('Tamat saja'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamat saja'));
    await tester.pumpAndSettle();
    expect(find.text('Judul buku-a'), findsOneWidget);
    expect(find.text('Judul buku-b'), findsOneWidget);
    expect(find.text('Buku Sidebar'), findsNothing);
    expect(seen.last.path, '/genre/fantasy/completed');
    expect(seen.last.queryParameters['sort'], 'RATING');

    await tester.tap(find.text('Muat hasil berikutnya (halaman 2)'));
    await tester.pumpAndSettle();
    expect(find.text('Judul buku-c'), findsOneWidget);
    expect(seen.last.queryParameters['sort'], 'RATING');
    expect(seen.last.queryParameters['page'], '2');
    await expectLater(
      find.byType(Scaffold).last,
      matchesGoldenFile('goldens/novel_genre_order_status_p0_rb2.png'),
    );
  });
}
