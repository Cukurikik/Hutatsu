import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zangetsu_source_bridge/stremio.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_repo.dart';
import 'package:hutatsu/core/cache/index_cache.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/lnreader/lnreader_extension_service.dart';
import 'package:hutatsu/core/lnreader/lnreader_manager.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/seanime/seanime_manager.dart';
import 'package:hutatsu/core/seanime/seanime_repo_url.dart';
import 'package:hutatsu/core/stremio/stremio_manager.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/update/extension_auto_updater.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

/// Ronde 55 integration: the pieces the shared cache plugs into
/// (CloudStream native check, Stremio manifest refresh, LNReader
/// catalogue, gate classification). Deterministic: FakeClock +
/// scripted transports, no network.
class _Secrets implements StremioSecretStore {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late FakeClock clock;
  var seq = 0;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('r55_integration');
    Hive.init(dir.path);
    clock = FakeClock(DateTime.utc(2026, 12, 14, 6));
  });
  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<IndexCache> makeCache(IndexFetcher fetcher) async {
    final name = 'r55_cache_${seq++}';
    await Hive.openBox<dynamic>(name);
    return IndexCache(clock: clock, fetcher: fetcher, boxName: name);
  }

  group('gate classification (A3/A4)', () {
    test('deferrable reasons are exactly the confirmable ones', () {
      for (final r in [
        DexTrustReason.firstInstall,
        DexTrustReason.signerChanged,
        DexTrustReason.signerMissing,
        DexTrustReason.hashChangedUnsignedUpdate,
      ]) {
        expect(DexTrustRefused(r).isDeferrable, isTrue, reason: '$r');
      }
      for (final r in [
        DexTrustReason.downgrade,
        DexTrustReason.hashMismatchIndex,
        DexTrustReason.indexSignerMismatch,
        DexTrustReason.malformedIntegrityField,
        DexTrustReason.unreadable,
        DexTrustReason.hashChangedSameVersion,
        DexTrustReason.versionUnknown,
      ]) {
        expect(DexTrustRefused(r).isDeferrable, isFalse, reason: '$r');
      }
    });
  });

  group('CloudStream check (TTL/negative/partial/hash)', () {
    const repoUrl = 'https://example.com/repo.json';
    final hash = 'a' * 64;

    Future<CloudStreamManager> seed(
      Future<Map<dynamic, dynamic>?> Function(WebUrl) channel, {
      Future<void> Function(WebUrl, String)? downloader,
      Directory? cs3Directory,
    }) async {
      await CloudStreamManager.init();
      final box = Hive.box<dynamic>(CloudStreamManager.boxName);
      await box.put('repos', [
        {
          'url': repoUrl,
          'name': 'Repo',
          'files': ['Plug@1'],
          'catalog': [
            {
              'internalName': 'Plug',
              'name': 'Plug',
              'url': 'https://example.com/plug1.cs3',
              'version': 1,
              'language': null,
              'tvTypes': <String>[],
              'iconUrl': null,
              'integrityHash': null,
            },
          ],
        },
      ]);
      final mgr = CloudStreamManager(
        platform: const PlatformInfo.android(),
        clock: clock,
        checkChannel: channel,
        downloader: downloader,
        cs3Directory: cs3Directory,
      );
      // loadInstalled would touch the native channel on Android;
      // the check path only needs the persisted repo record,
      // which checkRepoUpdates reads through _repos after a
      // load. Use the test rebuild seam + a direct check: the
      // record is loaded by loadInstalled's _loadRepos before
      // any channel call, and channel failures are swallowed.
      await mgr.loadInstalled();
      return mgr;
    }

    Map<dynamic, dynamic> complete() => {
      'url': repoUrl,
      'name': 'Repo',
      'failedLists': 0,
      'plugins': [
        {
          'internalName': 'Plug',
          'name': 'Plug',
          'url': 'https://example.com/plug2.cs3',
          'version': 2,
          'integrityHash': hash,
        },
      ],
      'outdated': [
        {
          'internalName': 'Plug',
          'name': 'Plug',
          'url': 'https://example.com/plug2.cs3',
          'installedVersion': 1,
          'onlineVersion': 2,
          'integrityHash': hash,
        },
      ],
    };

    test('complete check writes fresh catalogue+hash, TTL suppresses',
        () async {
      var calls = 0;
      final mgr = await seed((_) async {
        calls++;
        return complete();
      });
      final updates = await mgr.checkRepoUpdates(WebUrl(repoUrl));
      expect(updates, hasLength(1));
      expect(updates.single.integrityHash.value, hash);
      expect(mgr.checkFailedFor(WebUrl(repoUrl)), isFalse);
      final stored = Hive.box<dynamic>(CloudStreamManager.boxName)
          .get('repos') as List;
      final catalog = (stored.single as Map)['catalog'] as List;
      expect((catalog.single as Map)['integrityHash'], hash);
      expect((stored.single as Map)['checkedAtMs'], isNotNull);

      clock.advance(const Duration(hours: 11));
      await mgr.checkRepoUpdates(WebUrl(repoUrl));
      expect(calls, 1, reason: 'inside 12h TTL: zero native fetches');

      clock.advance(const Duration(hours: 1));
      await mgr.checkRepoUpdates(WebUrl(repoUrl));
      expect(calls, 2, reason: 'at TTL boundary the check runs again');
    });

    test('partial catalogue never replaces the good one, marked unknown',
        () async {
      final mgr = await seed((_) async => {
            'url': repoUrl,
            'name': 'Repo',
            'failedLists': 1,
            'plugins': [
              {
                'internalName': 'Other',
                'name': 'Other',
                'url': 'https://example.com/other.cs3',
                'version': 9,
              },
            ],
            'outdated': <dynamic>[],
          });
      await mgr.checkRepoUpdates(WebUrl(repoUrl), force: true);
      expect(mgr.checkFailedFor(WebUrl(repoUrl)), isTrue);
      final stored = Hive.box<dynamic>(CloudStreamManager.boxName)
          .get('repos') as List;
      final catalog = (stored.single as Map)['catalog'] as List;
      expect((catalog.single as Map)['internalName'], 'Plug');
    });

    test('failure keeps updates, negative-caches for an hour', () async {
      var calls = 0;
      var fail = false;
      final mgr = await seed((_) async {
        calls++;
        if (fail) throw StateError('offline');
        return complete();
      });
      await mgr.checkRepoUpdates(WebUrl(repoUrl), force: true);
      expect(mgr.updateCount, 1);
      fail = true;
      clock.advance(const Duration(hours: 13));
      final kept = await mgr.checkRepoUpdates(WebUrl(repoUrl));
      expect(kept, hasLength(1), reason: 'failure keeps previous updates');
      expect(mgr.checkFailedFor(WebUrl(repoUrl)), isTrue);
      final afterFail = calls;
      await mgr.checkRepoUpdates(WebUrl(repoUrl));
      expect(calls, afterFail, reason: 'negative cache suppresses retry');
      await mgr.checkRepoUpdates(WebUrl(repoUrl), force: true);
      expect(calls, afterFail + 1, reason: 'explicit force retries');
    });

    test('restart inside TTL restores updates+pending, no false '
        'up-to-date, background run consumes them', () async {
      var calls = 0;
      var downloads = 0;
      final mgr = await seed(
        (_) async {
          calls++;
          return complete();
        },
        downloader: (_, _) async {
          downloads++;
          throw const DexTrustRefused(DexTrustReason.signerChanged);
        },
        cs3Directory: dir,
      );
      await mgr.checkRepoUpdates(WebUrl(repoUrl));
      expect(mgr.updateCount, 1);
      // Background-style update: gate defers, pending recorded.
      expect(await mgr.updateRepo(WebUrl(repoUrl)), 0);
      expect(mgr.pendingTrustConfirmations, hasLength(1));
      expect(downloads, 1);
      final stored = Hive.box<dynamic>(CloudStreamManager.boxName)
          .get('repos') as List;
      expect((stored.single as Map)['updates'], hasLength(1));
      expect((stored.single as Map)['pendingTrust'], hasLength(1));

      // Restart: a brand-new manager over the same box, inside
      // the 12h TTL. Before the fix this answered [] (false
      // up-to-date) and a background run skipped the update.
      clock.advance(const Duration(hours: 2));
      var downloads2 = 0;
      final mgr2 = CloudStreamManager(
        platform: const PlatformInfo.android(),
        clock: clock,
        checkChannel: (_) async {
          calls++;
          return complete();
        },
        downloader: (_, _) async {
          downloads2++;
          throw const DexTrustRefused(DexTrustReason.signerChanged);
        },
        cs3Directory: dir,
      );
      await mgr2.loadInstalled();
      expect(mgr2.updateCount, 1, reason: 'restored, not empty');
      expect(mgr2.pendingTrustConfirmations, hasLength(1));
      final updates = await mgr2.checkRepoUpdates(WebUrl(repoUrl));
      expect(updates, hasLength(1));
      expect(updates.single.integrityHash.value, hash);
      expect(mgr2.checkFailedFor(WebUrl(repoUrl)), isFalse);
      expect(calls, 1, reason: 'TTL gate: zero native fetches');
      // The background run sees the deferred update and does
      // not re-download it.
      expect(await mgr2.updateRepo(WebUrl(repoUrl)), 0);
      expect(downloads2, 0, reason: 'deferred once, not per restart');
      expect(mgr2.pendingTrustConfirmations, hasLength(1));
    });

    test('restart inside negative hour keeps updates AND unknown',
        () async {
      var calls = 0;
      var fail = false;
      final mgr = await seed((_) async {
        calls++;
        if (fail) throw StateError('offline');
        return complete();
      });
      await mgr.checkRepoUpdates(WebUrl(repoUrl));
      expect(mgr.updateCount, 1);
      fail = true;
      clock.advance(const Duration(hours: 13));
      await mgr.checkRepoUpdates(WebUrl(repoUrl));
      expect(mgr.checkFailedFor(WebUrl(repoUrl)), isTrue);
      final callsAfterFail = calls;

      clock.advance(const Duration(minutes: 30));
      final mgr2 = CloudStreamManager(
        platform: const PlatformInfo.android(),
        clock: clock,
        checkChannel: (_) async {
          calls++;
          return complete();
        },
      );
      await mgr2.loadInstalled();
      final kept = await mgr2.checkRepoUpdates(WebUrl(repoUrl));
      expect(kept, hasLength(1), reason: 'updates restored');
      expect(
        mgr2.checkFailedFor(WebUrl(repoUrl)),
        isTrue,
        reason: 'negative gate after restart is unknown, not clean',
      );
      expect(calls, callsAfterFail, reason: 'negative hour suppresses');

      // Negative hour over: the newer failure no longer hides
      // behind the old complete stamp — the check runs again.
      clock.advance(const Duration(minutes: 31));
      final fresh = await mgr2.checkRepoUpdates(WebUrl(repoUrl));
      expect(fresh, hasLength(1));
      expect(calls, callsAfterFail + 1);
      expect(mgr2.checkFailedFor(WebUrl(repoUrl)), isFalse);
    });
  });

  group('Stremio manifest refresh (A8/S1)', () {
    test('adult/configurationRequired badge data, id change held, '
        'token never in cache box', () async {
      const token = 'SECRET-TOKEN-123';
      var manifestId = 'org.test.addon';
      var adult = false;
      final cache = await makeCache((url, headers) async {
        return IndexFetchResponse(
          status: 200,
          bytes: utf8.encode(
            jsonEncode({
              'id': manifestId,
              'name': 'Addon',
              'version': adult ? '2.0.0' : '1.0.0',
              'resources': ['stream'],
              'types': ['movie'],
              'catalogs': <dynamic>[],
              'behaviorHints': {
                'adult': adult,
                'configurationRequired': adult,
                'configurable': true,
              },
            }),
          ),
          headers: const {'etag': '"v1"'},
        );
      });
      final mgr = StremioManager(
        client: StremioClient(
          httpClient: MockClient((request) async {
            return http.Response.bytes(
              utf8.encode(
                jsonEncode({
                  'id': 'org.test.addon',
                  'name': 'Addon',
                  'version': '1.0.0',
                  'resources': ['stream'],
                  'types': ['movie'],
                  'catalogs': <dynamic>[],
                }),
              ),
              200,
            );
          }),
        ),
        secrets: _Secrets(),
        clock: clock,
        indexCache: cache,
        indexFetcher: null,
      );
      await mgr.init();
      final installation = await mgr.install(
        WebUrl('https://addon.example/$token'),
      );
      expect(installation.manifestId, 'org.test.addon');

      adult = true;
      clock.advance(const Duration(hours: 25));
      final changed = await mgr.refreshInstallation(installation.id);
      expect(changed, isTrue);
      final after = mgr.byId(installation.id)!;
      expect(after.adult, isTrue);
      expect(after.configurationRequired, isTrue);
      expect(after.version, '2.0.0');
      // Installed addon is NOT hidden automatically.
      expect(mgr.installations.map((i) => i.id), contains(installation.id));

      manifestId = 'org.evil.other';
      clock.advance(const Duration(hours: 25));
      final held = await mgr.refreshInstallation(
        installation.id,
        force: true,
      );
      expect(held, isFalse);
      expect(mgr.manifestIdChanged(installation.id), isTrue);
      expect(mgr.byId(installation.id)!.manifestId, 'org.test.addon');

      final dump = Hive.box<dynamic>('r55_cache_${seq - 1}')
          .toMap()
          .toString();
      expect(dump.contains(token), isFalse, reason: 'S1: no token on disk');
    });
  });

  group('LNReader catalogue (updateCount real)', () {
    test('recorded catalogue drives updates, newer only', () async {
      await Hive.openBox<Map>(LnReaderExtensionService.boxName);
      final service = LnReaderExtensionService(
        httpGet: (_) async => '[]',
      );
      final mgr = LnReaderManager(
        service: service,
        fetch: (_, _) async => throw StateError('unused'),
      );
      await mgr.init();
      LnReaderPluginMeta meta(String id, String version) =>
          LnReaderPluginMeta(
            id: EntityId(id),
            name: id,
            site: '',
            lang: 'en',
            version: version,
            url: WebUrl('https://example.com/$id.js'),
            iconUrl: const ImageUrl(''),
          );
      await service.install(meta('a', '1.0.0'));
      await service.install(meta('b', '2.0.0'));
      mgr.recordCatalogue('https://example.com/plugins.min.json', [
        meta('a', '1.1.0'),
        meta('b', '2.0.0'),
        meta('c', '9.9.9'),
      ]);
      expect(mgr.updateCount, 1);
      expect(mgr.updates.single.id, EntityId('a'));
    });

    test('profile B does not see profile A updates (P1/P2)', () async {
      await Hive.openBox<Map>(LnReaderExtensionService.boxName);
      var active = 'a';
      final profiles = ProfileSources(activeProfileId: () => active);
      await ProfileSources.init();
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      await profiles.setUsesPrimary(ProfileId('a'), false);
      await profiles.setUsesPrimary(ProfileId('b'), false);
      final service = LnReaderExtensionService(httpGet: (_) async => '[]');
      final mgr = LnReaderManager(
        service: service,
        fetch: (_, _) async => throw StateError('unused'),
        profiles: profiles,
      );
      await mgr.init();
      LnReaderPluginMeta meta(String version) => LnReaderPluginMeta(
        id: EntityId('a'),
        name: 'a',
        site: '',
        lang: 'en',
        version: version,
        url: WebUrl('https://example.com/a.js'),
        iconUrl: const ImageUrl(''),
      );
      await service.install(meta('1.0.0'));
      await profiles.addOwner(
        ProfileSources.nsLnr,
        'a',
        alreadyOnDevice: false,
      );
      mgr.recordCatalogue('https://example.com/plugins.min.json', [
        meta('2.0.0'),
      ]);
      expect(mgr.updateCount, 1);
      active = 'b';
      profiles.profileChanged();
      expect(mgr.installedMetas(), isEmpty);
      expect(mgr.updateCount, 0);
    });
  });

  group('Stremio manifest() discipline (MEDIUM-2)', () {
    Map<String, dynamic> manifestJson(String id, String version) => {
      'id': id,
      'name': 'Addon',
      'version': version,
      'resources': ['stream'],
      'types': ['movie'],
      'catalogs': <dynamic>[],
    };

    test('id change held on the use path, bridge never bypasses',
        () async {
      var bridgeCalls = 0;
      var manifestId = 'org.test.addon';
      final cache = await makeCache((url, headers) async {
        return IndexFetchResponse(
          status: 200,
          bytes: utf8.encode(jsonEncode(manifestJson(manifestId, '2.0.0'))),
          headers: const {},
        );
      });
      final mgr = StremioManager(
        client: StremioClient(
          httpClient: MockClient((request) async {
            bridgeCalls++;
            return http.Response.bytes(
              utf8.encode(
                jsonEncode(manifestJson('org.test.addon', '1.0.0')),
              ),
              200,
            );
          }),
        ),
        secrets: _Secrets(),
        clock: clock,
        indexCache: cache,
      );
      await mgr.init();
      final installation = await mgr.install(
        WebUrl('https://addon.example/secret'),
      );
      expect(bridgeCalls, 1);

      manifestId = 'org.evil.other';
      clock.advance(const Duration(hours: 25));
      await expectLater(
        mgr.manifest(installation.id),
        throwsA(isA<StremioInstallException>()),
        reason: 'changed identity is held, not handed to the caller',
      );
      expect(bridgeCalls, 1, reason: 'no bridge bypass fetch');
      expect(mgr.manifestIdChanged(installation.id), isTrue);
      expect(mgr.byId(installation.id)!.manifestId, 'org.test.addon');
    });

    test('negative cache respected on the use path', () async {
      var bridgeCalls = 0;
      var fetches = 0;
      final cache = await makeCache((url, headers) async {
        fetches++;
        return const IndexFetchResponse(status: 500, bytes: []);
      });
      final mgr = StremioManager(
        client: StremioClient(
          httpClient: MockClient((request) async {
            bridgeCalls++;
            return http.Response.bytes(
              utf8.encode(
                jsonEncode(manifestJson('org.test.addon', '1.0.0')),
              ),
              200,
            );
          }),
        ),
        secrets: _Secrets(),
        clock: clock,
        indexCache: cache,
      );
      await mgr.init();
      final installation = await mgr.install(
        WebUrl('https://addon.example/secret'),
      );
      clock.advance(const Duration(minutes: 16));
      await expectLater(
        mgr.manifest(installation.id),
        throwsA(isA<StremioInstallException>()),
      );
      await expectLater(
        mgr.manifest(installation.id),
        throwsA(isA<StremioInstallException>()),
      );
      expect(fetches, 1, reason: 'negative hour suppresses refetch');
      expect(bridgeCalls, 1, reason: 'bridge never bypasses');
    });

    test('no-cache bridge path also holds a changed id', () async {
      var bridgeId = 'org.test.addon';
      final mgr = StremioManager(
        client: StremioClient(
          httpClient: MockClient((request) async {
            return http.Response.bytes(
              utf8.encode(jsonEncode(manifestJson(bridgeId, '1.0.0'))),
              200,
            );
          }),
        ),
        secrets: _Secrets(),
        clock: clock,
      );
      await mgr.init();
      final installation = await mgr.install(
        WebUrl('https://addon.example/secret'),
      );
      bridgeId = 'org.evil.other';
      clock.advance(const Duration(minutes: 16));
      await expectLater(
        mgr.manifest(installation.id),
        throwsA(isA<StremioInstallException>()),
      );
      expect(mgr.manifestIdChanged(installation.id), isTrue);
      expect(mgr.byId(installation.id)!.manifestId, 'org.test.addon');
    });
  });

  group('SeAnime single-manifest refresh (MEDIUM-3)', () {
    const url = 'https://example.com/ext/manifest.json';

    String manifestBody(String version) => jsonEncode({
      'id': 'ext1',
      'name': 'Ext One',
      'version': version,
      'type': 'onlinestream-provider',
      'language': 'javascript',
      'lang': 'en',
      'payload': 'class Provider {}',
    });

    Future<({SeanimeManager mgr, String key, IndexCache cache})> seedSeanime(
      IndexFetcher fetcher,
    ) async {
      await Hive.openBox<dynamic>(SeanimeManager.boxName);
      final key = seanimeRepoUrlKey(url);
      await Hive.box<dynamic>(SeanimeManager.boxName).put(key, {
        'url': url,
        'name': 'Ext One',
        'extensions': [
          {
            'id': 'ext1',
            'name': 'Ext One',
            'type': 'onlinestream-provider',
            'manifestURI': url,
            'description': '',
            'author': '',
            'icon': null,
            'website': null,
            'language': 'javascript',
            'lang': 'en',
            'tags': <String>[],
            'version': '1.0.0',
            'isNsfw': false,
            'broken': false,
            'deprecated': false,
          },
        ],
        'filteredCounts': <String, int>{},
        'enabledByProfile': {
          'default': {'ext1': true},
        },
        'singleManifest': true,
        'code': {
          'ext1': {
            'version': '1.0.0',
            'manifestUri': url,
            'js': 'CACHED-CODE',
            'userConfig': <String, dynamic>{},
          },
        },
        'configByProfile': <String, dynamic>{},
        'storeByProfile': <String, dynamic>{},
      });
      final cache = await makeCache(fetcher);
      final mgr = SeanimeManager(
        dio: Dio(),
        loadAsset: (_) async => '',
        indexCache: cache,
      );
      await mgr.init();
      return (mgr: mgr, key: key, cache: cache);
    }

    Map<dynamic, dynamic> storedCode(String key) {
      final raw = Hive.box<dynamic>(SeanimeManager.boxName).get(key) as Map;
      return raw['code'] as Map;
    }

    test('same version refresh keeps cached code', () async {
      final seeded = await seedSeanime(
        (u, h) async => IndexFetchResponse(
          status: 200,
          bytes: utf8.encode(manifestBody('1.0.0')),
        ),
      );
      final changed = await seeded.mgr.refreshRepo(
        seeded.key,
        force: false,
        background: true,
      );
      expect(changed, 0);
      expect(
        (storedCode(seeded.key)['ext1'] as Map)['js'],
        'CACHED-CODE',
        reason: 'same version must not drop code',
      );
    });

    test('stale/offline refresh leaves repo and code untouched',
        () async {
      var offline = false;
      final seeded = await seedSeanime((u, h) async {
        if (offline) {
          return const IndexFetchResponse(status: 500, bytes: []);
        }
        // Cache holds a NEWER manifest than the record (e.g. a
        // crash between cache write and record write).
        return IndexFetchResponse(
          status: 200,
          bytes: utf8.encode(manifestBody('9.0.0')),
        );
      });
      // Prime the cache with the v9 body without touching the
      // record, then go offline past the TTL: refresh is
      // served stale and must apply nothing.
      await seeded.cache.getOrFetch(
        ecosystem: 'seanime',
        url: Uri.parse(url),
        ttl: IndexCacheTtl.jsIndex,
      );
      offline = true;
      clock.advance(const Duration(hours: 7));
      final changed = await seeded.mgr.refreshRepo(
        seeded.key,
        force: false,
        background: true,
      );
      expect(changed, 0);
      expect(seeded.mgr.repos.single.extensions.single.version, '1.0.0');
      expect(
        (storedCode(seeded.key)['ext1'] as Map)['js'],
        'CACHED-CODE',
        reason: 'stale refresh must not cost the extension its code',
      );
      // Manual refresh surfaces the failure honestly.
      await expectLater(
        seeded.mgr.refreshRepo(seeded.key),
        throwsA(isA<SeanimeInstallException>()),
      );
      expect(
        (storedCode(seeded.key)['ext1'] as Map)['js'],
        'CACHED-CODE',
      );
    });

    test('version bump still drops cached code', () async {
      final seeded = await seedSeanime(
        (u, h) async => IndexFetchResponse(
          status: 200,
          bytes: utf8.encode(manifestBody('2.0.0')),
        ),
      );
      final changed = await seeded.mgr.refreshRepo(
        seeded.key,
        force: false,
        background: true,
      );
      expect(changed, 1);
      expect(seeded.mgr.repos.single.extensions.single.version, '2.0.0');
      expect(storedCode(seeded.key), isEmpty);
    });
  });

  group('LOW fixes (recount / clearDeferred)', () {
    CsUpdate upd(String name, int online) => CsUpdate(
      internalName: name,
      name: name,
      url: WebUrl('https://example.com/$name$online.cs3'),
      installedVersion: 1,
      onlineVersion: online,
    );

    test('only newly deferred CS updates notify', () {
      expect(ExtensionAutoUpdater.newDeferredCount([], [upd('A', 2)]), 1);
      expect(
        ExtensionAutoUpdater.newDeferredCount([upd('A', 2)], [upd('A', 2)]),
        0,
        reason: 'known pending must not re-notify daily',
      );
      expect(
        ExtensionAutoUpdater.newDeferredCount(
          [upd('A', 2)],
          [upd('A', 2), upd('B', 3)],
        ),
        1,
      );
    });

    test('clearDeferred clears one package, keeps others', () async {
      await Hive.openBox<dynamic>(IndexCache.boxName);
      AniyomiRepoEntry entry(String pkg) => AniyomiRepoEntry(
        name: pkg,
        pkg: pkg,
        apk: '$pkg.apk',
        lang: 'en',
        version: '1.0',
        code: 2,
        nsfw: false,
        sources: const [],
        repoBaseUrl: const RepoUrl('https://example.com/repo'),
      );
      final fpA = ExtensionAutoUpdater.deferredFingerprintForTest(
        'mihon',
        'pkg.a',
        2,
        entry('pkg.a'),
      );
      final fpB = ExtensionAutoUpdater.deferredFingerprintForTest(
        'mihon',
        'pkg.b',
        2,
        entry('pkg.b'),
      );
      await ExtensionAutoUpdater.recordDeferredForTest(fpA);
      await ExtensionAutoUpdater.recordDeferredForTest(fpB);
      expect(ExtensionAutoUpdater.alreadyDeferredForTest(fpA), isTrue);
      await ExtensionAutoUpdater.clearDeferredForTest('mihon', 'pkg.a');
      expect(
        ExtensionAutoUpdater.alreadyDeferredForTest(fpA),
        isFalse,
        reason: 'confirmed package must not stay silently skipped',
      );
      expect(ExtensionAutoUpdater.alreadyDeferredForTest(fpB), isTrue);
    });
  });
}
