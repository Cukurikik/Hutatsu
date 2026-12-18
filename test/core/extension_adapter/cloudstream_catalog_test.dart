import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/extension_adapter/cloudstream_catalog.dart';

const _repo = 'https://raw.githubusercontent.com/example/repo/builds/repo.json';
final _fingerprint = 'a' * 64;
final _otherFingerprint = 'b' * 64;

Map<String, Object?> _plugin({
  String internalName = 'ExampleProvider',
  Object? tvTypes = const ['Movie', 'TvSeries'],
  bool includeTvTypes = true,
  Map<String, Object?> extra = const {},
}) {
  return {
    'internalName': internalName,
    'name': 'Example',
    'url':
        'https://raw.githubusercontent.com/example/repo/builds/$internalName.cs3',
    'version': 3,
    'language': 'id',
    if (includeTvTypes) 'tvTypes': tvTypes,
    'status': 1,
    ...extra,
  };
}

CloudStreamCatalog _ok(Object? body, {String repo = _repo}) {
  final bytes = body is List<int> ? body : utf8.encode('$body');
  final result = cloudStreamParsePluginList(bytes, repoUrl: repo);
  expect(result, isA<CloudStreamCatalogOk>());
  return (result as CloudStreamCatalogOk).catalog;
}

CloudStreamCatalogReject _reject(Object? body, {String repo = _repo}) {
  final bytes = body is List<int> ? body : utf8.encode('$body');
  final result = cloudStreamParsePluginList(bytes, repoUrl: repo);
  expect(result, isA<CloudStreamCatalogRejected>());
  return (result as CloudStreamCatalogRejected).reason;
}

const _adult = CloudStreamGateContext(
  identityLoaded: true,
  isKids: false,
  isIncognito: false,
  adultToggle18: true,
);
const _noAdult = CloudStreamGateContext(
  identityLoaded: true,
  isKids: false,
  isIncognito: false,
  adultToggle18: false,
);

void main() {
  group('repo.json manifest', () {
    test('parses strict manifest with plugin lists', () {
      final result = cloudStreamParseRepoManifest(
        utf8.encode(
          jsonEncode({
            'name': 'Example Repo',
            'description': 'Plugins',
            'manifestVersion': 1,
            'pluginLists': [
              'https://raw.githubusercontent.com/example/repo/builds/plugins.json',
            ],
            'iconUrl':
                'https://www.google.com/s2/favicons?domain=example.com&sz=%size%',
          }),
        ),
        repoUrl: _repo,
      );
      expect(result, isA<CloudStreamManifestOk>());
      final manifest = (result as CloudStreamManifestOk).manifest;
      expect(manifest.name, 'Example Repo');
      expect(manifest.pluginListUrls, hasLength(1));
      expect(manifest.iconUrl, contains('sz=%size%'));
    });

    test('blacklist, duplicate, unknown key and empty lists reject', () {
      CloudStreamCatalogReject reason(Map<String, Object?> body) {
        final result = cloudStreamParseRepoManifest(
          utf8.encode(jsonEncode(body)),
          repoUrl: _repo,
        );
        expect(result, isA<CloudStreamManifestRejected>());
        return (result as CloudStreamManifestRejected).reason;
      }

      expect(
        reason({
          'name': 'X',
          'pluginLists': ['https://animeindo.cloud/plugins.json'],
        }),
        CloudStreamCatalogReject.schema,
      );
      expect(
        reason({
          'name': 'X',
          'pluginLists': [
            'https://example.com/plugins.json',
            'https://example.com/plugins.json',
          ],
        }),
        CloudStreamCatalogReject.schema,
      );
      expect(
        reason({
          'name': 'X',
          'pluginLists': ['https://example.com/plugins.json'],
          'surprise': true,
        }),
        CloudStreamCatalogReject.schema,
      );
      expect(
        reason({'name': 'X', 'pluginLists': const []}),
        CloudStreamCatalogReject.schema,
      );
      expect(
        reason({
          'name': 'X',
          'pluginLists': ['https://sub.myanimeku.com/plugins.json'],
        }),
        CloudStreamCatalogReject.schema,
      );
      expect(
        reason({
          'name': 'X',
          'pluginLists': ['https://example.com/plugin.cs3'],
        }),
        CloudStreamCatalogReject.schema,
      );
    });

    test('repo url blacklist label is honest, private is invalid', () {
      final blacklisted = cloudStreamParseRepoManifest(
        utf8.encode('{}'),
        repoUrl: 'https://animeindo.cloud/repo.json',
      );
      expect(
        (blacklisted as CloudStreamManifestRejected).reason,
        CloudStreamCatalogReject.repoBlacklisted,
      );
      final private = cloudStreamParseRepoManifest(
        utf8.encode('{}'),
        repoUrl: 'https://192.168.1.1/repo.json',
      );
      expect(
        (private as CloudStreamManifestRejected).reason,
        CloudStreamCatalogReject.repoUrlInvalid,
      );
    });
  });

  group('plugins.json entries', () {
    test('parses strict entry, keeps hash signer size authors icon', () {
      final catalog = _ok(
        jsonEncode([
          _plugin(
            extra: {
              'authors': ['alice'],
              'description': 'Movies',
              'fileSize': 12345,
              'fileHash': _fingerprint,
              'sha256': _fingerprint,
              'signingKey': _otherFingerprint,
              'iconUrl':
                  'https://www.google.com/s2/favicons?domain=example.com&sz=%size%',
              'jarUrl': 'https://example.com/ExampleProvider.jar',
              'jarFileSize': 999,
              'jarHash': _fingerprint,
              'apiVersion': 1,
            },
          ),
        ]),
      );
      expect(catalog.droppedCount, 0);
      final entry = catalog.entries.single;
      expect(entry.cs3Url, endsWith('/ExampleProvider.cs3'));
      expect(entry.nsfw, isFalse);
      expect(entry.fileHash.value, _fingerprint);
      expect(entry.signingKey.value, _otherFingerprint);
      expect(entry.iconUrl, contains('sz=%size%'));
      expect(entry.authors, ['alice']);
    });

    test('missing empty or NSFW tvTypes is fail-closed NSFW', () {
      final catalog = _ok(
        jsonEncode([
          _plugin(internalName: 'NoTypes', includeTvTypes: false),
          _plugin(internalName: 'EmptyTypes', tvTypes: const []),
          _plugin(internalName: 'Adult', tvTypes: const ['nsfw']),
          _plugin(internalName: 'Clean', tvTypes: const ['Anime']),
        ]),
      );
      expect(catalog.droppedCount, 0);
      final visible = cloudStreamVisibleEntries(catalog, _noAdult);
      expect(visible.entries.map((e) => e.internalName), ['Clean']);
      final adultVisible = cloudStreamVisibleEntries(catalog, _adult);
      expect(adultVisible.entries, hasLength(4));
    });

    test('unknown tvType, unknown field and bad identity drop entry', () {
      final catalog = _ok(
        jsonEncode([
          _plugin(internalName: 'Good'),
          _plugin(internalName: 'BadType', tvTypes: const ['Whatever']),
          _plugin(internalName: 'BadField', extra: {'surprise': 1}),
          _plugin(internalName: '../Traversal'),
          _plugin(internalName: 'Has@At'),
        ]),
      );
      expect(catalog.entries.map((e) => e.internalName), ['Good']);
      expect(catalog.droppedCount, 4);
    });

    test('duplicate identity incl case variant rejects whole catalog', () {
      expect(
        _reject(
          jsonEncode([
            _plugin(internalName: 'Same'),
            _plugin(
              internalName: 'same',
              extra: const {},
            )..['url'] = 'https://example.com/other.cs3',
          ]),
        ),
        CloudStreamCatalogReject.duplicateIdentity,
      );
      expect(
        _reject(
          jsonEncode([
            _plugin(internalName: 'One'),
            _plugin(internalName: 'Two')
              ..['url'] =
                  'https://raw.githubusercontent.com/example/repo/builds/One.cs3',
          ]),
        ),
        CloudStreamCatalogReject.duplicateIdentity,
      );
    });

    test('blacklist cs3 icon jar and credential query drop entry', () {
      final catalog = _ok(
        jsonEncode([
          _plugin(internalName: 'Good'),
          _plugin(internalName: 'BlackCs3')
            ..['url'] = 'https://animeindo.cloud/x.cs3',
          _plugin(
            internalName: 'BlackIcon',
            extra: {'iconUrl': 'https://myanimeku.com/icon.png'},
          ),
          _plugin(
            internalName: 'BlackJar',
            extra: {'jarUrl': 'https://sub.animeindo.cloud/x.jar'},
          ),
          _plugin(internalName: 'CredQuery')
            ..['url'] = 'https://example.com/x.cs3?token=secret',
          _plugin(internalName: 'HttpCs3')
            ..['url'] = 'http://example.com/x.cs3',
          _plugin(internalName: 'NotCs3')
            ..['url'] = 'https://example.com/x.apk',
          _plugin(internalName: 'SignedQuery')
            ..['url'] = 'https://example.com/x.cs3?signature=abc',
        ]),
      );
      expect(catalog.entries.map((e) => e.internalName), ['Good']);
      expect(catalog.droppedCount, 7);
    });

    test('malformed or disagreeing hash signer drops entry', () {
      final catalog = _ok(
        jsonEncode([
          _plugin(internalName: 'Good'),
          _plugin(internalName: 'BadHash', extra: {'fileHash': 'xyz'}),
          _plugin(
            internalName: 'Disagree',
            extra: {'fileHash': _fingerprint, 'sha256': _otherFingerprint},
          ),
          _plugin(internalName: 'BadSigner', extra: {'signer': ''}),
          _plugin(
            internalName: 'SignerDisagree',
            extra: {'signingKey': _fingerprint, 'signer': _otherFingerprint},
          ),
        ]),
      );
      expect(catalog.entries.map((e) => e.internalName), ['Good']);
      expect(catalog.droppedCount, 4);
    });

    test('language case is normalized, not dropped', () {
      final catalog = _ok(
        jsonEncode([
          _plugin(extra: {'language': 'PT-BR'}),
        ]),
      );
      expect(catalog.entries.single.language, 'pt-br');
    });

    test('status 0 kill-switch hides and blocks plan', () {
      final catalog = _ok(
        jsonEncode([
          _plugin(internalName: 'Alive'),
          _plugin(internalName: 'Dead', extra: {'status': 0}),
        ]),
      );
      final visible = cloudStreamVisibleEntries(catalog, _adult);
      expect(visible.entries.map((e) => e.internalName), ['Alive']);
      final plan = cloudStreamPlanCommunityInstall(
        catalog,
        internalName: 'Dead',
        context: _adult,
        userSelected: true,
        acknowledgedUnverified: true,
      );
      expect(
        (plan as CloudStreamPlanBlocked).reason,
        CloudStreamGateBlock.pluginDown,
      );
    });

    test('bad version language size status drop entry', () {
      final catalog = _ok(
        jsonEncode([
          _plugin(internalName: 'Good'),
          _plugin(internalName: 'BadVersion', extra: {'version': 0}),
          _plugin(internalName: 'BadLang', extra: {'language': 'ENGLISH!'}),
          _plugin(
            internalName: 'BadSize',
            extra: {'fileSize': cloudStreamMaxFileSizeBytes + 1},
          ),
          _plugin(internalName: 'BadStatus', extra: {'status': 9}),
        ]),
      );
      expect(catalog.entries.map((e) => e.internalName), ['Good']);
      expect(catalog.droppedCount, 4);
    });

    test('official claim and invisible characters drop entry', () {
      final catalog = _ok(
        jsonEncode([
          _plugin(internalName: 'Good'),
          _plugin(internalName: 'Claim')..['name'] = 'Hutatsu Official',
          _plugin(internalName: 'Sneaky')..['name'] = 'Ex\u200bample',
        ]),
      );
      expect(catalog.entries.map((e) => e.internalName), ['Good']);
      expect(catalog.droppedCount, 2);
    });

    test('icon placeholder only as sz parameter', () {
      final catalog = _ok(
        jsonEncode([
          _plugin(
            internalName: 'Good',
            extra: {
              'iconUrl': 'https://example.com/icon.png?sz=%size%',
            },
          ),
          _plugin(
            internalName: 'BadPlaceholder',
            extra: {'iconUrl': 'https://example.com/%size%/icon.png'},
          ),
        ]),
      );
      expect(catalog.entries.map((e) => e.internalName), ['Good']);
      expect(catalog.entries.single.iconUrl, contains('sz=%size%'));
      expect(catalog.droppedCount, 1);
    });
  });

  group('strict bytes', () {
    test('duplicate keys incl escape reject', () {
      expect(
        _reject('[{"internalName":"A","internalName":"B"}]'),
        CloudStreamCatalogReject.duplicateKey,
      );
      expect(
        _reject('[{"internalName":"A","internal\\u004eame":"B"}]'),
        CloudStreamCatalogReject.duplicateKey,
      );
    });

    test('invalid utf8 malformed schema too large reject', () {
      expect(
        _reject([0xff, 0xfe, 0xfd]),
        CloudStreamCatalogReject.invalidUtf8,
      );
      expect(_reject('not json'), CloudStreamCatalogReject.malformedJson);
      expect(_reject('{}'), CloudStreamCatalogReject.schema);
      expect(
        _reject(List<int>.filled(cloudStreamMaxIndexBytes + 1, 0x20)),
        CloudStreamCatalogReject.tooLarge,
      );
    });

    test('repo blacklist rejects whole plugin list', () {
      expect(
        _reject('[]', repo: 'https://myanimeku.com/repo.json'),
        CloudStreamCatalogReject.repoBlacklisted,
      );
    });
  });

  group('merge', () {
    test('merges lists, sums dropped, duplicate across lists rejects', () {
      final a = _ok(
        jsonEncode([
          _plugin(internalName: 'One'),
          _plugin(internalName: 'Bad', tvTypes: const ['Nope']),
        ]),
      );
      final b = _ok(jsonEncode([_plugin(internalName: 'Two')]));
      final merged = cloudStreamMergeCatalogs([a, b]);
      expect(merged, isA<CloudStreamCatalogOk>());
      final catalog = (merged as CloudStreamCatalogOk).catalog;
      expect(catalog.entries, hasLength(2));
      expect(catalog.droppedCount, 1);

      final dup = _ok(jsonEncode([_plugin(internalName: 'one')]));
      final rejected = cloudStreamMergeCatalogs([a, dup]);
      expect(
        (rejected as CloudStreamCatalogRejected).reason,
        CloudStreamCatalogReject.duplicateIdentity,
      );
    });
  });

  group('gate and plan', () {
    test('kids incognito unloaded see nothing and cannot plan', () {
      final catalog = _ok(jsonEncode([_plugin()]));
      for (final context in const [
        CloudStreamGateContext(
          identityLoaded: false,
          isKids: false,
          isIncognito: false,
          adultToggle18: true,
        ),
        CloudStreamGateContext(
          identityLoaded: true,
          isKids: true,
          isIncognito: false,
          adultToggle18: true,
        ),
        CloudStreamGateContext(
          identityLoaded: true,
          isKids: false,
          isIncognito: true,
          adultToggle18: true,
        ),
      ]) {
        expect(cloudStreamVisibleEntries(catalog, context).entries, isEmpty);
        final plan = cloudStreamPlanCommunityInstall(
          catalog,
          internalName: 'ExampleProvider',
          context: context,
          userSelected: true,
          acknowledgedUnverified: true,
        );
        expect(plan, isA<CloudStreamPlanBlocked>());
      }
    });

    test('plan needs selection ack adult toggle, never automatic', () {
      final catalog = _ok(
        jsonEncode([
          _plugin(
            extra: {'fileHash': _fingerprint},
          ),
          _plugin(internalName: 'Adult', tvTypes: const ['NSFW']),
        ]),
      );
      CloudStreamGateBlock blocked({
        String name = 'ExampleProvider',
        CloudStreamGateContext context = _adult,
        bool selected = true,
        bool ack = true,
      }) {
        final plan = cloudStreamPlanCommunityInstall(
          catalog,
          internalName: name,
          context: context,
          userSelected: selected,
          acknowledgedUnverified: ack,
        );
        expect(plan, isA<CloudStreamPlanBlocked>());
        return (plan as CloudStreamPlanBlocked).reason;
      }

      expect(
        blocked(selected: false),
        CloudStreamGateBlock.notUserSelected,
      );
      expect(
        blocked(ack: false),
        CloudStreamGateBlock.unverifiedNotAcknowledged,
      );
      expect(blocked(name: 'Missing'), CloudStreamGateBlock.entryNotFound);
      expect(
        blocked(name: 'Adult', context: _noAdult),
        CloudStreamGateBlock.nsfwNeedsAdultToggle,
      );

      final plan = cloudStreamPlanCommunityInstall(
        catalog,
        internalName: 'ExampleProvider',
        context: _noAdult,
        userSelected: true,
        acknowledgedUnverified: true,
      );
      expect(plan, isA<CloudStreamPlanOk>());
      final ok = (plan as CloudStreamPlanOk).plan;
      expect(ok.automatic, isFalse);
      expect(ok.verified, isFalse);
      expect(ok.requiresDexGate, isTrue);
      expect(ok.executionAllowed, isFalse);
      expect(ok.capabilityDeclared, isFalse);
      expect(ok.fileHash.value, _fingerprint);
    });
  });
}
