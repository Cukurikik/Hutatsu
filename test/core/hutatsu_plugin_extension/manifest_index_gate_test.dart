import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext_artifact.dart';
import 'package:hutatsu/core/hutatsu_plugin_extension/hutatsu_plugin_extension.dart';

import 'fixture.dart';

void main() {
  group('manifest sah', () {
    test('parse manifest lengkap .example', () {
      final m = manifest();
      expect(m.kind, HutatsuExtPluginKind.extension);
      expect(m.site.baseHosts, <String>{'film.example'});
      expect(m.site.isSiteHost('film.example'), isTrue);
      expect(m.site.isSiteHost('sub.film.example'), isFalse);
      expect(m.site.isAllowedSourceHost('embed.example'), isTrue);
      expect(m.site.isAllowedSourceHost('lain.example'), isFalse);
      expect(hutatsuExtPluginManifestProblems(m), isEmpty);
      expect(m.capabilities, hasLength(6));
    });

    test('author tidak tertangkap deteksi kredensial', () {
      expect(hutatsuExtPluginFieldIsCredential('author'), isFalse);
      expect(hutatsuExtPluginFieldIsCredential('api_key'), isTrue);
      expect(hutatsuExtPluginFieldIsCredential('apiKey'), isTrue);
      expect(hutatsuExtPluginFieldIsCredential('access-token'), isTrue);
      expect(hutatsuExtPluginFieldIsCredential('clientSecret'), isTrue);
      expect(hutatsuExtPluginFieldIsCredential('token'), isTrue);
    });
  });

  group('manifest ditolak fail-closed', () {
    HutatsuExtPluginManifestReject rejectOf(Map<String, Object?> json) {
      try {
        parseHutatsuExtPluginManifest(jsonEncode(json));
      } on HutatsuExtPluginManifestException catch (e) {
        return e.reason;
      }
      fail('manifest seharusnya ditolak');
    }

    test('JSON rusak / bukan objek / terlalu besar tidak crash', () {
      expect(tryParseHutatsuExtPluginManifest('{'), isNull);
      expect(tryParseHutatsuExtPluginManifest('[]'), isNull);
      expect(tryParseHutatsuExtPluginManifest('null'), isNull);
      expect(tryParseHutatsuExtPluginManifest('x' * 70000), isNull);
      expect(
        () => parseHutatsuExtPluginManifest('{'),
        throwsA(isA<HutatsuExtPluginManifestException>()),
      );
    });

    test('kunci JSON duplikat ditolak, termasuk bentuk unicode', () {
      final dup = manifestText().replaceFirst(
          '"id":"contoh-film"', '"id":"contoh-film","id":"lain"');
      expect(
        () => parseHutatsuExtPluginManifest(dup),
        throwsA(predicate((Object e) =>
            e is HutatsuExtPluginManifestException &&
            e.reason == HutatsuExtPluginManifestReject.duplicateKey)),
      );
      final dupUnicode = manifestText().replaceFirst(
          '"id":"contoh-film"', '"id":"contoh-film","\\u0069d":"lain"');
      expect(tryParseHutatsuExtPluginManifest(dupUnicode), isNull);
    });

    test('field tak dikenal, hilang, kredensial ditolak', () {
      final unknown = manifestJson()..['extra'] = 1;
      expect(rejectOf(unknown),
          HutatsuExtPluginManifestReject.unknownField);
      final missing = manifestJson()..remove('nsfw');
      expect(rejectOf(missing),
          HutatsuExtPluginManifestReject.missingField);
      final credential = manifestJson()..['apiKey'] = 'x';
      expect(rejectOf(credential),
          HutatsuExtPluginManifestReject.credentialField);
      final siteCredential = manifestJson();
      (siteCredential['site']! as Map<String, Object?>)['password'] = 'x';
      expect(rejectOf(siteCredential),
          HutatsuExtPluginManifestReject.credentialField);
    });

    test('schemaVersion/kind/capability tertutup', () {
      final schema = manifestJson()..['schemaVersion'] = 2;
      expect(rejectOf(schema),
          HutatsuExtPluginManifestReject.unsupportedSchemaVersion);
      final kind = manifestJson()..['kind'] = 'player';
      expect(rejectOf(kind),
          HutatsuExtPluginManifestReject.unsupportedKind);
      final cap = manifestJson(capabilities: const <String>['download']);
      expect(rejectOf(cap), HutatsuExtPluginManifestReject.badCapability);
      final capDup =
          manifestJson(capabilities: const <String>['catalog', 'catalog']);
      expect(rejectOf(capDup),
          HutatsuExtPluginManifestReject.badCapability);
      final capEmpty = manifestJson(capabilities: const <String>[]);
      expect(rejectOf(capEmpty),
          HutatsuExtPluginManifestReject.badCapability);
    });

    test('id/name/author: bidi, invisible, surrogate, klaim resmi', () {
      final bidi = manifestJson()..['name'] = 'Contoh\u202eFilm';
      expect(rejectOf(bidi), HutatsuExtPluginManifestReject.badName);
      final invisible = manifestJson()..['author'] = 'Pembuat\u200bContoh';
      expect(rejectOf(invisible),
          HutatsuExtPluginManifestReject.badAuthor);
      final surrogate = manifestJson()..['name'] = 'Contoh\ud800';
      expect(rejectOf(surrogate), HutatsuExtPluginManifestReject.badName);
      final official = manifestJson()..['name'] = 'Hutatsu Official Film';
      expect(rejectOf(official),
          HutatsuExtPluginManifestReject.officialClaim);
      final officialId = manifestJson(id: 'hutatsu-film');
      expect(rejectOf(officialId),
          HutatsuExtPluginManifestReject.officialClaim);
      final badId = manifestJson()..['id'] = 'Contoh Film';
      expect(rejectOf(badId), HutatsuExtPluginManifestReject.badId);
    });

    test('version/minAppVersion semver ketat', () {
      final version = manifestJson()..['version'] = '1.2';
      expect(rejectOf(version), HutatsuExtPluginManifestReject.badVersion);
      final minApp = manifestJson()..['minAppVersion'] = 'v2.0.0';
      expect(rejectOf(minApp), HutatsuExtPluginManifestReject.badVersion);
      expect(hutatsuExtPluginCompareSemver('2.0.0', '2.0.0-beta.1'),
          greaterThan(0));
      expect(hutatsuExtPluginCompareSemver('2.0.0+build', '2.0.0'), 0);
      expect(hutatsuExtPluginCompareSemver('bukan', '2.0.0'), isNull);
    });

    test('site: bahasa/kategori/mechanism terbatas, baseUrls cap', () {
      final lang = manifestJson();
      (lang['site']! as Map<String, Object?>)['language'] = 'indonesia!';
      expect(rejectOf(lang), HutatsuExtPluginManifestReject.badSite);
      final category = manifestJson();
      (category['site']! as Map<String, Object?>)['category'] = 'berita';
      expect(rejectOf(category), HutatsuExtPluginManifestReject.badSite);
      final mechanism = manifestJson();
      (mechanism['site']! as Map<String, Object?>)['mechanism'] = 'torrent';
      expect(rejectOf(mechanism), HutatsuExtPluginManifestReject.badSite);
      final manyBases = manifestJson();
      (manyBases['site']! as Map<String, Object?>)['baseUrls'] =
          List<String>.generate(5, (i) => 'https://s$i.example/');
      expect(rejectOf(manyBases), HutatsuExtPluginManifestReject.badSite);
    });

    test('URL non-kanonik/privat/blacklist/kredensial ditolak', () {
      final http = manifestJson(host: 'film.example');
      (http['site']! as Map<String, Object?>)['baseUrls'] =
          <String>['http://film.example/'];
      expect(rejectOf(http), HutatsuExtPluginManifestReject.badUrl);

      final userInfo = manifestJson()
        ..['artifactUrl'] = 'https://user:pass@plugins.example/a.zip';
      expect(rejectOf(userInfo), HutatsuExtPluginManifestReject.badUrl);

      final fragment = manifestJson()
        ..['entryUrl'] = 'https://plugins.example/e.json#frag';
      expect(rejectOf(fragment), HutatsuExtPluginManifestReject.badUrl);

      final credentialQuery = manifestJson()
        ..['artifactUrl'] =
            'https://plugins.example/a.zip?api_key=rahasia';
      expect(
          rejectOf(credentialQuery), HutatsuExtPluginManifestReject.badUrl);

      final privateHost = manifestJson(host: '192.168.1.10');
      expect(rejectOf(privateHost),
          HutatsuExtPluginManifestReject.privateHost);

      final localhost = manifestJson(host: 'localhost');
      expect(rejectOf(localhost),
          HutatsuExtPluginManifestReject.privateHost);

      final blacklist = manifestJson(host: 'animeindo.cloud');
      expect(rejectOf(blacklist),
          HutatsuExtPluginManifestReject.blacklistedHost);

      final blacklistSub = manifestJson(host: 'cdn.myanimeku.com');
      expect(rejectOf(blacklistSub),
          HutatsuExtPluginManifestReject.blacklistedHost);

      final disguisedIp = manifestJson(host: '0x7f.0.0.1');
      expect(tryParseHutatsuExtPluginManifest(
              jsonEncode(disguisedIp)),
          isNull);

      final uppercase = manifestJson()
        ..['entryUrl'] = 'HTTPS://PLUGINS.EXAMPLE/e.json';
      expect(rejectOf(uppercase), HutatsuExtPluginManifestReject.badUrl);
    });

    test('sha256 wajib 64 hex huruf kecil, nsfw bool eksplisit', () {
      final sha = manifestJson()..['sha256'] = 'ABC';
      expect(rejectOf(sha), HutatsuExtPluginManifestReject.badSha256);
      final nsfw = manifestJson()..['nsfw'] = 'false';
      expect(rejectOf(nsfw), HutatsuExtPluginManifestReject.wrongType);
    });
  });

  group('index plugin ekstensi', () {
    String indexText({
      List<Map<String, Object?>>? entries,
      String generatedAt = '2026-12-18T10:00:00+09:00',
    }) =>
        jsonEncode(<String, Object?>{
          'schemaVersion': 1,
          'generatedAt': generatedAt,
          'entries': entries ?? <Map<String, Object?>>[manifestJson()],
        });

    final now = DateTime.parse('2026-12-18T10:05:00+09:00');

    test('index sah berisi manifest utuh', () {
      final index = parseHutatsuExtPluginIndex(indexText(), now: now);
      expect(index.entries, hasLength(1));
      expect(index.entryById('contoh-film')!.site.siteId, 'contoh-film');
      expect(index.entryById('tidak-ada'), isNull);
    });

    test('generatedAt tanpa zona / masa depan / basi ditolak', () {
      HutatsuExtPluginIndexReject reasonOf(String text) {
        try {
          parseHutatsuExtPluginIndex(text, now: now);
        } on HutatsuExtPluginIndexException catch (e) {
          return e.reason;
        }
        fail('index seharusnya ditolak');
      }

      expect(reasonOf(indexText(generatedAt: '2026-12-18T10:00:00')),
          HutatsuExtPluginIndexReject.badGeneratedAt);
      expect(reasonOf(indexText(generatedAt: '2026-12-19T10:00:00+09:00')),
          HutatsuExtPluginIndexReject.generatedAtFuture);
      expect(reasonOf(indexText(generatedAt: '2026-01-01T10:00:00+09:00')),
          HutatsuExtPluginIndexReject.generatedAtStale);
    });

    test('duplikat id/site, entri rusak, field tak dikenal ditolak', () {
      HutatsuExtPluginIndexReject reasonOf(String text) {
        try {
          parseHutatsuExtPluginIndex(text, now: now);
        } on HutatsuExtPluginIndexException catch (e) {
          return e.reason;
        }
        fail('index seharusnya ditolak');
      }

      expect(
        reasonOf(indexText(entries: <Map<String, Object?>>[
          manifestJson(),
          manifestJson(siteId: 'situs-lain'),
        ])),
        HutatsuExtPluginIndexReject.duplicateId,
      );
      expect(
        reasonOf(indexText(entries: <Map<String, Object?>>[
          manifestJson(),
          manifestJson(id: 'plugin-lain'),
        ])),
        HutatsuExtPluginIndexReject.duplicateSite,
      );
      final broken = manifestJson(host: 'animeindo.cloud');
      expect(reasonOf(indexText(entries: <Map<String, Object?>>[broken])),
          HutatsuExtPluginIndexReject.badManifest);
      final unknown = jsonDecode(indexText()) as Map<String, Object?>;
      unknown['extra'] = true;
      expect(reasonOf(jsonEncode(unknown)),
          HutatsuExtPluginIndexReject.unknownField);
    });

    test('batas 512 entri dan kunci duplikat ditolak', () {
      final many = List<Map<String, Object?>>.generate(
        513,
        (i) => manifestJson(id: 'plugin-$i', siteId: 'situs-$i'),
      );
      expect(
        () => parseHutatsuExtPluginIndex(indexText(entries: many),
            now: now),
        throwsA(predicate((Object e) =>
            e is HutatsuExtPluginIndexException &&
            e.reason == HutatsuExtPluginIndexReject.tooLarge)),
      );
      final dup = indexText().replaceFirst(
          '"schemaVersion":1', '"schemaVersion":1,"schemaVersion":1');
      expect(
        () => parseHutatsuExtPluginIndex(dup, now: now),
        throwsA(predicate((Object e) =>
            e is HutatsuExtPluginIndexException &&
            e.reason == HutatsuExtPluginIndexReject.duplicateKey)),
      );
    });
  });

  group('artefak', () {
    test('hash cocok/tidak cocok/rusak dan cap ukuran sebelum hashing', () {
      final bytes = utf8.encode('artefak-contoh');
      final digest = hutatsuExtSha256Hex(bytes);
      final json = manifestJson()..['sha256'] = digest;
      final m = parseHutatsuExtPluginManifest(jsonEncode(json));
      expect(verifyHutatsuExtPluginArtifact(bytes, m),
          HutatsuExtPluginHashVerdict.match);
      expect(verifyHutatsuExtPluginArtifact(utf8.encode('lain'), m),
          HutatsuExtPluginHashVerdict.mismatch);
      final huge = List<int>.filled(
          hutatsuExtPluginArtifactMaxBytes + 1, 0);
      expect(verifyHutatsuExtPluginArtifact(huge, m),
          HutatsuExtPluginHashVerdict.tooLarge);
    });
  });

  group('gate berurutan', () {
    HutatsuExtPluginGateDecision evaluate({
      HutatsuExtPluginGateMode mode = HutatsuExtPluginGateMode.activate,
      HutatsuExtPluginManifest? m,
      HutatsuExtPluginGateContext? ctx,
      HutatsuExtPluginSource source = HutatsuExtPluginSource.officialIndex,
      HutatsuExtPluginConsent? consentValue,
      HutatsuExtPluginHashVerdict? hash =
          HutatsuExtPluginHashVerdict.match,
      bool withConsent = true,
    }) {
      final manifestValue = m ?? manifest();
      return evaluateHutatsuExtPluginGate(HutatsuExtPluginGateRequest(
        mode: mode,
        manifest: manifestValue,
        context: ctx ?? context(),
        source: source,
        consent: consentValue ??
            (withConsent ? consent(manifestValue) : null),
        hashVerdict: hash,
      ));
    }

    test('urutan: identitas -> Kids -> incognito', () {
      expect(
        evaluate(
                ctx: context(
                    identityLoaded: false, isKids: true, incognito: true))
            .reason,
        HutatsuExtPluginGateReason.identityNotLoaded,
      );
      expect(
        evaluate(ctx: context(isKids: true, incognito: true)).reason,
        HutatsuExtPluginGateReason.kidsProfile,
      );
      expect(evaluate(ctx: context(incognito: true)).reason,
          HutatsuExtPluginGateReason.incognito);
    });

    test('versi aplikasi di bawah minAppVersion ditolak', () {
      expect(evaluate(ctx: context(appVersion: '1.9.9')).reason,
          HutatsuExtPluginGateReason.appVersionTooOld);
      expect(evaluate(ctx: context(appVersion: 'bukan-semver')).reason,
          HutatsuExtPluginGateReason.appVersionTooOld);
    });

    test('manifest disusun di kode tetap divalidasi ulang gate', () {
      final bad = HutatsuExtPluginManifest(
        schemaVersion: 1,
        kind: HutatsuExtPluginKind.extension,
        id: 'contoh-film',
        name: 'Contoh',
        author: 'Pembuat',
        version: '1.0.0',
        minAppVersion: '2.0.0',
        site: HutatsuExtPluginSite(
          siteId: 'contoh-film',
          baseUrls: <Uri>[Uri.parse('https://127.0.0.1/')],
          embedHosts: const <String>[],
          language: 'id',
          category: HutatsuExtPluginCategory.film,
          mechanism: HutatsuExtPluginMechanism.embed,
          subtitleMode: HutatsuExtPluginSubtitleMode.hardsub,
        ),
        capabilities: const <HutatsuExtPluginCapability>[
          HutatsuExtPluginCapability.catalog,
        ],
        entryUrl: Uri.parse('https://plugins.example/e.json'),
        artifactUrl: Uri.parse('https://plugins.example/a.zip'),
        sha256: fixtureSha,
        nsfw: false,
      );
      expect(evaluate(m: bad).reason,
          HutatsuExtPluginGateReason.privateHost);
    });

    test('nsfw tanpa toggle 18+ ditolak, dengan toggle lolos', () {
      final m = manifest(nsfw: true);
      expect(evaluate(m: m).reason,
          HutatsuExtPluginGateReason.nsfwNotEnabled);
      expect(evaluate(m: m, ctx: context(adultToggleEnabled: true)).allowed,
          isTrue);
    });

    test('persetujuan wajib dan terikat manifest persis', () {
      expect(evaluate(withConsent: false).reason,
          HutatsuExtPluginGateReason.consentMissing);
      final m = manifest();
      expect(
        evaluate(m: m, consentValue: consent(m, sensitive: false)).reason,
        HutatsuExtPluginGateReason.consentMissing,
      );
      final other = manifest(id: 'plugin-lain', siteId: 'situs-lain');
      expect(evaluate(m: m, consentValue: consent(other)).reason,
          HutatsuExtPluginGateReason.consentMismatch);
      // Versi berubah = sidik jari berubah = persetujuan gugur.
      final bumpedJson = manifestJson()..['version'] = '1.2.4';
      final bumped =
          parseHutatsuExtPluginManifest(jsonEncode(bumpedJson));
      expect(evaluate(m: bumped, consentValue: consent(m)).reason,
          HutatsuExtPluginGateReason.consentMismatch);
    });

    test('install tidak menuntut persetujuan, activate menuntut', () {
      expect(
        evaluate(
                mode: HutatsuExtPluginGateMode.install,
                withConsent: false)
            .allowed,
        isTrue,
      );
      expect(evaluate(withConsent: false).allowed, isFalse);
    });

    test('sideload wajib peringatan + pengakuan hash', () {
      final m = manifest();
      expect(
        evaluate(
                mode: HutatsuExtPluginGateMode.sideload,
                m: m,
                source: HutatsuExtPluginSource.sideload,
                consentValue: consent(m))
            .reason,
        HutatsuExtPluginGateReason.sideloadNotAcknowledged,
      );
      expect(
        evaluate(
                mode: HutatsuExtPluginGateMode.sideload,
                m: m,
                source: HutatsuExtPluginSource.sideload,
                consentValue:
                    consent(m, sideloadWarning: true, hashAck: true))
            .allowed,
        isTrue,
      );
    });

    test('hash belum diverifikasi/rusak/tidak cocok/besar ditolak', () {
      expect(evaluate(hash: null).reason,
          HutatsuExtPluginGateReason.hashMissing);
      expect(
          evaluate(hash: HutatsuExtPluginHashVerdict.malformedExpected)
              .reason,
          HutatsuExtPluginGateReason.hashMalformed);
      expect(evaluate(hash: HutatsuExtPluginHashVerdict.mismatch).reason,
          HutatsuExtPluginGateReason.hashMismatch);
      expect(evaluate(hash: HutatsuExtPluginHashVerdict.tooLarge).reason,
          HutatsuExtPluginGateReason.artifactTooLarge);
    });

    test('runtime: capability tak terdeklarasi dan target luar situs', () {
      final m = manifest(capabilities: const <String>['catalog']);
      final capabilityDecision = evaluateHutatsuExtPluginGate(
        HutatsuExtPluginGateRequest(
          mode: HutatsuExtPluginGateMode.runtime,
          manifest: m,
          context: context(),
          source: HutatsuExtPluginSource.officialIndex,
          consent: consent(m),
          capability: HutatsuExtPluginCapability.search,
        ),
      );
      expect(capabilityDecision.reason,
          HutatsuExtPluginGateReason.capabilityNotDeclared);

      final full = manifest();
      final siteDecision = evaluateHutatsuExtPluginGate(
        HutatsuExtPluginGateRequest(
          mode: HutatsuExtPluginGateMode.runtime,
          manifest: full,
          context: context(),
          source: HutatsuExtPluginSource.officialIndex,
          consent: consent(full),
          capability: HutatsuExtPluginCapability.detail,
          targetUrl: Uri.parse('https://lain.example/detail/1'),
        ),
      );
      expect(siteDecision.reason, HutatsuExtPluginGateReason.siteMismatch);

      final okDecision = evaluateHutatsuExtPluginGate(
        HutatsuExtPluginGateRequest(
          mode: HutatsuExtPluginGateMode.runtime,
          manifest: full,
          context: context(),
          source: HutatsuExtPluginSource.officialIndex,
          consent: consent(full),
          capability: HutatsuExtPluginCapability.detail,
          targetUrl: Uri.parse('https://film.example/detail/1'),
        ),
      );
      expect(okDecision.allowed, isTrue);
    });
  });
}

