import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext_a/hutatsu_ext_a.dart';

String b64(String value) => base64.encode(utf8.encode(value));

const goodHash =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

Map<String, dynamic> entryJson({
  String id = 'samehadaku',
  Object? nsfw = false,
  String artifactUrl = 'https://cdn.example/ext.zip',
  String sha256 = goodHash,
  String version = '1.0.0',
}) {
  return {
    'id': id,
    'name': 'Samehadaku',
    'version': version,
    'lang': 'id',
    'nsfw': nsfw,
    'artifactUrl': artifactUrl,
    'sha256': sha256,
  };
}

String indexJson(List<Map<String, dynamic>> entries) {
  return jsonEncode({
    'schemaVersion': 1,
    'generatedAt': '2026-12-18T00:00:00Z',
    'entries': entries,
  });
}

void main() {
  group('katalog klaster A', () {
    test('20 entri menaungi 22 situs, integritas bersih', () {
      expect(hutatsuExtACatalog, hasLength(20));
      final hosts = hutatsuExtACatalog
          .expand((s) => s.baseUrls)
          .map((u) => Uri.parse(u).host)
          .toList();
      expect(hosts, hasLength(22));
      expect(hutatsuExtAValidateCatalog(hutatsuExtACatalog), isEmpty);
    });

    test('blacklist dan registry mati di luar katalog', () {
      final hosts = hutatsuExtACatalog
          .expand((s) => s.baseUrls)
          .map((u) => Uri.parse(u).host);
      expect(hosts, isNot(contains('animeindo.cloud')));
      expect(hosts, isNot(contains('myanimeku.com')));
      expect(hutatsuExtAIsBlacklistedHost('animeindo.cloud'), isTrue);
      expect(hutatsuExtAIsBlacklistedHost('x.animeindo.cloud'), isTrue);
      expect(hutatsuExtAIsBlacklistedHost('myanimeku.com'), isTrue);
      expect(hutatsuExtAIsBlacklistedHost('samehadaku.li'), isFalse);
    });

    test('mirror satu ekstensi dua baseURL; pipeline tetap 3 entri', () {
      expect(hutatsuExtAById('anichin')!.baseUrls, hasLength(2));
      expect(hutatsuExtAById('lmanime')!.baseUrls, hasLength(2));
      for (final id in ['samehadaku', 'anoboy', 'anime-indo']) {
        expect(hutatsuExtAById(id)!.mirrorGroup, 'pipeline-samehadaku');
        expect(hutatsuExtAById(id)!.baseUrls, hasLength(1));
      }
    });

    test('animesub+animeplay ditahan, sisanya terbukti', () {
      final held = hutatsuExtACatalog.where((s) => s.activationHeld);
      expect(held.map((s) => s.id), ['animesub', 'animeplay']);
    });

    test('direct MP4 hanya nontonanimeid+animechina', () {
      final direct = hutatsuExtACatalog
          .where(
            (s) => s.mechanisms.contains(HutatsuExtAMechanism.directMp4),
          )
          .map((s) => s.id);
      expect(direct, ['nontonanimeid', 'animechina']);
    });

    test('subtitle semua belum terkonfirmasi, NSFW belum dinilai', () {
      for (final site in hutatsuExtACatalog) {
        expect(site.subtitleConfirmed, isFalse, reason: site.id);
        expect(site.nsfw, HutatsuExtANsfw.unassessed, reason: site.id);
      }
    });
  });

  group('index fail-closed', () {
    final now = DateTime.utc(2026, 12, 18, 12);

    test('index sah diterima', () {
      final result = hutatsuExtAParseIndex(
        indexJson([entryJson()]),
        now: now,
      );
      expect(result.isOk, isTrue);
      expect(result.index!.entries.single.id, 'samehadaku');
    });

    test('field tak dikenal, duplikat, id asing ditolak', () {
      final unknown = jsonDecode(indexJson([entryJson()]))
          as Map<String, dynamic>;
      unknown['surprise'] = true;
      expect(
        hutatsuExtAParseIndex(jsonEncode(unknown), now: now).reject,
        HutatsuExtAIndexReject.unknownField,
      );
      expect(
        hutatsuExtAParseIndex(
          indexJson([entryJson(), entryJson()]),
          now: now,
        ).reject,
        HutatsuExtAIndexReject.duplicateId,
      );
      expect(
        hutatsuExtAParseIndex(
          indexJson([entryJson(id: 'bukan-katalog')]),
          now: now,
        ).reject,
        HutatsuExtAIndexReject.unknownCatalogId,
      );
    });

    test('non-https, blacklist, hash rusak, nsfw bukan bool ditolak', () {
      expect(
        hutatsuExtAParseIndex(
          indexJson([entryJson(artifactUrl: 'http://cdn.example/x.zip')]),
          now: now,
        ).reject,
        HutatsuExtAIndexReject.badArtifactUrl,
      );
      expect(
        hutatsuExtAParseIndex(
          indexJson(
            [entryJson(artifactUrl: 'https://animeindo.cloud/x.zip')],
          ),
          now: now,
        ).reject,
        HutatsuExtAIndexReject.blacklistedHost,
      );
      expect(
        hutatsuExtAParseIndex(
          indexJson([entryJson(sha256: 'XYZ')]),
          now: now,
        ).reject,
        HutatsuExtAIndexReject.badSha256,
      );
      expect(
        hutatsuExtAParseIndex(
          indexJson([entryJson(nsfw: 'false')]),
          now: now,
        ).reject,
        HutatsuExtAIndexReject.badNsfw,
      );
    });

    test('generatedAt tanpa zona / masa jauh ditolak', () {
      final noTz = jsonEncode({
        'schemaVersion': 1,
        'generatedAt': '2026-12-18T00:00:00',
        'entries': <dynamic>[],
      });
      expect(
        hutatsuExtAParseIndex(noTz, now: now).reject,
        HutatsuExtAIndexReject.badGeneratedAt,
      );
      final future = jsonEncode({
        'schemaVersion': 1,
        'generatedAt': '2027-01-18T00:00:00Z',
        'entries': <dynamic>[],
      });
      expect(
        hutatsuExtAParseIndex(future, now: now).reject,
        HutatsuExtAIndexReject.generatedAtTooFarFuture,
      );
    });
  });

  group('hash artefak', () {
    test('match, mismatch, malformed', () {
      final bytes = utf8.encode('artefak-contoh');
      final hash = hutatsuExtASha256Hex(bytes);
      expect(
        hutatsuExtAVerifyArtifact(bytes: bytes, expectedSha256: hash),
        HutatsuExtAHashVerdict.match,
      );
      expect(
        hutatsuExtAVerifyArtifact(bytes: bytes, expectedSha256: goodHash),
        HutatsuExtAHashVerdict.mismatch,
      );
      expect(
        hutatsuExtAVerifyArtifact(bytes: bytes, expectedSha256: 'ABC'),
        HutatsuExtAHashVerdict.malformedExpected,
      );
    });
  });

  group('gate', () {
    final bytes = utf8.encode('artefak-contoh');
    final hash = hutatsuExtASha256Hex(bytes);

    HutatsuExtAGateContext context({
      bool identityLoaded = true,
      bool isKids = false,
      bool isIncognito = false,
      bool adultToggle18 = true,
    }) {
      return HutatsuExtAGateContext(
        identityLoaded: identityLoaded,
        isKids: isKids,
        isIncognito: isIncognito,
        adultToggle18: adultToggle18,
      );
    }

    HutatsuExtAGateRequest request({
      String entryId = 'samehadaku',
      String artifactUrl = 'https://cdn.example/ext.zip',
      bool indexNsfw = false,
      List<int>? artifactBytes,
      String? expectedSha256,
    }) {
      return HutatsuExtAGateRequest(
        entryId: entryId,
        artifactUrl: artifactUrl,
        indexNsfw: indexNsfw,
        artifactBytes: artifactBytes ?? bytes,
        expectedSha256: expectedSha256 ?? hash,
      );
    }

    test('jalur sah diizinkan (toggle 18+ karena NSFW belum dinilai)', () {
      expect(hutatsuExtAGate(context(), request()),
          HutatsuExtAGateDecision.allowed);
    });

    test('identitas, Kids, incognito ditolak berurutan', () {
      expect(
        hutatsuExtAGate(context(identityLoaded: false), request()),
        HutatsuExtAGateDecision.identityNotLoaded,
      );
      expect(
        hutatsuExtAGate(context(isKids: true), request()),
        HutatsuExtAGateDecision.kidsProfile,
      );
      expect(
        hutatsuExtAGate(context(isIncognito: true), request()),
        HutatsuExtAGateDecision.incognito,
      );
    });

    test('sumber belum terbukti ditahan aktivasi', () {
      for (final id in ['animesub', 'animeplay']) {
        expect(
          hutatsuExtAGate(context(), request(entryId: id)),
          HutatsuExtAGateDecision.sourceUnprovenHeld,
        );
      }
    });

    test('NSFW belum dinilai tanpa toggle 18+ ditolak', () {
      expect(
        hutatsuExtAGate(context(adultToggle18: false), request()),
        HutatsuExtAGateDecision.nsfwNeedsAdultToggle,
      );
    });

    test('artefak non-https/blacklist/hash salah ditolak', () {
      expect(
        hutatsuExtAGate(
          context(),
          request(artifactUrl: 'http://cdn.example/ext.zip'),
        ),
        HutatsuExtAGateDecision.nonHttpsUrl,
      );
      expect(
        hutatsuExtAGate(
          context(),
          request(artifactUrl: 'https://myanimeku.com/ext.zip'),
        ),
        HutatsuExtAGateDecision.blacklistedHost,
      );
      expect(
        hutatsuExtAGate(context(), request(expectedSha256: goodHash)),
        HutatsuExtAGateDecision.hashMismatch,
      );
    });
  });

  group('decode embed fail-closed', () {
    test('https absolut dan base64 iframe diterima', () {
      expect(
        hutatsuExtADecodeEmbed('https://player.example/e/1'),
        'https://player.example/e/1',
      );
      expect(
        hutatsuExtADecodeEmbed(
          b64('<iframe src="https://player.example/e/2"></iframe>'),
        ),
        'https://player.example/e/2',
      );
      expect(
        hutatsuExtADecodeEmbed(b64('https://player.example/e/3')),
        'https://player.example/e/3',
      );
    });

    test('javascript/data/http/relatif/#/base64 bukan URL ditolak', () {
      for (final raw in [
        'javascript:alert(1)',
        'data:text/html,halo',
        'http://player.example/e/1',
        '/embed/1',
        '#',
        '',
        b64('bukan url sama sekali'),
        b64('<iframe src="http://player.example/e/1"></iframe>'),
        b64('<iframe src="/relatif"></iframe>'),
        'https://animeindo.cloud/e/1',
      ]) {
        expect(hutatsuExtADecodeEmbed(raw), isNull, reason: raw);
      }
    });
  });

  group('parser fixture', () {
    test('daftar/cari: judul, url, cover', () {
      const html = '''
        <a href="/anime/contoh/" title="Contoh"><img src="/cover.jpg"></a>
        <a href="https://situs.example/anime/lain/">Lain</a>
        <a href="http://situs.example/anime/http/">HTTP ditolak</a>
      ''';
      final items = hutatsuExtAParseListing(html, 'https://situs.example');
      expect(items, hasLength(2));
      expect(items.first.title, 'Contoh');
      expect(items.first.coverUrl, 'https://situs.example/cover.jpg');
    });

    test('detail: metadata, genre, episode urut dedupe', () {
      const html = '''
        <html><head>
        <meta property="og:image" content="https://img.example/c.jpg">
        <meta property="og:description" content="Sinopsis contoh">
        </head><body>
        <h1>Judul Contoh</h1><p>Status Ongoing</p>
        <a href="/genre/action/">Action</a>
        <a href="/genre/drama/">Drama</a>
        <a href="/contoh-episode-2/">Episode 2</a>
        <a href="/contoh-episode-1/">Episode 1</a>
        <a href="/contoh-episode-1/">Episode 1 lagi</a>
        </body></html>
      ''';
      final detail = hutatsuExtAParseDetail(html, 'https://situs.example');
      expect(detail.title, 'Judul Contoh');
      expect(detail.coverUrl, 'https://img.example/c.jpg');
      expect(detail.genres, ['Action', 'Drama']);
      expect(detail.status, 'Ongoing');
      expect(detail.episodes.map((e) => e.number), [1, 2]);
    });

    test('episode animestream: iframe blogger + opsi base64', () {
      final option = b64(
        '<iframe src="https://player.example/e/hd2"></iframe>',
      );
      final html = '''
        <iframe src="https://www.blogger.example/video.g?token=contoh"></iframe>
        <select><option value="$option">HD-2</option>
        <option value="${b64('sampah')}">Rusak</option></select>
      ''';
      final episode =
          hutatsuExtAParseEpisode(html, 'https://situs.example/ep-1/');
      expect(episode.sources, hasLength(2));
      expect(episode.sources.last.label, 'HD-2');
      expect(episode.subtitleTracks, isEmpty);
    });

    test('episode direct MP4 data-embed + track nyata saja', () {
      const html = '''
        <div data-embed="https://cdn.example/video/contoh.mp4"></div>
        <video><track src="/sub/id.vtt" srclang="id" label="Indonesia"></video>
      ''';
      final episode =
          hutatsuExtAParseEpisode(html, 'https://situs.example/seri.html');
      expect(episode.sources.single.kind, HutatsuExtASourceKind.directMp4);
      expect(episode.subtitleTracks.single.language, 'id');
      expect(
        episode.subtitleTracks.single.url,
        'https://situs.example/sub/id.vtt',
      );
    });

    test('trembed hop, meta embedUrl, opsi /v/N/', () {
      const trembed =
          '<iframe src="https://situs.example/?trembed=0&trid=9&trtype=2"></iframe>';
      final hop = hutatsuExtAParseEpisode(trembed, 'https://situs.example');
      expect(hop.sources.single.kind, HutatsuExtASourceKind.trembedHop);

      const meta = '''
        <meta itemprop="embedUrl" content="https://player.example/e/meta">
        <select><option value="/contoh-episode-1/v/2/">Server 2</option></select>
      ''';
      final episode =
          hutatsuExtAParseEpisode(meta, 'https://situs.example/ep/');
      expect(episode.sources, hasLength(2));
      final serverPage = episode.sources
          .singleWhere((s) => s.kind == HutatsuExtASourceKind.serverPage);
      expect(serverPage.url, 'https://situs.example/contoh-episode-1/v/2/');
    });

    test('onclick donghuazone + SSR videos, embed # ditolak', () {
      const html = '''
        <button onclick="changeServer(this,'https://player.example/e/multi')">Multi Sub</button>
        <script>videos:[{host_name:"VIP",embed:"https://player.example/?id=1"},{host_name:"OK",embed:"https://player.example/#"}]</script>
      ''';
      final episode =
          hutatsuExtAParseEpisode(html, 'https://situs.example/ep.html');
      expect(episode.sources, hasLength(2));
      expect(episode.sources.map((s) => s.label), ['Multi Sub', 'VIP']);
    });

    test('donghuanation: player-config url + API JSON', () {
      const html = '''
        <button data-player-config-url="/api/player-config?episode_id=1&server_id=2">Multi</button>
      ''';
      final episode =
          hutatsuExtAParseEpisode(html, 'https://situs.example/watch/x');
      expect(
        episode.playerConfigUrls.single,
        'https://situs.example/api/player-config?episode_id=1&server_id=2',
      );
      final source = hutatsuExtAParsePlayerConfig(
        '{"provider":"iframe","embed_url":"/stream/embed/tokencontoh"}',
        'https://situs.example',
      );
      expect(source!.kind, HutatsuExtASourceKind.apiPlayerConfig);
      expect(source.url, 'https://situs.example/stream/embed/tokencontoh');
      expect(
        hutatsuExtAParsePlayerConfig(
          '{"provider":"x","embed_url":"javascript:alert(1)"}',
          'https://situs.example',
        ),
        isNull,
      );
      expect(hutatsuExtAParsePlayerConfig('bukan json', 'https://x.example'),
          isNull);
    });

    test('cover img data-src bukan sumber; video source iya', () {
      const html = '''
        <img data-src="https://img.example/cover.jpg">
        <video><source src="https://cdn.example/v.mp4"></video>
      ''';
      final episode =
          hutatsuExtAParseEpisode(html, 'https://situs.example/ep/');
      expect(episode.sources.single.url, 'https://cdn.example/v.mp4');
      expect(episode.sources.single.kind, HutatsuExtASourceKind.directMp4);
    });

    test('embed jahat di episode dibuang semua', () {
      const html = '''
        <iframe src="javascript:alert(1)"></iframe>
        <iframe src="http://player.example/e/1"></iframe>
        <iframe src="/relatif"></iframe>
        <div data-embed="data:text/html,halo"></div>
      ''';
      final episode =
          hutatsuExtAParseEpisode(html, 'https://situs.example/ep/');
      expect(episode.sources, isEmpty);
    });
  });
}
