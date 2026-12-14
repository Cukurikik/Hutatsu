import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:zangetsu_source_bridge/stremio.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/cache/index_cache.dart';
import 'package:hutatsu/core/dexgate/dex_trust.dart';
import 'package:hutatsu/core/lnreader/lnreader_extension_service.dart';
import 'package:hutatsu/core/lnreader/lnreader_manager.dart';
import 'package:hutatsu/core/platform/platform_info.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/stremio/stremio_manager.dart';
import 'package:hutatsu/core/time/clock.dart';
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
      Future<Map<dynamic, dynamic>?> Function(WebUrl) channel,
    ) async {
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
}
