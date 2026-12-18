import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/hutatsu_plugin_extension/hutatsu_plugin_extension.dart';

import 'fixture.dart';

// Fixture buatan sendiri, domain .example, nol situs/konten nyata.
Map<String, Object?> entryJson({
  String id = 'contoh-film',
  String version = '1.2.3',
  String siteId = 'contoh-film',
  String category = 'film',
  bool nsfw = false,
  List<String> hooks = const <String>['catalog', 'search'],
  List<String> sorts = const <String>['latest', 'popular'],
  List<String> languages = const <String>['id', 'en'],
  int pageSize = 24,
  String runtime = 'declarative',
}) {
  return <String, Object?>{
    'schemaVersion': 1,
    'id': id,
    'version': version,
    'kind': 'extension',
    'runtime': runtime,
    'hooks': hooks,
    'catalog': <String, Object?>{
      'siteId': siteId,
      'category': category,
      'sorts': sorts,
      'languages': languages,
      'pageSize': pageSize,
      'nsfw': nsfw,
    },
  };
}

List<int> entryBytes([Map<String, Object?>? json]) =>
    utf8.encode(jsonEncode(json ?? entryJson()));

String pinOf(List<int> bytes) => sha256.convert(bytes).toString();

HutatsuExtPluginCatalogPrepared prepare(
  HutatsuExtPluginManifest m,
  List<int> bytes, {
  String? pin,
  HutatsuExtPluginGateContext? ctx,
  HutatsuExtPluginSource source = HutatsuExtPluginSource.officialIndex,
  HutatsuExtPluginConsent? consentOverride,
  bool withConsent = true,
  List<int>? artifact,
}) {
  return prepareHutatsuExtPluginCatalog(
    manifest: m,
    entryBytes: bytes,
    entrySha256: pin ?? pinOf(bytes),
    context: ctx ?? context(),
    source: source,
    consent: withConsent ? (consentOverride ?? consent(m)) : null,
    artifactBytes: artifact ?? fixtureArtifactBytes,
  );
}

void main() {
  group('prepare katalog deklaratif', () {
    test('entry sah terpin lolos dan terikat manifest', () {
      final m = manifest();
      final result = prepare(m, entryBytes());
      expect(result.ok, isTrue);
      expect(result.entry!.siteId, 'contoh-film');
      expect(result.entry!.pageSize, 24);
      expect(result.entry!.supportsSearch, isTrue);
    });

    test('hash pin salah / rusak ditolak sebelum parse', () {
      final m = manifest();
      final bytes = entryBytes();
      expect(
        prepare(m, bytes, pin: '0' * 64).reject,
        HutatsuExtPluginCatalogReject.entryHashMismatch,
      );
      expect(
        prepare(m, bytes, pin: 'bukan-hash').reject,
        HutatsuExtPluginCatalogReject.entryHashMalformed,
      );
      expect(
        prepare(m, bytes, pin: pinOf(bytes).toUpperCase()).reject,
        HutatsuExtPluginCatalogReject.entryHashMalformed,
      );
    });

    test('entry berubah sesudah install ditolak di load', () {
      final m = manifest();
      final installed = entryBytes();
      final pin = pinOf(installed);
      final tampered = entryBytes(entryJson(pageSize: 100));
      expect(
        prepare(m, tampered, pin: pin).reject,
        HutatsuExtPluginCatalogReject.entryHashMismatch,
      );
    });

    test('BOM, kunci duplikat, field asing/kredensial ditolak', () {
      final m = manifest();
      final bom = <int>[0xEF, 0xBB, 0xBF, ...entryBytes()];
      expect(
        prepare(m, bom).reject,
        HutatsuExtPluginCatalogReject.entryMalformed,
      );
      final dup = utf8.encode(
        '{"schemaVersion":1,"schemaVersion":1}',
      );
      expect(
        prepare(m, dup).reject,
        HutatsuExtPluginCatalogReject.entryMalformed,
      );
      final extra = entryJson()..['token'] = 'x';
      expect(
        prepare(m, entryBytes(extra)).reject,
        HutatsuExtPluginCatalogReject.entryMalformed,
      );
      final extraCatalog = entryJson();
      (extraCatalog['catalog']! as Map<String, Object?>)['apiKey'] = 'x';
      expect(
        prepare(m, entryBytes(extraCatalog)).reject,
        HutatsuExtPluginCatalogReject.entryMalformed,
      );
    });

    test('runtime non-deklaratif dan schema asing ditolak', () {
      final m = manifest();
      expect(
        prepare(m, entryBytes(entryJson(runtime: 'quickjs'))).reject,
        HutatsuExtPluginCatalogReject.entryMalformed,
      );
      final badSchema = entryJson()..['schemaVersion'] = 2;
      expect(
        prepare(m, entryBytes(badSchema)).reject,
        HutatsuExtPluginCatalogReject.entryMalformed,
      );
      final boolSchema = entryJson()..['schemaVersion'] = true;
      expect(
        prepare(m, entryBytes(boolSchema)).reject,
        HutatsuExtPluginCatalogReject.entryMalformed,
      );
    });

    test('ikatan id/versi/situs/nsfw/kategori harus sama manifest', () {
      final m = manifest();
      for (final json in <Map<String, Object?>>[
        entryJson(id: 'plugin-lain'),
        entryJson(version: '9.9.9'),
        entryJson(siteId: 'situs-lain'),
        entryJson(nsfw: true),
        entryJson(category: 'anime'),
      ]) {
        expect(
          prepare(m, entryBytes(json)).reject,
          HutatsuExtPluginCatalogReject.entryBindingMismatch,
        );
      }
    });

    test('hook di luar capability manifest / tanpa catalog ditolak', () {
      final m = manifest(capabilities: const <String>['catalog']);
      expect(
        prepare(m, entryBytes()).reject,
        HutatsuExtPluginCatalogReject.hookNotDeclared,
      );
      final full = manifest();
      expect(
        prepare(full, entryBytes(entryJson(hooks: const <String>['search'])))
            .reject,
        HutatsuExtPluginCatalogReject.hookNotDeclared,
      );
      expect(
        prepare(
          full,
          entryBytes(entryJson(hooks: const <String>['catalog', 'catalog'])),
        ).reject,
        HutatsuExtPluginCatalogReject.entryMalformed,
      );
    });

    test('sortir/bahasa/pageSize di luar batas ditolak', () {
      final m = manifest();
      for (final json in <Map<String, Object?>>[
        entryJson(sorts: const <String>['acak']),
        entryJson(sorts: const <String>[]),
        entryJson(languages: const <String>['ID']),
        entryJson(languages: const <String>['id', 'id']),
        entryJson(pageSize: 0),
        entryJson(pageSize: 101),
      ]) {
        expect(
          prepare(m, entryBytes(json)).reject,
          HutatsuExtPluginCatalogReject.entryMalformed,
        );
      }
    });

    test('gate Kids/incognito/identitas/persetujuan/hash artefak', () {
      final m = manifest();
      final bytes = entryBytes();
      expect(
        prepare(m, bytes, ctx: context(isKids: true)).gateReason,
        HutatsuExtPluginGateReason.kidsProfile,
      );
      expect(
        prepare(m, bytes, ctx: context(incognito: true)).gateReason,
        HutatsuExtPluginGateReason.incognito,
      );
      expect(
        prepare(m, bytes, ctx: context(identityLoaded: false)).gateReason,
        HutatsuExtPluginGateReason.identityNotLoaded,
      );
      expect(
        prepare(m, bytes, withConsent: false).reject,
        HutatsuExtPluginCatalogReject.gateDenied,
      );
      expect(
        prepare(m, bytes, artifact: utf8.encode('artefak-lain')).reject,
        HutatsuExtPluginCatalogReject.gateDenied,
      );
    });

    test('nsfw butuh toggle 18+ saat prepare', () {
      final m = manifest(nsfw: true);
      final bytes = entryBytes(entryJson(nsfw: true));
      expect(
        prepare(m, bytes).gateReason,
        HutatsuExtPluginGateReason.nsfwNotEnabled,
      );
      expect(
        prepare(m, bytes, ctx: context(adultToggleEnabled: true)).ok,
        isTrue,
      );
    });


    test('probe: sideload tanpa ack dan consent manifest lain', () {
      final m = manifest();
      final bytes = entryBytes();
      expect(
        prepare(m, bytes, source: HutatsuExtPluginSource.sideload).reject,
        HutatsuExtPluginCatalogReject.gateDenied,
      );
      final other = manifest(id: 'lain-film', siteId: 'lain-film');
      expect(
        prepare(m, bytes, consentOverride: consent(other)).reject,
        HutatsuExtPluginCatalogReject.gateDenied,
      );
      final doublePage = entryJson();
      (doublePage['catalog']! as Map<String, Object?>)['pageSize'] = 24.0;
      expect(
        prepare(m, entryBytes(doublePage)).reject,
        HutatsuExtPluginCatalogReject.entryMalformed,
      );
      final badHooks = entryJson()..['hooks'] = <Object?>['catalog', 7];
      expect(
        prepare(m, entryBytes(badHooks)).reject,
        HutatsuExtPluginCatalogReject.entryMalformed,
      );
    });

    test('entry terlalu besar ditolak tanpa hash', () {
      final m = manifest();
      final big = List<int>.filled(
        hutatsuExtPluginCatalogEntryMaxBytes + 1,
        0x20,
      );
      expect(
        prepare(m, big, pin: '0' * 64).reject,
        HutatsuExtPluginCatalogReject.entryTooLarge,
      );
    });
  });

  group('perencana katalog host', () {
    HutatsuExtPluginCatalogEntry preparedEntry(
      HutatsuExtPluginManifest m, [
      Map<String, Object?>? json,
    ]) {
      final result = prepare(m, entryBytes(json));
      expect(result.ok, isTrue);
      return result.entry!;
    }

    test('rencana jelajah default immutable dari deklarasi', () {
      final m = manifest();
      final entry = preparedEntry(m);
      final result = planHutatsuExtPluginCatalog(
        manifest: m,
        entry: entry,
        context: context(),
      );
      expect(result.ok, isTrue);
      final plan = result.plan!;
      expect(plan.capability, HutatsuExtPluginCapability.catalog);
      expect(plan.sort, HutatsuExtPluginCatalogSort.latest);
      expect(plan.language, 'id');
      expect(plan.page, 1);
      expect(plan.pageSize, 24);
      expect(plan.baseUrl.host, 'film.example');
      expect(plan.query, isNull);
      expect(() => entry.sorts.add(HutatsuExtPluginCatalogSort.rating),
          throwsUnsupportedError);
    });

    test('query ternormalisasi memakai capability search', () {
      final m = manifest();
      final entry = preparedEntry(m);
      final result = planHutatsuExtPluginCatalog(
        manifest: m,
        entry: entry,
        context: context(),
        query: '  film   contoh ',
        page: 3,
        sort: HutatsuExtPluginCatalogSort.popular,
        language: 'en',
      );
      expect(result.ok, isTrue);
      expect(result.plan!.capability, HutatsuExtPluginCapability.search);
      expect(result.plan!.query, 'film contoh');
      expect(result.plan!.page, 3);
    });

    test('query tanpa hook search ditolak', () {
      final m = manifest();
      final entry = preparedEntry(
        m,
        entryJson(hooks: const <String>['catalog']),
      );
      expect(
        planHutatsuExtPluginCatalog(
          manifest: m,
          entry: entry,
          context: context(),
          query: 'contoh',
        ).reject,
        HutatsuExtPluginCatalogReject.queryNotAllowed,
      );
    });

    test('query kosong/panjang/bidi ditolak', () {
      final m = manifest();
      final entry = preparedEntry(m);
      for (final q in <String>[
        '   ',
        'x' * (hutatsuExtPluginCatalogMaxQueryLength + 1),
        'film\u202Econtoh',
      ]) {
        expect(
          planHutatsuExtPluginCatalog(
            manifest: m,
            entry: entry,
            context: context(),
            query: q,
          ).reject,
          HutatsuExtPluginCatalogReject.queryInvalid,
        );
      }
    });

    test('sortir/bahasa tak terdeklarasi dan halaman liar ditolak', () {
      final m = manifest();
      final entry = preparedEntry(m);
      expect(
        planHutatsuExtPluginCatalog(
          manifest: m,
          entry: entry,
          context: context(),
          sort: HutatsuExtPluginCatalogSort.rating,
        ).reject,
        HutatsuExtPluginCatalogReject.sortNotDeclared,
      );
      expect(
        planHutatsuExtPluginCatalog(
          manifest: m,
          entry: entry,
          context: context(),
          language: 'ja',
        ).reject,
        HutatsuExtPluginCatalogReject.categoryNotDeclared,
      );
      for (final page in <int>[0, -1, hutatsuExtPluginCatalogMaxPage + 1]) {
        expect(
          planHutatsuExtPluginCatalog(
            manifest: m,
            entry: entry,
            context: context(),
            page: page,
          ).reject,
          HutatsuExtPluginCatalogReject.pageOutOfRange,
        );
      }
    });

    test('flip gate sesudah prepare membatalkan rencana', () {
      final m = manifest();
      final entry = preparedEntry(m);
      for (final ctx in <HutatsuExtPluginGateContext>[
        context(isKids: true),
        context(incognito: true),
        context(identityLoaded: false),
      ]) {
        expect(
          planHutatsuExtPluginCatalog(
            manifest: m,
            entry: entry,
            context: ctx,
          ).reject,
          HutatsuExtPluginCatalogReject.gateDenied,
        );
      }
    });

    test('entry plugin lain tidak bisa direncanakan', () {
      final m = manifest();
      final other = manifest(id: 'lain-film', siteId: 'lain-film');
      final entry = preparedEntry(
        other,
        entryJson(id: 'lain-film', siteId: 'lain-film'),
      );
      expect(
        planHutatsuExtPluginCatalog(
          manifest: m,
          entry: entry,
          context: context(),
        ).reject,
        HutatsuExtPluginCatalogReject.entryBindingMismatch,
      );
    });
  });
}
