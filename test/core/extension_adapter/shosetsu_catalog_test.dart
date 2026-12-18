import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/extension_adapter/shosetsu_catalog.dart';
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

const repo = 'https://raw.githubusercontent.com/contoh/shosetsu/master/';
const md5Fixture = '0123456789abcdef0123456789abcdef';
const shaFixture =
    '0123456789abcdef0123456789abcdef'
    '0123456789abcdef0123456789abcdef';

Map<String, Object?> script({
  Object? id = 101,
  String name = 'Contoh Novel',
  String fileName = 'ContohNovel',
  String lang = 'en',
  Map<String, Object?> extra = const {},
}) => {
  'name': name,
  'fileName': fileName,
  'imageURL': 'icons/ContohNovel.png',
  'id': id,
  'lang': lang,
  'ver': '1.2.3',
  'libVer': '1.0.0',
  'md5': md5Fixture,
  ...extra,
};

Map<String, Object?> catalogJson({
  List<Object?> scripts = const [],
  List<Object?> libraries = const [],
  List<Object?> styles = const [],
}) => {
  'libraries': libraries,
  'scripts': scripts,
  'styles': styles,
};

List<int> bytes(Object? value) => utf8.encode(jsonEncode(value));

ShosetsuCatalog parse(Object? value, {String repositoryUrl = repo}) =>
    parseShosetsuCatalog(bytes(value), repositoryUrl: repositoryUrl);

void main() {
  group('Shosetsu catalog', () {
    test('parses a clean script, unverified not automatic', () {
      final catalog = parse(
        catalogJson(scripts: [script(extra: {'isNsfw': false})]),
      );
      expect(catalog.droppedCount, 0);
      expect(catalog.repositoryUrl, repo);
      final entry = catalog.entries.single;
      expect(entry.identity, 'sho:101');
      expect(entry.codeUrl, '${repo}src/en/ContohNovel.lua');
      expect(entry.iconUrl, '${repo}icons/ContohNovel.png');
      expect(entry.declaredMd5, md5Fixture);
      expect(entry.nsfw, isFalse);
      expect(entry.nsfwDeclared, isTrue);
      expect(entry.verified, isFalse);
      expect(entry.automatic, isFalse);
    });

    test('missing NSFW flag is adult fail-closed', () {
      final catalog = parse(catalogJson(scripts: [script()]));
      final entry = catalog.entries.single;
      expect(entry.nsfw, isTrue);
      expect(entry.nsfwDeclared, isFalse);
      expect(visibleShosetsuEntries(catalog, ctx()), isEmpty);
      expect(
        visibleShosetsuEntries(catalog, ctx(adultToggle18: true)),
        hasLength(1),
      );
    });

    test('conflicting or non-bool NSFW drops the entry', () {
      final catalog = parse(
        catalogJson(
          scripts: [
            script(extra: {'isNsfw': false, 'nsfw': true}),
            script(id: 102, fileName: 'Lain', extra: {'isNsfw': 'no'}),
          ],
        ),
      );
      expect(catalog.entries, isEmpty);
      expect(catalog.droppedCount, 2);
    });

    test('libraries resolve dep and external url/hash', () {
      final catalog = parse(
        catalogJson(
          libraries: [
            {'name': 'Madara', 'version': '2.0.0'},
            {
              'name': 'dkjson',
              'version': '1.0.0',
              'url': 'https://cdn.example.com/lib/dkjson.lua',
              'hash': shaFixture,
            },
          ],
          scripts: [
            script(extra: {'isNsfw': false, 'dep': ['madara', 'dkjson']}),
          ],
        ),
      );
      expect(catalog.libraries, hasLength(2));
      expect(catalog.libraries.first.url, '${repo}lib/Madara.lua');
      expect(catalog.libraries.first.external, isFalse);
      expect(catalog.libraries.last.external, isTrue);
      expect(catalog.libraries.last.sha256, shaFixture);
      final entry = catalog.entries.single;
      expect(entry.dependencies, ['Madara', 'dkjson']);
      expect(entry.dependenciesDeclared, isTrue);
    });

    test('dep on missing library drops the script', () {
      final catalog = parse(
        catalogJson(
          scripts: [script(extra: {'dep': ['TidakAda']})],
        ),
      );
      expect(catalog.entries, isEmpty);
      expect(catalog.droppedCount, 1);
    });

    test('duplicate library name rejects whole catalog', () {
      expect(
        () => parse(
          catalogJson(
            libraries: [
              {'name': 'Madara', 'version': '1.0.0'},
              {'name': 'MADARA', 'version': '2.0.0'},
            ],
            scripts: [script()],
          ),
        ),
        throwsA(
          isA<ShosetsuCatalogException>().having(
            (e) => e.reject,
            'reject',
            ShosetsuCatalogReject.duplicateLibrary,
          ),
        ),
      );
    });

    test('duplicate id int-vs-string rejects whole catalog', () {
      expect(
        () => parse(
          catalogJson(
            scripts: [
              script(),
              script(id: '101', fileName: 'Lain'),
            ],
          ),
        ),
        throwsA(
          isA<ShosetsuCatalogException>().having(
            (e) => e.reject,
            'reject',
            ShosetsuCatalogReject.duplicateIdentity,
          ),
        ),
      );
    });

    test('duplicate code url case variant rejects catalog', () {
      expect(
        () => parse(
          catalogJson(
            scripts: [
              script(),
              script(id: 102, fileName: 'contohnovel'),
            ],
          ),
        ),
        throwsA(
          isA<ShosetsuCatalogException>().having(
            (e) => e.reject,
            'reject',
            ShosetsuCatalogReject.duplicateCodeUrl,
          ),
        ),
      );
    });

    test('traversal fileName and lang are dropped', () {
      final catalog = parse(
        catalogJson(
          scripts: [
            script(fileName: '../evil'),
            script(id: 102, fileName: 'a/b'),
            script(id: 103, fileName: 'Ok', lang: '../en'),
            script(id: 104, fileName: 'Ok2', lang: 'en/../../x'),
          ],
        ),
      );
      expect(catalog.entries, isEmpty);
      expect(catalog.droppedCount, 4);
    });

    test('fileName .lua suffix is canonicalized once', () {
      final catalog = parse(
        catalogJson(scripts: [script(fileName: 'ContohNovel.lua')]),
      );
      expect(catalog.entries.single.fileName, 'ContohNovel');
      expect(
        catalog.entries.single.codeUrl,
        '${repo}src/en/ContohNovel.lua',
      );
    });

    test('unknown keys drop entry, unknown top key rejects', () {
      final catalog = parse(
        catalogJson(
          scripts: [script(extra: {'surprise': true})],
        ),
      );
      expect(catalog.entries, isEmpty);
      expect(catalog.droppedCount, 1);
      expect(
        () => parse({'scripts': [], 'surprise': []}),
        throwsA(
          isA<ShosetsuCatalogException>().having(
            (e) => e.reject,
            'reject',
            ShosetsuCatalogReject.unknownTopLevelKeys,
          ),
        ),
      );
    });

    test('array top level and missing scripts reject', () {
      expect(
        () => parse([script()]),
        throwsA(
          isA<ShosetsuCatalogException>().having(
            (e) => e.reject,
            'reject',
            ShosetsuCatalogReject.notObject,
          ),
        ),
      );
      expect(
        () => parse({'libraries': []}),
        throwsA(isA<ShosetsuCatalogException>()),
      );
    });

    test('duplicate JSON keys reject from raw text', () {
      final raw = utf8.encode(
        '{"scripts":[],"scripts":[]}',
      );
      expect(
        () => parseShosetsuCatalog(raw, repositoryUrl: repo),
        throwsA(
          isA<ShosetsuCatalogException>().having(
            (e) => e.reject,
            'reject',
            ShosetsuCatalogReject.duplicateKeys,
          ),
        ),
      );
    });

    test('oversize bytes reject before decode', () {
      final raw = List<int>.filled(16 * 1024 * 1024 + 1, 0x20);
      expect(
        () => parseShosetsuCatalog(raw, repositoryUrl: repo),
        throwsA(
          isA<ShosetsuCatalogException>().having(
            (e) => e.reject,
            'reject',
            ShosetsuCatalogReject.tooLarge,
          ),
        ),
      );
    });

    test('blacklisted repository is distinguished', () {
      for (final url in [
        'https://animeindo.cloud/repo/',
        'https://sub.myanimeku.com/repo/',
        'https://animeindo.cloud./repo/',
      ]) {
        expect(
          () => parse(catalogJson(), repositoryUrl: url),
          throwsA(
            isA<ShosetsuCatalogException>().having(
              (e) => e.reject,
              'reject',
              ShosetsuCatalogReject.repositoryBlacklisted,
            ),
          ),
          reason: url,
        );
      }
    });

    test('repository query, json file, http, private reject', () {
      for (final url in [
        'https://example.com/repo/?token=abc',
        'https://example.com/repo/index.json',
        'http://example.com/repo/',
        'https://127.0.0.1/repo/',
        'https://user:pass@example.com/repo/',
      ]) {
        expect(
          () => parse(catalogJson(), repositoryUrl: url),
          throwsA(isA<ShosetsuCatalogException>()),
          reason: url,
        );
      }
    });

    test('repository without trailing slash is normalized', () {
      final catalog = parse(
        catalogJson(scripts: [script()]),
        repositoryUrl:
            'https://raw.githubusercontent.com/contoh/shosetsu/master',
      );
      expect(catalog.repositoryUrl, repo);
      expect(
        catalog.entries.single.codeUrl,
        '${repo}src/en/ContohNovel.lua',
      );
    });

    test('blacklist in icon and library url drops entries', () {
      final catalog = parse(
        catalogJson(
          libraries: [
            {
              'name': 'Evil',
              'version': '1.0.0',
              'url': 'https://animeindo.cloud/lib/Evil.lua',
            },
          ],
          scripts: [
            script(
              extra: {'imageURL': 'https://myanimeku.com/icon.png'},
            ),
          ],
        ),
      );
      expect(catalog.entries, isEmpty);
      expect(catalog.libraries, isEmpty);
      expect(catalog.droppedCount, 1);
      expect(catalog.droppedLibraryCount, 1);
    });

    test('relative icon traversal and scheme-relative drop', () {
      final catalog = parse(
        catalogJson(
          scripts: [
            script(extra: {'imageURL': '../secret.png'}),
            script(
              id: 102,
              fileName: 'Lain',
              extra: {'imageURL': '//example.com/icon.png'},
            ),
            script(
              id: 103,
              fileName: 'Lain2',
              extra: {'imageURL': 'icons/evil.svg'},
            ),
          ],
        ),
      );
      expect(catalog.entries, isEmpty);
      expect(catalog.droppedCount, 3);
    });

    test('md5 blank allowed, malformed md5 drops', () {
      final catalog = parse(
        catalogJson(
          scripts: [
            script(extra: {'md5': ''}),
            script(id: 102, fileName: 'Lain', extra: {'md5': 'xyz'}),
          ],
        ),
      );
      expect(catalog.entries, hasLength(1));
      expect(catalog.entries.single.declaredMd5, isNull);
      expect(catalog.droppedCount, 1);
    });

    test('official claim and bidi names are dropped', () {
      final catalog = parse(
        catalogJson(
          scripts: [
            script(name: 'Hutatsu Official Novel'),
            script(id: 102, fileName: 'Lain', name: 'Novel\u202Etxt'),
          ],
        ),
      );
      expect(catalog.entries, isEmpty);
      expect(catalog.droppedCount, 2);
    });

    test('styles counted honestly, dup style dropped', () {
      final catalog = parse(
        catalogJson(
          scripts: [script()],
          styles: [
            {'name': 'Dark', 'version': '1.0.0'},
            {'name': 'dark'},
            {'name': 'Broken', 'surprise': 1},
            'not-a-map',
          ],
        ),
      );
      expect(catalog.styleNames, ['Dark']);
      expect(catalog.droppedStyleCount, 3);
    });

    test('merge same repo sums dropped, other repo refused', () {
      final a = parse(
        catalogJson(scripts: [script(), script(id: 'bad')]),
      );
      final b = parse(
        catalogJson(scripts: [script(id: 102, fileName: 'Lain')]),
      );
      final merged = mergeShosetsuCatalogs([a, b]);
      expect(merged.entries, hasLength(2));
      expect(merged.droppedCount, 1);
      final other = parse(
        catalogJson(scripts: [script(id: 999, fileName: 'X')]),
        repositoryUrl: 'https://example.com/other-repo/',
      );
      expect(
        () => mergeShosetsuCatalogs([a, other]),
        throwsArgumentError,
      );
      expect(
        () => mergeShosetsuCatalogs([a, a]),
        throwsA(isA<ShosetsuCatalogException>()),
      );
    });

    test('gate precedes search for kids/incognito/unloaded', () {
      final catalog = parse(
        catalogJson(scripts: [script(extra: {'isNsfw': false})]),
      );
      for (final context in [
        ctx(isKids: true),
        ctx(isIncognito: true),
        ctx(identityLoaded: false),
      ]) {
        expect(visibleShosetsuEntries(catalog, context), isEmpty);
        expect(
          () => planShosetsuInstall(
            catalog,
            'sho:tidak-ada',
            context,
            explicitUserChoice: true,
            unverifiedLabelAcknowledged: true,
          ),
          throwsA(
            isA<ShosetsuInstallPlanException>().having(
              (e) => e.reject,
              'reject',
              ShosetsuInstallPlanReject.gateBlocked,
            ),
          ),
        );
      }
    });

    test('plan needs explicit choice, ack, adult toggle', () {
      final catalog = parse(catalogJson(scripts: [script()]));
      ShosetsuInstallPlan plan(
        HutatsuPluginGateContext context, {
        bool choice = true,
        bool ack = true,
      }) => planShosetsuInstall(
        catalog,
        'sho:101',
        context,
        explicitUserChoice: choice,
        unverifiedLabelAcknowledged: ack,
      );
      expect(
        () => plan(ctx()),
        throwsA(
          isA<ShosetsuInstallPlanException>().having(
            (e) => e.reject,
            'reject',
            ShosetsuInstallPlanReject.nsfwNeedsAdultToggle,
          ),
        ),
      );
      expect(
        () => plan(ctx(adultToggle18: true), choice: false),
        throwsA(
          isA<ShosetsuInstallPlanException>().having(
            (e) => e.reject,
            'reject',
            ShosetsuInstallPlanReject.explicitChoiceRequired,
          ),
        ),
      );
      expect(
        () => plan(ctx(adultToggle18: true), ack: false),
        throwsA(
          isA<ShosetsuInstallPlanException>().having(
            (e) => e.reject,
            'reject',
            ShosetsuInstallPlanReject.unverifiedLabelNotAcknowledged,
          ),
        ),
      );
    });

    test('plan is immutable community, weak md5 honest', () {
      final catalog = parse(
        catalogJson(
          libraries: [
            {'name': 'Madara', 'version': '2.0.0'},
          ],
          scripts: [
            script(extra: {'isNsfw': false, 'dep': ['Madara']}),
          ],
        ),
      );
      final plan = planShosetsuInstall(
        catalog,
        'sho:101',
        ctx(),
        explicitUserChoice: true,
        unverifiedLabelAcknowledged: true,
      );
      expect(plan.automatic, isFalse);
      expect(plan.verified, isFalse);
      expect(plan.executionAllowed, isFalse);
      expect(plan.requiresSandboxGate, isTrue);
      expect(plan.capabilityDeclared, isFalse);
      expect(plan.integrityIsWeakOrAbsent, isTrue);
      expect(plan.declaredMd5, md5Fixture);
      expect(plan.libraries.single.name, 'Madara');
      expect(
        () => plan.libraries.add(plan.libraries.single),
        throwsUnsupportedError,
      );
      expect(
        () => catalog.entries.add(catalog.entries.single),
        throwsUnsupportedError,
      );
    });

    test('unicode-dot blacklist icon and repo fragment drop', () {
      final catalog = parse(
        catalogJson(
          scripts: [
            script(
              extra: {
                'imageURL': 'https://animeindo\u3002cloud/icon.png',
              },
            ),
          ],
        ),
      );
      expect(catalog.entries, isEmpty);
      expect(catalog.droppedCount, 1);
      expect(
        () => parse(
          catalogJson(),
          repositoryUrl: 'https://example.com/repo/#frag',
        ),
        throwsA(isA<ShosetsuCatalogException>()),
      );
    });

    test('library hash alias conflict and url query drop', () {
      final catalog = parse(
        catalogJson(
          libraries: [
            {
              'name': 'A',
              'version': '1.0.0',
              'hash': shaFixture,
              'sha256': 'f' * 64,
              'entrySha256': 'b' * 64,
            },
            {
              'name': 'B',
              'version': '1.0.0',
              'url': 'https://cdn.example.com/lib/B.lua?v=2',
            },
          ],
          scripts: [script()],
        ),
      );
      expect(catalog.libraries, isEmpty);
      expect(catalog.droppedLibraryCount, 2);
      expect(catalog.entries, hasLength(1));
    });

    test('script count cap rejects whole catalog', () {
      final many = [
        for (var i = 0; i < 5001; i++)
          script(id: i + 1, fileName: 'S$i'),
      ];
      expect(
        () => parse(catalogJson(scripts: many)),
        throwsA(
          isA<ShosetsuCatalogException>().having(
            (e) => e.reject,
            'reject',
            ShosetsuCatalogReject.tooManyEntries,
          ),
        ),
      );
    });

    test('kids with adult toggle still gate-blocked', () {
      final catalog = parse(
        catalogJson(scripts: [script(extra: {'isNsfw': false})]),
      );
      final context = ctx(isKids: true, adultToggle18: true);
      expect(visibleShosetsuEntries(catalog, context), isEmpty);
    });

    test('lang normalized, libVer optional empty undeclared', () {
      final catalog = parse(
        catalogJson(
          scripts: [
            script(lang: 'PT-BR', extra: {'libVer': ''}),
          ],
        ),
      );
      final entry = catalog.entries.single;
      expect(entry.lang, 'pt-br');
      expect(entry.libVersion, isNull);
      expect(entry.codeUrl, '${repo}src/pt-br/ContohNovel.lua');
    });
  });
}
