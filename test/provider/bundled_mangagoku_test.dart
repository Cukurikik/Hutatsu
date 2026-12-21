
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/provider/provider_downloader.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _FakeManager implements ProviderRuntimeLoader {
  final Set<String> loaded = {};

  @override
  JsProvider? get(EntityId id) => null;

  @override
  Future<void> load({
    required SourceId sourceId,
    required String jsSource,
    RepoUrl originRepoUrl = const RepoUrl(''),
    String displayName = '',
  }) async {
    loaded.add(sourceId);
  }

  @override
  void setSettings(SourceId sourceId, Map<String, dynamic> s) {}

  @override
  void remove(EntityId id) => loaded.remove(id);
}

class _FakeFetcher implements ProviderJsFetcher {
  @override
  Future<CachedProvider> fetch({
    required String name,
    required WebUrl url,
    bool force = false,
  }) async =>
      CachedProvider(
        name: name,
        jsCode: '// $name',
        url: WebUrl(url),
        fetchedAt: DateTime.now(),
      );

  @override
  Future<void> remove(String name) async {}
}

/// P0 RB3 isi ulang 12: MangaGoku is the third built-in manga source
/// (studied live 2026-12-21: SSR catalog/search/genre lists, full
/// chapter list via /api/manga/SLUG/chapters because the SSR detail
/// only carries first + latest 10, page images 200 only with a
/// Referer header). Same seams as MangaDex/MangaKatana: bundled
/// asset, purge keep-list, type/mode resolution with no manifest.
void main() {
  late Directory tempDir;
  late _FakeManager manager;
  late ProviderRegistry registry;

  setUp(() async {
    tempDir =
        await Directory.systemTemp.createTemp('bundled_mangagoku_test');
    Hive.init(tempDir.path);
    await ProviderRegistry.init();
    manager = _FakeManager();
    registry = ProviderRegistry(downloader: _FakeFetcher(), manager: manager);
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    await tempDir.delete(recursive: true);
  });

  test('bundled asset exists, is a manga provider, and is in pubspec', () {
    final js = File('providers/mangagoku.js').readAsStringSync();
    expect(js, contains("type: 'manga'"));
    expect(js, contains('function getPages'));
    expect(js, contains('function getChapters'));
    expect(js, contains('mangagoku.com'));
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- providers/mangagoku.js'));
  });

  test('chapter list uses the site API, images carry Referer', () {
    final js = File('providers/mangagoku.js').readAsStringSync();
    expect(js, contains("'/api/manga/' + slug + '/chapters'"));
    expect(js, contains('coverHeaders'));
    expect(js, contains("'Referer': SITE + '/'"));
    expect(js, contains('/manga-list/latest-manga'));
    expect(js, contains('/search?q='));
    expect(js, contains('bad genre slug'));
  });

  test('typeOf/typeMapOf resolve mangagoku as manga with no repos', () {
    expect(registry.typeOf(SourceId('mangagoku')), 'manga');
    expect(registry.typeMapOf()['mangagoku'], 'manga');
    expect(registry.manifestMapsOf().types['mangagoku'], 'manga');
  });

  test('purgeBundled keeps all three shipped manga sources', () async {
    for (final name in ['mangadex', 'mangakatana', 'mangagoku', 'legacy']) {
      await registry.installFromBundled(name: name, jsSource: '// $name');
    }
    await registry.purgeBundled(keep: {'mangadex', 'mangakatana', 'mangagoku'});
    final names = registry.getAll().map((e) => e.name).toList()..sort();
    expect(names, ['mangadex', 'mangagoku', 'mangakatana']);
    expect(manager.loaded, isNot(contains('legacy')));
  });

  test('bundled mangagoku belongs to manga mode, not streaming', () {
    expect(
        sourceIdMatchesContentMode(SourceId('mangagoku'), ContentMode.manga),
        isTrue);
    expect(
        sourceIdMatchesContentMode(SourceId('mangagoku'), ContentMode.anime),
        isFalse);
    expect(
        sourceIdMatchesContentMode(SourceId('mangagoku'), ContentMode.novel),
        isFalse);
  });
}
