import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';

/// P0 RB2 isi ulang 6: bentuk HTML meniru halaman cari NovelBin
/// asli yang di-probe ulang 21 Des 2026 dari lime —
/// `/search?keyword=hogwarts` 200 berisi hasil asli
/// (`.novel-title`) plus sidebar rekomendasi `.row.hot-item`;
/// cari tanpa hasil berisi nol hasil tapi sidebar tetap ada.
/// Fixture hanya untuk parser/klien; bukti nyata di laporan
/// P0-RB2-ISIULANG6-21DES.md.
const _searchHtml = '''
<html><body>
<div class="col-xs-12 col-sm-12 col-md-9 col-novel-main">
  <h3 class="novel-title">
    <a href="https://novelbin.com/b/a-life-in-hogwarts"
       title="A Life in Hogwarts">A Life in Hogwarts</a>
  </h3>
  <h3 class="novel-title">
    <a href="https://novelbin.com/b/hogwarts-model-wizard"
       title="Hogwarts Model Wizard">Hogwarts Model Wizard</a>
  </h3>
</div>
<div class="row hot-item">
  <h3 class="s-title">
    <a href="https://novelbin.com/b/buku-sidebar-panas"
       title="Buku Sidebar Panas">Buku Sidebar Panas</a>
  </h3>
</div>
</body></html>''';

const _searchEmptyHtml = '''
<html><body>
<div class="col-xs-12 col-sm-12 col-md-9 col-novel-main">
  <p>No novel found.</p>
</div>
<div class="row hot-item">
  <h3 class="s-title">
    <a href="https://novelbin.com/b/buku-sidebar-panas"
       title="Buku Sidebar Panas">Buku Sidebar Panas</a>
  </h3>
</div>
</body></html>''';

void main() {
  final site = hutatsuNovelSites.single;

  test('parser cari: hasil asli saja, sidebar hot-item dibuang', () {
    final items = parseNovelBinCatalog(_searchHtml, site.baseUrl);
    expect(items.map((i) => i.slug), [
      'a-life-in-hogwarts',
      'hogwarts-model-wizard',
    ]);
  });

  test('parser cari kosong: nol item, bukan buku sidebar', () {
    expect(parseNovelBinCatalog(_searchEmptyHtml, site.baseUrl), isEmpty);
  });

  test('klien cari tanpa hasil jujur, kata kunci kosong tanpa fetch',
      () async {
    var fetches = 0;
    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        fetches++;
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: _searchEmptyHtml,
          finalUrl: url,
        );
      },
    );

    final none = await client.search(site, 'zzzqqqxxxnothing');
    expect(none.items, isEmpty);
    expect(none.error, contains('Tidak ada novel yang cocok'));
    expect(none.error, contains('zzzqqqxxxnothing'));

    final blank = await client.search(site, '   ');
    expect(blank.items, isEmpty);
    expect(blank.error, contains('kosong'));
    expect(fetches, 1, reason: 'kata kunci kosong tidak boleh fetch');
  });
}
