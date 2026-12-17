import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext.dart';

// Fondasi ekstensi resmi klaster C. Semua fixture buatan sendiri,
// nol network, nol konten situs nyata.
void main() {
  group('katalog klaster C', () {
    test('8 entri, sehat, tanpa blacklist', () {
      expect(hutatsuExtClusterCCatalog, hasLength(8));
      expect(hutatsuExtCatalogProblems(hutatsuExtClusterCCatalog), isEmpty);
      final hosts = hutatsuExtClusterCCatalog
          .expand((e) => e.baseUrls)
          .map((u) => u.host)
          .toSet();
      expect(
        hosts,
        <String>{
          'lk21layarkacafilm.net',
          'klikxxi.app',
          'bioskopkeren.top',
          'kitanonton2.living',
          'idlix.casa',
          'klikxxi.cc',
          'indoxxidlix.tech',
          'drakorid.to',
        },
      );
      expect(hosts, isNot(contains('animeindo.cloud')));
      expect(hosts, isNot(contains('myanimeku.com')));
    });

    test('semua nsfw=false eksplisit, bahasa id, https', () {
      for (final entry in hutatsuExtClusterCCatalog) {
        expect(entry.nsfw, isFalse, reason: entry.id);
        expect(entry.language, 'id', reason: entry.id);
        expect(entry.primaryBaseUrl.scheme, 'https', reason: entry.id);
      }
    });

    test('mekanisme + status validasi sesuai inspeksi', () {
      HutatsuExtCatalogEntry byId(String id) =>
          hutatsuExtClusterCCatalog.singleWhere((e) => e.id == id);

      for (final id in <String>[
        'lk21layarkacafilm',
        'klikxxi-app',
        'klikxxi-cc',
        'indoxxidlix',
      ]) {
        expect(byId(id).mechanism, HutatsuExtMechanism.muviProAjax);
        expect(
          byId(id).validationStatus,
          HutatsuExtValidationStatus.chainProvenSourceUnproven,
        );
      }
      for (final id in <String>['bioskopkeren', 'kitanonton2', 'idlix']) {
        expect(byId(id).mechanism, HutatsuExtMechanism.embed);
        expect(
          byId(id).validationStatus,
          HutatsuExtValidationStatus.embedUrlProven,
        );
      }
      final drakor = byId('drakorid');
      expect(drakor.category, HutatsuExtCategory.drakor);
      expect(drakor.mechanism, HutatsuExtMechanism.directHls);
      expect(
        drakor.validationStatus,
        HutatsuExtValidationStatus.directHlsProven,
      );
      expect(
        hutatsuExtClusterCCatalog
            .where((e) => e.category == HutatsuExtCategory.film),
        hasLength(7),
      );
    });

    test('mirror group: lk21=indoxxidlix, klikxxi app/cc tidak disatukan',
        () {
      HutatsuExtCatalogEntry byId(String id) =>
          hutatsuExtClusterCCatalog.singleWhere((e) => e.id == id);
      expect(
        byId('lk21layarkacafilm').mirrorGroup,
        byId('indoxxidlix').mirrorGroup,
      );
      expect(byId('lk21layarkacafilm').mirrorGroup, isNotNull);
      expect(byId('klikxxi-app').mirrorGroup, isNull);
      expect(
        byId('klikxxi-cc').mirrorGroup,
        isNot(byId('lk21layarkacafilm').mirrorGroup),
      );
    });

    test('subtitle: kitanonton softsub-ui, sisanya hardsub, belum terbukti',
        () {
      for (final entry in hutatsuExtClusterCCatalog) {
        expect(entry.subtitleModeConfirmed, isFalse, reason: entry.id);
        expect(
          entry.subtitleMode,
          entry.id == 'kitanonton2'
              ? HutatsuExtSubtitleMode.softsubUi
              : HutatsuExtSubtitleMode.hardsub,
          reason: entry.id,
        );
      }
    });

    test('blacklist termasuk subdomain, tidak peka huruf', () {
      expect(isHutatsuExtBlacklistedHost('animeindo.cloud'), isTrue);
      expect(isHutatsuExtBlacklistedHost('www.myanimeku.com'), isTrue);
      expect(isHutatsuExtBlacklistedHost('ANIMEINDO.CLOUD.'), isTrue);
      expect(isHutatsuExtBlacklistedHost('drakorid.to'), isFalse);
      expect(isHutatsuExtBlacklistedHost('bukanmyanimeku.com'), isFalse);
      expect(isHutatsuExtBlacklistedHost(''), isFalse);
    });

    test('katalog rusak terdeteksi masalahnya', () {
      final rusak = HutatsuExtCatalogEntry(
        id: 'rusak',
        name: '',
        baseUrls: <Uri>[Uri.parse('http://animeindo.cloud/')],
        mirrorGroup: null,
        language: '',
        category: HutatsuExtCategory.film,
        mechanism: HutatsuExtMechanism.embed,
        subtitleMode: HutatsuExtSubtitleMode.hardsub,
        subtitleModeConfirmed: false,
        difficulty: HutatsuExtDifficulty.easy,
        validationStatus: HutatsuExtValidationStatus.embedUrlProven,
        nsfw: false,
        note: '',
      );
      final problems = hutatsuExtCatalogProblems(
        <HutatsuExtCatalogEntry>[rusak, rusak],
      );
      expect(problems.join('\n'), contains('duplikat'));
      expect(problems.join('\n'), contains('blacklist'));
      expect(problems.join('\n'), contains('bukan https'));
    });
  });

  group('index parser fail-closed', () {
    Map<String, Object?> entryJson() => <String, Object?>{
          'id': 'drakorid',
          'name': 'Drakor.id',
          'version': '1.2.3',
          'lang': 'id',
          'nsfw': false,
          'artifactUrl': 'https://repo.example/ext/drakorid-1.2.3.zip',
          'sha256': 'a' * 64,
        };

    String indexJson(List<Map<String, Object?>> entries) =>
        jsonEncode(<String, Object?>{
          'schemaVersion': 1,
          'generatedAt': '2026-12-18T00:00:00Z',
          'entries': entries,
        });

    HutatsuExtIndexReject rejectOf(String json) {
      try {
        parseHutatsuExtIndex(json);
      } on HutatsuExtIndexException catch (e) {
        return e.reason;
      }
      fail('index seharusnya ditolak');
    }

    test('index sah terparse', () {
      final index = parseHutatsuExtIndex(indexJson(<Map<String, Object?>>[
        entryJson(),
        entryJson()
          ..['id'] = 'idlix'
          ..['version'] = '0.1.0-beta.1+build.5',
      ]));
      expect(index.schemaVersion, 1);
      expect(index.generatedAt.isUtc, isTrue);
      expect(index.entries, hasLength(2));
      expect(index.entryById('idlix')!.version, '0.1.0-beta.1+build.5');
      expect(index.entryById('tidak-ada'), isNull);
    });

    test('json rusak / bukan objek ditolak', () {
      expect(rejectOf('{bukan json'), HutatsuExtIndexReject.malformedJson);
      expect(rejectOf('[1,2]'), HutatsuExtIndexReject.notAnObject);
    });

    test('unknown field ditolak di index dan entri (fail-closed)', () {
      final root = jsonDecode(indexJson(<Map<String, Object?>>[entryJson()]))
          as Map<String, Object?>;
      root['surprise'] = true;
      expect(
        rejectOf(jsonEncode(root)),
        HutatsuExtIndexReject.unknownField,
      );
      expect(
        rejectOf(indexJson(<Map<String, Object?>>[
          entryJson()..['signingKey'] = 'abc',
        ])),
        HutatsuExtIndexReject.unknownField,
      );
    });

    test('field wajib hilang ditolak', () {
      expect(
        rejectOf(indexJson(<Map<String, Object?>>[
          entryJson()..remove('sha256'),
        ])),
        HutatsuExtIndexReject.missingField,
      );
      expect(
        rejectOf(jsonEncode(<String, Object?>{
          'schemaVersion': 1,
          'entries': <Object?>[],
        })),
        HutatsuExtIndexReject.missingField,
      );
    });

    test('schemaVersion asing / tipe salah ditolak', () {
      expect(
        rejectOf(jsonEncode(<String, Object?>{
          'schemaVersion': 2,
          'generatedAt': '2026-12-18T00:00:00Z',
          'entries': <Object?>[],
        })),
        HutatsuExtIndexReject.unsupportedSchemaVersion,
      );
      expect(
        rejectOf(jsonEncode(<String, Object?>{
          'schemaVersion': '1',
          'generatedAt': '2026-12-18T00:00:00Z',
          'entries': <Object?>[],
        })),
        HutatsuExtIndexReject.wrongType,
      );
    });

    test('generatedAt tanpa zona waktu / rusak ditolak', () {
      for (final bad in <String>['2026-12-18T00:00:00', 'kemarin', '']) {
        expect(
          rejectOf(jsonEncode(<String, Object?>{
            'schemaVersion': 1,
            'generatedAt': bad,
            'entries': <Object?>[],
          })),
          HutatsuExtIndexReject.badGeneratedAt,
          reason: bad,
        );
      }
    });

    test('id duplikat dan id rusak ditolak', () {
      expect(
        rejectOf(indexJson(<Map<String, Object?>>[entryJson(), entryJson()])),
        HutatsuExtIndexReject.duplicateId,
      );
      expect(
        rejectOf(indexJson(<Map<String, Object?>>[
          entryJson()..['id'] = 'Drakor ID!',
        ])),
        HutatsuExtIndexReject.badId,
      );
    });

    test('semver rusak ditolak', () {
      for (final bad in <String>['1.2', 'v1.2.3', '01.2.3', '1.2.3-', '']) {
        expect(
          rejectOf(indexJson(<Map<String, Object?>>[
            entryJson()..['version'] = bad,
          ])),
          HutatsuExtIndexReject.badVersion,
          reason: bad,
        );
      }
    });

    test('artifact non-https / user-info / blacklist ditolak', () {
      expect(
        rejectOf(indexJson(<Map<String, Object?>>[
          entryJson()..['artifactUrl'] = 'http://repo.example/x.zip',
        ])),
        HutatsuExtIndexReject.nonHttpsArtifact,
      );
      expect(
        rejectOf(indexJson(<Map<String, Object?>>[
          entryJson()..['artifactUrl'] = 'https://user@repo.example/x.zip',
        ])),
        HutatsuExtIndexReject.nonHttpsArtifact,
      );
      expect(
        rejectOf(indexJson(<Map<String, Object?>>[
          entryJson()..['artifactUrl'] = 'https://cdn.myanimeku.com/x.zip',
        ])),
        HutatsuExtIndexReject.blacklistedDomain,
      );
    });

    test('sha256 hilang format / huruf besar / pendek ditolak', () {
      for (final bad in <String>['', 'abc', 'A' * 64, 'g' * 64]) {
        expect(
          rejectOf(indexJson(<Map<String, Object?>>[
            entryJson()..['sha256'] = bad,
          ])),
          HutatsuExtIndexReject.badSha256,
          reason: bad,
        );
      }
    });

    test('nsfw bukan bool dan lang rusak ditolak', () {
      expect(
        rejectOf(indexJson(<Map<String, Object?>>[
          entryJson()..['nsfw'] = 'false',
        ])),
        HutatsuExtIndexReject.wrongType,
      );
      expect(
        rejectOf(indexJson(<Map<String, Object?>>[
          entryJson()..['lang'] = 'Indonesia!',
        ])),
        HutatsuExtIndexReject.badLang,
      );
    });
  });

  group('verifikasi hash artefak', () {
    test('known-answer sha256 abc dan kosong', () {
      expect(
        hutatsuExtSha256Hex(utf8.encode('abc')),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        hutatsuExtSha256Hex(const <int>[]),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
    });

    test('match / mismatch / malformed', () {
      final bytes = utf8.encode('artefak contoh');
      final hash = hutatsuExtSha256Hex(bytes);
      expect(
        verifyHutatsuExtArtifactHash(bytes, hash),
        HutatsuExtHashVerdict.match,
      );
      expect(
        verifyHutatsuExtArtifactHash(utf8.encode('artefak lain'), hash),
        HutatsuExtHashVerdict.mismatch,
      );
      expect(
        verifyHutatsuExtArtifactHash(bytes, 'bukan-hash'),
        HutatsuExtHashVerdict.malformedExpected,
      );
      expect(
        verifyHutatsuExtArtifactHash(bytes, hash.toUpperCase()),
        HutatsuExtHashVerdict.malformedExpected,
      );
    });
  });

  group('gate pasang/aktifkan fail-closed', () {
    HutatsuExtGateContext context({
      bool identityLoaded = true,
      bool isKids = false,
      bool incognito = false,
      bool adultToggleEnabled = false,
    }) {
      return HutatsuExtGateContext(
        identityLoaded: identityLoaded,
        isKids: isKids,
        incognito: incognito,
        adultToggleEnabled: adultToggleEnabled,
      );
    }

    HutatsuExtGateDecision decide({
      HutatsuExtGateContext? ctx,
      bool nsfw = false,
      String url = 'https://repo.example/ext/contoh.zip',
      HutatsuExtHashVerdict? hash = HutatsuExtHashVerdict.match,
    }) {
      return evaluateHutatsuExtGate(
        HutatsuExtGateRequest(
          context: ctx ?? context(),
          nsfw: nsfw,
          artifactUrl: Uri.parse(url),
          hashVerdict: hash,
        ),
      );
    }

    test('profil dewasa + hash cocok = boleh', () {
      final decision = decide();
      expect(decision.allowed, isTrue);
      expect(decision.reason, HutatsuExtGateReason.allowed);
    });

    test('identitas belum termuat ditolak', () {
      expect(
        decide(ctx: context(identityLoaded: false)).reason,
        HutatsuExtGateReason.identityNotLoaded,
      );
    });

    test('Kids ditolak walau toggle 18+ menyala dan hash cocok', () {
      final decision = decide(
        ctx: context(isKids: true, adultToggleEnabled: true),
        nsfw: true,
      );
      expect(decision.allowed, isFalse);
      expect(decision.reason, HutatsuExtGateReason.kidsProfile);
    });

    test('incognito ditolak', () {
      expect(
        decide(ctx: context(incognito: true)).reason,
        HutatsuExtGateReason.incognito,
      );
    });

    test('domain blacklist ditolak', () {
      expect(
        decide(url: 'https://animeindo.cloud/ext.zip').reason,
        HutatsuExtGateReason.blacklistedDomain,
      );
    });

    test('nsfw ditolak tanpa toggle, boleh dengan toggle dewasa', () {
      expect(
        decide(nsfw: true).reason,
        HutatsuExtGateReason.nsfwNotEnabled,
      );
      expect(
        decide(ctx: context(adultToggleEnabled: true), nsfw: true).allowed,
        isTrue,
      );
    });

    test('hash belum diverifikasi / rusak / tidak cocok ditolak', () {
      expect(decide(hash: null).reason, HutatsuExtGateReason.hashMissing);
      expect(
        decide(hash: HutatsuExtHashVerdict.malformedExpected).reason,
        HutatsuExtGateReason.hashMalformed,
      );
      expect(
        decide(hash: HutatsuExtHashVerdict.mismatch).reason,
        HutatsuExtGateReason.hashMismatch,
      );
    });

    test('dari entri index langsung', () {
      final entry = HutatsuExtIndexEntry(
        id: 'contoh',
        name: 'Contoh',
        version: '1.0.0',
        lang: 'id',
        nsfw: false,
        artifactUrl: Uri.parse('https://repo.example/contoh.zip'),
        sha256: 'b' * 64,
      );
      final decision = evaluateHutatsuExtGate(
        HutatsuExtGateRequest.fromIndexEntry(
          entry,
          context: context(),
          hashVerdict: HutatsuExtHashVerdict.match,
        ),
      );
      expect(decision.allowed, isTrue);
      expect(decision.message, isNotEmpty);
    });

    test('review: gate menolak non-https walau request dibangun langsung',
        () {
      final decision = evaluateHutatsuExtGate(
        HutatsuExtGateRequest(
          context: context(),
          nsfw: false,
          artifactUrl: Uri.parse('http://repo.example/contoh.zip'),
          hashVerdict: HutatsuExtHashVerdict.match,
        ),
      );
      expect(decision.reason, HutatsuExtGateReason.nonHttpsArtifact);
      expect(decision.allowed, isFalse);
    });

    test('review: index raksasa dan generatedAt masa depan ditolak', () {
      expect(
        () => parseHutatsuExtIndex('x' * (hutatsuExtIndexMaxBytes + 1)),
        throwsA(isA<HutatsuExtIndexException>().having(
          (e) => e.reason,
          'reason',
          HutatsuExtIndexReject.tooLarge,
        )),
      );
      const future =
          '{"schemaVersion":1,"generatedAt":"2999-01-01T00:00:00Z",'
          '"entries":[]}';
      expect(
        () => parseHutatsuExtIndex(future,
            now: DateTime.utc(2026, 12, 18)),
        throwsA(isA<HutatsuExtIndexException>().having(
          (e) => e.reason,
          'reason',
          HutatsuExtIndexReject.badGeneratedAt,
        )),
      );
    });
  });
}
