import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';

/// AY20 RB2: kesehatan sumber bawaan film tercatat pola yang
/// sama dengan novel AY22 (sisa AY22 bernama). Fixture hanya
/// bentuk respons; mekanisme situs nyata terbukti probe P0
/// RB2 21 Des 2026 (403 bioskopkeren dsb di laporan lama).
void main() {
  final entry = hutatsuExtClusterCCatalog.first;

  const catalogHtml = '''
<html><body>
<article><a href="https://lk21layarkaca21film.com/trending/film-a-2026/"
 title="Permalink to: Film A (2026)"><img src="/a.jpg" alt="Film A"></a></article>
</body></html>''';

  const detailHtml = '''
<html><head><meta property="og:title" content="Film A (2026)"></head><body>
<div class="gmr-server-wrap muvipro_player_content"
 id="muvipro_player_content_id" data-id="105969">
<div id="p1" class="tab-content-ajax"></div>
</div></body></html>''';

  HutatsuExtClient clientWith(
    List<(String, SourceOutcome)> seen,
    HutatsuExtFetcher fetch,
  ) => HutatsuExtClient(
    fetch: fetch,
    onHealth: (siteId, outcome, responseMs) {
      expect(responseMs, greaterThanOrEqualTo(0));
      seen.add((siteId, outcome));
    },
  );

  HutatsuExtHttpResponse ok(Uri url, String body) =>
      HutatsuExtHttpResponse(statusCode: 200, body: body, finalUrl: url);

  test('katalog sukses ok, 403 error, kosong empty, lempar error', () async {
    final seen = <(String, SourceOutcome)>[];
    final good = clientWith(seen, (url, {formBody, referer}) async {
      // Redirect mirror terbukti: finalUrl host film21.
      return HutatsuExtHttpResponse(
        statusCode: 200,
        body: catalogHtml,
        finalUrl: Uri.parse('https://lk21layarkaca21film.com/'),
      );
    });
    expect((await good.catalog(entry)).error, isNull);
    expect(seen, [(entry.id, SourceOutcome.ok)]);

    final blocked = clientWith(seen, (url, {formBody, referer}) async {
      return HutatsuExtHttpResponse(
        statusCode: 403,
        body: 'Forbidden',
        finalUrl: url,
      );
    });
    expect((await blocked.catalog(entry)).error, contains('403'));
    expect(seen.last, (entry.id, SourceOutcome.error));

    final empty = clientWith(seen, (url, {formBody, referer}) async {
      return ok(url, '<html><body></body></html>');
    });
    expect((await empty.catalog(entry)).items, isEmpty);
    expect(seen.last, (entry.id, SourceOutcome.empty));

    final boom = clientWith(seen, (url, {formBody, referer}) async {
      throw StateError('jaringan mati');
    });
    expect((await boom.catalog(entry)).error, isNotNull);
    expect(seen.last, (entry.id, SourceOutcome.error));
    expect(seen, hasLength(4));
  });

  test('cari/genre/country/year tercatat; lokal tak tercatat', () async {
    final seen = <(String, SourceOutcome)>[];
    final client = clientWith(seen, (url, {formBody, referer}) async {
      return ok(url, catalogHtml);
    });
    await client.search(entry, 'film');
    await client.genre(entry, 'action');
    await client.country(entry, 'indonesia');
    await client.year(entry, 2026);
    expect(seen, hasLength(4));
    expect(seen.every((s) => s.$1 == entry.id), isTrue);

    // Masukan lokal / path tak tersedia: bukan kegagalan sumber.
    await client.search(entry, '   ');
    await client.genre(entry, 'genre-tidak-ada');
    await client.country(entry, 'negara-tidak-ada');
    await client.year(entry, 1800);
    expect(seen, hasLength(4));
  });

  test('watch sumber terbaca ok, tanpa sumber empty, 403 error', () async {
    final seen = <(String, SourceOutcome)>[];
    final good = clientWith(seen, (url, {formBody, referer}) async {
      if (formBody != null) {
        return ok(
          url,
          '<div class="gmr-embed-responsive"><iframe '
          'src="https://player.example/1"></iframe></div>',
        );
      }
      return ok(url, detailHtml);
    });
    final watched = await good.watch(
      entry,
      Uri.parse('https://lk21layarkaca21film.com/trending/film-a-2026/'),
    );
    expect(watched.sources, isNotEmpty);
    expect(seen, [(entry.id, SourceOutcome.ok)]);

    final noSource = clientWith(seen, (url, {formBody, referer}) async {
      return ok(
        url,
        '<html><head><meta property="og:title" '
        'content="Film A"></head><body></body></html>',
      );
    });
    final emptyWatch = await noSource.watch(
      entry,
      Uri.parse('https://lk21layarkaca21film.com/trending/film-a-2026/'),
    );
    expect(emptyWatch.sources, isEmpty);
    expect(seen.last, (entry.id, SourceOutcome.empty));

    final blocked = clientWith(seen, (url, {formBody, referer}) async {
      return HutatsuExtHttpResponse(
        statusCode: 403,
        body: 'Forbidden',
        finalUrl: url,
      );
    });
    await blocked.watch(
      entry,
      Uri.parse('https://lk21layarkaca21film.com/trending/film-a-2026/'),
    );
    expect(seen.last, (entry.id, SourceOutcome.error));

    // Blacklist tidak diambil, tidak dicatat.
    await blocked.watch(
      entry,
      Uri.parse('https://animeindo.cloud/trending/film-a-2026/'),
    );
    expect(seen, hasLength(3));
  });
}
