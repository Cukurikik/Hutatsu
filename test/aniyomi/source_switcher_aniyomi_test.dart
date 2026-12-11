import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_provider.dart';
import 'package:hutatsu/core/aniyomi/aniyomi_source_info.dart';
import 'package:hutatsu/core/di/injector.dart' show sl;
import 'package:hutatsu/core/playback/playback_prefs.dart';
import 'package:hutatsu/core/provider/cloudstream_provider.dart';
import 'package:hutatsu/core/provider/provider_downloader.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/ui/source_switcher.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// ---------------------------------------------------------------------------
// Stubs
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

// ---------------------------------------------------------------------------
// Helpers
// ---------------------------------------------------------------------------

AniyomiSourceInfo _makeInfo({
  EntityNumericId id = const EntityNumericId(1),
  String name = 'TestSource',
  String lang = 'en',
  String pkg = 'com.test',
}) =>
    AniyomiSourceInfo(
      id: EntityNumericId(id),
      name: name,
      lang: lang,
      baseUrl: BaseUrl('https://example.com'),
      pkg: pkg,
      nsfw: false,
    );

// ---------------------------------------------------------------------------
// Tests
// ---------------------------------------------------------------------------

void main() {
  // ── AniyomiManager unit tests (no GetIt, no Hive) ─────────────────────────
  group('AniyomiManager', () {
    late AniyomiManager manager;

    setUp(() => manager = AniyomiManager());

    test('get() returns null when nothing is registered', () {
      expect(manager.get(SourceId('ani:999')), isNull);
    });

    test('register() then get() returns the provider by sourceId', () {
      final provider = AniyomiProvider(info: _makeInfo(id: EntityNumericId(1), name: 'HiAnime'));
      manager.register(provider);
      expect(manager.get(SourceId('ani:1')), same(provider));
      expect(manager.get(SourceId('ani:1'))?.displayName, 'HiAnime');
    });

    test('_label equivalent: ani: id resolves to "Ani · <name>"', () {
      // The _label getter in SourceSwitcher performs exactly this lookup.
      manager.register(AniyomiProvider(info: _makeInfo(id: EntityNumericId(8272), name: 'HiAnime')));
      final name = manager.get(SourceId('ani:8272'))?.displayName;
      expect(name, 'HiAnime');
      final label =
          (name != null && name.isNotEmpty) ? 'Ani · $name' : 'ani:8272';
      expect(label, 'Ani · HiAnime');
    });

    test('get() returns raw id fallback when source is not registered', () {
      const currentId = 'ani:8272';
      final name = manager.get(SourceId(currentId))?.displayName;
      // When name is null, the getter falls back to the raw id.
      final label =
          (name != null && name.isNotEmpty) ? 'Ani · $name' : currentId;
      expect(label, 'ani:8272');
    });

    test('registerAll() registers every provider in the list', () {
      manager.registerAll([
        AniyomiProvider(info: _makeInfo(id: EntityNumericId(1), name: 'A', pkg: 'com.a')),
        AniyomiProvider(info: _makeInfo(id: EntityNumericId(2), name: 'B', pkg: 'com.b')),
      ]);
      expect(manager.all, hasLength(2));
    });

    test('removeWhere() removes matching provider by pkg', () {
      manager.registerAll([
        AniyomiProvider(info: _makeInfo(id: EntityNumericId(1), pkg: 'com.s1')),
        AniyomiProvider(info: _makeInfo(id: EntityNumericId(2), pkg: 'com.s2')),
      ]);
      manager.removeWhere(
        (p) => p is AniyomiProvider && p.info.pkg == 'com.s1',
      );
      expect(manager.get(SourceId('ani:1')), isNull);
      expect(manager.get(SourceId('ani:2')), isNotNull);
    });

    test('removeWhere() is a no-op when predicate matches nothing', () {
      manager.register(AniyomiProvider(info: _makeInfo(id: EntityNumericId(1), pkg: 'com.keep')));
      manager.removeWhere((p) => p is AniyomiProvider && p.info.pkg == 'com.gone');
      expect(manager.all, hasLength(1));
    });
  });

  // ── categorizedSources includes Aniyomi (integration, uses GetIt + Hive) ──
  // Uses setUpAll/tearDownAll so Hive is initialised once for the group,
  // avoiding the "box already open" conflict caused by per-test reinit.
  group('categorizedSources', () {
    late Directory tempDir;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('cat_src_ani_test');
      Hive.init(tempDir.path);
      await ProviderRegistry.init();
      await PlaybackPrefs.init();
      await CloudStreamManager.init();

      sl.registerSingleton<ProviderRegistry>(
        ProviderRegistry(
          downloader: _FakeFetcher(),
          manager: _FakeManager(),
        ),
      );
      sl.registerSingleton<PlaybackPrefs>(PlaybackPrefs());
      sl.registerSingleton<CloudStreamManager>(CloudStreamManager());

      final aniMgr = AniyomiManager();
      aniMgr.register(
        AniyomiProvider(
          info: _makeInfo(id: EntityNumericId(42), name: 'HiAnime', pkg: 'eu.kanade.hianime'),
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

    test('Aniyomi source appears in anime bucket with correct id and label', () {
      final buckets = categorizedSources();
      final aniRow =
          buckets.anime.where((r) => r.id == 'ani:42').toList();
      expect(aniRow, hasLength(1));
      expect(aniRow.first.label, 'Ani · HiAnime');
      expect(aniRow.first.repo, 'Aniyomi');
    });

    test('sourceRowName strips every ecosystem tag', () {
      // What the bucket sort orders on. Sorting the tagged label instead put
      // every CloudStream row under "C" and would have put the app's own under
      // "Z" the moment they were tagged — this is what keeps a bucket ordered
      // by what a source is CALLED.
      expect(sourceRowName('Z · AniKoto'), 'AniKoto');
      expect(sourceRowName('Ani · AniKoto'), 'AniKoto');
      expect(sourceRowName('CS · MovieBox'), 'MovieBox');
      expect(sourceRowName('Mihon · MangaDex'), 'MangaDex');
      expect(sourceRowName('LNReader · Plugin A'), 'Plugin A');
      // An untagged name is returned as-is, not mangled.
      expect(sourceRowName('AniKoto'), 'AniKoto');
      // Only the FIRST tag goes — a source with a dot in its own name keeps it.
      expect(sourceRowName('Z · Anime· Land'), 'Anime· Land');
    });

    test('Aniyomi source does NOT appear in movies or nsfw buckets', () {
      final buckets = categorizedSources();
      expect(buckets.movies.any((r) => r.id == 'ani:42'), isFalse);
      expect(buckets.nsfw.any((r) => r.id == 'ani:42'), isFalse);
    });
  });
}
