import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext_a/hutatsu_ext_a.dart';

String b64(String value) => base64.encode(utf8.encode(value));

const goodHash =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';

Map<String, dynamic> entryJson({
  String id = 'samehadaku',
  Object? nsfw = false,
  String artifactUrl = 'https://cdn.example.com/ext.zip',
  String sha256 = goodHash,
  String version = '1.0.0',
  String? name,
  String? lang,
}) {
  final site = hutatsuExtAById(id);
  return {
    'id': id,
    'name': name ?? site?.name ?? 'Samehadaku',
    'version': version,
    'lang': lang ?? site?.languages.first ?? 'id',
    'nsfw': nsfw,
    'artifactUrl': artifactUrl,
    'sha256': sha256,
  };
}

String indexJson(
  List<Map<String, dynamic>> entries, {
  String generatedAt = '2026-12-18T00:00:00Z',
}) {
  return jsonEncode({
    'schemaVersion': 1,
    'generatedAt': generatedAt,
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
          indexJson([entryJson(artifactUrl: 'http://cdn.example.com/x.zip')]),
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
      String artifactUrl = 'https://cdn.example.com/ext.zip',
      bool indexNsfw = false,
      List<int>? artifactBytes,
      String? expectedSha256,
      String? entryName,
      String? entryLang,
      bool omitBytes = false,
    }) {
      final site = hutatsuExtAById(entryId);
      return HutatsuExtAGateRequest(
        indexEntry: HutatsuExtAIndexEntry(
          id: entryId,
          name: entryName ?? site?.name ?? 'Samehadaku',
          version: '1.0.0',
          lang: entryLang ?? site?.languages.first ?? 'id',
          nsfw: indexNsfw,
          artifactUrl: artifactUrl,
          sha256: expectedSha256 ?? hash,
        ),
        artifactBytes: omitBytes ? null : (artifactBytes ?? bytes),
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

    test('kontrol orang tua memblokir ekstensi profil dewasa (B18)', () {
      expect(
        hutatsuExtAGate(
          const HutatsuExtAGateContext(
            identityLoaded: true,
            isKids: false,
            isIncognito: false,
            adultToggle18: true,
            parentalBlockExtensions: true,
          ),
          request(),
        ),
        HutatsuExtAGateDecision.parentalBlocked,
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
          request(artifactUrl: 'http://cdn.example.com/ext.zip'),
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
        hutatsuExtADecodeEmbed('https://player.example.com/e/1'),
        'https://player.example.com/e/1',
      );
      expect(
        hutatsuExtADecodeEmbed(
          b64('<iframe src="https://player.example.com/e/2"></iframe>'),
        ),
        'https://player.example.com/e/2',
      );
      expect(
        hutatsuExtADecodeEmbed(b64('https://player.example.com/e/3')),
        'https://player.example.com/e/3',
      );
    });

    test('javascript/data/http/relatif/#/base64 bukan URL ditolak', () {
      for (final raw in [
        'javascript:alert(1)',
        'data:text/html,halo',
        'http://player.example.com/e/1',
        '/embed/1',
        '#',
        '',
        b64('bukan url sama sekali'),
        b64('<iframe src="http://player.example.com/e/1"></iframe>'),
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
        <a href="https://situs.example.com/anime/lain/">Lain</a>
        <a href="http://situs.example.com/anime/http/">HTTP ditolak</a>
      ''';
      final items = hutatsuExtAParseListing(html, 'https://situs.example.com');
      expect(items, hasLength(2));
      expect(items.first.title, 'Contoh');
      expect(items.first.coverUrl, 'https://situs.example.com/cover.jpg');
    });

    test('detail: metadata, genre, episode urut dedupe', () {
      const html = '''
        <html><head>
        <meta property="og:image" content="https://img.example.com/c.jpg">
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
      final detail = hutatsuExtAParseDetail(html, 'https://situs.example.com');
      expect(detail.title, 'Judul Contoh');
      expect(detail.coverUrl, 'https://img.example.com/c.jpg');
      expect(detail.genres, ['Action', 'Drama']);
      expect(detail.status, 'Ongoing');
      expect(detail.episodes.map((e) => e.number), [1, 2]);
    });

    test('episode animestream: iframe blogger + opsi base64', () {
      final option = b64(
        '<iframe src="https://player.example.com/e/hd2"></iframe>',
      );
      final html = '''
        <iframe src="https://www.blogger.example.com/video.g?token=contoh"></iframe>
        <select><option value="$option">HD-2</option>
        <option value="${b64('sampah')}">Rusak</option></select>
      ''';
      final episode =
          hutatsuExtAParseEpisode(html, 'https://situs.example.com/ep-1/');
      expect(episode.sources, hasLength(2));
      expect(episode.sources.last.label, 'HD-2');
      expect(episode.subtitleTracks, isEmpty);
    });

    test('episode direct MP4 data-embed + track nyata saja', () {
      const html = '''
        <div data-embed="https://cdn.example.com/video/contoh.mp4"></div>
        <video><track src="/sub/id.vtt" srclang="id" label="Indonesia"></video>
      ''';
      final episode =
          hutatsuExtAParseEpisode(html, 'https://situs.example.com/seri.html');
      expect(episode.sources.single.kind, HutatsuExtASourceKind.directMp4);
      expect(episode.subtitleTracks.single.language, 'id');
      expect(
        episode.subtitleTracks.single.url,
        'https://situs.example.com/sub/id.vtt',
      );
    });

    test('trembed hop, meta embedUrl, opsi /v/N/', () {
      const trembed =
          '<iframe src="https://situs.example.com/?trembed=0&trid=9&trtype=2"></iframe>';
      final hop = hutatsuExtAParseEpisode(trembed, 'https://situs.example.com');
      expect(hop.sources.single.kind, HutatsuExtASourceKind.trembedHop);

      const meta = '''
        <meta itemprop="embedUrl" content="https://player.example.com/e/meta">
        <select><option value="/contoh-episode-1/v/2/">Server 2</option></select>
      ''';
      final episode =
          hutatsuExtAParseEpisode(meta, 'https://situs.example.com/ep/');
      expect(episode.sources, hasLength(2));
      final serverPage = episode.sources
          .singleWhere((s) => s.kind == HutatsuExtASourceKind.serverPage);
      expect(serverPage.url, 'https://situs.example.com/contoh-episode-1/v/2/');
    });

    test('onclick donghuazone + SSR videos, embed # ditolak', () {
      const html = '''
        <button onclick="changeServer(this,'https://player.example.com/e/multi')">Multi Sub</button>
        <script>videos:[{host_name:"VIP",embed:"https://player.example.com/?id=1"},{host_name:"OK",embed:"https://player.example.com/#"}]</script>
      ''';
      final episode =
          hutatsuExtAParseEpisode(html, 'https://situs.example.com/ep.html');
      expect(episode.sources, hasLength(2));
      expect(episode.sources.map((s) => s.label), ['Multi Sub', 'VIP']);
    });

    test('donghuanation: player-config url + API JSON', () {
      const html = '''
        <button data-player-config-url="/api/player-config?episode_id=1&server_id=2">Multi</button>
      ''';
      final episode =
          hutatsuExtAParseEpisode(html, 'https://situs.example.com/watch/x');
      expect(
        episode.playerConfigUrls.single,
        'https://situs.example.com/api/player-config?episode_id=1&server_id=2',
      );
      final source = hutatsuExtAParsePlayerConfig(
        '{"provider":"iframe","embed_url":"/stream/embed/tokencontoh"}',
        'https://situs.example.com',
      );
      expect(source!.kind, HutatsuExtASourceKind.apiPlayerConfig);
      expect(source.url, 'https://situs.example.com/stream/embed/tokencontoh');
      expect(
        hutatsuExtAParsePlayerConfig(
          '{"provider":"x","embed_url":"javascript:alert(1)"}',
          'https://situs.example.com',
        ),
        isNull,
      );
      expect(hutatsuExtAParsePlayerConfig('bukan json', 'https://x.example.com'),
          isNull);
    });

    test('cover img data-src bukan sumber; video source iya', () {
      const html = '''
        <img data-src="https://img.example.com/cover.jpg">
        <video><source src="https://cdn.example.com/v.mp4"></video>
      ''';
      final episode =
          hutatsuExtAParseEpisode(html, 'https://situs.example.com/ep/');
      expect(episode.sources.single.url, 'https://cdn.example.com/v.mp4');
      expect(episode.sources.single.kind, HutatsuExtASourceKind.directMp4);
    });

    test('embed jahat di episode dibuang semua', () {
      const html = '''
        <iframe src="javascript:alert(1)"></iframe>
        <iframe src="http://player.example.com/e/1"></iframe>
        <iframe src="/relatif"></iframe>
        <div data-embed="data:text/html,halo"></div>
      ''';
      final episode =
          hutatsuExtAParseEpisode(html, 'https://situs.example.com/ep/');
      expect(episode.sources, isEmpty);
    });
  });

  group('regresi review: host + URL kanonik', () {
    test('trailing dot, titik Unicode, huruf besar dilipat', () {
      expect(hutatsuExtANormalizeHost('ANIMEINDO.CLOUD.'),
          'animeindo.cloud');
      expect(hutatsuExtANormalizeHost('animeindo。cloud'),
          'animeindo.cloud');
      expect(hutatsuExtANormalizeHost('animeindo．cloud.'),
          'animeindo.cloud');
      expect(hutatsuExtAIsBlacklistedHost('x.animeindo.cloud.'),
          isTrue);
      expect(hutatsuExtAIsBlacklistedHost('myanimeku｡com'), isTrue);
      expect(
        hutatsuExtACanonicalHttpsUrl(
            'HTTPS://CDN.EXAMPLE.COM.:443/a/../b/%41'),
        'https://cdn.example.com/b/A',
      );
      expect(
        hutatsuExtACanonicalHttpsUrl('https://cdn。example.com/x.zip'),
        'https://cdn.example.com/x.zip',
      );
    });

    test('persen, backslash, non-ASCII, user-info ditolak', () {
      for (final raw in [
        'https://%61nimeindo.cloud/x.zip',
        'https://animeindo.cloud%2e/x.zip',
        'https://cdn.example.com\\@evil.example.com/x',
        'https://cdn.example.com\\x.zip',
        'https://cdn.éxample.com/x.zip',
        'https://user@cdn.example.com/x.zip',
        'https://cdn.example.com:0443/x.zip',
        'https://cdn.example.com:99999/x.zip',
        'https://cdn_example.com/x.zip',
        '//cdn.example.com/x.zip',
      ]) {
        expect(hutatsuExtACanonicalHttpsUrl(raw), isNull, reason: raw);
      }
    });

    test('privat, loopback, link-local, IP alternatif ditolak', () {
      for (final host in [
        'localhost',
        'x.localhost',
        'router.local',
        'db.internal',
        '127.0.0.1',
        '127.1',
        '0177.0.0.1',
        '0x7f.1',
        '10.0.0.5',
        '172.16.0.1',
        '192.168.1.1',
        '169.254.1.1',
        '2130706433',
        '0x7f000001',
        '3232235521',
        '[::1]',
        '8.8.8.8',
      ]) {
        expect(hutatsuExtANormalizeHost(host), isNull, reason: host);
        expect(
          hutatsuExtACanonicalHttpsUrl('https://$host/x'),
          isNull,
          reason: host,
        );
      }
    });
  });

  group('regresi review: index freshness + identitas', () {
    final now = DateTime.utc(2026, 12, 18, 12);

    test('generatedAt basi dan entries kosong ditolak', () {
      expect(
        hutatsuExtAParseIndex(
          indexJson([entryJson()],
              generatedAt: '2026-11-01T00:00:00Z'),
          now: now,
        ).reject,
        HutatsuExtAIndexReject.generatedAtStale,
      );
      expect(
        hutatsuExtAParseIndex(indexJson([]), now: now).reject,
        HutatsuExtAIndexReject.emptyEntries,
      );
    });

    test('tanggal ketat: mustahil/longgar ditolak', () {
      for (final bad in [
        '2026-02-30T00:00:00Z',
        '2026-12-18T25:00:00Z',
        '2026-12-18 00:00:00Z',
        '2026-12-18T00:00:00+0700',
        '2026-12-18T00:00:00z',
        '2026-12-18',
        '2026-13-01T00:00:00Z',
      ]) {
        expect(
          hutatsuExtAParseIndex(
            indexJson([entryJson()], generatedAt: bad),
            now: now,
          ).reject,
          HutatsuExtAIndexReject.badGeneratedAt,
          reason: bad,
        );
      }
      expect(
        hutatsuExtAParseIndex(
          indexJson([entryJson()],
              generatedAt: '2026-12-18T07:00:00+07:00'),
          now: now,
        ).isOk,
        isTrue,
      );
    });

    test('name/lang wajib cocok katalog', () {
      expect(
        hutatsuExtAParseIndex(
          indexJson([entryJson(name: 'Bukan Samehadaku')]),
          now: now,
        ).reject,
        HutatsuExtAIndexReject.nameMismatch,
      );
      expect(
        hutatsuExtAParseIndex(
          indexJson([entryJson(lang: 'en')]),
          now: now,
        ).reject,
        HutatsuExtAIndexReject.langMismatch,
      );
      // Bahasa kedua katalog sah.
      expect(
        hutatsuExtAParseIndex(
          indexJson([entryJson(id: 'animexin', lang: 'en')]),
          now: now,
        ).isOk,
        isTrue,
      );
    });

    test('artefak trailing-dot dikanonikkan, privat/blacklist varian ditolak',
        () {
      final ok = hutatsuExtAParseIndex(
        indexJson(
            [entryJson(artifactUrl: 'https://CDN.example.com.:443/x.zip')]),
        now: now,
      );
      expect(ok.index!.entries.single.artifactUrl,
          'https://cdn.example.com/x.zip');
      for (final url in [
        'https://animeindo.cloud./x.zip',
        'https://animeindo。cloud/x.zip',
        'https://%61nimeindo.cloud/x.zip',
      ]) {
        expect(
          hutatsuExtAParseIndex(
            indexJson([entryJson(artifactUrl: url)]),
            now: now,
          ).reject,
          HutatsuExtAIndexReject.blacklistedHost,
          reason: url,
        );
      }
      expect(
        hutatsuExtAParseIndex(
          indexJson([entryJson(artifactUrl: 'https://127.0.0.1/x.zip')]),
          now: now,
        ).reject,
        HutatsuExtAIndexReject.privateHost,
      );
    });
  });

  group('regresi review: gate terikat entry + artefak kosong', () {
    final bytes = utf8.encode('artefak-contoh');
    final hash = hutatsuExtASha256Hex(bytes);
    const context = HutatsuExtAGateContext(
      identityLoaded: true,
      isKids: false,
      isIncognito: false,
      adultToggle18: true,
    );

    HutatsuExtAGateRequest req({
      String artifactUrl = 'https://cdn.example.com/ext.zip',
      bool nsfw = false,
      String name = 'Samehadaku',
      String lang = 'id',
      List<int>? artifactBytes,
      String? sha,
      bool omitBytes = false,
    }) {
      return HutatsuExtAGateRequest(
        indexEntry: HutatsuExtAIndexEntry(
          id: 'samehadaku',
          name: name,
          version: '1.0.0',
          lang: lang,
          nsfw: nsfw,
          artifactUrl: artifactUrl,
          sha256: sha ?? hash,
        ),
        artifactBytes: omitBytes ? null : (artifactBytes ?? bytes),
      );
    }

    test('artefak kosong ditolak walau hash kosong cocok', () {
      final emptyHash = hutatsuExtASha256Hex(const []);
      expect(
        hutatsuExtAGate(
          context,
          req(artifactBytes: const [], sha: emptyHash),
        ),
        HutatsuExtAGateDecision.artifactEmpty,
      );
      expect(
        hutatsuExtAVerifyArtifact(
            bytes: const [], expectedSha256: emptyHash),
        HutatsuExtAHashVerdict.emptyArtifact,
      );
      expect(hutatsuExtAGate(context, req(omitBytes: true)),
          HutatsuExtAGateDecision.artifactMissing);
    });

    test('entry manual tidak cocok katalog ditolak', () {
      expect(hutatsuExtAGate(context, req(name: 'Palsu')),
          HutatsuExtAGateDecision.indexEntryMismatch);
      expect(hutatsuExtAGate(context, req(lang: 'en')),
          HutatsuExtAGateDecision.indexEntryMismatch);
    });

    test('blacklist varian dan privat di artefak ditolak', () {
      for (final url in [
        'https://animeindo.cloud./x.zip',
        'https://animeindo。cloud/x.zip',
        'https://%61nimeindo.cloud/x.zip',
      ]) {
        expect(hutatsuExtAGate(context, req(artifactUrl: url)),
            HutatsuExtAGateDecision.blacklistedHost,
            reason: url);
      }
      expect(
        hutatsuExtAGate(
            context, req(artifactUrl: 'https://192.168.0.1/x.zip')),
        HutatsuExtAGateDecision.privateHost,
      );
      expect(
        hutatsuExtAGate(
            context, req(artifactUrl: 'https://2130706433/x.zip')),
        HutatsuExtAGateDecision.privateHost,
      );
    });

    test('flag NSFW dari entry yang sama mengikat gate', () {
      const noToggle = HutatsuExtAGateContext(
        identityLoaded: true,
        isKids: false,
        isIncognito: false,
        adultToggle18: false,
      );
      expect(hutatsuExtAGate(noToggle, req(nsfw: true)),
          HutatsuExtAGateDecision.nsfwNeedsAdultToggle);
    });
  });

  group('regresi review: parser batas + protocol-relative', () {
    test('protocol-relative cross-host ditolak, same-host diterima', () {
      const html = '''
        <a href="//evil.example.com/anime/x/" title="Jahat">Jahat</a>
        <a href="//situs.example.com/anime/y/" title="Sama">Sama</a>
        <a href="/anime/z/" title="Relatif">Relatif</a>
      ''';
      final items =
          hutatsuExtAParseListing(html, 'https://situs.example.com');
      expect(items.map((i) => i.title), ['Sama', 'Relatif']);
      expect(items.first.url, 'https://situs.example.com/anime/y/');
    });

    test('protocol-relative cross-host di episode/player-config ditolak',
        () {
      const html = '''
        <iframe src="//player.example.com/e/1"></iframe>
        <video><track src="//evil.example.com/sub.vtt" srclang="id"></video>
        <button data-player-config-url="//evil.example.com/api/x">S</button>
      ''';
      final episode =
          hutatsuExtAParseEpisode(html, 'https://situs.example.com/ep/');
      expect(episode.sources, isEmpty);
      expect(episode.subtitleTracks, isEmpty);
      expect(episode.playerConfigUrls, isEmpty);
      expect(
        hutatsuExtAParsePlayerConfig(
          '{"provider":"x","embed_url":"//evil.example.com/e/1"}',
          'https://situs.example.com',
        ),
        isNull,
      );
      expect(hutatsuExtADecodeEmbed('//player.example.com/e/1'), isNull);
      expect(
          hutatsuExtADecodeEmbed('https://127.0.0.1/e/1'), isNull);
    });

    test('base rusak dan nomor episode raksasa tidak crash', () {
      for (final base in ['::::', 'http://situs.example.com', 'https://127.0.0.1', '']) {
        expect(hutatsuExtAParseListing('<a href="/x">X</a>', base),
            isEmpty,
            reason: base);
        expect(hutatsuExtAParseDetail('<h1>X</h1>', base).title, '',
            reason: base);
        expect(
            hutatsuExtAParseEpisode('<iframe src="https://p.example.com/e"></iframe>', base)
                .sources,
            isEmpty,
            reason: base);
        expect(
            hutatsuExtAParsePlayerConfig(
                '{"provider":"x","embed_url":"/e"}', base),
            isNull,
            reason: base);
      }
      const html =
          '<a href="/x-episode-99999999999999999999999/">Raksasa</a>'
          '<a href="/x-episode-1/">Satu</a>';
      final detail =
          hutatsuExtAParseDetail(html, 'https://situs.example.com');
      expect(detail.episodes.map((e) => e.number), [1]);
    });

    test('batas HTML dan jumlah item', () {
      final big = 'x' * (hutatsuExtAMaxHtmlLength + 1);
      expect(
          hutatsuExtAParseListing(big, 'https://situs.example.com'),
          isEmpty);
      expect(
          hutatsuExtAParseEpisode(big, 'https://situs.example.com')
              .sources,
          isEmpty);
      final many = StringBuffer();
      for (var i = 0; i < hutatsuExtAMaxListingItems + 50; i++) {
        many.write('<a href="/anime/$i/" title="Judul $i">Judul $i</a>');
      }
      expect(
        hutatsuExtAParseListing(
                many.toString(), 'https://situs.example.com')
            .length,
        hutatsuExtAMaxListingItems,
      );
      final manySources = StringBuffer();
      for (var i = 0; i < hutatsuExtAMaxSources + 20; i++) {
        manySources
            .write('<iframe src="https://player.example.com/e/$i"></iframe>');
      }
      expect(
        hutatsuExtAParseEpisode(
                manySources.toString(), 'https://situs.example.com/ep/')
            .sources
            .length,
        hutatsuExtAMaxSources,
      );
    });

    test('varian penyelundupan lain tetap ditolak', () {
      for (final raw in [
        'https://0.0.0.0/x',
        'https://100.64.0.1/x',
        'https://-cdn.example.com/x',
        'https://cdn-.example.com/x',
        'https://cdn.example.com/%5c..%5cadmin',
        'https://cdn.example.com:443@evil.example.com/x',
      ]) {
        expect(hutatsuExtACanonicalHttpsUrl(raw), isNull, reason: raw);
      }
      expect(
        hutatsuExtACanonicalHttpsUrl(
            'https://cdn.example.com/a/%2e%2e/b'),
        'https://cdn.example.com/b',
      );
      const html = '''
        <a href="////evil.example.com/x/" title="Empat">Empat</a>
        <a href="/\\evil.example.com/x/" title="Backslash">Backslash</a>
        <a href="https://situs.example.com./anime/y/" title="Titik">Titik</a>
      ''';
      final items =
          hutatsuExtAParseListing(html, 'https://situs.example.com');
      expect(items.map((i) => i.title), ['Titik']);
      expect(items.single.url, 'https://situs.example.com/anime/y/');
      expect(
        hutatsuExtADecodeEmbed(
            b64('<iframe src="//player.example.com/e/9"></iframe>')),
        isNull,
      );
    });
  });

  group('regresi re-review: suffix, same-origin, duplicate key, gate', () {
    test('suffix privat arpa/localdomain/alt ditolak', () {
      for (final host in [
        'x.arpa',
        '1.0.0.127.in-addr.arpa',
        'home.arpa',
        'router.localdomain',
        'x.localdomain.',
        'foo.alt',
        'a.b.alt',
      ]) {
        expect(hutatsuExtANormalizeHost(host), isNull, reason: host);
        expect(
          hutatsuExtACanonicalHttpsUrl('https://$host/x'),
          isNull,
          reason: host,
        );
        expect(hutatsuExtAIsPrivateOrInvalidHost(host), isTrue,
            reason: host);
      }
      // Label sama di tengah host publik tetap sah.
      expect(hutatsuExtANormalizeHost('alt.example.com'),
          'alt.example.com');
      expect(hutatsuExtANormalizeHost('arpa.example.com'),
          'arpa.example.com');
    });

    test('listing wajib same-origin termasuk port', () {
      const html = '''
        <a href="https://evil.example.com/anime/a/" title="Cross">Cross</a>
        <a href="https://situs.example.com:8443/anime/b/" title="Port">Port</a>
        <a href="//situs.example.com:8443/anime/c/" title="ProtoPort">PP</a>
        <a href="https://situs.example.com:443/anime/d/" title="Sama443">S</a>
        <a href="/anime/e/" title="Relatif">Relatif</a>
      ''';
      final items =
          hutatsuExtAParseListing(html, 'https://situs.example.com');
      expect(items.map((i) => i.title), ['Sama443', 'Relatif']);
      // Base berport: relatif + absolut port sama diterima,
      // absolut tanpa port (443) ditolak.
      const htmlPort = '''
        <a href="/anime/a/" title="Relatif">Relatif</a>
        <a href="https://situs.example.com:8443/anime/b/" title="Sama">Sama</a>
        <a href="https://situs.example.com/anime/c/" title="443">443</a>
      ''';
      final portItems = hutatsuExtAParseListing(
          htmlPort, 'https://situs.example.com:8443');
      expect(portItems.map((i) => i.title), ['Relatif', 'Sama']);
      expect(portItems.first.url,
          'https://situs.example.com:8443/anime/a/');
    });

    test('episode detail wajib same-origin termasuk port', () {
      const html = '''
        <h1>Judul</h1>
        <a href="https://evil.example.com/contoh-episode-1/">E1</a>
        <a href="https://situs.example.com:8443/contoh-episode-2/">E2</a>
        <a href="//evil.example.com/contoh-episode-3/">E3</a>
        <a href="/contoh-episode-4/">E4</a>
        <a href="https://situs.example.com:443/contoh-episode-5/">E5</a>
      ''';
      final detail =
          hutatsuExtAParseDetail(html, 'https://situs.example.com');
      expect(detail.episodes.map((e) => e.number), [4, 5]);
    });

    test('server-page wajib same-origin termasuk port', () {
      const html = '''
        <select>
        <option value="https://evil.example.com/ep/v/1/">Cross</option>
        <option value="https://situs.example.com:8443/ep/v/2/">Port</option>
        <option value="//evil.example.com/ep/v/3/">Proto</option>
        <option value="//situs.example.com:8443/ep/v/4/">ProtoPort</option>
        <option value="/ep/v/5/">Relatif</option>
        <option value="https://situs.example.com/ep/v/6/">Sama</option>
        </select>
      ''';
      final episode =
          hutatsuExtAParseEpisode(html, 'https://situs.example.com/ep/');
      expect(episode.sources.map((s) => s.label), ['Relatif', 'Sama']);
      expect(
        episode.sources.every(
            (s) => s.kind == HutatsuExtASourceKind.serverPage),
        isTrue,
      );
      // Base berport: server-page 443 ditolak, 8443 diterima.
      const htmlPort = '''
        <select>
        <option value="https://situs.example.com/ep/v/1/">443</option>
        <option value="https://situs.example.com:8443/ep/v/2/">8443</option>
        <option value="/ep/v/3/">Relatif</option>
        </select>
      ''';
      final portEpisode = hutatsuExtAParseEpisode(
          htmlPort, 'https://situs.example.com:8443/ep/');
      expect(
          portEpisode.sources.map((s) => s.label), ['8443', 'Relatif']);
    });

    test('duplicate JSON key index ditolak di semua level', () {
      final now = DateTime.utc(2026, 12, 18, 12);
      final entry = jsonEncode(entryJson());
      final dupTop = '{"schemaVersion":1,"schemaVersion":1,'
          '"generatedAt":"2026-12-18T00:00:00Z","entries":[$entry]}';
      expect(hutatsuExtAParseIndex(dupTop, now: now).reject,
          HutatsuExtAIndexReject.duplicateKey);
      // Duplikat di entry: nilai terakhir tidak boleh menang.
      final dupEntry = '{"schemaVersion":1,'
          '"generatedAt":"2026-12-18T00:00:00Z","entries":['
          '{"id":"samehadaku","id":"anoboy","name":"Samehadaku",'
          '"version":"1.0.0","lang":"id","nsfw":false,'
          '"artifactUrl":"https://cdn.example.com/x.zip",'
          '"sha256":"$goodHash"}]}';
      expect(hutatsuExtAParseIndex(dupEntry, now: now).reject,
          HutatsuExtAIndexReject.duplicateKey);
      // Ejaan escape kunci yang sama tetap duplikat.
      final dupEscaped = r'{"schemaVersion":1,'
          r'"generatedAt":"2026-12-18T00:00:00Z","entries":['
          r'{"id":"samehadaku","\u0069d":"samehadaku",'
          r'"name":"Samehadaku","version":"1.0.0","lang":"id",'
          r'"nsfw":false,'
          r'"artifactUrl":"https://cdn.example.com/x.zip",'
          r'"sha256":"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"}]}';
      expect(hutatsuExtAParseIndex(dupEscaped, now: now).reject,
          HutatsuExtAIndexReject.duplicateKey);
      // Kurung/kutip di dalam nilai string bukan kunci:
      // field tak dikenal tetap unknownField, bukan duplikat.
      final bracesInString = '{"schemaVersion":1,'
          '"generatedAt":"2026-12-18T00:00:00Z","entries":[$entry],'
          '"surprise":"{\\"id\\":1},{\\"id\\":2}"}';
      expect(hutatsuExtAParseIndex(bracesInString, now: now).reject,
          HutatsuExtAIndexReject.unknownField);
      // Index sah biasa tetap diterima.
      expect(hutatsuExtAParseIndex(indexJson([entryJson()]), now: now).isOk,
          isTrue);
    });

    test('gate entry manual: semver + format lang wajib sah', () {
      final bytes = utf8.encode('artefak-contoh');
      final hash = hutatsuExtASha256Hex(bytes);
      const context = HutatsuExtAGateContext(
        identityLoaded: true,
        isKids: false,
        isIncognito: false,
        adultToggle18: true,
      );
      HutatsuExtAGateRequest req({
        String version = '1.0.0',
        String lang = 'id',
      }) {
        return HutatsuExtAGateRequest(
          indexEntry: HutatsuExtAIndexEntry(
            id: 'samehadaku',
            name: 'Samehadaku',
            version: version,
            lang: lang,
            nsfw: false,
            artifactUrl: 'https://cdn.example.com/ext.zip',
            sha256: hash,
          ),
          artifactBytes: bytes,
        );
      }

      for (final bad in ['1.0', 'v1.0.0', '', '01.0.0', '1.0.0-', 'bukan']) {
        expect(hutatsuExtAGate(context, req(version: bad)),
            HutatsuExtAGateDecision.indexEntryMismatch,
            reason: bad);
      }
      for (final bad in [
        'id-',
        'id-ID-extra',
        'id-id',
        'ID',
        'id_ID',
        'id-1D',
        'id/../../x',
      ]) {
        expect(hutatsuExtAGate(context, req(lang: bad)),
            HutatsuExtAGateDecision.indexEntryMismatch,
            reason: bad);
      }
      expect(hutatsuExtAGate(context, req(lang: 'id-ID')),
          HutatsuExtAGateDecision.allowed);
      expect(
        hutatsuExtAGate(
            context, req(version: '1.0.0-beta.1+build.5')),
        HutatsuExtAGateDecision.allowed,
      );
    });
  });
}
