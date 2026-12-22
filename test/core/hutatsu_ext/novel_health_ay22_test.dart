import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';
import 'package:hutatsu/core/playback/source_health_dashboard.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// AY22: kesehatan sumber bawaan novel tercatat + dashboard jujur.
/// Probe nyata 22 Des 2026 dari lime: NovelBin menjawab 503,
/// Samehadaku/Anoboy/MangaDex/Radio Browser 200. Fixture di sini
/// hanya bentuk respons; bukti nyata di laporan AY22-RB2-22DES.md.
void main() {
  final site = hutatsuNovelSites.single;
  const catalogHtml =
      '<html><body><a href="https://novelbin.com/b/buku-a" '
      'title="Buku A"></a></body></html>';

  HutatsuNovelClient clientWith(
    List<(String, SourceOutcome)> seen,
    HutatsuExtFetcher fetch,
  ) => HutatsuNovelClient(
    fetch: fetch,
    onHealth: (siteId, outcome, responseMs) {
      expect(responseMs, greaterThanOrEqualTo(0));
      seen.add((siteId, outcome));
    },
  );

  test('katalog sukses tercatat ok, 503 tercatat error', () async {
    final seen = <(String, SourceOutcome)>[];
    final ok = clientWith(
      seen,
      (url, {formBody, referer}) async => HutatsuExtHttpResponse(
        statusCode: 200,
        body: catalogHtml,
        finalUrl: url,
      ),
    );
    expect((await ok.catalog(site)).error, isNull);
    expect(seen, [('novelbin', SourceOutcome.ok)]);

    final down = clientWith(
      seen,
      (url, {formBody, referer}) async =>
          HutatsuExtHttpResponse(statusCode: 503, body: '', finalUrl: url),
    );
    expect((await down.catalog(site)).error, contains('HTTP 503'));
    expect(seen.last, ('novelbin', SourceOutcome.error));
  });

  test('katalog kosong terbaca = empty (hidup), lempar = error', () async {
    final seen = <(String, SourceOutcome)>[];
    final empty = clientWith(
      seen,
      (url, {formBody, referer}) async => HutatsuExtHttpResponse(
        statusCode: 200,
        body: '<html><body></body></html>',
        finalUrl: url,
      ),
    );
    expect((await empty.catalog(site)).items, isEmpty);
    expect(seen, [('novelbin', SourceOutcome.empty)]);

    final boom = clientWith(seen, (url, {formBody, referer}) async {
      throw StateError('jaringan mati');
    });
    expect((await boom.catalog(site)).error, isNotNull);
    expect(seen.last, ('novelbin', SourceOutcome.error));
  });

  test('blacklist dan kata kunci kosong tidak dicatat', () async {
    final seen = <(String, SourceOutcome)>[];
    final client = clientWith(
      seen,
      (url, {formBody, referer}) async =>
          HutatsuExtHttpResponse(statusCode: 200, body: '', finalUrl: url),
    );
    await client.chapterText(
      Uri.parse('https://animeindo.cloud/b/x/chapter-1'),
    );
    await client.search(site, '   ');
    expect(seen, isEmpty);
  });

  test('detail dan chapter gagal tercatat error', () async {
    final seen = <(String, SourceOutcome)>[];
    final client = clientWith(
      seen,
      (url, {formBody, referer}) async =>
          HutatsuExtHttpResponse(statusCode: 503, body: '', finalUrl: url),
    );
    await client.detail(site, Uri.parse('https://novelbin.com/b/buku-a'));
    await client.chapterText(
      Uri.parse('https://novelbin.com/b/buku-a/chapter-1'),
    );
    expect(seen, [
      ('novelbin', SourceOutcome.error),
      ('novelbin', SourceOutcome.error),
    ]);
  });

  test('dashboard: reason timeout/blocked bukan healthy', () {
    SourceHealthRecord rec(String reason) => SourceHealthRecord(
      status: SourceHealth.ok,
      reason: reason,
      checkedAtMs: 100000,
      responseMs: 300,
      lastSuccessAtMs: 90000,
    );
    final d = buildSourceHealthDashboard(
      sources: [
        (id: EntityId('a'), name: 'Alpha'),
        (id: EntityId('b'), name: 'Beta'),
        (id: EntityId('c'), name: 'Gamma'),
      ],
      recordOf: (id) => switch (id) {
        'a' => rec('timeout'),
        'b' => rec('blocked'),
        _ => rec('slow'),
      },
      trustById: const {},
      activeId: null,
      block: null,
    );
    final byId = {for (final e in d.entries) e.id: e};
    expect(byId['a']!.status, SourceDashboardStatus.failed);
    expect(byId['a']!.latencyMs, isNull);
    expect(byId['a']!.canSwitch, isFalse);
    expect(byId['b']!.status, SourceDashboardStatus.failed);
    expect(byId['c']!.status, SourceDashboardStatus.slow);
  });
}
