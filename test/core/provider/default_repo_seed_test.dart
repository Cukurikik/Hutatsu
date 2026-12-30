import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/cache/index_cache.dart';
import 'package:hutatsu/core/provider/default_repo_seed.dart';
import 'package:hutatsu/core/provider/provider_downloader.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu/core/stremio/stremio_manager.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/sources/suggested_repos.dart';

/// Owner order 23 Dec 2026: the default repository for anime/film/
/// comic/novel is the seeded Hutatsu repository, not Stremio.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('default-repo-seed');
    Hive.init(dir.path);
    await Hive.openBox<Map>(ProviderReposRegistry.boxName);
    await Hive.openBox<Map>(ProviderRegistry.boxName);
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  ProviderReposRegistry reposWith(String manifest) {
    final dio = Dio()..httpClientAdapter = _ManifestAdapter(manifest);
    return ProviderReposRegistry(
      dio: dio,
      indexCache: IndexCache(boxName: 'index_cache_seed_test'),
    );
  }

  ProviderRegistry registry() =>
      ProviderRegistry(downloader: _NoopFetcher(), manager: _NoopLoader());

  final manifest = jsonEncode({
    'name': 'Legacy Name',
    'description': 'legacy',
    'sources': [
      {
        'id': 'ani1',
        'name': 'Ani One',
        'version': '1.0.0',
        'type': 'anime',
        'lang': 'en',
        'file': 'providers/ani1.js',
        'nsfw': false,
      },
      {
        'id': 'mov1',
        'name': 'Mov One',
        'version': '1.0.0',
        'type': 'movie',
        'lang': 'en',
        'file': 'providers/mov1.js',
        'nsfw': false,
      },
      {
        'id': 'man1',
        'name': 'Man One',
        'version': '1.0.0',
        'type': 'manga',
        'lang': 'en',
        'file': 'providers/man1.js',
        'nsfw': false,
      },
    ],
  });

  test('default repo covers anime/movie/manga/novel, label Hutatsu', () {
    expect(kDefaultRepoCategories, ['anime', 'movie', 'manga', 'novel']);
    for (final c in kDefaultRepoCategories) {
      expect(kDefaultRepoUrlByCategory[c], kDefaultRepoUrl);
    }
    expect(kDefaultRepoLabel, 'Hutatsu');
    final tile = kSuggestedRepos.singleWhere(
      (r) =>
          r.format == SuggestedRepoFormat.hutatsu && r.url == kDefaultRepoUrl,
    );
    expect(tile.name, 'Hutatsu');
    expect(tile.url, kDefaultRepoUrl);
  });

  test('seed adds repo as Hutatsu and installs anime+movie only', () async {
    final repos = reposWith(manifest);
    final reg = registry();
    final result = await ensureDefaultRepoSeed(repos: repos, registry: reg);
    expect(result.seeded, isTrue);
    expect(result.installed, 2);
    expect(result.failed, 0);
    final repo = repos.get(const WebUrl(kDefaultRepoUrl));
    expect(repo, isNotNull);
    expect(repo!.displayName, 'Hutatsu');
    expect(reg.getAllInstalled().map((e) => e.name), ['ani1', 'mov1']);
    expect(reg.getAllInstalled().every((e) => e.enabled), isTrue);
  });

  test('seed is one-shot: user removal is not resurrected', () async {
    final repos = reposWith(manifest);
    final reg = registry();
    await ensureDefaultRepoSeed(repos: repos, registry: reg);
    await repos.remove(const WebUrl(kDefaultRepoUrl));
    final again = await ensureDefaultRepoSeed(repos: repos, registry: reg);
    expect(again.skipped, isTrue);
    expect(repos.get(const WebUrl(kDefaultRepoUrl)), isNull);
  });

  test('manifest failure writes no marker and retries next launch', () async {
    final repos = reposWith('not json');
    final reg = registry();
    final result = await ensureDefaultRepoSeed(repos: repos, registry: reg);
    expect(result.seeded, isFalse);
    expect(result.failed, 1);
    final ok = await ensureDefaultRepoSeed(
      repos: reposWith(manifest),
      registry: reg,
    );
    expect(ok.seeded, isTrue);
    expect(ok.installed, 2);
  });

  // AY121 P0: boot order in injector is seedBuiltinSources() then
  // scheduleDefaultRepoSeed(). The latter must never purge the
  // just-seeded built-in bundled sources (it used to call
  // purgeBundled() with no keep-set, wiping all 13 every boot).
  test('scheduleDefaultRepoSeed keeps seeded built-in sources', () async {
    final reg = registry();
    for (final name in ['mangadex', 'samehadaku', 'readnovelfull']) {
      await reg.installFromBundled(name: name, jsSource: '// $name');
    }
    await scheduleDefaultRepoSeed(repos: reposWith('not json'), registry: reg);
    // Let the unawaited background seed settle before tearDown.
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(
      reg.getAllInstalled().map((e) => e.name),
      containsAll(['mangadex', 'samehadaku', 'readnovelfull']),
    );
  });

  test('stremio default seed is removed and never reseeded', () async {
    final manager = StremioManager();
    await manager.ensureDefaultMetadata();
    expect(
      manager.byId(const EntityId(StremioManager.defaultMetadataId)),
      isNotNull,
    );
    await manager.removeDefaultMetadataSeed();
    expect(
      manager.byId(const EntityId(StremioManager.defaultMetadataId)),
      isNull,
    );
    await manager.ensureDefaultMetadata();
    expect(
      manager.byId(const EntityId(StremioManager.defaultMetadataId)),
      isNull,
    );
    expect(manager.installations, isEmpty);
  });
  test('second Hutatsu repo bare-array index seeds drama+music', () async {
    final bare = jsonEncode([
      {
        'id': 'dra1',
        'name': 'Dra One',
        'version': '1.0.0',
        'type': 'drama',
        'lang': 'id',
        'file': 'providers/dra1.js',
      },
      {
        'id': 'mus1',
        'name': 'Mus One',
        'version': '1.0.0',
        'type': 'music',
        'lang': 'id',
        'file': 'providers/mus1.js',
      },
    ]);
    final repos = reposWith(bare);
    final reg = registry();
    final result = await ensureDefaultRepoSeed(
      repos: repos,
      registry: reg,
      repoUrl: kSecondDefaultRepoUrl,
      label: kSecondDefaultRepoLabel,
      marker: 'seeded_hutatsu_extensions_v1',
      installTypes: kSecondDefaultRepoInstallTypes,
    );
    expect(result.seeded, isTrue);
    expect(result.installed, 1);
    expect(
      repos.get(const WebUrl(kSecondDefaultRepoUrl))!.displayName,
      'Hutatsu Extension',
    );
  });

  test(
    'scheduleDefaultRepoSeed loads extractors only for second repo',
    () async {
      final requested = <String>[];
      final dio = Dio()
        ..httpClientAdapter = _RoutingAdapter((options) {
          requested.add(options.uri.toString());
          if (options.uri.path.endsWith('/extractors.json')) {
            return ResponseBody.fromString(
              jsonEncode([
                {
                  'id': 'repoex',
                  'name': 'Repo Ex',
                  'version': '1.0.0',
                  'file': 'extractors/repoex.js',
                  'hosts': ['repoex.example'],
                },
              ]),
              200,
            );
          }
          if (options.uri.path.endsWith('/extractors/repoex.js')) {
            return ResponseBody.fromString(
              'function getInfo(){return{hosts:["repoex.example"]};}',
              200,
            );
          }
          // Both repo manifests: empty bare array installs nothing.
          return ResponseBody.fromString('[]', 200);
        });
      final repos = ProviderReposRegistry(
        dio: dio,
        indexCache: IndexCache(boxName: 'index_cache_seed_test'),
      );
      final loaded = <String>[];
      await scheduleDefaultRepoSeed(
        repos: repos,
        registry: registry(),
        onLoadExtractor: (id, js) async => loaded.add(id),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(loaded, ['repoex']);
      // extractors.json fetched exactly once, for the second repo only.
      expect(requested.where((u) => u.endsWith('/extractors.json')).toList(), [
        'https://raw.githubusercontent.com/Cukurikik/hutatsu-extensions/'
            'main/extractors.json',
      ]);
    },
  );

  test('extractor sync runs even when seed marker already done', () async {
    // Pre-mark both seeds done and keep the second repo registered:
    // seed must skip, extractor sync must not.
    final markerBox = await Hive.openBox<Map>('default_repo_seed');
    await markerBox.put('seeded_v1', {'done': true});
    await markerBox.put('seeded_hutatsu_extensions_v1', {'done': true});
    await Hive.box<Map>(ProviderReposRegistry.boxName)
        .put(kSecondDefaultRepoUrl, {'url': kSecondDefaultRepoUrl});
    final dio = Dio()
      ..httpClientAdapter = _RoutingAdapter((options) {
        if (options.uri.path.endsWith('/extractors.json')) {
          return ResponseBody.fromString(
            jsonEncode([
              {
                'id': 'repoex',
                'name': 'Repo Ex',
                'version': '1.0.0',
                'file': 'extractors/repoex.js',
                'hosts': ['repoex.example'],
              },
            ]),
            200,
          );
        }
        if (options.uri.path.endsWith('/extractors/repoex.js')) {
          return ResponseBody.fromString(
            'function getInfo(){return{hosts:["repoex.example"]};}',
            200,
          );
        }
        return ResponseBody.fromString('[]', 200);
      });
    final repos = ProviderReposRegistry(
      dio: dio,
      indexCache: IndexCache(boxName: 'index_cache_seed_test'),
    );
    final loaded = <String>[];
    await scheduleDefaultRepoSeed(
      repos: repos,
      registry: registry(),
      onLoadExtractor: (id, js) async => loaded.add(id),
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(loaded, ['repoex']);
  });

  test('offline boot loads cached extractor JS, no cache no crash',
      () async {
    ProviderReposRegistry reposFailing() {
      final dio = Dio()
        ..httpClientAdapter = _RoutingAdapter(
          (options) => ResponseBody.fromString('down', 500),
        );
      return ProviderReposRegistry(
        dio: dio,
        indexCache: IndexCache(boxName: 'index_cache_seed_test'),
      );
    }

    // No cache yet: failure is reported, nothing throws.
    final loaded = <String>[];
    final noCache = await syncDefaultRepoExtractors(
      repos: reposFailing(),
      onLoadExtractor: (id, js) async => loaded.add(id),
    );
    expect(noCache.failed, 1);
    expect(noCache.fromCache, 0);
    expect(loaded, isEmpty);

    // Seed the cache as a previous online boot would have.
    final box = Hive.box<Map>(kRepoExtractorCacheBox);
    await box.put(kSecondDefaultRepoUrl, {
      'entries': [
        {
          'id': 'repoex',
          'name': 'Repo Ex',
          'version': '1.0.0',
          'file': 'extractors/repoex.js',
          'hosts': ['repoex.example'],
          'js': 'function getInfo(){return{hosts:["repoex.example"]};}',
        },
      ],
    });
    final cached = await syncDefaultRepoExtractors(
      repos: reposFailing(),
      onLoadExtractor: (id, js) async => loaded.add(id),
    );
    expect(cached.fromCache, 1);
    expect(loaded, ['repoex']);
  });

  // Owner 29 Dec 2026 (ext focus): removing "Hutatsu Extension"
  // must stop extractor sync too, and clear the cached JS.
  test('repo removed + marker done: no sync, cache cleared', () async {
    final markerBox = await Hive.openBox<Map>('default_repo_seed');
    await markerBox.put(kSecondDefaultRepoSeedMarker, {'done': true});
    final cacheBox = await Hive.openBox<Map>(kRepoExtractorCacheBox);
    await cacheBox.put(kSecondDefaultRepoUrl, {
      'entries': [
        {
          'id': 'repoex',
          'hosts': ['repoex.example'],
          'js': 'function getInfo(){return{hosts:["repoex.example"]};}',
        },
      ],
    });
    var requests = 0;
    final dio = Dio()
      ..httpClientAdapter = _RoutingAdapter((options) {
        requests++;
        return ResponseBody.fromString('[]', 200);
      });
    final repos = ProviderReposRegistry(
      dio: dio,
      indexCache: IndexCache(boxName: 'index_cache_seed_test'),
    );
    final loaded = <String>[];
    final result = await syncDefaultRepoExtractors(
      repos: repos,
      onLoadExtractor: (id, js) async => loaded.add(id),
    );
    expect(result.skippedRemoved, isTrue);
    expect(result.loaded, 0);
    expect(loaded, isEmpty);
    expect(requests, 0);
    expect(cacheBox.get(kSecondDefaultRepoUrl), isNull);
  });

  test('fresh install (no repo, marker not done) still syncs', () async {
    final dio = Dio()
      ..httpClientAdapter = _RoutingAdapter((options) {
        if (options.uri.path.endsWith('/extractors.json')) {
          return ResponseBody.fromString(
            jsonEncode([
              {
                'id': 'repoex',
                'name': 'Repo Ex',
                'version': '1.0.0',
                'file': 'extractors/repoex.js',
                'hosts': ['repoex.example'],
              },
            ]),
            200,
          );
        }
        return ResponseBody.fromString(
          'function getInfo(){return{hosts:["repoex.example"]};}',
          200,
        );
      });
    final repos = ProviderReposRegistry(
      dio: dio,
      indexCache: IndexCache(boxName: 'index_cache_seed_test'),
    );
    final loaded = <String>[];
    final result = await syncDefaultRepoExtractors(
      repos: repos,
      onLoadExtractor: (id, js) async => loaded.add(id),
    );
    expect(result.skippedRemoved, isFalse);
    expect(loaded, ['repoex']);
  });

  test('offline + repo present falls back to cache', () async {
    final markerBox = await Hive.openBox<Map>('default_repo_seed');
    await markerBox.put(kSecondDefaultRepoSeedMarker, {'done': true});
    await Hive.box<Map>(ProviderReposRegistry.boxName)
        .put(kSecondDefaultRepoUrl, {'url': kSecondDefaultRepoUrl});
    final cacheBox = await Hive.openBox<Map>(kRepoExtractorCacheBox);
    await cacheBox.put(kSecondDefaultRepoUrl, {
      'entries': [
        {
          'id': 'repoex',
          'hosts': ['repoex.example'],
          'js': 'function getInfo(){return{hosts:["repoex.example"]};}',
        },
      ],
    });
    final dio = Dio()
      ..httpClientAdapter = _RoutingAdapter(
        (options) => ResponseBody.fromString('down', 500),
      );
    final repos = ProviderReposRegistry(
      dio: dio,
      indexCache: IndexCache(boxName: 'index_cache_seed_test'),
    );
    final loaded = <String>[];
    final result = await syncDefaultRepoExtractors(
      repos: repos,
      onLoadExtractor: (id, js) async => loaded.add(id),
    );
    expect(result.skippedRemoved, isFalse);
    expect(result.fromCache, 1);
    expect(loaded, ['repoex']);
    expect(cacheBox.get(kSecondDefaultRepoUrl), isNotNull);
  });

  test('sync runs after second seed settles, not in parallel', () async {
    final requested = <String>[];
    final dio = Dio()
      ..httpClientAdapter = _RoutingAdapter((options) {
        requested.add(options.uri.toString());
        if (options.uri.path.endsWith('/extractors.json')) {
          return ResponseBody.fromString('[]', 200);
        }
        return ResponseBody.fromString('[]', 200);
      });
    final repos = ProviderReposRegistry(
      dio: dio,
      indexCache: IndexCache(boxName: 'index_cache_seed_test'),
    );
    await scheduleDefaultRepoSeed(
      repos: repos,
      registry: registry(),
      onLoadExtractor: (id, js) async {},
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final seedIdx = requested.indexWhere(
      (u) => u == kSecondDefaultRepoUrl,
    );
    final syncIdx = requested.indexWhere(
      (u) => u.endsWith('/extractors.json'),
    );
    expect(seedIdx, greaterThanOrEqualTo(0));
    expect(syncIdx, greaterThan(seedIdx));
  });

  test('default Aniyomi repo seeded once, removal sticks', () async {
    expect(await ensureDefaultAniyomiRepoSeed(), isTrue);
    final box = Hive.box<String>('aniyomi_repos');
    expect(box.values, contains(kDefaultAniyomiRepoUrl));
    await box.clear();
    expect(await ensureDefaultAniyomiRepoSeed(), isFalse);
    expect(box.values, isEmpty);
  });
  test('second repo sync installs new, updates newer, keeps removals',
      () async {
    String index(List<Map<String, String>> rows) => jsonEncode([
          for (final r in rows)
            {
              'id': r['id'],
              'name': r['id'],
              'version': r['version'],
              'type': 'anime',
              'lang': 'id',
              'file': 'providers/${r['id']}.js',
            },
        ]);
    final reg = registry();
    // First sync (fresh install): both entries install.
    final first = await syncSecondDefaultRepo(
      repos: reposWith(index([
        {'id': 'old1', 'version': '1.0.0'},
        {'id': 'gone1', 'version': '1.0.0'},
      ])),
      registry: reg,
    );
    expect(first.installed, 2);
    expect(first.failed, 0);
    // User uninstalls gone1; repo gains new1 and bumps old1.
    await reg.uninstall(
      ProviderRegistry.providerKey(
        const RepoUrl(kSecondDefaultRepoUrl),
        const SourceId('gone1'),
      ),
    );
    final second = await syncSecondDefaultRepo(
      repos: reposWith(index([
        {'id': 'old1', 'version': '1.1.0'},
        {'id': 'gone1', 'version': '1.0.0'},
        {'id': 'new1', 'version': '1.0.0'},
      ])),
      registry: reg,
    );
    expect(second.installed, 2); // old1 update + new1, gone1 stays removed
    final byName = {for (final e in reg.getAllInstalled()) e.name: e.version};
    expect(byName, {'old1': '1.1.0', 'new1': '1.0.0'});
    // Third sync with the same index is a no-op.
    final third = await syncSecondDefaultRepo(
      repos: reposWith(index([
        {'id': 'old1', 'version': '1.1.0'},
        {'id': 'gone1', 'version': '1.0.0'},
        {'id': 'new1', 'version': '1.0.0'},
      ])),
      registry: reg,
    );
    expect(third.installed, 0);
    expect(third.failed, 0);
  });

  test('second repo sync skips when user removed the repo', () async {
    final reg = registry();
    final repos = reposWith(jsonEncode([
      {
        'id': 'ani9',
        'name': 'Ani Nine',
        'version': '1.0.0',
        'type': 'anime',
        'lang': 'id',
        'file': 'providers/ani9.js',
      },
    ]));
    await syncSecondDefaultRepo(repos: repos, registry: reg);
    await repos.remove(const WebUrl(kSecondDefaultRepoUrl));
    final again = await syncSecondDefaultRepo(repos: repos, registry: reg);
    expect(again.skipped, isTrue);
    expect(repos.get(const WebUrl(kSecondDefaultRepoUrl)), isNull);
  });
}

class _ManifestAdapter implements HttpClientAdapter {
  _ManifestAdapter(this.body);
  final String body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

class _NoopFetcher implements ProviderJsFetcher {
  @override
  Future<CachedProvider> fetch({
    required String name,
    required WebUrl url,
    bool force = false,
  }) async => CachedProvider(
    name: name,
    jsCode: '',
    url: WebUrl(url),
    fetchedAt: DateTime.now(),
  );

  @override
  Future<void> remove(String name) async {}
}

class _NoopLoader implements ProviderRuntimeLoader {
  @override
  JsProvider? get(EntityId id) => null;

  @override
  Future<void> load({
    required SourceId sourceId,
    required String jsSource,
    RepoUrl originRepoUrl = const RepoUrl(''),
    String displayName = '',
  }) async {}

  @override
  void setSettings(SourceId sourceId, Map<String, dynamic> settings) {}

  @override
  void remove(EntityId id) {}
}

class _RoutingAdapter implements HttpClientAdapter {
  _RoutingAdapter(this.handler);
  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => handler(options);

  @override
  void close({bool force = false}) {}
}
