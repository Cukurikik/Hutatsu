import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';

const catalogHtml = '''
<html><body>
<article><a href="https://lk21layarkaca21film.com/trending/film-a-2026/"
 title="Permalink to: Film A (2026)"><img src="/a.jpg" alt="Film A"></a></article>
<article><a href="https://lk21layarkaca21film.com/trending/film-b-2026/"
 title="Permalink ke: Film B (2026)"><img src="/b.jpg" alt="Film B"></a></article>
<a href="https://lk21layarkaca21film.com/quality/hd/" title="HD">
<img src="/hd.png" alt="HD"></a>
</body></html>''';

const detailHtml = '''
<html><head><meta property="og:title" content="Film A (2026)"></head><body>
<div class="gmr-server-wrap muvipro_player_content"
 id="muvipro_player_content_id" data-id="105969">
<div id="p1" class="tab-content-ajax"></div>
<div id="p2" class="tab-content-ajax"></div></div>
</body></html>''';

void main() {
  final entry = hutatsuExtClusterCCatalog.first;

  test('katalog: judul bersih tanpa Permalink, junk dibuang', () async {
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async => HutatsuExtHttpResponse(
        statusCode: 200,
        body: catalogHtml,
        // lk21layarkacafilm.net redirect ke host ini (terbukti 21 Des).
        finalUrl: Uri.parse('https://lk21layarkaca21film.com/'),
      ),
    );
    final result = await client.catalog(entry);
    expect(result.error, isNull);
    expect(result.items.map((e) => e.title),
        ['Film A (2026)', 'Film B (2026)']);
  });

  test('watch: POST ajax per tab mengembalikan server embed', () async {
    final posts = <Map<String, String>>[];
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async {
        if (formBody != null) {
          posts.add(formBody);
          return HutatsuExtHttpResponse(
            statusCode: 200,
            body: '<div class="gmr-embed-responsive"><iframe '
                'src="https://player.example/${formBody['tab']}"></iframe></div>',
            finalUrl: url,
          );
        }
        return HutatsuExtHttpResponse(
          statusCode: 200,
          body: detailHtml,
          finalUrl: url,
        );
      },
    );
    final result = await client.watch(
      entry,
      Uri.parse('https://lk21layarkaca21film.com/trending/film-a-2026/'),
    );
    expect(posts, hasLength(2));
    expect(posts.first['action'], 'muvipro_player_content');
    expect(posts.first['post_id'], '105969');
    expect(result.sources.map((s) => s.label), ['Server 1', 'Server 2']);
    expect(result.error, isNull);
  });

  test('HTTP gagal dilaporkan jujur', () async {
    final client = HutatsuExtClient(
      fetch: (url, {formBody, referer}) async => HutatsuExtHttpResponse(
        statusCode: 403,
        body: 'Forbidden',
        finalUrl: url,
      ),
    );
    final result = await client.catalog(entry);
    expect(result.items, isEmpty);
    expect(result.error, contains('403'));
  });
}
