import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/di/injector.dart' show sl;
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_downloader.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/provider/provider_repo_registry.dart';
import 'package:hutatsu/core/ui/source_switcher.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// ---------------------------------------------------------------------------
// Regression test for the source-switching lag bug: filterBucketsForMode (and
// categorizedSources) used to resolve each row's ProviderType via
// sourceTypeOf -> ProviderRegistry.typeOf -> ProviderReposRegistry.getAll(),
// which fully re-deserializes every cached repo manifest from Hive on EVERY
// call. That meant one getAll() per row instead of one per picker-open. This
// file proves the fixed cost, so the per-row shape can't quietly come back.
// ---------------------------------------------------------------------------

class _FakeManager implements ProviderRuntimeLoader {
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

class _FakeFetcher implements ProviderJsFetcher {
  @override
  Future<CachedProvider> fetch({
    required String name,
    required WebUrl url,
    bool force = false,
  }) async =>
      CachedProvider(name: name, jsCode: '', url: WebUrl(url), fetchedAt: DateTime.now());
  @override
  Future<void> remove(String name) async {}
}

/// Counts calls to [getAll] — the expensive full-manifest deserialize + sort
/// — so a test can assert it's invoked a fixed number of times per picker
/// operation, not once per row.
class _CountingReposRegistry extends ProviderReposRegistry {
  _CountingReposRegistry(Dio dio) : super(dio: dio);
  int getAllCalls = 0;

  // Manifest lookups read every repo on the device (getAllRaw), not one
  // profile's view — that's the full deserialize + sort being counted.
  @override
  List<ProviderRepo> getAllRaw() {
    getAllCalls++;
    return super.getAllRaw();
  }
}

/// Same seeding shape as reading_source_buckets_test.dart / source_picker_test.dart.
Future<void> _seedJsSource({
  required EntityId id,
  required String type,
  RepoUrl repoUrl = const RepoUrl('https://example.com/repo/index.json'),
}) async {
  final reposBox = Hive.box<Map>(ProviderReposRegistry.boxName);
  final existingRaw = reposBox.get(repoUrl);
  final existingSources = existingRaw == null
      ? const <RepoSource>[]
      : ProviderRepo.fromJson(Map<String, dynamic>.from(existingRaw)).sources;
  final repo = ProviderRepo(
    url: WebUrl(repoUrl),
    name: 'Test Repo',
    description: '',
    lastSyncedAt: DateTime.now(),
    sources: [
      ...existingSources,
      RepoSource(id: EntityId(id), name: id, version: '1.0.0', type: type, lang: 'en', file: '$id.js'),
    ],
  );
  await reposBox.put(repoUrl, repo.toJson());

  final regBox = Hive.box<Map>(ProviderRegistry.boxName);
  final entry = ProviderRegistryEntry(
    name: id,
    url: WebUrl('$repoUrl/$id.js'),
    originRepoUrl: RepoUrl(repoUrl),
    displayName: id,
  );
  await regBox.put(ProviderRegistry.providerKey(RepoUrl(repoUrl), SourceId(id)), entry.toJson());
}

void main() {
  late Directory tempDir;
  late _CountingReposRegistry repos;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('source_switcher_perf_test');
    Hive.init(tempDir.path);
    await ProviderRegistry.init();
    await ProviderReposRegistry.init();
    await PlaybackPrefs.init();
    await CloudStreamManager.init();

    repos = _CountingReposRegistry(Dio());
    sl.registerSingleton<ProviderRegistry>(
      ProviderRegistry(downloader: _FakeFetcher(), manager: _FakeManager(), repos: repos),
    );
    sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
    sl.registerSingleton<CloudStreamManager>(CloudStreamManager());
    sl.registerSingleton<AniyomiManager>(AniyomiManager());
  });

  tearDown(() async {
    await sl.reset();
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test(
    'filterBucketsForMode resolves the repo-manifest map once per call, '
    'not once per row',
    () async {
      // Spread rows across two repos so getAll() has real deserialize work
      // to do on every call, matching the reported shape (N rows x R repos).
      for (var i = 0; i < 8; i++) {
        await _seedJsSource(
          id: EntityId('js:a$i'),
          type: 'anime',
          repoUrl: RepoUrl('https://example.com/repoA/index.json'),
        );
      }
      for (var i = 0; i < 8; i++) {
        await _seedJsSource(
          id: EntityId('js:b$i'),
          type: 'movie',
          repoUrl: RepoUrl('https://example.com/repoB/index.json'),
        );
      }

      final raw = categorizedSources();
      expect(raw.anime.length + raw.movies.length, 16); // sanity: rows landed

      repos.getAllCalls = 0; // isolate the call under test

      final filtered = filterBucketsForMode(raw, ContentMode.anime);

      // Before the fix this was 16 (one getAll() per row across every
      // bucket). The fix hoists the id->type resolution to one map built
      // once per filterBucketsForMode call.
      expect(repos.getAllCalls, 1);
      expect(filtered.anime.length + filtered.movies.length, 16);
    },
  );

  test(
    'categorizedSources resolves the repo-manifest map once per call, not '
    'twice per row',
    () async {
      for (var i = 0; i < 5; i++) {
        await _seedJsSource(id: EntityId('js:x$i'), type: 'anime');
      }

      repos.getAllCalls = 0;
      categorizedSources();

      // Before the fix this was 11 (1 for nsfwSourceIds() + 2 per row: one
      // via reg.typeOf(), one via sourceTypeOf()). nsfwSourceIds() is its
      // own single upfront getAll() call and is untouched by this fix, so
      // the fixed cost here is 1 (nsfw) + 1 (the hoisted type map) = 2,
      // regardless of row count.
      expect(repos.getAllCalls, 2);
    },
  );
}
