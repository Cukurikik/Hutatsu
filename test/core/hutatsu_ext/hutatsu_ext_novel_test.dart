import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';

/// Bentuk HTML meniru halaman NovelBin asli yang diinspeksi
/// 21 Des 2026 dari lime (katalog `/`, detail `/b/<slug>`, arsip
/// ajax chapter, `#chr-content`). Fixture ini hanya untuk parser;
/// bukti data nyata ada di laporan P0 RB2 isi ulang 2.
const _catalogHtml = '''
<html><body>
<a href="https://novelbin.com/b/buku-a" title="Buku A">
  <img src="https://images.novelbin.com/novel_150_223/buku-a.jpg" alt="Buku A">
</a>
<a href="https://novelbin.com/b/buku-a/chapter-9-terbaru">Chapter 9</a>
<a href="https://novelbin.com/b/buku-a" title="Buku A duplikat"></a>
<a href="https://novelbin.com/b/buku-b"><img alt="Buku B"></a>
<a href="https://novelbin.com/genre/action">Action</a>
</body></html>''';

const _detailHtml = '''
<html><head>
<meta property="og:image" content="https://images.novelbin.com/novel/buku-a.jpg">
</head><body>
<h1><a href="https://novelbin.com/b/buku-a"><span>Buku A</span></a></h1>
<div data-novel-id="buku-a"></div>
<div class="desc-text desc-text-collapsed">Sinopsis   buku A.</div>
<a href="https://novelbin.com/b/buku-a/chapter-1-awal">
  <span class="nchr-text chapter-title">Chapter 1: Awal</span></a>
</body></html>''';

const _archiveHtml = '''
<html><body>
<a href="https://novelbin.com/b/buku-a/chapter-1-awal">
  <span class="nchr-text chapter-title">Chapter 1: Awal</span></a>
<a href="https://novelbin.com/b/buku-a/chapter-2-lanjut">
  <span class="nchr-text chapter-title">Chapter 2: Lanjut</span></a>
<a href="https://novelbin.com/b/buku-a/chapter-2-lanjut">duplikat</a>
</body></html>''';

const _chapterHtml = '''
<html><head><title>Buku A – Chapter 1: Awal | Novel Bin</title></head>
<body><div id="chr-content" class="chr-c">
<p>Paragraf pertama.</p><p>  </p><p>Paragraf kedua.</p>
<script>var iklan = 1;</script>
</div><p>Di luar wadah.</p></body></html>''';

void main() {
  final site = hutatsuNovelSites.single;

  test('parser katalog: buku unik, chapter/genre dibuang, cover terbaca', () {
    final items = parseNovelBinCatalog(_catalogHtml, site.baseUrl);
    expect(items.map((i) => i.slug), ['buku-a', 'buku-b']);
    expect(items.first.title, 'Buku A');
    expect(
      items.first.coverUrl.toString(),
      'https://images.novelbin.com/novel_150_223/buku-a.jpg',
    );
    expect(items.last.title, 'Buku B');
  });

  test('parser detail + arsip chapter + teks chapter', () {
    final meta = parseNovelBinDetailMeta(
      _detailHtml,
      Uri.parse('https://novelbin.com/b/buku-a'),
    );
    expect(meta.title, 'Buku A');
    expect(meta.slug, 'buku-a');
    expect(meta.synopsis, 'Sinopsis buku A.');
    expect(meta.coverUrl.toString(), contains('/novel/buku-a.jpg'));

    final chapters = parseNovelBinChapters(_archiveHtml, site.baseUrl);
    expect(chapters.map((c) => c.title), [
      'Chapter 1: Awal',
      'Chapter 2: Lanjut',
    ]);

    final text = parseNovelBinChapterText(_chapterHtml);
    expect(text.title, contains('Chapter 1'));
    expect(text.paragraphs, ['Paragraf pertama.', 'Paragraf kedua.']);
  });

  test('klien rantai katalog→detail ajax→teks, error jujur', () async {
    final requested = <String>[];
    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        requested.add(url.toString());
        final body = switch (url.path) {
          '/' => _catalogHtml,
          '/search' => _catalogHtml,
          '/b/buku-a' => _detailHtml,
          '/ajax/chapter-archive' => _archiveHtml,
          '/b/buku-a/chapter-1-awal' => _chapterHtml,
          _ => '',
        };
        return HutatsuExtHttpResponse(
          statusCode: body.isEmpty ? 404 : 200,
          body: body,
          finalUrl: url,
        );
      },
    );

    final catalog = await client.catalog(site);
    expect(catalog.error, isNull);
    expect(catalog.items, hasLength(2));

    final search = await client.search(site, 'buku a');
    expect(search.items, hasLength(2));
    expect(requested.last, contains('/search?keyword=buku+a'));

    final detail = await client.detail(site, catalog.items.first.detailUrl);
    expect(detail.error, isNull);
    // Arsip ajax (2 chapter) menang atas daftar sebagian detail (1).
    expect(detail.detail!.chapters, hasLength(2));
    expect(
      requested.any((u) => u.contains('/ajax/chapter-archive?novelId=buku-a')),
      isTrue,
    );

    final text = await client.chapterText(detail.detail!.chapters.first.url);
    expect(text.error, isNull);
    expect(text.paragraphs.first, 'Paragraf pertama.');

    final missing = await client.chapterText(
      Uri.parse('https://novelbin.com/b/buku-a/chapter-404'),
    );
    expect(missing.paragraphs, isEmpty);
    expect(missing.error, contains('HTTP 404'));
  });

  test('host blacklist tidak pernah diambil', () async {
    var called = false;
    final client = HutatsuNovelClient(
      fetch: (url, {formBody, referer}) async {
        called = true;
        return HutatsuExtHttpResponse(statusCode: 200, body: '', finalUrl: url);
      },
    );
    final result = await client.chapterText(
      Uri.parse('https://animeindo.cloud/b/x/chapter-1'),
    );
    expect(called, isFalse);
    expect(result.error, contains('blacklist'));
  });
}
