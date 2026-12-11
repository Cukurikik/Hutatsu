import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_provider.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart';
import 'package:hutatsu/core/di/injector.dart' show sl;
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_downloader.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/ui/source_switcher.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// ---------------------------------------------------------------------------
// Stubs (same shape as test/aniyomi/source_switcher_aniyomi_test.dart)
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

void main() {
  // ── Pure filter function — no DI, no Hive ─────────────────────────────────
  group('filterSourcesForMode', () {
    final srcs = {
      'js:a': ProviderType.anime,
      'js:mv': ProviderType.movie,
      'js:m': ProviderType.manga,
      'js:n': ProviderType.novel,
    };
    Map<String, ProviderType> f(ContentMode m) =>
        filterSourcesForMode(srcs, m, (t) => t);

    test('anime mode sees anime+movie sources, reading modes see only their own', () {
      expect(f(ContentMode.anime).keys, ['js:a', 'js:mv']); // unchanged today
      expect(f(ContentMode.manga).keys, ['js:m']);
      expect(f(ContentMode.novel).keys, ['js:n']);
    });

    test('anime mode is byte-identical to the unfiltered map for an anime/movie-only set', () {
      // This is the hard constraint ("don't touch anime mode") expressed as a
      // test: filtering must drop and reorder NOTHING when every source is
      // already anime or movie typed.
      final animeMovieOnly = {
        'js:a': ProviderType.anime,
        'cs:x': ProviderType.movie,
        'ani:1': ProviderType.anime,
      };
      final filtered =
          filterSourcesForMode(animeMovieOnly, ContentMode.anime, (t) => t);
      expect(filtered, animeMovieOnly);
      expect(filtered.keys.toList(), animeMovieOnly.keys.toList());
    });
  });

  // ── Wiring: sourceTypeOf + filterBucketsForMode (uses GetIt + Hive) ───────
  group('filterBucketsForMode', () {
    late Directory tempDir;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('mode_filtered_src_test');
      Hive.init(tempDir.path);
      await ProviderRegistry.init();
      await PlaybackPrefs.init();
      await CloudStreamManager.init();

      sl.registerSingleton<ProviderRegistry>(
        ProviderRegistry(downloader: _FakeFetcher(), manager: _FakeManager()),
      );
      sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
      sl.registerSingleton<CloudStreamManager>(CloudStreamManager());

      final aniMgr = AniyomiManager();
      aniMgr.register(
        AniyomiProvider(
          info: AniyomiSourceInfo(
            id: EntityNumericId(42),
            name: 'HiAnime',
            lang: 'en',
            baseUrl: BaseUrl('https://example.com'),
            pkg: 'eu.kanade.hianime',
            nsfw: false,
          ),
        ),
      );
      sl.registerSingleton<AniyomiManager>(aniMgr);
    });

    tearDownAll(() async {
      await sl.reset();
      await Hive.close();
      try {
        await tempDir.delete(recursive: true);
      } catch (_) {}
    });

    test('Aniyomi sources are always ProviderType.anime', () {
      expect(sourceTypeOf(EntityId('ani:42')), ProviderType.anime);
    });

    test('an id with no cached manifest defaults to anime (matches categorizedSources)', () {
      expect(sourceTypeOf(EntityId('js:nowhere')), ProviderType.anime);
    });

    test('anime mode: filtered buckets are byte-identical to categorizedSources()', () {
      final raw = categorizedSources();
      final filtered = filterBucketsForMode(raw, ContentMode.anime);
      expect(filtered.anime, raw.anime);
      expect(filtered.movies, raw.movies);
      expect(filtered.nsfw, raw.nsfw);
    });

    test('manga mode: an anime-only source set filters down to nothing', () {
      final raw = categorizedSources();
      expect(raw.anime.any((r) => r.id == 'ani:42'), isTrue); // sanity
      final filtered = filterBucketsForMode(raw, ContentMode.manga);
      expect(filtered.anime.any((r) => r.id == 'ani:42'), isFalse);
    });

    test(
      'anime mode never drops or reorders rows that share a sourceId '
      '(the same source installed from two different repos)',
      () {
        // A map-by-id round trip would collapse these into one row — a real
        // regression, since ProviderRegistry keys entries by repoUrl+sourceId
        // and explicitly supports the same sourceId installed twice.
        final buckets = (
          anime: <({EntityId id, String label, String? repo, String? icon})>[
            (id: EntityId('js:dup'), label: 'Dup', repo: 'repoA', icon: null),
            (id: EntityId('js:dup'), label: 'Dup', repo: 'repoB', icon: null),
            (id: EntityId('js:solo'), label: 'Solo', repo: null, icon: null),
          ],
          movies: const <({EntityId id, String label, String? repo, String? icon})>[],
          nsfw: const <({EntityId id, String label, String? repo, String? icon})>[],
          manga: const <({EntityId id, String label, String? repo, String? icon})>[],
          novel: const <({EntityId id, String label, String? repo, String? icon})>[],
        );
        final filtered = filterBucketsForMode((anime: (buckets.anime).map((e) => (id: EntityId(e.id), label: e.label, repo: e.repo, icon: e.icon)).toList(), movies: (buckets.movies).map((e) => (id: EntityId(e.id), label: e.label, repo: e.repo, icon: e.icon)).toList(), nsfw: (buckets.nsfw).map((e) => (id: EntityId(e.id), label: e.label, repo: e.repo, icon: e.icon)).toList(), manga: (buckets.manga).map((e) => (id: EntityId(e.id), label: e.label, repo: e.repo, icon: e.icon)).toList(), novel: (buckets.novel).map((e) => (id: EntityId(e.id), label: e.label, repo: e.repo, icon: e.icon)).toList()), ContentMode.anime);
        expect(filtered.anime, buckets.anime); // byte-identical: all 3 survive, in order
        expect(
          filtered.anime.map((r) => r.repo).toList(),
          ['repoA', 'repoB', null], // each duplicate keeps its own repo tag
        );
      },
    );
  });
}
