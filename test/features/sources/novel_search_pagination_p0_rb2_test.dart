import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/features/sources/novel_catalog_screen.dart';

/// P0 RB2 isi ulang 7: pagination hasil cari novel bawaan.
/// Bentuk HTML meniru halaman cari NovelBin asli yang di-probe
/// ulang 21 Des 2026 dari lime — `/search?keyword=hogwarts`
/// halaman 1 = 20 hasil + `.pagination` menautkan `page=2`,
/// `&page=2` = hasil berbeda, `&page=99` = nol hasil; katalog
/// `/` tidak berpaginasi. Fixture hanya untuk parser/klien/UI;
/// bukti data nyata di laporan P0-RB2-ISIULANG7-21DES.md.
String _page(List<String> slugs, {required int current, int? last}) {
  final books = slugs
      .map(
        (s) =>
            '<h3 class="novel-title">'
            '<a href="https://novelbin.com/b/$s" title="Judul $s">'
            'Judul $s</a></h3>',
      )
      .join();
  final links = StringBuffer();
  if (last != null) {
    for (var n = 1; n <= last; n++) {
      links.write(
        '<li${n == current ? ' class="active"' : ''}>'
        '<a href="https://novelbin.com/search?keyword=hogwarts'
        '&amp;page=$n"><span> $n</span></a></li>',
      );
    }
  }
  return '<html><body>$books'
      '<ul class="pagination pagination-sm">$links</ul>'
      '</body></html>';
}

void main() {
  final site = hutatsuNovelSites.single;

  test('hasNext: tautan page lebih besar saja, disabled diabaikan', () {
    expect(
      parseNovelBinHasNext(_page(['a'], current: 1, last: 3), 1),
      isTrue,
    );
    expect(
      parseNovelBinHasNext(_page(['a'], current: 3, last: 3), 3),
      isFalse,
    );
    expect(parseNovelBinHasNext(_page(['a'], current: 1), 1), isFalse);
    const disabledNext =
        '<html><body><ul class="pagination">'
        '<li class="next disabled">'
        '<a href="https://novelbin.com/search?keyword=x&amp;page=2">»</a>'
        '</li></ul></body></html>';
    expect(parseNovelBinHasNext(disabledNext, 1), isFalse);
  });

  test('klien search page 2 mengambil &page=2, page 99 jujur kosong',
      () async {
    final urls = <Uri>[];
    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        urls.add(url);
        final page = url.queryParameters['page'];
        final body = switch (page) {
          null => _page(['satu', 'dua'], current: 1, last: 2),
          '2' => _page(['tiga'], current: 2, last: 2),
          _ => _page(const [], current: 99, last: 2),
        };
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: body,
          finalUrl: url,
        );
      },
    );

    final first = await client.search(site, 'hogwarts');
    expect(first.page, 1);
    expect(first.hasNext, isTrue);
    expect(first.items.map((i) => i.slug), ['satu', 'dua']);

    final second = await client.search(site, 'hogwarts', page: 2);
    expect(urls.last.queryParameters['page'], '2');
    expect(second.page, 2);
    expect(second.hasNext, isFalse);
    expect(second.items.map((i) => i.slug), ['tiga']);

    final beyond = await client.search(site, 'hogwarts', page: 99);
    expect(beyond.items, isEmpty);
    expect(beyond.hasNext, isFalse);
    expect(beyond.error, contains('Tidak ada hasil lagi'));
  });

  testWidgets('cari → muat hasil berikutnya menggabung tanpa duplikat',
      (tester) async {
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
          '/search' => url.queryParameters['page'] == '2'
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
    expect(find.textContaining('Muat hasil berikutnya'), findsNothing);

    await tester.enterText(find.byType(TextField), 'hogwarts');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.text('Judul satu'), findsOneWidget);
    expect(find.text('Judul dua'), findsOneWidget);
    expect(
      find.text('Muat hasil berikutnya (halaman 2)'),
      findsOneWidget,
    );
    await expectLater(
      find.byType(NovelCatalogScreen),
      matchesGoldenFile('goldens/novel_search_pagination_p0_rb2.png'),
    );

    await tester.tap(find.text('Muat hasil berikutnya (halaman 2)'));
    await tester.pumpAndSettle();
    expect(find.text('Judul satu'), findsOneWidget);
    expect(find.text('Judul dua'), findsOneWidget);
    expect(find.text('Judul tiga'), findsOneWidget);
    expect(find.textContaining('Muat hasil berikutnya'), findsNothing);
  });
}
