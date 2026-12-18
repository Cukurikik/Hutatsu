import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/extension_adapter/aniyomi_mihon_catalog.dart';

const _base = 'https://raw.githubusercontent.com/example/repo/main';
final _fingerprint = 'a' * 64;
final _otherFingerprint = 'b' * 64;

AniyomiMihonCatalogResult _parse(
  Object? body, {
  String base = _base,
  AniyomiMihonEcosystem ecosystem = AniyomiMihonEcosystem.aniyomi,
}) {
  final bytes = body is List<int> ? body : utf8.encode('$body');
  return aniyomiMihonParseCatalog(
    bytes,
    ecosystem: ecosystem,
    repoBaseUrl: base,
  );
}

AniyomiMihonCatalog _ok(Object? body, {String base = _base}) {
  final result = _parse(body, base: base);
  expect(result, isA<AniyomiMihonCatalogOk>());
  return (result as AniyomiMihonCatalogOk).catalog;
}

Map<String, Object?> _legacy({
  String pkg = 'eu.kanade.tachiyomi.animeextension.en.example',
  Object? nsfw = 0,
  bool includeNsfw = true,
  Map<String, Object?> extra = const {},
}) {
  return {
    'name': 'Example',
    'pkg': pkg,
    'apk': 'example-v1.0.apk',
    'lang': 'en',
    'code': 3,
    'version': '1.0.3',
    if (includeNsfw) 'nsfw': nsfw,
    'sources': [
      {
        'id': 123,
        'lang': 'en',
        'name': 'Example',
        'baseUrl': 'https://example.com',
      },
    ],
    ...extra,
  };
}

const _adult = AniyomiMihonGateContext(
  identityLoaded: true,
  isKids: false,
  isIncognito: false,
  adultToggle18: true,
);
const _noAdult = AniyomiMihonGateContext(
  identityLoaded: true,
  isKids: false,
  isIncognito: false,
  adultToggle18: false,
);

void main() {
  group('legacy index.min.json', () {
    test('parses strict entry, derives apk/icon, keeps hash+signer', () {
      final catalog = _ok(jsonEncode([
        _legacy(extra: {
          'signingKey': _fingerprint,
          'sha256': _otherFingerprint,
        }),
      ]));
      expect(catalog.droppedCount, 0);
      final entry = catalog.entries.single;
      expect(entry.apkUrl, '$_base/apk/example-v1.0.apk');
      expect(entry.iconUrl, contains('/icon/eu.kanade.'));
      expect(entry.nsfw, isFalse);
      expect(entry.signingKey.value, _fingerprint);
      expect(entry.apkHash.value, _otherFingerprint);
      expect(entry.sources.single.homeUrl, 'https://example.com/');
    });

    test('missing or malformed nsfw is fail-closed NSFW', () {
      final catalog = _ok(jsonEncode([
        _legacy(pkg: 'com.example.a', includeNsfw: false),
        _legacy(pkg: 'com.example.b', nsfw: 'yes'),
        _legacy(pkg: 'com.example.c', nsfw: 1),
        _legacy(pkg: 'com.example.d'),
      ]));
      expect(
        catalog.entries.map((e) => e.nsfw),
        [true, true, true, false],
      );
      final visible = aniyomiMihonVisibleEntries(catalog, _noAdult);
      expect(visible.entries.map((e) => e.pkg), ['com.example.d']);
      expect(
        aniyomiMihonVisibleEntries(catalog, _adult).entries,
        hasLength(4),
      );
    });

    test('unknown field, traversal apk, bad pkg, official claim dropped', () {
      final catalog = _ok(jsonEncode([
        _legacy(pkg: 'com.example.a', extra: {'surprise': 1}),
        _legacy(pkg: 'com.example.b', extra: {})..['apk'] = '../evil.apk',
        _legacy(pkg: 'Not A Package'),
        _legacy(pkg: 'com.example.c')..['name'] = 'Hutatsu Official X',
        _legacy(pkg: 'com.example.good'),
      ]));
      expect(catalog.entries.map((e) => e.pkg), ['com.example.good']);
      expect(catalog.droppedCount, 4);
    });

    test('blacklist source/apk hosts dropped incl subdomain variant', () {
      final a = _legacy(pkg: 'com.example.a');
      (a['sources'] as List).first['baseUrl'] =
          'https://sub.animeindo.cloud./x';
      final b = _legacy(pkg: 'com.example.b');
      (b['sources'] as List).first['baseUrl'] = 'https://myanimeku.com';
      final catalog = _ok(jsonEncode([a, b, _legacy(pkg: 'com.example.c')]));
      expect(catalog.entries.map((e) => e.pkg), ['com.example.c']);
      expect(catalog.droppedCount, 2);
    });

    test('malformed or disagreeing integrity fields drop entry', () {
      final catalog = _ok(jsonEncode([
        _legacy(pkg: 'com.example.a', extra: {'signingKey': 'xyz'}),
        _legacy(pkg: 'com.example.b', extra: {
          'sha256': _fingerprint,
          'hash': _otherFingerprint,
        }),
        _legacy(pkg: 'com.example.c', extra: {
          'sha256': _fingerprint,
          'checksum': _fingerprint,
        }),
      ]));
      expect(catalog.entries.map((e) => e.pkg), ['com.example.c']);
      expect(catalog.droppedCount, 2);
    });

    test('duplicate source id inside entry drops it', () {
      final entry = _legacy();
      (entry['sources'] as List).add({
        'id': 123,
        'lang': 'id',
        'name': 'Lain',
        'baseUrl': 'https://lain.example.com',
      });
      final catalog = _ok(jsonEncode([entry]));
      expect(catalog.entries, isEmpty);
      expect(catalog.droppedCount, 1);
    });
  });

  group('modern index.json', () {
    Map<String, Object?> modern({Object? warning = 'CONTENT_WARNING_SAFE'}) {
      return {
        'name': 'Example Repo',
        'badgeLabel': 'EX',
        'signingKey': _fingerprint,
        'extensionList': {
          'extensions': [
            {
              'name': 'Manga Example',
              'packageName': 'eu.kanade.tachiyomi.extension.en.example',
              'versionName': '1.4.5',
              'versionCode': '45',
              'contentWarning': ?warning,
              'resources': {
                'apkUrl':
                    'https://github.com/example/repo/releases/download/v1/example-v1.4.5.apk',
                'iconUrl': 'https://example.com/icon.png',
              },
              'sources': [
                {
                  'id': '9876543210',
                  'language': 'en',
                  'name': 'Manga Example',
                  'homeUrl': 'https://example.com',
                },
              ],
            },
          ],
        },
      };
    }

    test('parses, inherits repo signer, absolute apk url kept', () {
      final catalog = _ok(
        jsonEncode(modern()),
        base: '$_base/index.json',
      );
      expect(catalog.repoBaseUrl, _base);
      expect(catalog.repoName, 'Example Repo');
      final entry = catalog.entries.single;
      expect(entry.versionCode, 45);
      expect(entry.signingKey.value, _fingerprint);
      expect(entry.apkFileName, 'example-v1.4.5.apk');
      expect(entry.nsfw, isFalse);
    });

    test('MIXED and missing warning are NSFW fail-closed', () {
      for (final warning in ['CONTENT_WARNING_MIXED', null, 0, '???']) {
        final catalog = _ok(jsonEncode(modern(warning: warning)));
        expect(catalog.entries.single.nsfw, isTrue, reason: '$warning');
      }
    });

    test('malformed repo signingKey rejects whole catalog', () {
      final body = modern()..['signingKey'] = 'not-a-fingerprint';
      final result = _parse(jsonEncode(body));
      expect(
        (result as AniyomiMihonCatalogRejected).reason,
        AniyomiMihonCatalogReject.malformedRepoSigningKey,
      );
    });

    test('entry signer conflicting with repo signer drops entry', () {
      final body = modern();
      final extensions =
          ((body['extensionList'] as Map)['extensions'] as List);
      (extensions.first as Map)['signingKey'] = _otherFingerprint;
      final catalog = _ok(jsonEncode(body));
      expect(catalog.entries, isEmpty);
      expect(catalog.droppedCount, 1);
    });

    test('unknown top-level field rejects schema', () {
      final body = modern()..['surprise'] = true;
      final result = _parse(jsonEncode(body));
      expect(
        (result as AniyomiMihonCatalogRejected).reason,
        AniyomiMihonCatalogReject.schema,
      );
    });
  });

  group('whole-catalog rejects', () {
    test('duplicate package rejects, never picks one', () {
      final result = _parse(jsonEncode([_legacy(), _legacy()]));
      expect(
        (result as AniyomiMihonCatalogRejected).reason,
        AniyomiMihonCatalogReject.duplicatePackage,
      );
    });

    test('duplicate JSON key incl escape rejected', () {
      const raw = '[{"name":"A","na\\u006de":"B"}]';
      final result = _parse(raw);
      expect(
        (result as AniyomiMihonCatalogRejected).reason,
        AniyomiMihonCatalogReject.duplicateKey,
      );
    });

    test('oversize, invalid utf8, malformed json rejected', () {
      expect(
        (_parse(List.filled(aniyomiMihonMaxIndexBytes + 1, 0x20))
                as AniyomiMihonCatalogRejected)
            .reason,
        AniyomiMihonCatalogReject.tooLarge,
      );
      expect(
        (_parse([0xff, 0xfe]) as AniyomiMihonCatalogRejected).reason,
        AniyomiMihonCatalogReject.invalidUtf8,
      );
      expect(
        (_parse('[{"name":}]') as AniyomiMihonCatalogRejected).reason,
        AniyomiMihonCatalogReject.malformedJson,
      );
    });

    test('blacklist and non-https repo bases rejected distinctly', () {
      expect(
        (_parse('[]', base: 'https://animeindo.cloud/repo')
                as AniyomiMihonCatalogRejected)
            .reason,
        AniyomiMihonCatalogReject.repoBlacklisted,
      );
      expect(
        (_parse('[]', base: 'http://example.com/repo')
                as AniyomiMihonCatalogRejected)
            .reason,
        AniyomiMihonCatalogReject.repoUrlInvalid,
      );
      expect(
        (_parse('[]', base: 'https://127.0.0.1/repo')
                as AniyomiMihonCatalogRejected)
            .reason,
        AniyomiMihonCatalogReject.repoUrlInvalid,
      );
    });

    test('too many entries rejected before parsing entries', () {
      final many = List.filled(aniyomiMihonMaxEntries + 1, _legacy());
      final result = _parse(jsonEncode(many));
      expect(
        (result as AniyomiMihonCatalogRejected).reason,
        AniyomiMihonCatalogReject.tooManyEntries,
      );
    });
  });

  group('gate + community install plan', () {
    AniyomiMihonCatalog catalog() => _ok(jsonEncode([
          _legacy(pkg: 'com.example.safe'),
          _legacy(pkg: 'com.example.adult', nsfw: 1),
        ]));

    test('kids/incognito/unloaded hide everything, block plan first', () {
      for (final context in const [
        AniyomiMihonGateContext(
          identityLoaded: false,
          isKids: false,
          isIncognito: false,
          adultToggle18: true,
        ),
        AniyomiMihonGateContext(
          identityLoaded: true,
          isKids: true,
          isIncognito: false,
          adultToggle18: true,
        ),
        AniyomiMihonGateContext(
          identityLoaded: true,
          isKids: false,
          isIncognito: true,
          adultToggle18: true,
        ),
      ]) {
        final visible = aniyomiMihonVisibleEntries(catalog(), context);
        expect(visible.entries, isEmpty);
        expect(visible.block, isNotNull);
        final plan = aniyomiMihonPlanCommunityInstall(
          catalog(),
          pkg: 'com.example.safe',
          context: context,
          userSelected: true,
          acknowledgedUnverified: true,
        );
        expect(plan, isA<AniyomiMihonPlanBlocked>());
      }
    });

    test('plan requires explicit selection + unverified acknowledgement', () {
      final noSelect = aniyomiMihonPlanCommunityInstall(
        catalog(),
        pkg: 'com.example.safe',
        context: _adult,
        userSelected: false,
        acknowledgedUnverified: true,
      );
      expect(
        (noSelect as AniyomiMihonPlanBlocked).reason,
        AniyomiMihonGateBlock.notUserSelected,
      );
      final noAck = aniyomiMihonPlanCommunityInstall(
        catalog(),
        pkg: 'com.example.safe',
        context: _adult,
        userSelected: true,
        acknowledgedUnverified: false,
      );
      expect(
        (noAck as AniyomiMihonPlanBlocked).reason,
        AniyomiMihonGateBlock.unverifiedNotAcknowledged,
      );
    });

    test('nsfw plan blocked without toggle, allowed plan is inert', () {
      final blocked = aniyomiMihonPlanCommunityInstall(
        catalog(),
        pkg: 'com.example.adult',
        context: _noAdult,
        userSelected: true,
        acknowledgedUnverified: true,
      );
      expect(
        (blocked as AniyomiMihonPlanBlocked).reason,
        AniyomiMihonGateBlock.nsfwNeedsAdultToggle,
      );
      final ok = aniyomiMihonPlanCommunityInstall(
        catalog(),
        pkg: 'com.example.adult',
        context: _adult,
        userSelected: true,
        acknowledgedUnverified: true,
      );
      final plan = (ok as AniyomiMihonPlanOk).plan;
      expect(plan.automatic, isFalse);
      expect(plan.verified, isFalse);
      expect(plan.requiresDexGate, isTrue);
      expect(plan.executionAllowed, isFalse);
      expect(plan.apkUrl, endsWith('/apk/example-v1.0.apk'));
    });

    test('unknown package blocked without leaking entries', () {
      final result = aniyomiMihonPlanCommunityInstall(
        catalog(),
        pkg: 'com.example.missing',
        context: _adult,
        userSelected: true,
        acknowledgedUnverified: true,
      );
      expect(
        (result as AniyomiMihonPlanBlocked).reason,
        AniyomiMihonGateBlock.entryNotFound,
      );
    });
  });
}
