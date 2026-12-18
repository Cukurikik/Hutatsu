import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext_b/hutatsu_ext_b.dart';

String b64(String value) => base64.encode(utf8.encode(value));

const goodHash =
    'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
final now = DateTime.utc(2026, 12, 18, 12);

Map<String, dynamic> entryJson({
  String id = 'drakorid',
  Object? nsfw = false,
  String artifactUrl = 'https://cdn.example.com/ext.zip',
  String sha256 = goodHash,
  String version = '1.0.0',
  String? name,
  String? lang,
}) {
  final site = hutatsuExtBById(id);
  return {
    'id': id,
    'name': name ?? site?.name ?? 'Drakor.id',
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

HutatsuExtBIndexEntry gateEntry({
  String id = 'drakorid',
  bool nsfw = false,
  String artifactUrl = 'https://cdn.example.com/ext.zip',
  String sha256 = goodHash,
  String version = '1.0.0',
  String? name,
  String lang = 'id',
}) {
  return HutatsuExtBIndexEntry(
    id: id,
    name: name ?? hutatsuExtBById(id)?.name ?? 'Drakor.id',
    version: version,
    lang: lang,
    nsfw: nsfw,
    artifactUrl: artifactUrl,
    sha256: sha256,
  );
}

const adultCtx = HutatsuExtBGateContext(
  identityLoaded: true,
  isKids: false,
  isIncognito: false,
  adultToggle18: true,
);

void main() {
  group('katalog klaster B', () {
    test('8 entri persis inspeksi, integritas bersih', () {
      expect(hutatsuExtBCatalog, hasLength(8));
      expect(
        hutatsuExtBCatalog.map((s) => s.id),
        [
          'lk21-layarkaca',
          'klikxxi-app',
          'klikxxi-cc',
          'indoxxidlix',
          'bioskopkeren',
          'kitanonton',
          'idlix',
          'drakorid',
        ],
      );
      expect(
        hutatsuExtBCatalog.expand((s) => s.baseUrls).toList(),
        [
          'https://lk21layarkacafilm.net',
          'https://klikxxi.app',
          'https://klikxxi.cc',
          'https://indoxxidlix.tech',
          'https://bioskopkeren.top',
          'https://kitanonton2.living',
          'https://idlix.casa',
          'https://drakorid.to',
        ],
      );
      expect(hutatsuExtBValidateCatalog(hutatsuExtBCatalog), isEmpty);
      expect(
        hutatsuExtBCatalog.where(
          (s) => s.category == HutatsuExtBCategory.drakor,
        ),
        hasLength(1),
      );
      expect(
        hutatsuExtBCatalog.every((s) => s.languages.contains('id')),
        isTrue,
      );
      expect(hutatsuExtBCatalog.every((s) => s.searchSupported), isTrue);
    });

    test('mirror/keluarga sesuai bukti inspeksi', () {
      expect(
        hutatsuExtBById('lk21-layarkaca')!.mirrorGroup,
        hutatsuExtBById('indoxxidlix')!.mirrorGroup,
      );
      expect(
        hutatsuExtBById('klikxxi-app')!.mirrorGroup,
        hutatsuExtBById('klikxxi-cc')!.mirrorGroup,
      );
      // klikxxi .app/.cc katalog terpisah, bukan satu entri.
      expect(hutatsuExtBById('klikxxi-app')!.baseUrls, hasLength(1));
      expect(hutatsuExtBById('klikxxi-cc')!.baseUrls, hasLength(1));
      expect(hutatsuExtBById('bioskopkeren')!.mirrorGroup, isNull);
      expect(hutatsuExtBById('drakorid')!.mirrorGroup, isNull);
    });

    test('4 MuviPro-ajax ditahan; embed terbukti; drakor HLS', () {
      final held = hutatsuExtBCatalog.where((s) => s.activationHeld);
      expect(held.map((s) => s.id), [
        'lk21-layarkaca',
        'klikxxi-app',
        'klikxxi-cc',
        'indoxxidlix',
      ]);
      for (final site in held) {
        expect(site.mechanisms, [HutatsuExtBMechanism.muviProAjax]);
        expect(site.directStreamProven, isFalse);
      }
      for (final id in ['bioskopkeren', 'kitanonton', 'idlix']) {
        expect(
          hutatsuExtBById(id)!.validation,
          HutatsuExtBValidation.embedProvenStreamUnproven,
        );
        expect(hutatsuExtBById(id)!.activationHeld, isFalse);
        expect(hutatsuExtBById(id)!.directStreamProven, isFalse);
      }
      expect(hutatsuExtBById('drakorid')!.directStreamProven, isTrue);
      expect(
        hutatsuExtBById('drakorid')!.difficulty,
        HutatsuExtBDifficulty.easy,
      );
      expect(
        hutatsuExtBById('idlix')!.difficulty,
        HutatsuExtBDifficulty.easyMedium,
      );
    });

    test('subtitle + NSFW jujur belum terkonfirmasi/dinilai', () {
      for (final site in hutatsuExtBCatalog) {
        expect(site.subtitleConfirmed, isFalse, reason: site.id);
        expect(site.nsfw, HutatsuExtBNsfw.unassessed, reason: site.id);
      }
      expect(
        hutatsuExtBById('kitanonton')!.subtitleMode,
        HutatsuExtBSubtitleMode.softsubUi,
      );
      expect(
        hutatsuExtBById('drakorid')!.subtitleMode,
        HutatsuExtBSubtitleMode.hardsub,
      );
      expect(
        hutatsuExtBById('bioskopkeren')!.subtitleMode,
        HutatsuExtBSubtitleMode.unknown,
      );
    });

    test('blacklist di luar katalog, subdomain + varian tertangkap', () {
      final hosts = hutatsuExtBCatalog
          .expand((s) => s.baseUrls)
          .map((u) => Uri.parse(u).host);
      expect(hosts, isNot(contains('animeindo.cloud')));
      expect(hosts, isNot(contains('myanimeku.com')));
      expect(hutatsuExtBIsBlacklistedHost('animeindo.cloud'), isTrue);
      expect(hutatsuExtBIsBlacklistedHost('x.animeindo.cloud'), isTrue);
      expect(hutatsuExtBIsBlacklistedHost('ANIMEINDO。CLOUD.'), isTrue);
      expect(hutatsuExtBIsBlacklistedHost('cdn.myanimeku.com'), isTrue);
      expect(hutatsuExtBIsBlacklistedHost('drakorid.to'), isFalse);
      // Host rusak bukan bersih.
      expect(hutatsuExtBIsBlacklistedHost('127.0.0.1'), isTrue);
      expect(hutatsuExtBIsBlacklistedHost('%61nimeindo.cloud'), isTrue);
    });

    test('validateCatalog menangkap entri rusak', () {
      const bad = HutatsuExtBSite(
        id: 'Bad Id',
        name: ' Rusak ',
        baseUrls: ['http://animeindo.cloud', 'https://drakorid.to'],
        category: HutatsuExtBCategory.film,
        languages: ['ID', 'ID'],
        mechanisms: [],
        subtitleMode: HutatsuExtBSubtitleMode.unknown,
        validation: HutatsuExtBValidation.proven,
        difficulty: HutatsuExtBDifficulty.easy,
        nsfw: HutatsuExtBNsfw.unassessed,
      );
      final problems =
          hutatsuExtBValidateCatalog([...hutatsuExtBCatalog, bad]);
      expect(problems.length, greaterThanOrEqualTo(5));
    });
  });

  group('url kanonik + host privat', () {
    test('https bersih dikanonikkan', () {
      expect(
        hutatsuExtBCanonicalHttpsUrl('HTTPS://DrakorID.to:443/watch'),
        'https://drakorid.to/watch',
      );
      expect(
        hutatsuExtBCanonicalHttpsUrl('https://drakorid.to./watch'),
        'https://drakorid.to/watch',
      );
      expect(hutatsuExtBIsCleanHttpsUrl('https://cdn.example.com/a.zip'),
          isTrue);
    });

    test('skema/user-info/backslash/persen authority ditolak', () {
      for (final raw in [
        'http://drakorid.to/',
        '//drakorid.to/',
        '/watch',
        'https://user:pass@drakorid.to/',
        'https://drakorid.to\\@evil.example.com/',
        'https://%64rakorid.to/',
        'https://drakorid.to:0443/',
        'https://drakorid.to:99999/',
        'javascript:alert(1)',
        '',
      ]) {
        expect(hutatsuExtBCanonicalHttpsUrl(raw), isNull, reason: raw);
      }
    });

    test('host privat/IP alternatif/special-use ditolak', () {
      for (final host in [
        'localhost',
        'x.localhost',
        'server.local',
        'host.internal',
        'a.arpa',
        'a.localdomain',
        'a.alt',
        '127.0.0.1',
        '178.211.139.171',
        '127.1',
        '2130706433',
        '0x7f000001',
        '0177.0.0.1',
        '[::1]',
        'situs',
        'xn--.com',
        'under_score.example.com',
      ]) {
        expect(hutatsuExtBNormalizeHost(host), isNull, reason: host);
        expect(hutatsuExtBIsPrivateOrInvalidHost(host), isTrue);
      }
      expect(hutatsuExtBNormalizeHost('Player.AbyssPlayer.com.'),
          'player.abyssplayer.com');
    });
  });

  group('index fail-closed', () {
    test('index sah lolos, artefak dikanonikkan', () {
      final result = hutatsuExtBParseIndex(
        indexJson([entryJson(), entryJson(id: 'idlix')]),
        now: now,
      );
      expect(result.isOk, isTrue);
      expect(result.index!.entries, hasLength(2));
      expect(result.index!.entries.first.artifactUrl,
          'https://cdn.example.com/ext.zip');
    });

    test('duplicate key mentah + escape ditolak', () {
      const dup = '{"schemaVersion":1,"schemaVersion":1,'
          '"generatedAt":"2026-12-18T00:00:00Z","entries":[]}';
      expect(hutatsuExtBParseIndex(dup, now: now).reject,
          HutatsuExtBIndexReject.duplicateKey);
      final entry = entryJson();
      final rawEntry = jsonEncode(entry)
          .replaceFirst('"id"', '"id":"jahat","\\u0069d"');
      final raw = '{"schemaVersion":1,'
          '"generatedAt":"2026-12-18T00:00:00Z",'
          '"entries":[$rawEntry]}';
      expect(hutatsuExtBParseIndex(raw, now: now).reject,
          HutatsuExtBIndexReject.duplicateKey);
    });

    test('field asing/hilang, schema, entries kosong/banyak', () {
      final unknown = jsonDecode(indexJson([entryJson()]))
          as Map<String, dynamic>;
      unknown['extra'] = 1;
      expect(hutatsuExtBParseIndex(jsonEncode(unknown), now: now).reject,
          HutatsuExtBIndexReject.unknownField);
      final entryUnknown = entryJson()..['extra'] = 1;
      expect(
          hutatsuExtBParseIndex(indexJson([entryUnknown]), now: now).reject,
          HutatsuExtBIndexReject.unknownField);
      final missing = entryJson()..remove('nsfw');
      expect(hutatsuExtBParseIndex(indexJson([missing]), now: now).reject,
          HutatsuExtBIndexReject.missingField);
      final schema = jsonDecode(indexJson([entryJson()]))
          as Map<String, dynamic>;
      schema['schemaVersion'] = 2;
      expect(hutatsuExtBParseIndex(jsonEncode(schema), now: now).reject,
          HutatsuExtBIndexReject.badSchemaVersion);
      expect(hutatsuExtBParseIndex(indexJson([]), now: now).reject,
          HutatsuExtBIndexReject.emptyEntries);
      final many = List.generate(513, (_) => entryJson());
      expect(hutatsuExtBParseIndex(indexJson(many), now: now).reject,
          HutatsuExtBIndexReject.tooManyEntries);
      expect(hutatsuExtBParseIndex('bukan json', now: now).reject,
          HutatsuExtBIndexReject.notJsonObject);
      expect(hutatsuExtBParseIndex('[1,2]', now: now).reject,
          HutatsuExtBIndexReject.notJsonObject);
    });

    test('generatedAt zona wajib, tidak masa jauh/basi/mustahil', () {
      for (final bad in [
        '2026-12-18T00:00:00',
        '2026-12-18 00:00:00Z',
        '2026-02-30T00:00:00Z',
        '2026-12-18T00:00:00+15:00',
        'bukan-tanggal',
      ]) {
        expect(
          hutatsuExtBParseIndex(
            indexJson([entryJson()], generatedAt: bad),
            now: now,
          ).reject,
          HutatsuExtBIndexReject.badGeneratedAt,
          reason: bad,
        );
      }
      expect(
        hutatsuExtBParseIndex(
          indexJson([entryJson()],
              generatedAt: '2026-12-20T00:00:01Z'),
          now: now,
        ).reject,
        HutatsuExtBIndexReject.generatedAtTooFarFuture,
      );
      expect(
        hutatsuExtBParseIndex(
          indexJson([entryJson()],
              generatedAt: '2026-11-01T00:00:00Z'),
          now: now,
        ).reject,
        HutatsuExtBIndexReject.generatedAtStale,
      );
      // Offset sah diterima.
      expect(
        hutatsuExtBParseIndex(
          indexJson([entryJson()],
              generatedAt: '2026-12-18T09:00:00+09:00'),
          now: now,
        ).isOk,
        isTrue,
      );
    });

    test('batas 1MiB', () {
      final big = 'x' * (hutatsuExtBIndexMaxBytes + 1);
      expect(hutatsuExtBParseIndex(big, now: now).reject,
          HutatsuExtBIndexReject.tooLarge);
    });

    test('entry: duplikat/asing/nama/versi/bahasa/nsfw/hash', () {
      expect(
        hutatsuExtBParseIndex(
          indexJson([entryJson(), entryJson()]),
          now: now,
        ).reject,
        HutatsuExtBIndexReject.duplicateId,
      );
      expect(
        hutatsuExtBParseIndex(
          indexJson([entryJson(id: 'tidak-ada', name: 'X')]),
          now: now,
        ).reject,
        HutatsuExtBIndexReject.unknownCatalogId,
      );
      expect(
        hutatsuExtBParseIndex(
          indexJson([entryJson(name: 'Drakor Palsu')]),
          now: now,
        ).reject,
        HutatsuExtBIndexReject.nameMismatch,
      );
      for (final version in ['1.0', 'v1.0.0', '01.0.0', '1.0.0-']) {
        expect(
          hutatsuExtBParseIndex(
            indexJson([entryJson(version: version)]),
            now: now,
          ).reject,
          HutatsuExtBIndexReject.badVersion,
          reason: version,
        );
      }
      expect(
        hutatsuExtBParseIndex(
          indexJson([entryJson(lang: 'en')]),
          now: now,
        ).reject,
        HutatsuExtBIndexReject.langMismatch,
      );
      expect(
        hutatsuExtBParseIndex(
          indexJson([entryJson(lang: 'id-ID-extra')]),
          now: now,
        ).reject,
        HutatsuExtBIndexReject.badLang,
      );
      expect(
        hutatsuExtBParseIndex(
          indexJson([entryJson(nsfw: 'false')]),
          now: now,
        ).reject,
        HutatsuExtBIndexReject.badNsfw,
      );
      for (final sha in ['ABC', 'A' * 64, 'g' * 64, '']) {
        expect(
          hutatsuExtBParseIndex(
            indexJson([entryJson(sha256: sha)]),
            now: now,
          ).reject,
          HutatsuExtBIndexReject.badSha256,
          reason: sha,
        );
      }
    });

    test('artefak https tanpa user-info, blacklist/privat dibedakan', () {
      final cases = <String, HutatsuExtBIndexReject>{
        'http://cdn.example.com/ext.zip':
            HutatsuExtBIndexReject.badArtifactUrl,
        'https://user@cdn.example.com/ext.zip':
            HutatsuExtBIndexReject.badArtifactUrl,
        'https://cdn.example.com/ext.zip#frag':
            HutatsuExtBIndexReject.badArtifactUrl,
        'https://animeindo.cloud/ext.zip':
            HutatsuExtBIndexReject.blacklistedHost,
        'https://x.myanimeku.com./ext.zip':
            HutatsuExtBIndexReject.blacklistedHost,
        'https://127.0.0.1/ext.zip': HutatsuExtBIndexReject.privateHost,
        'https://localhost/ext.zip': HutatsuExtBIndexReject.privateHost,
      };
      cases.forEach((url, reject) {
        expect(
          hutatsuExtBParseIndex(
            indexJson([entryJson(artifactUrl: url)]),
            now: now,
          ).reject,
          reject,
          reason: url,
        );
      });
    });
  });

  group('hash artefak', () {
    test('match/mismatch/malformed/kosong', () {
      final bytes = utf8.encode('artefak-contoh');
      final hash = hutatsuExtBSha256Hex(bytes);
      expect(hutatsuExtBIsSha256(hash), isTrue);
      expect(
        hutatsuExtBVerifyArtifact(bytes: bytes, expectedSha256: hash),
        HutatsuExtBHashVerdict.match,
      );
      expect(
        hutatsuExtBVerifyArtifact(
          bytes: bytes,
          expectedSha256: goodHash,
        ),
        HutatsuExtBHashVerdict.mismatch,
      );
      expect(
        hutatsuExtBVerifyArtifact(bytes: bytes, expectedSha256: 'xyz'),
        HutatsuExtBHashVerdict.malformedExpected,
      );
      expect(
        hutatsuExtBVerifyArtifact(
          bytes: const [],
          expectedSha256: hutatsuExtBSha256Hex(const []),
        ),
        HutatsuExtBHashVerdict.emptyArtifact,
      );
    });
  });

  group('gate fail-closed terikat entry', () {
    final bytes = utf8.encode('artefak-contoh');
    final hash = hutatsuExtBSha256Hex(bytes);

    HutatsuExtBGateDecision decide(
      HutatsuExtBGateContext ctx,
      HutatsuExtBIndexEntry entry, [
      List<int>? artifact,
    ]) {
      return hutatsuExtBGate(
        ctx,
        HutatsuExtBGateRequest(
          indexEntry: entry,
          artifactBytes: artifact ?? bytes,
        ),
      );
    }

    test('drakorid + toggle 18+ + hash cocok = allowed', () {
      expect(decide(adultCtx, gateEntry(sha256: hash)),
          HutatsuExtBGateDecision.allowed);
      // Embed terbukti (idlix) juga boleh, HLS belum terbukti
      // dicatat di katalog, bukan ditahan gate.
      expect(decide(adultCtx, gateEntry(id: 'idlix', sha256: hash)),
          HutatsuExtBGateDecision.allowed);
    });

    test('identitas/Kids/incognito di depan', () {
      const noIdentity = HutatsuExtBGateContext(
        identityLoaded: false,
        isKids: true,
        isIncognito: true,
        adultToggle18: true,
      );
      expect(decide(noIdentity, gateEntry(sha256: hash)),
          HutatsuExtBGateDecision.identityNotLoaded);
      const kids = HutatsuExtBGateContext(
        identityLoaded: true,
        isKids: true,
        isIncognito: false,
        adultToggle18: true,
      );
      expect(decide(kids, gateEntry(sha256: hash)),
          HutatsuExtBGateDecision.kidsProfile);
      const incognito = HutatsuExtBGateContext(
        identityLoaded: true,
        isKids: false,
        isIncognito: true,
        adultToggle18: true,
      );
      expect(decide(incognito, gateEntry(sha256: hash)),
          HutatsuExtBGateDecision.incognito);
    });

    test('NSFW belum dinilai butuh toggle 18+', () {
      const noToggle = HutatsuExtBGateContext(
        identityLoaded: true,
        isKids: false,
        isIncognito: false,
        adultToggle18: false,
      );
      // Index bilang nsfw false pun tetap ditahan: katalog
      // belum dinilai, index tidak bisa membersihkannya.
      expect(decide(noToggle, gateEntry(sha256: hash, nsfw: false)),
          HutatsuExtBGateDecision.nsfwNeedsAdultToggle);
      expect(decide(noToggle, gateEntry(sha256: hash, nsfw: true)),
          HutatsuExtBGateDecision.nsfwNeedsAdultToggle);
    });

    test('4 MuviPro-ajax ditahan walau semua lain sah', () {
      for (final id in [
        'lk21-layarkaca',
        'klikxxi-app',
        'klikxxi-cc',
        'indoxxidlix',
      ]) {
        expect(decide(adultCtx, gateEntry(id: id, sha256: hash)),
            HutatsuExtBGateDecision.sourceUnprovenHeld,
            reason: id);
      }
    });

    test('entry manual tidak cocok katalog ditolak', () {
      expect(decide(adultCtx, gateEntry(id: 'asing', sha256: hash)),
          HutatsuExtBGateDecision.unknownEntry);
      expect(
        decide(adultCtx, gateEntry(sha256: hash, name: 'Palsu')),
        HutatsuExtBGateDecision.indexEntryMismatch,
      );
      expect(
        decide(adultCtx, gateEntry(sha256: hash, version: '1.0')),
        HutatsuExtBGateDecision.indexEntryMismatch,
      );
      expect(
        decide(adultCtx, gateEntry(sha256: hash, lang: 'id-')),
        HutatsuExtBGateDecision.indexEntryMismatch,
      );
      expect(
        decide(adultCtx, gateEntry(sha256: hash, lang: 'en')),
        HutatsuExtBGateDecision.indexEntryMismatch,
      );
    });

    test('artefak non-https/blacklist/privat + hash', () {
      expect(
        decide(
          adultCtx,
          gateEntry(
            sha256: hash,
            artifactUrl: 'http://cdn.example.com/ext.zip',
          ),
        ),
        HutatsuExtBGateDecision.nonHttpsUrl,
      );
      expect(
        decide(
          adultCtx,
          gateEntry(
            sha256: hash,
            artifactUrl: 'https://x.animeindo.cloud./ext.zip',
          ),
        ),
        HutatsuExtBGateDecision.blacklistedHost,
      );
      expect(
        decide(
          adultCtx,
          gateEntry(
            sha256: hash,
            artifactUrl: 'https://192.168.1.1/ext.zip',
          ),
        ),
        HutatsuExtBGateDecision.privateHost,
      );
      expect(
        hutatsuExtBGate(
          adultCtx,
          HutatsuExtBGateRequest(indexEntry: gateEntry(sha256: hash)),
        ),
        HutatsuExtBGateDecision.artifactMissing,
      );
      expect(decide(adultCtx, gateEntry(sha256: hash), const []),
          HutatsuExtBGateDecision.artifactEmpty);
      expect(decide(adultCtx, gateEntry(sha256: '')),
          HutatsuExtBGateDecision.hashMissing);
      expect(decide(adultCtx, gateEntry(sha256: 'xyz')),
          HutatsuExtBGateDecision.hashMalformed);
      expect(decide(adultCtx, gateEntry(sha256: goodHash)),
          HutatsuExtBGateDecision.hashMismatch);
      for (final decision in HutatsuExtBGateDecision.values) {
        expect(hutatsuExtBGateMessage(decision), isNotEmpty);
      }
    });
  });

  group('parser listing/detail same-origin', () {
    const base = 'https://film.example.com';

    test('listing: detail same-origin, cover CDN, cross-host dibuang', () {
      final items = hutatsuExtBParseListing(
        '''
        <a href="/film-contoh-2026/" title="Film Contoh 2026">
          <img src="https://cdn.example.com/poster.jpg"></a>
        <a href="https://jahat.example.com/film/">Jahat</a>
        <a href="//jahat.example.com/film/">Protocol Jahat</a>
        <a href="https://film.example.com:8443/film/">Port Lain</a>
        <a href="/tv/serial-contoh/">Serial Contoh</a>
        <a href="/film-contoh-2026/">Duplikat</a>
        ''',
        base,
      );
      expect(items.map((i) => i.url), [
        'https://film.example.com/film-contoh-2026/',
        'https://film.example.com/tv/serial-contoh/',
      ]);
      expect(items.first.coverUrl, 'https://cdn.example.com/poster.jpg');
      expect(items.first.year, 2026);
    });

    test('detail MuviPro: episode /eps/, genre, durasi, tahun', () {
      final detail = hutatsuExtBParseDetail(
        '''
        <h1>Serial Contoh 2026</h1>
        <meta property="og:image" content="https://cdn.example.com/c.jpg">
        <meta property="og:description" content="Sinopsis contoh.">
        <a href="/category/drama/">Drama</a>
        <a href="/genre/aksi/">Aksi</a>
        <p>Durasi 70 min</p>
        <a href="/eps/serial-contoh-season-1-episode-2/">Eps 2</a>
        <a href="/eps/serial-contoh-season-1-episode-1/">Eps 1</a>
        <a href="https://jahat.example.com/eps/x-episode-3/">Eps 3</a>
        ''',
        '$base/tv/serial-contoh-2026/',
      );
      expect(detail.title, 'Serial Contoh 2026');
      expect(detail.year, 2026);
      expect(detail.durationMinutes, 70);
      expect(detail.genres, containsAll(['Drama', 'Aksi']));
      expect(detail.episodes.map((e) => e.number), [1, 2]);
      expect(detail.episodes.first.url,
          'https://film.example.com/eps/serial-contoh-season-1-episode-1/');
    });

    test('detail drakor: data-episode + metode watch dibangun', () {
      final detail = hutatsuExtBParseDetail(
        '''
        <h1>Drama Contoh 2026</h1>
        <a href="/kategori/drama-korea/1">Drama Korea</a>
        <button data-episode="1">1</button>
        <button data-episode="2">2</button>
        <button data-episode="999999999">rusak</button>
        <script>pageNonton('lite'); pageNonton('max');
        pageNonton('jahat');</script>
        ''',
        'https://drakor.example.com/nonton/drama-contoh-2026/',
      );
      expect(detail.serverMethods, ['lite', 'max']);
      expect(detail.episodes.map((e) => e.number), [1, 2]);
      expect(detail.episodes.first.url,
          'https://drakor.example.com/watch-lite/drama-contoh-2026/1');
    });

    test('detail kitanonton: playUrl same-origin', () {
      final detail = hutatsuExtBParseDetail(
        '<h1>Film Contoh</h1><a href="/film-contoh-2026/play">Nonton</a>',
        '$base/film-contoh-2026/',
      );
      expect(detail.playUrl, 'https://film.example.com/film-contoh-2026/play');
    });

    test('base rusak/blacklist/privat = kosong, bukan crash', () {
      for (final badBase in [
        'http://film.example.com',
        'https://animeindo.cloud',
        'https://127.0.0.1',
        'bukan url',
        '',
      ]) {
        expect(hutatsuExtBParseListing('<a href="/x/">X</a>', badBase),
            isEmpty);
        expect(hutatsuExtBParseDetail('<h1>X</h1>', badBase).title, '');
        expect(
          hutatsuExtBParseEpisode('<iframe src="https://e.example.com/x">',
                  badBase)
              .sources,
          isEmpty,
        );
      }
    });
  });

  group('parser MuviPro-ajax', () {
    const base = 'https://film.example.com/film-contoh-2026/';
    const html = '''
      <div id="muvipro_player_content_id" data-id="123456">
        <div id="p1" class="tab-content-ajax"></div>
        <div id="p2" class="tab-content-ajax"></div>
        <div id="p3" class="tab-content-ajax"></div>
      </div>
      <span>Server 1</span><span>Server 2</span><span>Server 3</span>
    ''';

    test('penanda + tab + ajaxBody persis pola tema', () {
      final marker = hutatsuExtBParseMuviPro(html, base);
      expect(marker, isNotNull);
      expect(marker!.postId, '123456');
      expect(marker.tabs, ['p1', 'p2', 'p3']);
      expect(marker.ajaxUrl,
          'https://film.example.com/wp-admin/admin-ajax.php');
      expect(marker.requests.first.ajaxBody,
          'action=muvipro_player_content&tab=p1&post_id=123456');
      expect(marker.requests.last.ajaxBody,
          'action=muvipro_player_content&tab=p3&post_id=123456');
      final episode = hutatsuExtBParseEpisode(html, base);
      expect(episode.sources, isEmpty);
      expect(episode.muviPro?.postId, '123456');
    });

    test('tanpa tab terlihat = p1; post_id rusak = null', () {
      final single = hutatsuExtBParseMuviPro(
        '<div id="muvipro_player_content_id" data-id="42"></div>',
        base,
      );
      expect(single!.tabs, ['p1']);
      for (final bad in [
        '<div id="muvipro_player_content_id" data-id="abc"></div>',
        '<div id="muvipro_player_content_id" data-id=""></div>',
        '<div id="muvipro_player_content_id"></div>',
        '<div data-id="42"></div>',
        '',
      ]) {
        expect(hutatsuExtBParseMuviPro(bad, base), isNull, reason: bad);
      }
    });

    test('id pN di luar kontainer bukan tab server', () {
      final marker = hutatsuExtBParseMuviPro(
        '<div id="p9"></div>'
        '<div id="muvipro_player_content_id" data-id="7">'
        '<div id="p1" class="tab-content-ajax"></div></div>',
        base,
      );
      expect(marker!.tabs, ['p1']);
    });

    test('tab banjir dibatasi 20', () {
      final tabs = List.generate(
        60,
        (i) => '<div id="p${i + 1}"></div>',
      ).join();
      final marker = hutatsuExtBParseMuviPro(
        '<div id="muvipro_player_content_id" data-id="7">$tabs</div>',
        base,
      );
      expect(marker!.tabs, hasLength(hutatsuExtBMaxMuviProTabs));
    });

    test('respons ajax: iframe sumber; kosong = nol sumber', () {
      final episode = hutatsuExtBParseMuviProResponse(
        '<iframe src="https://embed.example.com/e/abc"></iframe>',
        base,
      );
      expect(episode.sources.single.url, 'https://embed.example.com/e/abc');
      expect(episode.sources.single.kind, HutatsuExtBSourceKind.embed);
      expect(hutatsuExtBParseMuviProResponse('', base).sources, isEmpty);
      expect(
        hutatsuExtBParseMuviProResponse(
          '<iframe src="http://embed.example.com/e/abc"></iframe>',
          base,
        ).sources,
        isEmpty,
      );
    });
  });

  group('parser embed film', () {
    test('idlix: iframe listeamed langsung + requiresReferer', () {
      final episode = hutatsuExtBParseEpisode(
        '<iframe src="https://listeamed.example.net/e/abc123"></iframe>',
        'https://film.example.com/eps/contoh-episode-1/',
        requiresReferer: true,
      );
      expect(episode.sources.single.host, 'listeamed.example.net');
      expect(episode.sources.single.requiresReferer, isTrue);
      expect(episode.muviPro, isNull);
    });

    test('bioskopkeren: data-embed putarin', () {
      final episode = hutatsuExtBParseEpisode(
        '<div data-embed="https://putarin.example.xyz/e/abc123"></div>'
        '<img data-src="https://cdn.example.com/poster.jpg">',
        'https://film.example.com/film-contoh/',
      );
      expect(episode.sources.single.url,
          'https://putarin.example.xyz/e/abc123');
      expect(episode.sources.single.kind, HutatsuExtBSourceKind.embed);
    });

    test('kitanonton: data-iframe base64 Abyss, IP mentah ditolak', () {
      final abyss = b64('https://player.example.com/abc123');
      final ip = b64('https://178.211.139.171/embed/abc123');
      final episode = hutatsuExtBParseEpisode(
        '<button data-iframe="$abyss">720P</button>'
        '<button data-iframe="$ip">Server IP</button>'
        '<div id="pilsub"></div>',
        'https://film.example.com/film-contoh/play/',
      );
      expect(episode.sources, hasLength(1));
      expect(episode.sources.single.url, 'https://player.example.com/abc123');
      expect(episode.sources.single.label, '720P');
      expect(episode.softsubUiDetected, isTrue);
      // UI softsub tanpa file nyata bukan track.
      expect(episode.subtitleTracks, isEmpty);
    });

    test('decode embed menolak skema/relatif/blacklist/rusak', () {
      for (final raw in [
        'javascript:alert(1)',
        'data:text/html;base64,SGVsbG8=',
        'http://embed.example.com/e/x',
        '/embed/x',
        '//embed.example.com/e/x',
        '#',
        'https://animeindo.cloud/e/x',
        b64('http://embed.example.com/e/x'),
        b64('bukan url sama sekali'),
        '!!!bukan-base64!!!',
        '',
      ]) {
        expect(hutatsuExtBDecodeEmbed(raw), isNull, reason: raw);
      }
      expect(
        hutatsuExtBDecodeEmbed(
          b64('<iframe src="https://embed.example.com/e/x"></iframe>'),
        ),
        'https://embed.example.com/e/x',
      );
    });
  });

  group('parser drakor HLS', () {
    const base = 'https://drakor.example.com/watch-lite/drama-contoh/1';
    final hls = 'https://hls.example.cc/drama/480p/contoh.mp4/mono.m3u8'
        '?token=contoh123&expires=1899999999';

    test('bunny.php v=base64 -> HLS bertoken utuh', () {
      final src = 'player/bunny.php?c=${b64('poster')}&v=${b64(hls)}';
      expect(hutatsuExtBDecodeDrakorHls(src, base), hls);
      final episode = hutatsuExtBParseEpisode(
        '<iframe src="$src"></iframe>',
        base,
      );
      expect(episode.sources.single.kind, HutatsuExtBSourceKind.hls);
      expect(episode.sources.single.url, hls);
      expect(episode.subtitleTracks, isEmpty);
    });

    test('HLS rusak/http/IP/blacklist/bukan-m3u8 ditolak', () {
      for (final bad in [
        'http://hls.example.cc/x.m3u8?token=a',
        'https://127.0.0.1/x.m3u8',
        'https://animeindo.cloud/x.m3u8',
        'https://hls.example.cc/x.mp4',
        'bukan url',
      ]) {
        final src = 'player/bunny.php?v=${b64(bad)}';
        expect(hutatsuExtBDecodeDrakorHls(src, base), isNull, reason: bad);
      }
      expect(
        hutatsuExtBDecodeDrakorHls('player/bunny.php?v=!!!', base),
        isNull,
      );
      expect(hutatsuExtBDecodeDrakorHls('player/bunny.php', base), isNull);
      // Iframe bunny cross-host tidak dipercaya.
      expect(
        hutatsuExtBDecodeDrakorHls(
          'https://jahat.example.com/player/bunny.php?v=${b64(hls)}',
          base,
        ),
        isNull,
      );
    });
  });

  group('subtitle hanya nyata + batas anti-crash', () {
    const base = 'https://film.example.com/film-contoh/';

    test('track .vtt/.srt nyata saja, href kosong dibuang', () {
      final episode = hutatsuExtBParseEpisode(
        '''
        <video src="https://cdn.example.com/film.mp4">
          <track src="/subs/contoh-id.vtt" srclang="id" label="Indonesia">
          <track src="" srclang="en" label="Kosong">
          <track src="https://cdn.example.com/subs/en.txt" srclang="en">
        </video>
        <a href="https://cdn.example.com/subs/contoh.srt">Unduh SRT</a>
        <a href="">SUB</a>
        ''',
        base,
      );
      expect(episode.subtitleTracks.map((t) => t.url), [
        'https://film.example.com/subs/contoh-id.vtt',
        'https://cdn.example.com/subs/contoh.srt',
      ]);
      expect(episode.sources.single.kind, HutatsuExtBSourceKind.directMp4);
    });

    test('HTML raksasa ditolak, item/sumber dibatasi', () {
      final huge = 'x' * (hutatsuExtBMaxHtmlLength + 1);
      expect(hutatsuExtBParseListing(huge, base), isEmpty);
      expect(hutatsuExtBParseEpisode(huge, base).sources, isEmpty);
      expect(hutatsuExtBParseMuviPro(huge, base), isNull);

      final manyLinks = List.generate(
        400,
        (i) => '<a href="/film-$i/">Film $i</a>',
      ).join();
      expect(hutatsuExtBParseListing(manyLinks, base),
          hasLength(hutatsuExtBMaxListingItems));

      final manyEmbeds = List.generate(
        200,
        (i) => '<iframe src="https://embed.example.com/e/$i"></iframe>',
      ).join();
      expect(hutatsuExtBParseEpisode(manyEmbeds, base).sources,
          hasLength(hutatsuExtBMaxSources));
    });

    test('HTML rusak/base64 raksasa tidak crash', () {
      for (final junk in [
        '<iframe src=',
        '<<<>>>',
        '<div data-iframe="${'A' * 50000}"></div>',
        '<a href="https://film.example.com/%">persen</a>',
        '\x00\x01\x02',
      ]) {
        expect(
          () => hutatsuExtBParseEpisode(junk, base),
          returnsNormally,
        );
        expect(
          () => hutatsuExtBParseDetail(junk, base),
          returnsNormally,
        );
      }
    });
  });

  group('review adversarial klaster B', () {
    const base = 'https://film.example.com/film-contoh/';
    String nested(int depth, String inner) =>
        '${'<div>' * depth}$inner${'</div>' * depth}';

    test('MEDIUM HTML bersarang ribuan ditolak semua pintu, bukan crash',
        () {
      expect(
        hutatsuExtBParseDetail(nested(5000, '<h1>X</h1>'), base).title,
        '',
      );
      expect(
        hutatsuExtBParseListing(
          nested(20000, '<a href="/x/">X</a>'),
          base,
        ),
        isEmpty,
      );
      final episode = hutatsuExtBParseEpisode(
        nested(
          5000,
          '<iframe src="https://embed.example.com/e/x"></iframe>',
        ),
        base,
      );
      expect(episode.sources, isEmpty);
      expect(episode.muviPro, isNull);
      expect(
        hutatsuExtBParseMuviPro(
          nested(
            5000,
            '<div id="muvipro_player_content_id" data-id="7"></div>',
          ),
          base,
        ),
        isNull,
      );
      expect(
        hutatsuExtBParseMuviProResponse(
          nested(
            5000,
            '<iframe src="https://embed.example.com/e/x"></iframe>',
          ),
          base,
        ).sources,
        isEmpty,
      );
      expect(
        hutatsuExtBDecodeEmbed(
          b64(nested(
            1000,
            '<iframe src="https://embed.example.com/e/x"></iframe>',
          )),
        ),
        isNull,
      );
      // Self-closing elemen HTML tidak menutup di parser:
      // tidak boleh jadi jalan memutar guard.
      expect(
        hutatsuExtBParseDetail('${'<div/>' * 5000}<h1>X</h1>', base).title,
        '',
      );
      // Apostrof nilai atribut tak berkuotasi bukan pembuka
      // kuotasi yang menelan tag berikutnya dari pindai.
      expect(
        hutatsuExtBParseDetail(
          "${"<div title=don't>" * 5000}<h1>X</h1>",
          base,
        ).title,
        '',
      );
      // Tag penutup di dalam select/noscript diabaikan
      // parser (DOM tetap bersarang) walau pindai teks
      // mengira tumpukan tertutup: cek DOM pasca-parse
      // yang menangkapnya.
      final selectTrick = List.generate(
        50,
        (_) => '${'<div>' * 100}<select>${'</div>' * 100}</select>',
      ).join();
      expect(
        hutatsuExtBParseDetail('$selectTrick<h1>X</h1>', base).title,
        '',
      );
      final noscriptTrick = List.generate(
        50,
        (_) =>
            '${'<div>' * 100}<noscript>${'</div>' * 100}</noscript>',
      ).join();
      expect(
        hutatsuExtBParseDetail('$noscriptTrick<h1>X</h1>', base).title,
        '',
      );
    });

    test('kedalaman wajar + raw-text/svg/li implisit tidak ditolak', () {
      expect(
        hutatsuExtBParseDetail(nested(100, '<h1>X</h1>'), base).title,
        'X',
      );
      expect(
        hutatsuExtBParseListing(nested(100, '<a href="/x/">X</a>'), base),
        hasLength(1),
      );
      expect(
        hutatsuExtBParseDetail(
          '<script>${'<div>' * 5000}</script><h1>X</h1>',
          base,
        ).title,
        'X',
      );
      expect(
        hutatsuExtBParseDetail(
          '<!-- ${'<div>' * 5000} --><h1>X</h1>',
          base,
        ).title,
        'X',
      );
      expect(
        hutatsuExtBParseDetail(
          '<svg>${'<path d="M0 0"/>' * 300}</svg><h1>X</h1>',
          base,
        ).title,
        'X',
      );
      expect(
        hutatsuExtBParseDetail(
          '<ul>${'<li>item' * 1000}</ul><h1>X</h1>',
          base,
        ).title,
        'X',
      );
    });

    test('MEDIUM semver >128 ditolak sebelum regex', () {
      expect(hutatsuExtBIsSemver('1.0.0'), isTrue);
      expect(hutatsuExtBIsSemver('1.0.0+${'a' * 122}'), isTrue);
      expect(hutatsuExtBIsSemver('1.0.0+${'a' * 123}'), isFalse);
      expect(hutatsuExtBIsSemver('1.0.0-${'a' * 5000}'), isFalse);
      expect(hutatsuExtBIsSemver('1.0.0-${'a.' * 5000}!'), isFalse);
      final result = hutatsuExtBParseIndex(
        indexJson([entryJson(version: '1.0.0-${'a' * 5000}')]),
        now: now,
      );
      expect(result.reject, HutatsuExtBIndexReject.badVersion);
    });

    test('listing: judul kosong tidak memblokir, cover fallback CDN', () {
      final items = hutatsuExtBParseListing(
        '''
        <a href="/film/"></a>
        <a href="/film/">Judul Film</a>
        <a href="/a/" title="A"><img
          src="data:image/gif;base64,R0lGODlhAQABAAAAACw="
          data-src="//cdn.example.com/p.jpg"></a>
        <a href="/b/" title="B"><img src="//cdn.example.com/q.jpg"></a>
        <a href="/c/" title="C"><img src="//animeindo.cloud/p.jpg"></a>
        ''',
        base,
      );
      expect(items.map((i) => i.title), ['Judul Film', 'A', 'B', 'C']);
      expect(items[1].coverUrl, 'https://cdn.example.com/p.jpg');
      expect(items[2].coverUrl, 'https://cdn.example.com/q.jpg');
      expect(items[3].coverUrl, isNull);
    });

    test('detail: h1 kosong fallback og:title + cover protocol-relative',
        () {
      final detail = hutatsuExtBParseDetail(
        '<h1>   </h1>'
        '<meta property="og:title" content="Judul OG">'
        '<meta property="og:image" content="//cdn.example.com/c.jpg">',
        base,
      );
      expect(detail.title, 'Judul OG');
      expect(detail.coverUrl, 'https://cdn.example.com/c.jpg');
    });

    test('detail: watch cross-origin tidak mengotori metode', () {
      final detail = hutatsuExtBParseDetail(
        '<h1>Drama</h1>'
        '<a href="https://jahat.example.com/watch-lite/drama/1">1</a>'
        '<button data-episode="1">1</button>',
        'https://drakor.example.com/nonton/drama/',
      );
      expect(detail.serverMethods, isEmpty);
      expect(detail.episodes, isEmpty);
    });

    test('detail: data-episode hex/plus/spasi ditolak, digit sah lolos',
        () {
      final detail = hutatsuExtBParseDetail(
        '<h1>Drama</h1>'
        '<button data-episode="0x2">2</button>'
        '<button data-episode="+3">3</button>'
        '<button data-episode=" 4">4</button>'
        '<button data-episode="5">5</button>'
        "<script>pageNonton('lite');</script>",
        'https://drakor.example.com/nonton/drama/',
      );
      expect(detail.episodes.map((e) => e.number), [5]);
    });

    test('detail: slug %3F/%23 di-encode ulang di URL watch', () {
      final detail = hutatsuExtBParseDetail(
        '<h1>Drama</h1>'
        '<button data-episode="1">1</button>'
        "<script>pageNonton('lite');</script>",
        'https://drakor.example.com/nonton/drama%3Fjahat%23x/',
      );
      final url = detail.episodes.single.url;
      expect(
        url,
        'https://drakor.example.com/watch-lite/drama%3Fjahat%23x/1',
      );
      expect(Uri.parse(url).query, isEmpty);
      expect(Uri.parse(url).fragment, isEmpty);
    });

    test('episode: listeamed query bunny.php fallback embed', () {
      final episode = hutatsuExtBParseEpisode(
        '<iframe src="https://listeamed.example.net/e/abc'
        '?next=bunny.php"></iframe>',
        base,
      );
      expect(episode.sources.single.kind, HutatsuExtBSourceKind.embed);
      expect(
        episode.sources.single.url,
        'https://listeamed.example.net/e/abc?next=bunny.php',
      );
      // Bunny same-origin gagal decode tetap bukan sumber.
      expect(
        hutatsuExtBParseEpisode(
          '<iframe src="https://film.example.com/player/bunny.php'
          '?v=!!!"></iframe>',
          base,
        ).sources,
        isEmpty,
      );
    });

    test('episode: data-embed kosong fallback data-src', () {
      final episode = hutatsuExtBParseEpisode(
        '<div data-embed="" '
        'data-src="https://putarin.example.xyz/e/abc"></div>',
        base,
      );
      expect(
        episode.sources.single.url,
        'https://putarin.example.xyz/e/abc',
      );
    });

    test('cap teks tidak memotong pasangan surrogate', () {
      final title = '${'a' * 499}😀${'b' * 10}';
      final items = hutatsuExtBParseListing(
        '<a href="/film/" title="$title">x</a>',
        base,
      );
      expect(items.single.title, 'a' * 499);
    });

    test('konstruktor MuviPro menolak injeksi ajaxBody', () {
      const ajax = 'https://film.example.com/wp-admin/admin-ajax.php';
      final request = HutatsuExtBMuviProRequest(
        postId: '123',
        tab: 'p2',
        ajaxUrl: ajax,
      );
      expect(
        request.ajaxBody,
        'action=muvipro_player_content&tab=p2&post_id=123',
      );
      for (final bad in <void Function()>[
        () => HutatsuExtBMuviProRequest(
              postId: '1&action=jahat',
              tab: 'p1',
              ajaxUrl: ajax,
            ),
        () => HutatsuExtBMuviProRequest(
              postId: '1',
              tab: 'p1&post_id=9',
              ajaxUrl: ajax,
            ),
        () => HutatsuExtBMuviProRequest(
              postId: '1',
              tab: 'p21',
              ajaxUrl: ajax,
            ),
        () => HutatsuExtBMuviProRequest(
              postId: '1',
              tab: 'p0',
              ajaxUrl: ajax,
            ),
        () => HutatsuExtBMuviProRequest(
              postId: '1',
              tab: 'p1',
              ajaxUrl: 'http://film.example.com/wp-admin/admin-ajax.php',
            ),
        () => HutatsuExtBMuviProMarker(
              postId: '1&x=2',
              tabs: const ['p1'],
              ajaxUrl: ajax,
            ),
        () => HutatsuExtBMuviProMarker(
              postId: '1',
              tabs: const ['p1', 'p1'],
              ajaxUrl: ajax,
            ),
      ]) {
        expect(bad, throwsArgumentError);
      }
    });

    test('MEDIUM bypass pra-pindai kedalaman ditolak skala 20k', () {
      // Semua vektor re-review: pra-pindai lama mengira
      // dangkal, DOM bersarang 20k, parse kuadratik.
      // Hasil kosong membuktikan penolakan pra-parse
      // tanpa test timing yang flaky.
      const n = 20000;
      final divs = '<div>' * n;
      String closeTrick(String open, String close) =>
          List.generate(
            200,
            (_) => '${'<div>' * 100}$open${'</div>' * 100}$close',
          ).join();
      final vectors = <String, String>{
        'komentar abrupt <!-->': '<!-->$divs<h1>X</h1>',
        'komentar abrupt <!--->': '<!--->$divs<h1>X</h1>',
        'komentar --!>': '<!-- x --!>$divs<h1>X</h1>',
        'atribut tak berkuotasi a=b="': '<div a=b=">$divs"><h1>X</h1>',
        "atribut tak berkuotasi a=b='": "<div a=b='>$divs'><h1>X</h1>",
        'svg plaintext': '<svg><plaintext>$divs<h1>X</h1>',
        'math plaintext': '<math><plaintext>$divs<h1>X</h1>',
        'svg script breakout': '<svg><script>$divs</script><h1>X</h1>',
        'svg style breakout': '<svg><style>$divs</style><h1>X</h1>',
        'math script breakout':
            '<math><script>$divs</script><h1>X</h1>',
        'math style breakout': '<math><style>$divs</style><h1>X</h1>',
        'close-trick select':
            '${closeTrick('<select>', '</select>')}<h1>X</h1>',
        'close-trick table':
            '${closeTrick('<table>', '</table>')}<h1>X</h1>',
        'close-trick caption':
            '${closeTrick('<table><caption>', '</caption></table>')}'
            '<h1>X</h1>',
        'close-trick foreignObject':
            '${closeTrick('<svg><foreignObject>', '</foreignObject></svg>')}'
            '<h1>X</h1>',
        'close-trick sel':
            '${closeTrick('<table><tr><td>', '</td></tr></table>')}'
            '<h1>X</h1>',
        'rekonstruksi formatting':
            '${'<div><b><i><u>x</div>y' * 7000}<h1>X</h1>',
        'penutup generik span':
            '${'<span><div></span>' * 10000}<h1>X</h1>',
        'path svg self-closing palsu':
            '<svg>${'<path d=x/>' * n}</svg><h1>X</h1>',
        'nama tag script=x': '<script=x>$divs</script><h1>X</h1>',
        'biaya parse kedalaman x token':
            '${'<div>' * 200}${'<span>x</span>' * 100000}<h1>X</h1>',
      };
      for (final entry in vectors.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          '',
          reason: entry.key,
        );
      }
      // Pintu lain ikut menolak vektor yang sama.
      expect(
        hutatsuExtBParseListing(
          '<!-->${'<div>' * n}<a href="/x/">X</a>',
          base,
        ),
        isEmpty,
      );
      expect(
        hutatsuExtBParseEpisode(
          '<svg><script>${'<div>' * n}</script>'
          '<iframe src="https://embed.example.com/e/x"></iframe>',
          base,
        ).sources,
        isEmpty,
      );
    });

    test('halaman sah skala besar tidak ditolak pra-pindai', () {
      final legit = <String, String>{
        'li implisit 5000': '<ul>${'<li>item' * 5000}</ul><h1>X</h1>',
        'option implisit 5000':
            '<select>${'<option>x' * 5000}</select><h1>X</h1>',
        'tr/td implisit 3000 baris':
            '<table>${'<tr><td>x<td>y' * 3000}</table><h1>X</h1>',
        'dt/dd implisit 3000': '<dl>${'<dt>a<dd>b' * 3000}</dl><h1>X</h1>',
        'path svg self-closing 5000':
            '<svg>${'<path d="M0 0"/>' * 5000}</svg><h1>X</h1>',
        'div teks script 5000':
            '<script>${'<div>' * 5000}</script><h1>X</h1>',
        'div teks komentar 5000':
            '<!-- ${'<div>' * 5000} --><h1>X</h1>',
        'komentar abrupt sah': '<!--><h1>X</h1>',
        'caption sah':
            '<table><caption><div>cap</div></caption>'
            '<tr><td>x</td></tr></table><h1>X</h1>',
        'foreignObject sah':
            '<svg><foreignObject><div>hi</div></foreignObject></svg>'
            '<h1>X</h1>',
        'script svg sah': '<svg><script>var x=1;</script></svg><h1>X</h1>',
        'kartu span tak tertutup 1000':
            '${'<div><span>x</div>' * 1000}<h1>X</h1>',
        'anchor 2000': '${'<a href="/x/">judul</a>' * 2000}<h1>X</h1>',
      };
      for (final entry in legit.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          'X',
          reason: entry.key,
        );
      }
    });

    test('MEDIUM komentar 40k linear, klon/foster amplifikasi ditolak',
        () {
      // Pra-pindai lama: dua indexOf penutup per komentar
      // memindai sisa dokumen (`--!>` tidak ada), 40k
      // komentar kecil ~20 detik. Satu lintasan `--`
      // membuat halaman ini lolos cepat, bukan ditolak.
      expect(
        hutatsuExtBParseDetail('${'<!--x-->' * 40000}<h1>X</h1>', base)
            .title,
        'X',
      );
      expect(
        hutatsuExtBParseDetail('${'<!--x--!>' * 40000}<h1>X</h1>', base)
            .title,
        'X',
      );
      // Penutup tumpang-tindih tetap ditemukan.
      expect(
        hutatsuExtBParseDetail('<!-- a ---><h1>X</h1>', base).title,
        'X',
      );
      expect(
        hutatsuExtBParseDetail('<!-- a --!--><h1>X</h1>', base).title,
        'X',
      );

      // Rekonstruksi formatting: 200 entri active beda
      // atribut diklon ulang tiap siklus div+teks; klon
      // tanpa token sumber wajib di-charge, hasil kosong
      // membuktikan penolakan pra-parse.
      final formatting = StringBuffer('<div>');
      for (var k = 0; k < 200; k++) {
        formatting.write('<b class=c$k>');
      }
      formatting.write('x</div>');
      formatting.write('<div>y</div>' * 5000);
      formatting.write('<h1>X</h1>');
      expect(
        hutatsuExtBParseDetail(formatting.toString(), base).title,
        '',
      );

      // Foster parenting tabel: tiap node foster membuat
      // parser memindai saudara sebelum table, jadi
      // token foster di-charge sebesar node sebelumnya.
      final foster = <String, String>{
        'div foster 40000':
            '<table>${'<div>x</div>' * 40000}</table><h1>X</h1>',
        'br foster 40000': '<table>${'<br>' * 40000}</table><h1>X</h1>',
        'teks+br foster 40000':
            '<table>${'x<br>' * 40000}</table><h1>X</h1>',
        'svg self-closing foster 40000':
            '<table>${'<svg/>' * 40000}</table><h1>X</h1>',
        'tutup p foster 40000':
            '<table>${'</p>' * 40000}</table><h1>X</h1>',
        'tutup br foster 40000':
            '<table>${'</br>' * 40000}</table><h1>X</h1>',
      };
      for (final entry in foster.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          '',
          reason: entry.key,
        );
      }

      // Skala sah yang sama bentuknya tetap lolos:
      // foster seribu node, rekonstruksi kecil, baris
      // tabel normal sudah diuji di test skala sah.
      expect(
        hutatsuExtBParseDetail(
          '<table>${'<div>x</div>' * 1000}</table><h1>X</h1>',
          base,
        ).title,
        'X',
      );
      expect(
        hutatsuExtBParseDetail(
          '<div><b><i>x</div>${'<div>y</div>' * 100}<h1>X</h1>',
          base,
        ).title,
        'X',
      );
    });

    test('MEDIUM annotation-xml encoding entitas integrasi ditolak',
        () {
      // `text&sol;html` terdekode tokenizer menjadi
      // text/html: annotation-xml titik integrasi,
      // `<article/>` self-closing diabaikan dan
      // bersarang 20k (parse ~9 detik sebelum fix).
      // Semua bentuk kuotasi mendekode entitas sama.
      final articles = '<article/>' * 20000;
      final vectors = <String, String>{
        'sol kuotasi ganda':
            '<math><annotation-xml encoding="text&sol;html">'
                '$articles</annotation-xml></math><h1>X</h1>',
        'sol kuotasi tunggal':
            "<math><annotation-xml encoding='text&sol;html'>"
                '$articles</annotation-xml></math><h1>X</h1>',
        'sol tak berkuotasi':
            '<math><annotation-xml encoding=text&sol;html>'
                '$articles</annotation-xml></math><h1>X</h1>',
        'plus kuotasi ganda':
            '<math><annotation-xml '
                'encoding="application/xhtml&plus;xml">'
                '$articles</annotation-xml></math><h1>X</h1>',
        'plus tak berkuotasi':
            '<math><annotation-xml '
                'encoding=application/xhtml&plus;xml>'
                '$articles</annotation-xml></math><h1>X</h1>',
        'numerik tanpa titik koma':
            '<math><annotation-xml encoding="text&#47html">'
                '$articles</annotation-xml></math><h1>X</h1>',
        'heksadesimal tanpa titik koma':
            '<math><annotation-xml encoding="text&#x2fhtml">'
                '$articles</annotation-xml></math><h1>X</h1>',
      };
      for (final entry in vectors.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          '',
          reason: entry.key,
        );
      }
      // Integrasi dangkal tetap lolos.
      expect(
        hutatsuExtBParseDetail(
          '<math><annotation-xml encoding="text&sol;html">'
          '${'<article/>' * 100}</annotation-xml></math><h1>X</h1>',
          base,
        ).title,
        'X',
      );
      // Encoding bukan integrasi persis parser (entitas
      // asing / spasi di sekeliling nilai): isinya
      // konten asing, article self-closing dangkal
      // lolos skala besar, tetapi option asing
      // bersarang tetap ditolak kedalaman (di integrasi
      // HTML option implisit menutup option sebelumnya,
      // jadi fail-closed buta akan meloloskannya).
      for (final encoding in ['x&y;', ' text/html ']) {
        expect(
          hutatsuExtBParseDetail(
            '<math><annotation-xml encoding="$encoding">'
            '$articles</annotation-xml></math><h1>X</h1>',
            base,
          ).title,
          'X',
          reason: encoding,
        );
        expect(
          hutatsuExtBParseDetail(
            '<math><annotation-xml encoding="$encoding">'
            '${'<option>' * 20000}</annotation-xml></math><h1>X</h1>',
            base,
          ).title,
          '',
          reason: encoding,
        );
      }
    });

    test('MEDIUM template foster tabel/colgroup di-charge', () {
      // Template di konteks tabel di-foster-parent
      // sebelum table (bukan exempt): 60k template
      // parse kuadratik ~3,9 detik sebelum fix.
      // `</br>`/`</p>` di colgroup juga foster sesudah
      // colgroup tertutup dan col membuka colgroup baru.
      final templates = '<template></template>' * 60000;
      final vectors = <String, String>{
        'template table': '<table>$templates</table><h1>X</h1>',
        'template tbody':
            '<table><tbody>$templates</tbody></table><h1>X</h1>',
        'template thead':
            '<table><thead>$templates</thead></table><h1>X</h1>',
        'template tfoot':
            '<table><tfoot>$templates</tfoot></table><h1>X</h1>',
        'template tr':
            '<table><tr>$templates</tr></table><h1>X</h1>',
        'template colgroup':
            '<table><colgroup>$templates</colgroup></table><h1>X</h1>',
        'tutup br colgroup':
            '<table><colgroup>${'</br><col>' * 60000}'
                '</colgroup></table><h1>X</h1>',
        'tutup p colgroup':
            '<table><colgroup>${'</p><col>' * 60000}'
                '</colgroup></table><h1>X</h1>',
      };
      for (final entry in vectors.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          '',
          reason: entry.key,
        );
      }
      // Skala sah tetap lolos: template foster seribu,
      // template di caption (masuk isi caption, bukan
      // foster), teks+col colgroup (teks foster menyatu
      // satu node), col colgroup normal.
      final legit = <String, String>{
        'template table 1000':
            '<table>${'<template></template>' * 1000}</table><h1>X</h1>',
        'template colgroup 1000':
            '<table><colgroup>${'<template></template>' * 1000}'
                '</colgroup></table><h1>X</h1>',
        'template caption 10000':
            '<table><caption>${'<template></template>' * 10000}'
                '</caption></table><h1>X</h1>',
        'teks+col colgroup 20000':
            '<table><colgroup>${'x<col>' * 20000}'
                '</colgroup></table><h1>X</h1>',
        'col colgroup 20000':
            '<table><colgroup>${'<col>' * 20000}'
                '</colgroup></table><h1>X</h1>',
      };
      for (final entry in legit.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          'X',
          reason: entry.key,
        );
      }
    });

    test('MEDIUM foster multi-tabel charge saudara induk', () {
      // Satu foster per tabel terdistribusi di 40k tabel:
      // charge lama reset per tabel (fostered=0) sehingga
      // lolos, padahal `indexOf(table)` parser memindai
      // semua tabel+foster pendahulu di induk yang sama
      // tiap penyisipan (parse 2,5-3,4 detik sebelum
      // fix). Charge wajib berbasis saudara induk saat
      // tabel disisipkan + foster tabel itu.
      final vectors = <String, String>{
        'template multi-tabel 40000':
            '${'<table><template></template>' * 40000}<h1>X</h1>',
        'br multi-tabel 40000':
            '${'<table><br></table>' * 40000}<h1>X</h1>',
        'teks multi-tabel 40000':
            '${'<table>x</table>' * 40000}<h1>X</h1>',
        'br multi-tabel dalam div 40000':
            '<div>${'<table><br></table>' * 40000}</div><h1>X</h1>',
        'template multi-tabel dalam div 40000':
            '<div>${'<table><template></template>' * 40000}</div>'
                '<h1>X</h1>',
        'br multi-tabel body eksplisit 40000':
            '<html><head><title>t</title></head><body>'
                '${'<table><br></table>' * 40000}<h1>X</h1>',
        'saudara sebelum body foster 1000':
            '${'<br>' * 40000}<body><table>${'<br>' * 1000}</table>'
                '<h1>X</h1>',
      };
      for (final entry in vectors.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          '',
          reason: entry.key,
        );
      }
      // Skala sah tidak false-reject: multi-tabel seribu,
      // dan saudara pendahulu sangat banyak dengan foster
      // kecil (pindai induknya memang terbayar anggaran).
      final legit = <String, String>{
        'br multi-tabel 1000':
            '${'<table><br></table>' * 1000}<h1>X</h1>',
        'template multi-tabel 1000':
            '${'<table><template></template>' * 1000}<h1>X</h1>',
        'teks multi-tabel 1000':
            '${'<table>x</table>' * 1000}<h1>X</h1>',
        'saudara 40000 foster 100':
            '${'<br>' * 40000}<table>${'<br>' * 100}</table><h1>X</h1>',
        'saudara div 20000 foster 100':
            '<div>${'<br>' * 20000}<table>${'<br>' * 100}</table>'
                '</div><h1>X</h1>',
        'saudara teks+elemen foster kecil':
            '${'x<br>' * 10000}<table>${'y<br>' * 50}</table>'
                '<h1>X</h1>',
        'saudara sebelum body foster 100':
            '${'<br>' * 40000}<body><table>${'<br>' * 100}</table>'
                '<h1>X</h1>',
        'dokumen normal foster kecil':
            '<html><head><title>t</title></head><body><p>x</p>'
                '<table><br></table><h1>X</h1></body></html>',
      };
      for (final entry in legit.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          'X',
          reason: entry.key,
        );
      }
    });

    test('MEDIUM html/head/body di tabel tidak bypass foster', () {
      // html/head/body pertama di mode tabel diabaikan
      // parser; scanner lama mem-push-nya sehingga puncak
      // bukan elemen mode tabel dan br/template/teks
      // berikutnya lolos charge foster padahal parser
      // mem-foster-nya sebelum table (kuadratik).
      final brs = '<br>' * 40000;
      final templates = '<template></template>' * 40000;
      final vectors = <String, String>{
        // Satu tabel: br/template/teks sesudah token abaian.
        'body br table': '<table><body>$brs</table><h1>X</h1>',
        'head template table':
            '<table><head>$templates</table><h1>X</h1>',
        'html teks+br table':
            '<table><html>${'x<br>' * 40000}</table><h1>X</h1>',
        'body br tbody':
            '<table><tbody><body>$brs</tbody></table><h1>X</h1>',
        'head br thead':
            '<table><thead><head>$brs</thead></table><h1>X</h1>',
        'html br tfoot':
            '<table><tfoot><html>$brs</tfoot></table><h1>X</h1>',
        'body template tr':
            '<table><tr><body>$templates</tr></table><h1>X</h1>',
        'html br colgroup':
            '<table><colgroup><html>$brs</colgroup></table><h1>X</h1>',
        'body teks+br colgroup':
            '<table><colgroup><body>${'x<br>' * 40000}'
                '</colgroup></table><h1>X</h1>',
        // Saudara induk: satu foster per tabel terdistribusi,
        // token abaian di tiap tabel tidak mereset charge
        // saudara pendahulu di induk yang sama.
        'body br multi-tabel':
            '${'<table><body><br></table>' * 40000}<h1>X</h1>',
        'head template multi-tabel':
            '${'<table><head><template></template></table>' * 40000}'
                '<h1>X</h1>',
        'html teks multi-tabel':
            '${'<table><html>x</table>' * 40000}<h1>X</h1>',
        // Token abaian di tabel pertama tidak membuka push
        // html/head sesudah tabel yang mereset saudara.
        'head tabel lalu head saudara':
            '<table><head></table>${'<br>' * 40000}'
                '<head><table>${'<br>' * 1000}</table><h1>X</h1>',
        'html colgroup lalu html saudara':
            '<table><colgroup><html></table>${'<br>' * 40000}'
                '<html><table>${'<br>' * 1000}</table><h1>X</h1>',
      };
      for (final entry in vectors.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          '',
          reason: entry.key,
        );
      }
      // Skala sah bentuk yang sama tetap lolos, termasuk
      // dokumen normal dan caption/sel berisi token abaian.
      final legit = <String, String>{
        'body br table 1000':
            '<table><body>${'<br>' * 1000}</table><h1>X</h1>',
        'head template table 1000':
            '<table><head>${'<template></template>' * 1000}'
                '</table><h1>X</h1>',
        'html teks+br table 1000':
            '<table><html>${'x<br>' * 1000}</table><h1>X</h1>',
        'body br multi-tabel 1000':
            '${'<table><body><br></table>' * 1000}<h1>X</h1>',
        'caption body sah':
            '<table><caption><body>cap</caption>'
                '<tr><td>x</td></tr></table><h1>X</h1>',
        'sel head sah':
            '<table><tr><td><head>x</td></tr></table><h1>X</h1>',
        'dokumen normal':
            '<html><head><title>t</title></head><body><p>x</p>'
                '<table><tr><td>y</td></tr></table>'
                '<h1>X</h1></body></html>',
      };
      for (final entry in legit.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          'X',
          reason: entry.key,
        );
      }
    });

    test('MEDIUM html/head/frameset/form abaian tidak reset saudara',
        () {
      // Html/head pertama di div/span/button/template/
      // foreignObject/annotation-xml integrasi diabaikan
      // parser, frameset di button/sesudah konten dan form
      // selama form pointer terpasang juga diabaikan.
      // Scanner lama mem-push-nya sehingga hitungan saudara
      // pendahulu foster reset ke nol: 40k saudara + tabel
      // foster 1000 lolos padahal `indexOf(table)` parser
      // memindai 40k pendahulu tiap foster (kuadratik).
      // Token hanya di-push di posisi sahnya, lain
      // diabaikan + seen; token sah sesudah konten mewarisi
      // hitungan pendahulunya dan isi head berpindah ke
      // body/akar saat head tertutup.
      final brs = '<br>' * 40000;
      final foster = '<table>${'<br>' * 1000}</table>';
      final vectors = <String, String>{
        'html div': '<div>$brs<html>$foster</div><h1>X</h1>',
        'head div': '<div>$brs<head>$foster</div><h1>X</h1>',
        'html span': '<span>$brs<html>$foster</span><h1>X</h1>',
        'head span': '<span>$brs<head>$foster</span><h1>X</h1>',
        'html button':
            '<button>$brs<html>$foster</button><h1>X</h1>',
        'head button':
            '<button>$brs<head>$foster</button><h1>X</h1>',
        'html template':
            '<template>$brs<html>$foster</template><h1>X</h1>',
        'head template':
            '<template>$brs<head>$foster</template><h1>X</h1>',
        'html foreignObject':
            '<svg><foreignObject>$brs<html>$foster'
                '</foreignObject></svg><h1>X</h1>',
        'head foreignObject':
            '<svg><foreignObject>$brs<head>$foster'
                '</foreignObject></svg><h1>X</h1>',
        'html annotation':
            '<math><annotation-xml encoding="text/html">'
                '$brs<html>$foster</annotation-xml></math>'
                '<h1>X</h1>',
        'head annotation':
            '<math><annotation-xml encoding="text/html">'
                '$brs<head>$foster</annotation-xml></math>'
                '<h1>X</h1>',
        'frameset button':
            '<button>$brs<frameset>$foster</button><h1>X</h1>',
        'frameset sesudah konten div':
            '<div>$brs<frameset>$foster</div><h1>X</h1>',
        'frameset sesudah body':
            '<body>$brs<frameset>$foster</body><h1>X</h1>',
        'form pointer pop implisit div':
            '<div><form></div>$brs<form>$foster<h1>X</h1>',
        'form pointer di template':
            '<form><template>$brs<form>$foster</template>'
                '</form><h1>X</h1>',
        'form pointer form tabel':
            '<table><form></table>$brs<form>$foster<h1>X</h1>',
        'form pointer pop implisit template':
            '<template><form></template>$brs<form>$foster'
                '<h1>X</h1>',
        // Token sah sesudah konten mewarisi pendahulunya.
        'html akar sesudah br': '$brs<html>$foster<h1>X</h1>',
        'head bawah html sesudah br':
            '<html>$brs<head>$foster<h1>X</h1>',
        // Isi head menjadi isi body: hitungan saudaranya
        // berpindah saat `</head>`/`<body>` menutup head.
        'isi head tutup head body':
            '<html><head>$brs</head><body>$foster'
                '<h1>X</h1></body></html>',
        'isi head tutup head tanpa body':
            '<html><head>$brs</head>$foster<h1>X</h1></html>',
        'isi head ditutup body':
            '<html><head>$brs<body>$foster<h1>X</h1>'
                '</body></html>',
      };
      for (final entry in vectors.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          '',
          reason: entry.key,
        );
      }
      // Bentuk sama skala sah tetap lolos, termasuk dokumen
      // normal, head sah, head tanpa html eksplisit, dan
      // form/frameset sah kecil.
      final fosterSmall = '<table>${'<br>' * 100}</table>';
      final legit = <String, String>{
        'html div foster kecil':
            '<div>$brs<html>$fosterSmall</div><h1>X</h1>',
        'head template foster kecil':
            '<template>$brs<head>$fosterSmall</template>'
                '<h1>X</h1>',
        'frameset button foster kecil':
            '<button>$brs<frameset>$fosterSmall</button>'
                '<h1>X</h1>',
        'form pointer foster kecil':
            '<div><form></div>$brs<form>$fosterSmall<h1>X</h1>',
        'isi head foster kecil':
            '<html><head>$brs</head><body>$fosterSmall'
                '<h1>X</h1></body></html>',
        'dokumen normal':
            '<!doctype html><!--c--><html><head>'
                '<title>t</title><meta charset="utf-8"></head>'
                '<body><p>x</p><table><tr><td>y</td></tr>'
                '</table><h1>X</h1></body></html>',
        'head sah meta banyak foster kecil':
            '<html><head>${'<meta>' * 1000}</head><body>'
                '$fosterSmall<h1>X</h1></body></html>',
        'head tanpa html eksplisit':
            '<head><title>t</title></head><body><p>x</p>'
                '<table><br></table><h1>X</h1></body>',
        'form sah berurutan':
            '<form><p>a</p></form><form><p>b</p></form>'
                '<h1>X</h1>',
        'form template sah':
            '<template><form><p>a</p></form></template>'
                '<h1>X</h1>',
        'frameset kecil sesudah body':
            '<body><p>x</p><frameset><frame></frameset>'
                '<h1>X</h1></body>',
      };
      for (final entry in legit.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          'X',
          reason: entry.key,
        );
      }
    });

    test('MEDIUM body abaian tidak blokir end-tag generik', () {
      // Body pertama di div/span/button/template/
      // foreignObject/annotation-xml integrasi diabaikan
      // parser (body implisit sudah ada). Scanner lama
      // mem-push-nya di posisi mana pun: entri body
      // special memblokir tag penutup generik di
      // bawahnya (`</span>`/`</custom-x>`) sehingga
      // tabel foster sesudahnya masuk kolam saudara
      // body baru yang kosong, padahal parser menutup
      // span/custom dan foster memindai 40k saudara
      // pendahulu di induknya. Body hanya di-push di
      // akar/bawah html/menutup head, lain diabaikan +
      // seenBody.
      final brs = '<br>' * 40000;
      final foster = '<table>${'<br>' * 1000}</table>';
      final vectors = <String, String>{
        'body div span': '<div>$brs<span><body></span>$foster'
            '</div><h1>X</h1>',
        'body span custom': '<span>$brs<custom-x><body></custom-x>'
            '$foster</span><h1>X</h1>',
        'body button span': '<button>$brs<span><body></span>'
            '$foster</button><h1>X</h1>',
        'body template span': '<template>$brs<span><body></span>'
            '$foster</template><h1>X</h1>',
        'body foreignObject span':
            '<svg><foreignObject>$brs<span><body></span>$foster'
                '</foreignObject></svg><h1>X</h1>',
        'body annotation span':
            '<math><annotation-xml encoding="text/html">'
                '$brs<span><body></span>$foster'
                '</annotation-xml></math><h1>X</h1>',
        'body div di head span':
            '<html><head><div>$brs<span><body></span>$foster'
                '</div><h1>X</h1>',
        // Body abaian tetap seen: body kedua di akar
        // sesudahnya juga diabaikan, bukan mem-push
        // entri pereset saudara.
        'body abaian lalu body akar':
            '<div><span><body></span></div>$brs<body>$foster'
                '<h1>X</h1>',
        // Body sah sesudah konten mewarisi pendahulunya.
        'body akar sesudah br': '$brs<body>$foster<h1>X</h1>',
        'body bawah html sesudah br':
            '<html>$brs<body>$foster<h1>X</h1>',
        'body menutup head isi br':
            '<html><head>$brs<body>$foster<h1>X</h1>',
      };
      for (final entry in vectors.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          '',
          reason: entry.key,
        );
      }
      // Bentuk sama skala sah tetap lolos, termasuk body
      // di template dan dokumen normal.
      final fosterSmall = '<table>${'<br>' * 100}</table>';
      final legit = <String, String>{
        'body div span foster kecil':
            '<div>$brs<span><body></span>$fosterSmall</div>'
                '<h1>X</h1>',
        'body template kecil':
            '<template><body><p>x</p></template><h1>X</h1>',
        'body sah dokumen normal':
            '<html><head><title>t</title></head>'
                '<body><p>x</p><table><br></table>'
                '<h1>X</h1></body></html>',
      };
      for (final entry in legit.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          'X',
          reason: entry.key,
        );
      }
    });

    test('MEDIUM end template tidak pop melewati special', () {
      // `</template>` parser tidak mem-pop melewati
      // elemen special: div/h1/li/section/button/form/
      // table/foreignObject SVG di atas template membuat
      // token diabaikan dan template beserta isinya
      // tetap terbuka. Scanner lama mem-pop sampai
      // template melewati special itu sehingga tabel
      // foster sesudahnya reset ke kolam saudara akar,
      // padahal parser foster di dalam special dengan
      // 40k saudara pendahulu. Implied end tags di atas
      // special juga tidak terpop.
      final brs = '<br>' * 40000;
      final foster = '<table>${'<br>' * 1000}</table>';
      final vectors = <String, String>{
        'template div': '<template><div>$brs</template>$foster'
            '<h1>X</h1>',
        'template h1': '<template><h1>$brs</template>$foster'
            '<h1>X</h1>',
        'template blockquote':
            '<template><blockquote>$brs</template>$foster'
                '<h1>X</h1>',
        'template li': '<template><li>$brs</template>$foster'
            '<h1>X</h1>',
        'template section':
            '<template><section>$brs</template>$foster<h1>X</h1>',
        'template button':
            '<template><button>$brs</template>$foster<h1>X</h1>',
        'template form':
            '<template><form>$brs</template>$foster<h1>X</h1>',
        'template span div':
            '<template><span><div>$brs</template>$foster<h1>X</h1>',
        'template div span':
            '<template><div><span>$brs</template>$foster<h1>X</h1>',
        'template bersarang div':
            '<template><template><div>$brs</template>$foster'
                '</template><h1>X</h1>',
        'template table':
            '<template>$brs<table></template>$foster<h1>X</h1>',
        'template foreignObject':
            '<template><svg><foreignObject>$brs</template>'
                '$foster<h1>X</h1>',
      };
      for (final entry in vectors.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          '',
          reason: entry.key,
        );
      }
      // Implied end tags yang memang dilewati parser
      // tetap menutup template: span/option/rb bukan
      // special, struktur tabel thorough
      // (caption/colgroup/tbody/tr/td), dan elemen yang
      // special-nya tidak dikenal parser (main/menu)
      // tidak menghalangi, jadi foster sesudahnya di
      // akar dan skala besar sah. Special foster kecil
      // dan template tertutup normal juga lolos.
      final fosterSmall = '<table>${'<br>' * 100}</table>';
      final legit = <String, String>{
        'template span tutup': '<template><span>$brs</template>'
            '$foster<h1>X</h1>',
        'template option tutup':
            '<template><option>$brs</template>$foster<h1>X</h1>',
        'template rb tutup': '<template><rb>$brs</template>'
            '$foster<h1>X</h1>',
        'template td tutup': '<template><td>$brs</template>'
            '$foster<h1>X</h1>',
        'template caption tutup':
            '<template><caption>$brs</template>$foster<h1>X</h1>',
        'template tbody tr td tutup':
            '<template><tbody><tr><td>$brs</template>$foster'
                '<h1>X</h1>',
        'template colgroup tutup':
            '<template><colgroup>${'<col>' * 40000}</template>'
                '$foster<h1>X</h1>',
        'template main tutup': '<template><main>$brs</template>'
            '$foster<h1>X</h1>',
        'template menu tutup': '<template><menu>$brs</template>'
            '$foster<h1>X</h1>',
        'template b tutup': '<template><b>$brs</template>'
            '$foster<h1>X</h1>',
        'template div foster kecil':
            '<template><div>$brs</template>$fosterSmall<h1>X</h1>',
        'template div tertutup normal':
            '<template><div>$brs</div></template>$foster'
                '<h1>X</h1>',
      };
      for (final entry in legit.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          'X',
          reason: entry.key,
        );
      }
    });

    test('MEDIUM table quirks tidak tutup p, doctype sah tutup', () {
      // `<table>` hanya menutup `<p>` di luar quirks.
      // Scanner lama selalu menutup p, jadi
      // `<p>br x40k<table>br x1000` tanpa doctype lolos
      // charge foster (tabel di akar, saudara pendahulu
      // 1) padahal parser quirks menaruh table di dalam
      // p dan mem-foster 1000 node memindai 40k saudara
      // di p per node. Table kini tidak menutup p
      // kecuali terbukti bukan quirks: doctype sah di
      // fase initial (whitespace/komentar/bogus comment
      // sebelumnya boleh) atau fragment embed.
      final brs = '<br>' * 40000;
      final foster = '<table>${'<br>' * 1000}</table>';
      final shape = '<p>$brs$foster<h1>X</h1>';
      final vectors = <String, String>{
        'tanpa doctype': shape,
        'tanpa doctype p di div': '<div>$shape</div>',
        'doctype nama lain': '<!DOCTYPE foo>$shape',
        'doctype tanpa nama': '<!DOCTYPE>$shape',
        'doctype sampah sesudah nama': '<!DOCTYPE html garbage>$shape',
        'doctype 4.01 transitional tanpa system quirks':
            '<!DOCTYPE HTML PUBLIC '
                '"-//W3C//DTD HTML 4.01 Transitional//EN">$shape',
        'doctype html 3.2 quirks':
            '<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 3.2//EN" '
                '"http://www.w3.org/TR/html4/strict.dtd">$shape',
        'doctype system ibm quirks':
            '<!DOCTYPE html SYSTEM '
                '"http://www.ibm.com/data/dtd/v11/'
                'ibmxhtml1-transitional.dtd">$shape',
        'doctype sesudah tag': '<br><!DOCTYPE html>$shape',
        'doctype sesudah teks': 'x<!DOCTYPE html>$shape',
        'doctype kedua tidak menyelamatkan':
            '<!DOCTYPE foo><!DOCTYPE html>$shape',
      };
      for (final entry in vectors.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          '',
          reason: entry.key,
        );
      }
      // Bentuk sama skala besar dengan doctype terbukti
      // bukan quirks tetap lolos: table menutup p,
      // foster di induk p dengan saudara pendahulu
      // kecil. Limited-quirks (4.01 transitional +
      // system, XHTML transitional) juga menutup p.
      final legit = <String, String>{
        'doctype html': '<!DOCTYPE html>$shape',
        'doctype html p di div': '<!DOCTYPE html><div>$shape</div>',
        'komentar whitespace bogus sebelum doctype':
            '<!--c-->\n<?xml version="1.0"?>\n'
                '<!doctype html>\n<html><head><title>t</title>'
                '</head><body>$shape</body></html>',
        'doctype legacy-compat':
            '<!DOCTYPE html SYSTEM "about:legacy-compat">$shape',
        'doctype 4.01 transitional limited':
            '<!DOCTYPE HTML PUBLIC '
                '"-//W3C//DTD HTML 4.01 Transitional//EN" '
                '"http://www.w3.org/TR/html4/loose.dtd">$shape',
        'doctype xhtml 1.0 transitional limited':
            '<!DOCTYPE html PUBLIC '
                '"-//W3C//DTD XHTML 1.0 Transitional//EN" '
                '"http://www.w3.org/TR/xhtml1/DTD/'
                'xhtml1-transitional.dtd">$shape',
        'doctype 4.01 strict':
            '<!DOCTYPE HTML PUBLIC "-//W3C//DTD HTML 4.01//EN" '
                '"http://www.w3.org/TR/html4/strict.dtd">$shape',
        // Quirks skala kecil bukan penolakan: foster
        // kecil di dalam p tetap halaman sah.
        'quirks foster kecil': '<p><br><table><br></table><h1>X</h1>',
        'doctype foster kecil':
            '<!DOCTYPE html><p><br><table><br></table><h1>X</h1>',
      };
      for (final entry in legit.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          'X',
          reason: entry.key,
        );
      }
      // Fragment embed selalu no-quirks di parser:
      // table menutup p walau tanpa doctype.
      expect(
        hutatsuExtBDecodeEmbed(
          b64(
            '<p><br><table><br></table>'
            '<iframe src="https://embed.example.com/e/1"></iframe>',
          ),
        ),
        'https://embed.example.com/e/1',
      );
    });

    test('LOW isi head sah tidak ikut kolam saudara body', () {
      // Meta/komentar/title/script sah di head tinggal
      // di head, komentar sebelum <html> anak dokumen,
      // komentar/meta di html sebelum/sesudah head anak
      // html/head: foster tabel di body tidak memindai
      // mereka. Scanner lama menghitung semuanya ke
      // kolam saudara head/akar/html lalu memindahkannya
      // ke body saat head tertutup, jadi halaman sah
      // bermeta/berkomentar 40k + foster 1000
      // false-reject. Hanya konten yang pindah ke body
      // yang ditransfer; sesudah konten body mulai,
      // meta/komentar yang sama adalah isi body dan
      // tetap saudara pendahulu foster.
      final foster = '<table>${'<br>' * 1000}</table>';
      final metas = '<meta>' * 40000;
      final comments = '<!--c-->' * 40000;
      final legit = <String, String>{
        'meta head 40000':
            '<html><head>$metas</head><body>$foster'
                '<h1>X</h1></body></html>',
        'komentar head 40000':
            '<html><head>$comments</head><body>$foster'
                '<h1>X</h1></body></html>',
        'komentar sebelum html 40000':
            '$comments<html><head><title>t</title></head>'
                '<body>$foster<h1>X</h1></body></html>',
        'meta sebelum html 40000':
            '$metas<html><head><title>t</title></head>'
                '<body>$foster<h1>X</h1></body></html>',
        'komentar html sebelum head 40000':
            '<html>$comments<head><title>t</title></head>'
                '<body>$foster<h1>X</h1></body></html>',
        'komentar sesudah head 40000':
            '<html><head><title>t</title></head>$comments'
                '<body>$foster<h1>X</h1></body></html>',
        'meta sesudah head 40000':
            '<html><head><title>t</title></head>$metas'
                '<body>$foster<h1>X</h1></body></html>',
        'isi head campuran 42000':
            '<html><head>${'<meta><link><!--c-->'
                '<title>t</title><script>s</script>'
                '<style>s</style>' * 7000}</head>'
                '<body>$foster<h1>X</h1></body></html>',
        'noscript head 40000':
            '<html><head>${'<noscript>n</noscript>' * 40000}'
                '</head><body>$foster<h1>X</h1></body></html>',
        'whitespace komentar head':
            '<html><head>${' <!--c--> ' * 20000}</head>'
                '<body>$foster<h1>X</h1></body></html>',
      };
      for (final entry in legit.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          'X',
          reason: entry.key,
        );
      }
      // Penjaga arah sebaliknya: konten yang memang
      // pindah/masuk body tetap dihitung penuh.
      final vectors = <String, String>{
        'meta sesudah br di head':
            '<html><head><br>$metas</head><body>$foster'
                '<h1>X</h1>',
        'komentar sesudah br akar': '<br>$comments$foster'
            '<h1>X</h1>',
        'meta sesudah br akar': '<br>$metas$foster<h1>X</h1>',
        'komentar body 40000': '<body>$comments$foster'
            '<h1>X</h1></body>',
        'meta body 40000': '<body>$metas$foster<h1>X</h1></body>',
        'noscript sesudah head':
            '<html><head><title>t</title></head>'
                '${'<noscript>n</noscript>' * 40000}'
                '<body>$foster<h1>X</h1>',
        'template di head 40000':
            '<html><head>${'<template></template>' * 40000}'
                '</head><body>$foster<h1>X</h1>',
      };
      for (final entry in vectors.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          '',
          reason: entry.key,
        );
      }
    });

    test('LOW input hidden di tabel tidak false-reject foster', () {
      // Input type=hidden di mode tabel disisipkan parser
      // ke tabel/tbody/tr tanpa foster parenting, jadi
      // skala besar sah; nilai type didekode entitas dan
      // case-insensitive persis parser.
      final legit = <String, String>{
        'hidden table 40000':
            '<table>${'<input type=hidden>' * 40000}</table><h1>X</h1>',
        'HIDDEN table 40000':
            '<table>${'<input type="HIDDEN">' * 40000}</table><h1>X</h1>',
        'hidden entitas desimal 40000':
            '<table>${'<input type="hid&#100;en">' * 40000}'
                '</table><h1>X</h1>',
        'hidden entitas heksa 40000':
            "<table>${"<input type='hid&#x64;en'>" * 40000}"
                '</table><h1>X</h1>',
        'hidden tak berkuotasi entitas 40000':
            '<table>${'<input type=hid&#100;en>' * 40000}'
                '</table><h1>X</h1>',
        'hidden duplikat pertama menang 40000':
            '<table>${'<input type=hidden type=text>' * 40000}'
                '</table><h1>X</h1>',
        'hidden tbody 40000':
            '<table><tbody>${'<input type=hidden>' * 40000}'
                '</tbody></table><h1>X</h1>',
        'hidden tr 40000':
            '<table><tr>${'<input type=hidden>' * 40000}'
                '</tr></table><h1>X</h1>',
        'hidden colgroup 10000':
            '<table><colgroup>${'<input type=hidden><col>' * 10000}'
                '</colgroup></table><h1>X</h1>',
        // Hidden adalah anak tabel, bukan saudara foster
        // sebelum tabel: tabel berikutnya dengan foster
        // kecil tidak membayar hidden tabel sebelumnya.
        'hidden lalu foster kecil tabel berikut':
            '<table>${'<input type=hidden>' * 40000}</table>'
                '<table>${'<br>' * 100}</table><h1>X</h1>',
      };
      for (final entry in legit.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          'X',
          reason: entry.key,
        );
      }
      // Bukan hidden persis parser tetap di-foster dan
      // di-charge: type lain, spasi di nilai, entitas
      // heksa tanpa titik koma yang menelan huruf, dan
      // duplikat dengan type pertama bukan hidden.
      final vectors = <String, String>{
        'text table 40000':
            '<table>${'<input type=text>' * 40000}</table><h1>X</h1>',
        'tanpa type table 40000':
            '<table>${'<input>' * 40000}</table><h1>X</h1>',
        'hidden spasi table 40000':
            '<table>${'<input type="hidden ">' * 40000}</table><h1>X</h1>',
        'hidden entitas heksa rakus 40000':
            '<table>${'<input type="hid&#x64en">' * 40000}'
                '</table><h1>X</h1>',
        'duplikat text pertama 40000':
            '<table>${'<input type=text type=hidden>' * 40000}'
                '</table><h1>X</h1>',
      };
      for (final entry in vectors.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          '',
          reason: entry.key,
        );
      }
    });

    test('LOW isindex ekspansi di-charge, di form/select tidak', () {
      // Satu isindex mengembang jadi form/hr/label/
      // input/hr: 40k token murah wajib ditolak
      // amplifikasi, di body maupun template/caption.
      final vectors = <String, String>{
        'isindex body 40000': '${'<isindex>' * 40000}<h1>X</h1>',
        'isindex template 40000':
            '<template>${'<isindex>' * 40000}</template><h1>X</h1>',
        'isindex caption 40000':
            '<table><caption>${'<isindex>' * 40000}'
                '</caption></table><h1>X</h1>',
        'isindex sesudah tutup form 40000':
            '<form></form>${'<isindex>' * 40000}<h1>X</h1>',
      };
      for (final entry in vectors.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          '',
          reason: entry.key,
        );
      }
      // Isindex di dalam form/select/form-tabel
      // diabaikan parser tanpa ekspansi: skala sama
      // tidak false-reject. Isindex sah seribu lolos.
      final legit = <String, String>{
        'isindex 1000': '${'<isindex>' * 1000}<h1>X</h1>',
        'isindex form 40000':
            '<form>${'<isindex>' * 40000}</form><h1>X</h1>',
        'isindex select 40000':
            '<select>${'<isindex>' * 40000}</select><h1>X</h1>',
        'isindex form tabel 40000':
            '<table><form>${'<isindex>' * 40000}</table><h1>X</h1>',
      };
      for (final entry in legit.entries) {
        expect(
          hutatsuExtBParseDetail(entry.value, base).title,
          'X',
          reason: entry.key,
        );
      }
    });

    test('LOW select script + script double-escape tidak false-reject',
        () {
      // Script di select ditutup parser; entri pra-pindai
      // tidak boleh menumpuk sampai ditolak kedalaman.
      expect(
        hutatsuExtBParseDetail(
          '<select>${'<script>x</script>' * 5000}</select><h1>X</h1>',
          base,
        ).title,
        'X',
      );
      // Double-escape: `</script>` pertama hanya keluar
      // double-escape, div sesudahnya masih teks script.
      expect(
        hutatsuExtBParseDetail(
          '<script><!--<script></script>${'<div>' * 5000}'
          '</script><h1>X</h1>',
          base,
        ).title,
        'X',
      );
      // Sesudah `-->` keluar escape dan `</script>`
      // menutup, div berikutnya elemen nyata: ditolak.
      expect(
        hutatsuExtBParseDetail(
          '<script><!--<script></script>--></script>'
          '${'<div>' * 5000}<h1>X</h1>',
          base,
        ).title,
        '',
      );
      // `<!-->` langsung keluar escape: `<script>` di
      // dalamnya teks biasa, `</script>` menutup outer.
      expect(
        hutatsuExtBParseDetail(
          '<script><!--><script></script>${'<div>' * 5000}<h1>X</h1>',
          base,
        ).title,
        '',
      );
      // Single-escape: `</script>` tetap menutup.
      expect(
        hutatsuExtBParseDetail(
          '<script><!--</script><h1>X</h1>',
          base,
        ).title,
        'X',
      );
    });

    test('LOW listing title kosong fallback teks, h1 kedua dipakai', () {
      final items = hutatsuExtBParseListing(
        '<a href="/film/" title="">Judul Teks</a>',
        base,
      );
      expect(items.single.title, 'Judul Teks');
      expect(
        hutatsuExtBParseDetail('<h1>  </h1><h1>Kedua</h1>', base).title,
        'Kedua',
      );
    });

    test('LOW pageNonton komentar bukan metode, onclick metode', () {
      const drakorBase = 'https://drakor.example.com/nonton/drama/';
      expect(
        hutatsuExtBParseDetail(
          "<!-- pageNonton('lite') --><h1>X</h1>",
          drakorBase,
        ).serverMethods,
        isEmpty,
      );
      expect(
        hutatsuExtBParseDetail(
          "<p>pageNonton('lite')</p><h1>X</h1>",
          drakorBase,
        ).serverMethods,
        isEmpty,
      );
      expect(
        hutatsuExtBParseDetail(
          '<button onclick="pageNonton(\'max\')">x</button><h1>X</h1>',
          drakorBase,
        ).serverMethods,
        ['max'],
      );
    });

    test('LOW data-embed invalid fallback data-src', () {
      final episode = hutatsuExtBParseEpisode(
        '<div data-embed="bukan-url!!" '
        'data-src="https://putarin.example.xyz/e/abc"></div>',
        base,
      );
      expect(
        episode.sources.single.url,
        'https://putarin.example.xyz/e/abc',
      );
    });

    test('LOW tab p01 ditolak manual, id p01 dinormalisasi parser', () {
      const ajax = 'https://film.example.com/wp-admin/admin-ajax.php';
      expect(
        () => HutatsuExtBMuviProRequest(
          postId: '1',
          tab: 'p01',
          ajaxUrl: ajax,
        ),
        throwsArgumentError,
      );
      final marker = hutatsuExtBParseMuviPro(
        '<div id="muvipro_player_content_id" data-id="7">'
        '<div id="p01"></div></div>',
        base,
      );
      expect(marker?.tabs, ['p1']);
    });

    test('LOW ajaxUrl manual wajib path admin-ajax tanpa query', () {
      for (final bad in [
        'https://film.example.com/wp-admin/admin-ajax.php?x=1',
        'https://film.example.com/wp-admin/admin-ajax.php#x',
        'https://jahat.example.com/lain.php',
        'https://film.example.com/wp-admin/admin-ajax.php/extra',
      ]) {
        expect(
          () => HutatsuExtBMuviProRequest(
            postId: '1',
            tab: 'p1',
            ajaxUrl: bad,
          ),
          throwsArgumentError,
          reason: bad,
        );
        expect(
          () => HutatsuExtBMuviProMarker(
            postId: '1',
            tabs: const ['p1'],
            ajaxUrl: bad,
          ),
          throwsArgumentError,
          reason: bad,
        );
      }
    });
  });
}
