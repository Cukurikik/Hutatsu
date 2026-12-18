import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/extension_adapter/mangayomi_lnreader_catalog.dart';

const _mgRepo =
    'https://raw.githubusercontent.com/example/mg/main/index.json';
const _lnRepo =
    'https://raw.githubusercontent.com/example/ln/plugins/v3.0.0/.dist/plugins.min.json';

Map<String, Object?> _mg({
  Object? id = 12345,
  String lang = 'en',
  Map<String, Object?> extra = const {},
  bool includeNsfw = true,
}) {
  return {
    'name': 'Example Source',
    'lang': lang,
    'id': id,
    'baseUrl': 'https://example.com',
    'apiUrl': '',
    'iconUrl': 'https://example.com/icon.png',
    'typeSource': 'single',
    'itemType': 0,
    'version': '0.1.0',
    'pkgPath': 'manga/src/en/example/example.js',
    'notes': '',
    'sourceCodeUrl':
        'https://raw.githubusercontent.com/example/mg/main/manga/src/en/example/example.js',
    if (includeNsfw) 'isNsfw': false,
    'hasCloudflare': false,
    'dateFormat': '',
    'dateFormatLocale': '',
    'additionalParams': '',
    'appMinVerReq': '0.5.0',
    ...extra,
  };
}

Map<String, Object?> _ln({
  String id = 'example-novel',
  Map<String, Object?> extra = const {},
}) {
  return {
    'id': id,
    'name': 'Example Novel',
    'site': 'https://novels.example.com',
    'lang': 'English',
    'version': '1.2.3',
    'url':
        'https://raw.githubusercontent.com/example/ln/main/plugins/english/$id.js',
    'iconUrl': 'https://novels.example.com/icon.png',
    ...extra,
  };
}

MangayomiCatalog _mgOk(Object? body, {String repo = _mgRepo}) {
  final bytes = body is List<int> ? body : utf8.encode(jsonEncode(body));
  final result = mangayomiParseIndex(bytes, repoUrl: repo);
  expect(result, isA<MangayomiCatalogOk>());
  return (result as MangayomiCatalogOk).catalog;
}

MangayomiLnReaderCatalogReject _mgReject(
  Object? body, {
  String repo = _mgRepo,
}) {
  final bytes = body is List<int> ? body : utf8.encode(jsonEncode(body));
  final result = mangayomiParseIndex(bytes, repoUrl: repo);
  expect(result, isA<MangayomiCatalogRejected>());
  return (result as MangayomiCatalogRejected).reason;
}

LnReaderCatalog _lnOk(Object? body, {String repo = _lnRepo}) {
  final bytes = body is List<int> ? body : utf8.encode(jsonEncode(body));
  final result = lnReaderParsePlugins(bytes, repoUrl: repo);
  expect(result, isA<LnReaderCatalogOk>());
  return (result as LnReaderCatalogOk).catalog;
}

MangayomiLnReaderCatalogReject _lnReject(
  Object? body, {
  String repo = _lnRepo,
}) {
  final bytes = body is List<int> ? body : utf8.encode(jsonEncode(body));
  final result = lnReaderParsePlugins(bytes, repoUrl: repo);
  expect(result, isA<LnReaderCatalogRejected>());
  return (result as LnReaderCatalogRejected).reason;
}

const _adult = MangayomiLnReaderGateContext(
  identityLoaded: true,
  isKids: false,
  isIncognito: false,
  adultToggle18: true,
);
const _noAdult = MangayomiLnReaderGateContext(
  identityLoaded: true,
  isKids: false,
  isIncognito: false,
  adultToggle18: false,
);

void main() {
  group('Mangayomi index', () {
    test('parses strict entry, normalizes lang and empty optionals', () {
      final catalog = _mgOk([
        _mg(lang: 'PT-BR', extra: {'itemType': 1}),
      ]);
      expect(catalog.droppedCount, 0);
      final entry = catalog.entries.single;
      expect(entry.id, '12345');
      expect(entry.lang, 'pt-br');
      expect(entry.itemType, MangayomiItemType.anime);
      expect(entry.apiUrl, isNull);
      expect(entry.notes, isNull);
      expect(entry.dateFormat, isNull);
      expect(entry.nsfw, isFalse);
      expect(entry.appMinVerReq, '0.5.0');
    });

    test('duplicate id+lang rejects whole, incl int/string and case', () {
      expect(
        _mgReject([_mg(), _mg(id: '12345')]),
        MangayomiLnReaderCatalogReject.duplicateIdentity,
      );
      expect(
        _mgReject([_mg(lang: 'en'), _mg(lang: 'EN')]),
        MangayomiLnReaderCatalogReject.duplicateIdentity,
      );
      // Same id, different lang is a different identity.
      expect(_mgOk([_mg(), _mg(lang: 'id')]).entries, hasLength(2));
    });

    test('nsfw fail-closed: only explicit false is clean', () {
      final catalog = _mgOk([
        _mg(id: 1, includeNsfw: false),
        _mg(id: 2, extra: {'isNsfw': true}),
        _mg(id: 3, extra: {'isNsfw': 'false'}),
        _mg(id: 4),
      ]);
      expect(
        catalog.entries.map((e) => e.nsfw),
        [true, true, true, false],
      );
      expect(mangayomiVisibleEntries(catalog, _noAdult).entries,
          hasLength(1));
      expect(mangayomiVisibleEntries(catalog, _adult).entries,
          hasLength(4));
    });

    test('broken entries dropped with honest count, not whole catalog',
        () {
      final catalog = _mgOk([
        _mg(),
        _mg(id: 2, extra: {'unknownKey': 1}),
        _mg(id: 3, extra: {'itemType': 3}),
        _mg(id: 4, extra: {'itemType': '0'}),
        _mg(id: 5, extra: {'typeSource': 'weird'}),
        _mg(id: 6, extra: {'version': 'v1.2.3'}),
        _mg(id: 7, extra: {'version': '01.2.3'}),
        _mg(id: 8, extra: {'hasCloudflare': 'yes'}),
        'not-a-map',
      ]);
      expect(catalog.entries, hasLength(1));
      expect(catalog.droppedCount, 8);
    });

    test('pkgPath traversal and unsafe shapes dropped', () {
      for (final pkgPath in [
        '../evil.js',
        'manga/../../evil.js',
        '/abs/evil.js',
        r'manga\src\evil.js',
        'manga/src/%2e%2e/evil.js',
        'manga/src/en/example/example.exe',
        'example.js',
        'https://example.com/evil.js',
      ]) {
        final catalog = _mgOk([_mg(extra: {'pkgPath': pkgPath})]);
        expect(catalog.entries, isEmpty, reason: pkgPath);
        expect(catalog.droppedCount, 1, reason: pkgPath);
      }
      final dart = _mgOk([
        _mg(extra: {'pkgPath': 'manga/src/en/example/example.dart'}),
      ]);
      expect(dart.entries, hasLength(1));
    });

    test('blacklist and private hosts refused in every url', () {
      for (final extra in [
        {'baseUrl': 'https://animeindo.cloud'},
        {'baseUrl': 'https://sub.myanimeku.com'},
        {'apiUrl': 'https://myanimeku.com./api'},
        {'iconUrl': 'https://cdn.animeindo.cloud/i.png'},
        {
          'sourceCodeUrl':
              'https://animeindo.cloud/x.js',
        },
        {'baseUrl': 'https://127.0.0.1'},
        {'baseUrl': 'https://192.168.1.10'},
        {'baseUrl': 'http://example.com'},
        {'iconUrl': 'https://example.com/i.png?token=abc'},
        {
          'sourceCodeUrl':
              'https://raw.githubusercontent.com/e/m/main/x.js?x=1',
        },
      ]) {
        final catalog = _mgOk([_mg(extra: extra)]);
        expect(catalog.entries, isEmpty, reason: '$extra');
      }
    });

    test('repo url blacklist label is honest vs private', () {
      expect(
        _mgReject([], repo: 'https://animeindo.cloud/index.json'),
        MangayomiLnReaderCatalogReject.repoBlacklisted,
      );
      expect(
        _mgReject([], repo: 'https://10.0.0.5/index.json'),
        MangayomiLnReaderCatalogReject.repoUrlInvalid,
      );
      expect(
        _mgReject([], repo: 'https://example.com/index.json?token=x'),
        MangayomiLnReaderCatalogReject.repoUrlInvalid,
      );
    });

    test('name with bidi, zero-width or official claim dropped', () {
      for (final name in [
        'Evil\u202ename',
        'Evil\u200bname',
        'Hutatsu Official Source',
        'Sumber Resmi Hutatsu',
        '',
      ]) {
        final catalog = _mgOk([_mg(extra: {'name': name})]);
        expect(catalog.entries, isEmpty, reason: name);
      }
    });

    test('merge same repo sums dropped, duplicate rejects', () {
      final a = _mgOk([_mg(), _mg(id: 9, extra: {'itemType': 9})]);
      final b = _mgOk([_mg(id: 2, lang: 'id')]);
      final merged = mangayomiMergeCatalogs([a, b]);
      expect(merged, isA<MangayomiCatalogOk>());
      final catalog = (merged as MangayomiCatalogOk).catalog;
      expect(catalog.entries, hasLength(2));
      expect(catalog.droppedCount, 1);
      expect(
        mangayomiMergeCatalogs([a, a]),
        isA<MangayomiCatalogRejected>(),
      );
      final other = _mgOk(
        [_mg(id: 3)],
        repo: 'https://example.com/other/index.json',
      );
      final rejected = mangayomiMergeCatalogs([a, other]);
      expect(
        (rejected as MangayomiCatalogRejected).reason,
        MangayomiLnReaderCatalogReject.schema,
      );
    });
  });

  group('LNReader plugins', () {
    test('parses strict entry, normalizes language names and codes', () {
      final catalog = _lnOk([
        _ln(),
        _ln(id: 'b', extra: {'lang': 'Brazilian Portuguese'}),
        _ln(id: 'c', extra: {'lang': 'EN'}),
      ]);
      expect(catalog.entries.map((e) => e.lang), [
        'english',
        'brazilian-portuguese',
        'en',
      ]);
      expect(catalog.droppedCount, 0);
    });

    test('no nsfw signal is nsfw; explicit false clean; conflict nsfw',
        () {
      final catalog = _lnOk([
        _ln(id: 'a'),
        _ln(id: 'b', extra: {'isNsfw': false}),
        _ln(id: 'c', extra: {'isNsfw': false, 'nsfw': true}),
        _ln(id: 'd', extra: {'nsfw': 'false'}),
      ]);
      expect(catalog.entries.map((e) => e.nsfw), [
        true,
        false,
        true,
        true,
      ]);
      expect(lnReaderVisibleEntries(catalog, _noAdult).entries,
          hasLength(1));
    });

    test('duplicate id case variant or plugin url rejects whole', () {
      expect(
        _lnReject([_ln(id: 'Example'), _ln(id: 'example')]),
        MangayomiLnReaderCatalogReject.duplicateIdentity,
      );
      final sameUrl = _ln(id: 'other');
      sameUrl['url'] = _ln()['url'];
      expect(
        _lnReject([_ln(), sameUrl]),
        MangayomiLnReaderCatalogReject.duplicateIdentity,
      );
    });

    test('plugin url must be safe js, blacklist everywhere', () {
      for (final extra in [
        {'url': 'https://example.com/plugin.dart'},
        {'url': 'https://example.com/plugin.js?token=x'},
        {'url': 'https://animeindo.cloud/plugin.js'},
        {'site': 'https://sub.myanimeku.com'},
        {'iconUrl': 'https://myanimeku.com/i.png'},
        {'customJS': 'https://animeindo.cloud/x.js'},
        {'customCSS': 'https://example.com/x.js'},
        {'version': '1'},
        {'lang': 'English!!'},
        {'unknown': true},
      ]) {
        final catalog = _lnOk([_ln(extra: extra)]);
        expect(catalog.entries, isEmpty, reason: '$extra');
        expect(catalog.droppedCount, 1, reason: '$extra');
      }
    });

    test('customJS/customCSS bool and url shapes', () {
      final catalog = _lnOk([
        _ln(
          extra: {
            'customJS': true,
            'customCSS': 'https://example.com/theme.css',
          },
        ),
        _ln(id: 'b', extra: {'customJS': false, 'customCSS': ''}),
      ]);
      expect(catalog.entries[0].customJs, '');
      expect(catalog.entries[0].customCss, 'https://example.com/theme.css');
      expect(catalog.entries[1].customJs, isNull);
      expect(catalog.entries[1].customCss, isNull);
    });

    test('merge duplicate rejects, dropped summed', () {
      final a = _lnOk([_ln(), _ln(id: 'x', extra: {'version': 'bad'})]);
      final b = _lnOk([_ln(id: 'y')]);
      final merged = lnReaderMergeCatalogs([a, b]);
      final catalog = (merged as LnReaderCatalogOk).catalog;
      expect(catalog.entries, hasLength(2));
      expect(catalog.droppedCount, 1);
      expect(lnReaderMergeCatalogs([a, a]), isA<LnReaderCatalogRejected>());
    });
  });

  group('strict bytes shared', () {
    test('duplicate json keys rejected from raw text incl escape', () {
      final dup = utf8.encode('[{"name":"a","name":"b"}]');
      expect(
        _mgReject(dup),
        MangayomiLnReaderCatalogReject.duplicateKey,
      );
      final escaped = utf8.encode(r'[{"name":"a","n\u0061me":"b"}]');
      expect(
        _lnReject(escaped),
        MangayomiLnReaderCatalogReject.duplicateKey,
      );
    });

    test('too large, invalid utf8, malformed, schema, too many', () {
      expect(
        _mgReject(List.filled(mangayomiLnReaderMaxIndexBytes + 1, 0x20)),
        MangayomiLnReaderCatalogReject.tooLarge,
      );
      expect(
        _lnReject([0xff, 0xfe, 0x5b]),
        MangayomiLnReaderCatalogReject.invalidUtf8,
      );
      expect(
        _mgReject(utf8.encode('[{"name":]')),
        MangayomiLnReaderCatalogReject.malformedJson,
      );
      expect(
        _lnReject({'not': 'a list'}),
        MangayomiLnReaderCatalogReject.schema,
      );
      expect(
        _mgReject(List.filled(mangayomiLnReaderMaxEntries + 1, null)),
        MangayomiLnReaderCatalogReject.tooManyEntries,
      );
    });
  });

  group('gate and community plan', () {
    test('profile gate precedes search for both formats', () {
      final mg = _mgOk([_mg()]);
      final ln = _lnOk([_ln(extra: {'isNsfw': false})]);
      for (final context in [
        const MangayomiLnReaderGateContext(
          identityLoaded: false,
          isKids: false,
          isIncognito: false,
          adultToggle18: true,
        ),
        const MangayomiLnReaderGateContext(
          identityLoaded: true,
          isKids: true,
          isIncognito: false,
          adultToggle18: true,
        ),
        const MangayomiLnReaderGateContext(
          identityLoaded: true,
          isKids: false,
          isIncognito: true,
          adultToggle18: true,
        ),
      ]) {
        expect(mangayomiVisibleEntries(mg, context).entries, isEmpty);
        expect(lnReaderVisibleEntries(ln, context).entries, isEmpty);
        final mgPlan = mangayomiPlanCommunityInstall(
          mg,
          id: 'missing',
          lang: 'en',
          context: context,
          userSelected: false,
          acknowledgedUnverified: false,
        );
        expect(mgPlan, isA<MangayomiPlanBlocked>());
        expect(
          (mgPlan as MangayomiPlanBlocked).reason,
          context.profileBlock,
        );
        final lnPlan = lnReaderPlanCommunityInstall(
          ln,
          id: 'missing',
          context: context,
          userSelected: false,
          acknowledgedUnverified: false,
        );
        expect(
          (lnPlan as LnReaderPlanBlocked).reason,
          context.profileBlock,
        );
      }
    });

    test('plan needs explicit selection and unverified ack', () {
      final mg = _mgOk([_mg()]);
      MangayomiLnReaderGateBlock? block({
        bool selected = true,
        bool ack = true,
        String id = '12345',
      }) {
        final result = mangayomiPlanCommunityInstall(
          mg,
          id: id,
          lang: 'en',
          context: _noAdult,
          userSelected: selected,
          acknowledgedUnverified: ack,
        );
        return result is MangayomiPlanBlocked ? result.reason : null;
      }

      expect(block(selected: false),
          MangayomiLnReaderGateBlock.notUserSelected);
      expect(block(ack: false),
          MangayomiLnReaderGateBlock.unverifiedNotAcknowledged);
      expect(block(id: 'nope'),
          MangayomiLnReaderGateBlock.entryNotFound);
      expect(block(), isNull);
    });

    test('mangayomi plan immutable community sandbox flags', () {
      final mg = _mgOk([_mg()]);
      final result = mangayomiPlanCommunityInstall(
        mg,
        id: '12345',
        lang: 'EN',
        context: _noAdult,
        userSelected: true,
        acknowledgedUnverified: true,
      );
      final plan = (result as MangayomiPlanOk).plan;
      expect(plan.automatic, isFalse);
      expect(plan.verified, isFalse);
      expect(plan.requiresSandboxGate, isTrue);
      expect(plan.executionAllowed, isFalse);
      expect(plan.capabilityDeclared, isFalse);
      expect(plan.pkgPath, 'manga/src/en/example/example.js');
    });

    test('lnreader nsfw plan blocked without toggle, ok with', () {
      final ln = _lnOk([_ln()]);
      final blocked = lnReaderPlanCommunityInstall(
        ln,
        id: 'example-novel',
        context: _noAdult,
        userSelected: true,
        acknowledgedUnverified: true,
      );
      expect(
        (blocked as LnReaderPlanBlocked).reason,
        MangayomiLnReaderGateBlock.nsfwNeedsAdultToggle,
      );
      final ok = lnReaderPlanCommunityInstall(
        ln,
        id: 'EXAMPLE-NOVEL',
        context: _adult,
        userSelected: true,
        acknowledgedUnverified: true,
      );
      final plan = (ok as LnReaderPlanOk).plan;
      expect(plan.automatic, isFalse);
      expect(plan.verified, isFalse);
      expect(plan.requiresSandboxGate, isTrue);
      expect(plan.executionAllowed, isFalse);
      expect(plan.capabilityDeclared, isFalse);
      expect(plan.nsfw, isTrue);
    });

    test('fragment, user-info and unicode-dot blacklist refused', () {
      for (final extra in [
        {'baseUrl': 'https://example.com/#frag'},
        {'baseUrl': 'https://user:pass@example.com'},
        {'baseUrl': 'https://animeindo\u3002cloud'},
        {'baseUrl': 'https://animeindo.cloud:443'},
        {'iconUrl': 'https://example.com/i.png?%74oken=x'},
      ]) {
        final catalog = _mgOk([_mg(extra: extra)]);
        expect(catalog.entries, isEmpty, reason: '$extra');
      }
      final ln = _lnOk([
        _ln(extra: {'site': 'https://user@example.com'}),
      ]);
      expect(ln.entries, isEmpty);
    });

    test('dateFormatLocale underscore form normalized', () {
      final catalog = _mgOk([
        _mg(extra: {'dateFormat': 'yyyy-MM-dd', 'dateFormatLocale': 'en_US'}),
      ]);
      expect(catalog.entries.single.dateFormatLocale, 'en-us');
    });

    test('catalog entries unmodifiable', () {
      final mg = _mgOk([_mg()]);
      expect(() => mg.entries.clear(), throwsUnsupportedError);
      final ln = _lnOk([_ln()]);
      expect(() => ln.entries.clear(), throwsUnsupportedError);
    });
  });
}
