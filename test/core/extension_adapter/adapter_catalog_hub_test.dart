import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/extension_adapter/adapter_catalog_hub.dart';
import 'package:hutatsu/core/hutatsu_ext/hutatsu_ext_catalog.dart';

List<int> bytes(Object? value) => utf8.encode(jsonEncode(value));

const mgRepo =
    'https://raw.githubusercontent.com/contoh/repo/main/index.json';
const lnrRepo =
    'https://raw.githubusercontent.com/contoh/plugins/main/plugins.min.json';
const shoRepo =
    'https://raw.githubusercontent.com/contoh/shosetsu/master/index.json';

Map<String, Object?> mgEntry({Object? isNsfw = false}) => {
  'id': 1,
  'name': 'Contoh Manga',
  'baseUrl': 'https://contoh.example.com',
  'sourceCodeUrl':
      'https://raw.githubusercontent.com/contoh/repo/main/dart/manga/id/contoh.dart',
  'version': '0.0.1',
  'itemType': 0,
  'sourceCodeLanguage': 0,
  'lang': 'id',
  'iconUrl': 'https://contoh.example.com/icon.png',
  'isNsfw': isNsfw,
  'hasCloudflare': false,
};

Map<String, Object?> lnrEntry() => {
  'id': 'contohnovel',
  'name': 'Contoh Novel',
  'site': 'https://novel.example.com',
  'lang': 'English',
  'version': '1.0.0',
  'url':
      'https://raw.githubusercontent.com/contoh/plugins/main/plugins/english/contohnovel.js',
  'iconUrl': 'https://novel.example.com/icon.png',
};

Map<String, Object?> shoCatalog() => {
  'libraries': <Object?>[],
  'scripts': <Object?>[
    {
      'name': 'Contoh Novel Sho',
      'fileName': 'ContohNovel',
      'imageURL': 'icons/ContohNovel.png',
      'id': 101,
      'lang': 'en',
      'ver': '1.2.3',
      'libVer': '1.0.0',
      'md5': '0123456789abcdef0123456789abcdef',
      'isNsfw': false,
    },
  ],
  'styles': <Object?>[],
};

/// Fetcher fixture: mencatat panggilan, nol network nyata.
class FakeFetcher {
  FakeFetcher(this.response);

  final AdapterCatalogFetchResponse response;
  int calls = 0;
  Uri? lastUrl;
  Duration? lastTimeout;
  int? lastMaxBytes;

  Future<AdapterCatalogFetchResponse> call(
    Uri url, {
    required Duration timeout,
    required int maxBytes,
  }) async {
    calls++;
    lastUrl = url;
    lastTimeout = timeout;
    lastMaxBytes = maxBytes;
    return response;
  }
}

AdapterCatalogFetchResponse ok(Object? body) =>
    AdapterCatalogFetchResponse(statusCode: 200, bytes: bytes(body));

void main() {
  group('fetch wiring', () {
    test('mangayomi fetch parses into unverified hub entries',
        () async {
      final fetcher = FakeFetcher(ok([mgEntry()]));
      final catalog = await fetchAdapterCatalog(
        ecosystem: AdapterHubEcosystem.mangayomi,
        repositoryUrl: mgRepo,
        fetcher: fetcher.call,
      );
      expect(fetcher.calls, 1);
      expect(fetcher.lastUrl.toString(), mgRepo);
      expect(fetcher.lastMaxBytes, 16 * 1024 * 1024);
      final entry = catalog.entries.single;
      expect(entry.ecosystem, AdapterHubEcosystem.mangayomi);
      expect(entry.identity, 'mg:0:0:1');
      expect(entry.verified, isFalse);
      expect(entry.automatic, isFalse);
      expect(entry.unverifiedLabelRequired, isTrue);
      expect(entry.nsfw, isFalse);
    });

    test('lnreader missing NSFW flag stays adult fail-closed',
        () async {
      final fetcher = FakeFetcher(ok([lnrEntry()]));
      final catalog = await fetchAdapterCatalog(
        ecosystem: AdapterHubEcosystem.lnreader,
        repositoryUrl: lnrRepo,
        fetcher: fetcher.call,
      );
      final entry = catalog.entries.single;
      expect(entry.nsfw, isTrue);
      expect(entry.nsfwDeclared, isFalse);
      expect(entry.verified, isFalse);
      expect(entry.automatic, isFalse);
    });

    test('shosetsu index URL derives repository base', () async {
      final fetcher = FakeFetcher(ok(shoCatalog()));
      final catalog = await fetchAdapterCatalog(
        ecosystem: AdapterHubEcosystem.shosetsu,
        repositoryUrl: shoRepo,
        fetcher: fetcher.call,
      );
      final entry = catalog.entries.single;
      expect(entry.ecosystem, AdapterHubEcosystem.shosetsu);
      expect(
        entry.identity,
        'sho:https://raw.githubusercontent.com/contoh/shosetsu/master/#101',
      );
      expect(entry.verified, isFalse);
      expect(entry.automatic, isFalse);
    });

    test('blacklist hosts rejected before fetcher, no retry',
        () async {
      for (final url in [
        'https://animeindo.cloud/index.json',
        'https://sub.myanimeku.com/index.json',
        'https://ANIMEINDO.CLOUD./index.json',
      ]) {
        final fetcher = FakeFetcher(ok([]));
        await expectLater(
          fetchAdapterCatalog(
            ecosystem: AdapterHubEcosystem.mangayomi,
            repositoryUrl: url,
            fetcher: fetcher.call,
          ),
          throwsA(
            isA<AdapterHubException>().having(
              (e) => e.reject,
              'reject',
              AdapterHubReject.blacklisted,
            ),
          ),
        );
        expect(fetcher.calls, 0, reason: url);
      }
    });

    test('host outside allowlist rejected before fetcher',
        () async {
      final fetcher = FakeFetcher(ok([]));
      await expectLater(
        fetchAdapterCatalog(
          ecosystem: AdapterHubEcosystem.mangayomi,
          repositoryUrl: 'https://contoh.example.com/index.json',
          fetcher: fetcher.call,
        ),
        throwsA(
          isA<AdapterHubException>().having(
            (e) => e.reject,
            'reject',
            AdapterHubReject.hostNotAllowed,
          ),
        ),
      );
      expect(fetcher.calls, 0);
    });

    test('http and private hosts rejected before fetcher',
        () async {
      for (final url in [
        'http://raw.githubusercontent.com/contoh/repo/main/index.json',
        'https://127.0.0.1/index.json',
        'https://user:pass@raw.githubusercontent.com/index.json',
      ]) {
        final fetcher = FakeFetcher(ok([]));
        await expectLater(
          fetchAdapterCatalog(
            ecosystem: AdapterHubEcosystem.mangayomi,
            repositoryUrl: url,
            fetcher: fetcher.call,
          ),
          throwsA(isA<AdapterHubException>()),
        );
        expect(fetcher.calls, 0, reason: url);
      }
    });

    test('429 is rateLimited with retryAfter, single attempt',
        () async {
      final fetcher = FakeFetcher(
        const AdapterCatalogFetchResponse(
          statusCode: 429,
          bytes: [],
          retryAfter: Duration(minutes: 5),
        ),
      );
      await expectLater(
        fetchAdapterCatalog(
          ecosystem: AdapterHubEcosystem.mangayomi,
          repositoryUrl: mgRepo,
          fetcher: fetcher.call,
        ),
        throwsA(
          isA<AdapterHubException>()
              .having(
                (e) => e.reject,
                'reject',
                AdapterHubReject.rateLimited,
              )
              .having(
                (e) => e.retryAfter,
                'retryAfter',
                const Duration(minutes: 5),
              ),
        ),
      );
      expect(fetcher.calls, 1);
    });

    test('non-200 is httpStatus, single attempt', () async {
      final fetcher = FakeFetcher(
        const AdapterCatalogFetchResponse(
          statusCode: 404,
          bytes: [],
        ),
      );
      await expectLater(
        fetchAdapterCatalog(
          ecosystem: AdapterHubEcosystem.lnreader,
          repositoryUrl: lnrRepo,
          fetcher: fetcher.call,
        ),
        throwsA(
          isA<AdapterHubException>()
              .having(
                (e) => e.reject,
                'reject',
                AdapterHubReject.httpStatus,
              )
              .having((e) => e.statusCode, 'statusCode', 404),
        ),
      );
      expect(fetcher.calls, 1);
    });

    test('oversize body rejected by hub cap', () async {
      final fetcher = FakeFetcher(
        AdapterCatalogFetchResponse(
          statusCode: 200,
          bytes: List<int>.filled(64, 0x20),
        ),
      );
      await expectLater(
        fetchAdapterCatalog(
          ecosystem: AdapterHubEcosystem.mangayomi,
          repositoryUrl: mgRepo,
          fetcher: fetcher.call,
          maxBytes: 16,
        ),
        throwsA(
          isA<AdapterHubException>().having(
            (e) => e.reject,
            'reject',
            AdapterHubReject.tooLarge,
          ),
        ),
      );
      expect(fetcher.lastMaxBytes, 16);
    });

    test('slow fetcher dies at hub timeout', () async {
      Future<AdapterCatalogFetchResponse> slow(
        Uri url, {
        required Duration timeout,
        required int maxBytes,
      }) async {
        await Future<void>.delayed(
          const Duration(milliseconds: 200),
        );
        return ok([]);
      }

      await expectLater(
        fetchAdapterCatalog(
          ecosystem: AdapterHubEcosystem.mangayomi,
          repositoryUrl: mgRepo,
          fetcher: slow,
          timeout: const Duration(milliseconds: 20),
        ),
        throwsA(
          isA<AdapterHubException>().having(
            (e) => e.reject,
            'reject',
            AdapterHubReject.timedOut,
          ),
        ),
      );
    });

    test('redirect outside allowlist rejected', () async {
      final fetcher = FakeFetcher(
        AdapterCatalogFetchResponse(
          statusCode: 200,
          bytes: bytes([]),
          finalUrl: 'https://contoh.example.com/index.json',
        ),
      );
      await expectLater(
        fetchAdapterCatalog(
          ecosystem: AdapterHubEcosystem.mangayomi,
          repositoryUrl: mgRepo,
          fetcher: fetcher.call,
        ),
        throwsA(
          isA<AdapterHubException>().having(
            (e) => e.reject,
            'reject',
            AdapterHubReject.redirectNotAllowed,
          ),
        ),
      );
    });

    test('redirect to blacklist stays blacklisted', () async {
      final fetcher = FakeFetcher(
        AdapterCatalogFetchResponse(
          statusCode: 200,
          bytes: bytes([]),
          finalUrl: 'https://myanimeku.com/index.json',
        ),
      );
      await expectLater(
        fetchAdapterCatalog(
          ecosystem: AdapterHubEcosystem.mangayomi,
          repositoryUrl: mgRepo,
          fetcher: fetcher.call,
        ),
        throwsA(
          isA<AdapterHubException>().having(
            (e) => e.reject,
            'reject',
            AdapterHubReject.blacklisted,
          ),
        ),
      );
    });

    test('aniyomi/cloudstream honest unsupported in branch',
        () async {
      for (final ecosystem in [
        AdapterHubEcosystem.aniyomi,
        AdapterHubEcosystem.cloudstream,
        AdapterHubEcosystem.official,
      ]) {
        final fetcher = FakeFetcher(ok([]));
        await expectLater(
          fetchAdapterCatalog(
            ecosystem: ecosystem,
            repositoryUrl: mgRepo,
            fetcher: fetcher.call,
          ),
          throwsA(
            isA<AdapterHubException>().having(
              (e) => e.reject,
              'reject',
              AdapterHubReject.unsupportedEcosystem,
            ),
          ),
        );
        expect(fetcher.calls, 0);
      }
    });

    test('maxBytes above hard cap is clamped to 16 MiB',
        () async {
      final fetcher = FakeFetcher(ok([]));
      await fetchAdapterCatalog(
        ecosystem: AdapterHubEcosystem.mangayomi,
        repositoryUrl: mgRepo,
        fetcher: fetcher.call,
        maxBytes: 64 * 1024 * 1024,
      );
      expect(fetcher.lastMaxBytes, 16 * 1024 * 1024);
    });

    test('allowlist hosts from owner list', () {
      expect(adapterHubHostAllowed('raw.githubusercontent.com'),
          isTrue);
      expect(adapterHubHostAllowed('cdn.jsdelivr.net'), isTrue);
      expect(adapterHubHostAllowed('codeberg.org'), isTrue);
      expect(adapterHubHostAllowed('repo.shosetsu.app'), isTrue);
      expect(adapterHubHostAllowed('contoh.github.io'), isTrue);
      expect(adapterHubHostAllowed('github.io'), isFalse);
      expect(adapterHubHostAllowed('evilraw.githubusercontent.com'),
          isFalse);
      expect(
        adapterHubHostAllowed('raw.githubusercontent.com.evil.com'),
        isFalse,
      );
    });
  });

  group('combined hub', () {
    Future<AdapterCatalogHub> buildHub() async {
      final mg = await fetchAdapterCatalog(
        ecosystem: AdapterHubEcosystem.mangayomi,
        repositoryUrl: mgRepo,
        fetcher: FakeFetcher(ok([mgEntry()])).call,
      );
      final lnr = await fetchAdapterCatalog(
        ecosystem: AdapterHubEcosystem.lnreader,
        repositoryUrl: lnrRepo,
        fetcher: FakeFetcher(ok([lnrEntry()])).call,
      );
      return mergeAdapterCatalogHub(
        official: officialHubEntries(hutatsuExtClusterCCatalog),
        community: [mg, lnr],
      );
    }

    test('official automatic verified, community not', () async {
      final hub = await buildHub();
      expect(hub.officialEntries, isNotEmpty);
      for (final entry in hub.officialEntries) {
        expect(entry.verified, isTrue);
        expect(entry.automatic, isTrue);
        expect(entry.unverifiedLabelRequired, isFalse);
      }
      expect(hub.communityEntries.length, 2);
      for (final entry in hub.communityEntries) {
        expect(entry.verified, isFalse);
        expect(entry.automatic, isFalse);
        expect(entry.unverifiedLabelRequired, isTrue);
      }
      expect(hub.repositoryCount, 2);
      expect(
        hub.entries.first.ecosystem,
        AdapterHubEcosystem.official,
      );
    });

    test('NSFW fail-closed visibility per profile', () async {
      final hub = await buildHub();
      // LNReader tanpa flag = dewasa: tersembunyi default,
      // Kids, dan incognito walau toggle 18+ menyala.
      final defaults = hub.visibleEntries(
        adultToggle18: false,
        isKids: false,
        isIncognito: false,
      );
      expect(
        defaults.any((e) => e.identity.startsWith('lnr:')),
        isFalse,
      );
      final adult = hub.visibleEntries(
        adultToggle18: true,
        isKids: false,
        isIncognito: false,
      );
      expect(
        adult.any((e) => e.identity.startsWith('lnr:')),
        isTrue,
      );
      for (final visible in [
        hub.visibleEntries(
          adultToggle18: true,
          isKids: true,
          isIncognito: false,
        ),
        hub.visibleEntries(
          adultToggle18: true,
          isKids: false,
          isIncognito: true,
        ),
      ]) {
        expect(
          visible.any((e) => e.identity.startsWith('lnr:')),
          isFalse,
        );
        expect(visible.any((e) => e.nsfw), isFalse);
      }
    });

    test('duplicate identity across repos rejects whole hub',
        () async {
      final first = await fetchAdapterCatalog(
        ecosystem: AdapterHubEcosystem.mangayomi,
        repositoryUrl: mgRepo,
        fetcher: FakeFetcher(ok([mgEntry()])).call,
      );
      final second = await fetchAdapterCatalog(
        ecosystem: AdapterHubEcosystem.mangayomi,
        repositoryUrl:
            'https://cdn.jsdelivr.net/gh/contoh/repo@main/index.json',
        fetcher: FakeFetcher(ok([mgEntry()])).call,
      );
      expect(
        () => mergeAdapterCatalogHub(
          official: const [],
          community: [first, second],
        ),
        throwsA(isA<AdapterHubException>()),
      );
    });

    test('community entry claiming verified never enters hub',
        () {
      final forged = AdapterHubCatalog(
        ecosystem: AdapterHubEcosystem.mangayomi,
        repositoryUrl: mgRepo,
        entries: const [
          AdapterHubEntry(
            ecosystem: AdapterHubEcosystem.mangayomi,
            identity: 'mg:0:0:9',
            name: 'Palsu',
            lang: 'id',
            version: '1',
            repositoryUrl: mgRepo,
            nsfw: false,
            nsfwDeclared: true,
            verified: true,
            automatic: true,
          ),
        ],
        droppedCount: 0,
      );
      expect(
        () => mergeAdapterCatalogHub(
          official: const [],
          community: [forged],
        ),
        throwsA(
          isA<AdapterHubException>().having(
            (e) => e.reject,
            'reject',
            AdapterHubReject.trustClaimInvalid,
          ),
        ),
      );
    });
  });
}
