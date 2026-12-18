import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/extension_adapter/mangayomi_lnreader_community_catalog.dart';
import 'package:hutatsu/core/hutatsu_plugin/hutatsu_plugin_gate.dart';

HutatsuPluginGateContext ctx({
  bool identityLoaded = true,
  bool isKids = false,
  bool isIncognito = false,
  bool adultToggle18 = false,
}) => HutatsuPluginGateContext(
  identityLoaded: identityLoaded,
  isKids: isKids,
  isIncognito: isIncognito,
  adultToggle18: adultToggle18,
  currentAppVersion: '2.3.7',
);

Map<String, Object?> mgEntry({
  int id = 1,
  String name = 'Contoh Manga',
  String lang = 'id',
  Object? isNsfw = false,
  String sourceCodeUrl =
      'https://raw.githubusercontent.com/contoh/repo/main/dart/manga/id/contoh.dart',
}) => {
  'id': id,
  'name': name,
  'baseUrl': 'https://contoh.example.com',
  'sourceCodeUrl': sourceCodeUrl,
  'version': '0.0.1',
  'itemType': 0,
  'sourceCodeLanguage': 0,
  'lang': lang,
  'iconUrl': 'https://contoh.example.com/icon.png',
  'isNsfw': isNsfw,
  'hasCloudflare': false,
};

Map<String, Object?> lnrEntry({
  String id = 'contohnovel',
  String name = 'Contoh Novel',
  Map<String, Object?> extra = const {},
}) => {
  'id': id,
  'name': name,
  'site': 'https://novel.example.com',
  'lang': 'English',
  'version': '1.0.0',
  'url':
      'https://raw.githubusercontent.com/contoh/plugins/main/plugins/english/contohnovel.js',
  'iconUrl': 'https://novel.example.com/icon.png',
  ...extra,
};

List<int> bytes(Object? value) => utf8.encode(jsonEncode(value));

const mgRepo =
    'https://raw.githubusercontent.com/contoh/repo/main/index.json';
const lnrRepo =
    'https://raw.githubusercontent.com/contoh/plugins/main/plugins.min.json';

void main() {
  group('Mangayomi catalog', () {
    test('parses a clean entry, unverified and not automatic', () {
      final catalog = parseMangayomiCatalog(
        bytes([mgEntry()]),
        repositoryUrl: mgRepo,
      );
      expect(catalog.droppedCount, 0);
      final entry = catalog.entries.single;
      expect(entry.identity, 'mg:0:0:1');
      expect(entry.nsfw, isFalse);
      expect(entry.nsfwDeclared, isTrue);
      expect(entry.verified, isFalse);
      expect(entry.automatic, isFalse);
    });

    test('missing isNsfw is adult fail-closed', () {
      final raw = mgEntry()..remove('isNsfw');
      final catalog = parseMangayomiCatalog(
        bytes([raw]),
        repositoryUrl: mgRepo,
      );
      expect(catalog.entries.single.nsfw, isTrue);
      expect(catalog.entries.single.nsfwDeclared, isFalse);
      expect(visibleCommunityEntries(catalog, ctx()), isEmpty);
      expect(
        visibleCommunityEntries(catalog, ctx(adultToggle18: true)),
        hasLength(1),
      );
    });

    test('http baseUrl, unknown field, bad extension dropped', () {
      final http = mgEntry(id: 2)..['baseUrl'] = 'http://contoh.example.com';
      final unknown = mgEntry(id: 3)..['evil'] = true;
      final wrongExt = mgEntry(
        id: 4,
        sourceCodeUrl: 'https://contoh.example.com/code.js',
      );
      final catalog = parseMangayomiCatalog(
        bytes([mgEntry(), http, unknown, wrongExt, 'bukan-map']),
        repositoryUrl: mgRepo,
      );
      expect(catalog.entries, hasLength(1));
      expect(catalog.droppedCount, 4);
    });

    test('blacklisted hosts dropped anywhere in entry', () {
      final base = mgEntry(id: 2)
        ..['baseUrl'] = 'https://sub.animeindo.cloud';
      final code = mgEntry(
        id: 3,
        sourceCodeUrl: 'https://myanimeku.com./code.dart',
      );
      final catalog = parseMangayomiCatalog(
        bytes([base, code]),
        repositoryUrl: mgRepo,
      );
      expect(catalog.entries, isEmpty);
      expect(catalog.droppedCount, 2);
    });

    test('multilingual same id merges to lang all', () {
      final catalog = parseMangayomiCatalog(
        bytes([mgEntry(lang: 'en'), mgEntry(lang: 'id')]),
        repositoryUrl: mgRepo,
      );
      expect(catalog.entries.single.lang, 'all');
    });

    test('conflicting duplicate identity rejects whole catalog', () {
      expect(
        () => parseMangayomiCatalog(
          bytes([mgEntry(), mgEntry(name: 'Nama Lain')]),
          repositoryUrl: mgRepo,
        ),
        throwsA(
          isA<CommunityCatalogException>().having(
            (e) => e.reject,
            'reject',
            CommunityCatalogReject.duplicateIdentity,
          ),
        ),
      );
    });

    test('duplicate code url across identities rejects', () {
      expect(
        () => parseMangayomiCatalog(
          bytes([mgEntry(id: 1), mgEntry(id: 2)]),
          repositoryUrl: mgRepo,
        ),
        throwsA(
          isA<CommunityCatalogException>().having(
            (e) => e.reject,
            'reject',
            CommunityCatalogReject.duplicateCodeUrl,
          ),
        ),
      );
    });

    test('language normalized, official claim dropped', () {
      final catalog = parseMangayomiCatalog(
        bytes([
          mgEntry(lang: 'PT-BR'),
          mgEntry(id: 2, name: 'Hutatsu Official Manga'),
        ]),
        repositoryUrl: mgRepo,
      );
      expect(catalog.entries.single.lang, 'pt-br');
      expect(catalog.droppedCount, 1);
    });

    test('empty optional strings treated absent, not dropped', () {
      final raw = mgEntry()
        ..['appMinVerReq'] = ''
        ..['notes'] = ''
        ..['iconUrl'] = '';
      final catalog = parseMangayomiCatalog(
        bytes([raw]),
        repositoryUrl: mgRepo,
      );
      expect(catalog.entries.single.iconUrl, isNull);
      expect(catalog.droppedCount, 0);
    });

    test('declared hash aliases must agree and be fingerprints', () {
      final ok = mgEntry()
        ..['sha256'] = 'a' * 64
        ..['fileHash'] = 'A' * 64;
      final bad = mgEntry(
        id: 2,
        sourceCodeUrl: 'https://contoh.example.com/lain.dart',
      )..['sha256'] = 'bukan-hash';
      final catalog = parseMangayomiCatalog(
        bytes([ok, bad]),
        repositoryUrl: mgRepo,
      );
      expect(catalog.entries.single.sha256, 'a' * 64);
      expect(catalog.droppedCount, 1);
    });
  });

  group('LNReader catalog', () {
    test('parses entry; no NSFW flag means adult fail-closed', () {
      final raw = lnrEntry();
      final catalog = parseLnReaderCatalog(
        bytes([raw]),
        repositoryUrl: lnrRepo,
      );
      final entry = catalog.entries.single;
      expect(entry.identity, 'lnr:contohnovel');
      expect(entry.contentKind, CommunityContentKind.novel);
      expect(entry.nsfw, isTrue);
      expect(entry.nsfwDeclared, isFalse);
    });

    test('explicit isNsfw false clean; display lang kept, control dropped', () {
      final clean = lnrEntry(extra: {'isNsfw': false});
      final langName = lnrEntry(id: 'lain', name: 'Lain')
        ..['lang'] = 'English\u202e'
        ..['url'] = 'https://contoh.example.com/lain.js';
      final catalog = parseLnReaderCatalog(
        bytes([clean, langName]),
        repositoryUrl: lnrRepo,
      );
      expect(catalog.entries.single.nsfw, isFalse);
      expect(catalog.entries.single.lang, 'English');
      expect(catalog.droppedCount, 1);
    });

    test('empty id/name/url no longer accepted silently', () {
      final catalog = parseLnReaderCatalog(
        bytes([
          lnrEntry(id: ''),
          lnrEntry(id: 'x')..['name'] = '',
          lnrEntry(id: 'y')..['url'] = '',
        ]),
        repositoryUrl: lnrRepo,
      );
      expect(catalog.entries, isEmpty);
      expect(catalog.droppedCount, 3);
    });

    test('case-variant duplicate id rejects whole catalog', () {
      final a = lnrEntry(id: 'ContohNovel');
      final b = lnrEntry(id: 'contohnovel')
        ..['url'] = 'https://contoh.example.com/lain.js';
      expect(
        () => parseLnReaderCatalog(bytes([a, b]), repositoryUrl: lnrRepo),
        throwsA(
          isA<CommunityCatalogException>().having(
            (e) => e.reject,
            'reject',
            CommunityCatalogReject.duplicateIdentity,
          ),
        ),
      );
    });

    test('non-js code url and credential query dropped', () {
      final a = lnrEntry()
        ..['url'] = 'https://contoh.example.com/plugin.dart';
      final b = lnrEntry(id: 'lain')
        ..['url'] = 'https://contoh.example.com/lain.js?token=abc';
      final catalog = parseLnReaderCatalog(
        bytes([a, b]),
        repositoryUrl: lnrRepo,
      );
      expect(catalog.entries, isEmpty);
      expect(catalog.droppedCount, 2);
    });

    test('bracket multisrc code url canonicalized', () {
      final raw = lnrEntry(id: '69shu')
        ..['url'] =
            'https://raw.githubusercontent.com/contoh/plugins/main/ArNovel[madara].js';
      final catalog = parseLnReaderCatalog(
        bytes([raw]),
        repositoryUrl: lnrRepo,
      );
      expect(catalog.entries.single.identity, 'lnr:69shu');
      expect(catalog.entries.single.codeUrl, contains('%5Bmadara%5D.js'));
    });
  });

  group('catalog envelope', () {
    test('duplicate JSON keys rejected from raw text', () {
      final raw = utf8.encode(
        '[{"id":1,"id":2,"name":"X"}]',
      );
      expect(
        () => parseMangayomiCatalog(raw, repositoryUrl: mgRepo),
        throwsA(
          isA<CommunityCatalogException>().having(
            (e) => e.reject,
            'reject',
            CommunityCatalogReject.duplicateKeys,
          ),
        ),
      );
    });

    test('non-array and malformed rejected', () {
      expect(
        () => parseLnReaderCatalog(
          bytes({'id': 'x'}),
          repositoryUrl: lnrRepo,
        ),
        throwsA(isA<CommunityCatalogException>()),
      );
      expect(
        () => parseLnReaderCatalog(
          utf8.encode('bukan json'),
          repositoryUrl: lnrRepo,
        ),
        throwsA(isA<CommunityCatalogException>()),
      );
    });

    test('blacklisted repository distinguished from invalid', () {
      expect(
        () => parseMangayomiCatalog(
          bytes(const []),
          repositoryUrl: 'https://animeindo.cloud/index.json',
        ),
        throwsA(
          isA<CommunityCatalogException>().having(
            (e) => e.reject,
            'reject',
            CommunityCatalogReject.repositoryBlacklisted,
          ),
        ),
      );
      expect(
        () => parseMangayomiCatalog(
          bytes(const []),
          repositoryUrl: 'http://contoh.example.com/index.json',
        ),
        throwsA(
          isA<CommunityCatalogException>().having(
            (e) => e.reject,
            'reject',
            CommunityCatalogReject.repositoryUrlInvalid,
          ),
        ),
      );
    });

    test('merge sums dropped and rejects cross-index duplicates', () {
      final a = parseMangayomiCatalog(
        bytes([mgEntry(), 'rusak']),
        repositoryUrl: mgRepo,
      );
      final b = parseMangayomiCatalog(
        bytes([
          mgEntry(
            id: 2,
            sourceCodeUrl: 'https://contoh.example.com/dua.dart',
          ),
        ]),
        repositoryUrl: mgRepo,
      );
      final merged = mergeCommunityCatalogs([a, b]);
      expect(merged.entries, hasLength(2));
      expect(merged.droppedCount, 1);
      expect(
        () => mergeCommunityCatalogs([a, a]),
        throwsA(isA<CommunityCatalogException>()),
      );
    });
  });

  group('gate and install plan', () {
    CommunityCatalog cleanCatalog() => parseMangayomiCatalog(
      bytes([mgEntry()]),
      repositoryUrl: mgRepo,
    );

    test('kids/incognito/unloaded see nothing, plan gate first', () {
      final catalog = cleanCatalog();
      for (final context in [
        ctx(isKids: true),
        ctx(isIncognito: true),
        ctx(identityLoaded: false),
      ]) {
        expect(visibleCommunityEntries(catalog, context), isEmpty);
        expect(
          () => planCommunityInstall(
            catalog,
            'mg:0:0:tidak-ada',
            context,
            explicitUserChoice: true,
            unverifiedLabelAcknowledged: true,
          ),
          throwsA(
            isA<CommunityInstallPlanException>().having(
              (e) => e.reject,
              'reject',
              CommunityInstallPlanReject.gateBlocked,
            ),
          ),
        );
      }
    });

    test('plan needs explicit choice and label acknowledgement', () {
      final catalog = cleanCatalog();
      expect(
        () => planCommunityInstall(
          catalog,
          'mg:0:0:1',
          ctx(),
          explicitUserChoice: false,
          unverifiedLabelAcknowledged: true,
        ),
        throwsA(
          isA<CommunityInstallPlanException>().having(
            (e) => e.reject,
            'reject',
            CommunityInstallPlanReject.explicitChoiceRequired,
          ),
        ),
      );
      expect(
        () => planCommunityInstall(
          catalog,
          'mg:0:0:1',
          ctx(),
          explicitUserChoice: true,
          unverifiedLabelAcknowledged: false,
        ),
        throwsA(
          isA<CommunityInstallPlanException>().having(
            (e) => e.reject,
            'reject',
            CommunityInstallPlanReject.unverifiedLabelNotAcknowledged,
          ),
        ),
      );
    });

    test('plan is never automatic, verified, or executable', () {
      final plan = planCommunityInstall(
        cleanCatalog(),
        'mg:0:0:1',
        ctx(),
        explicitUserChoice: true,
        unverifiedLabelAcknowledged: true,
      );
      expect(plan.automatic, isFalse);
      expect(plan.verified, isFalse);
      expect(plan.executionAllowed, isFalse);
      expect(plan.requiresSandboxGate, isTrue);
      expect(plan.capabilityDeclared, isFalse);
    });

    test('adult entry plan blocked without 18+ toggle', () {
      final catalog = parseLnReaderCatalog(
        bytes([lnrEntry()]),
        repositoryUrl: lnrRepo,
      );
      expect(
        () => planCommunityInstall(
          catalog,
          'lnr:contohnovel',
          ctx(),
          explicitUserChoice: true,
          unverifiedLabelAcknowledged: true,
        ),
        throwsA(
          isA<CommunityInstallPlanException>().having(
            (e) => e.reject,
            'reject',
            CommunityInstallPlanReject.nsfwNeedsAdultToggle,
          ),
        ),
      );
    });
  });
}
