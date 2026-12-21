import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
import 'package:hutatsu/core/models/media_detail.dart';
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
        fetchedAt: DateTime.utc(2026, 12, 21),
      );

  @override
  Future<void> remove(String name) async {}
}

/// P0 RB3 isi ulang 18: MangaSushi is the fifth built-in manga
/// source (studied live 2026-12-21 from plantain: Madara catalog
/// 20 cards, genre rows 12, search no-match 0 honestly, unknown
/// slug 404, chapters only via POST ajax/chapters - Game of
/// Familia 87 chapters, chapter-1 carries 60 page images in one
/// fetch, bare image GET 200 JPEG). Same seams as the other
/// four: bundled asset, purge keep-list, type/mode resolution
/// with no manifest.
void main() {
  late Directory tempDir;
  late _FakeManager manager;
  late ProviderRegistry registry;

  setUp(() async {
    tempDir =
        await Directory.systemTemp.createTemp('bundled_mangasushi_test');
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
    final js = File('providers/mangasushi.js').readAsStringSync();
    expect(js, contains("type: 'manga'"));
    expect(js, contains('function getPages'));
    expect(js, contains('function getChapters'));
    expect(js, contains('mangasushi.org'));
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- providers/mangasushi.js'));
  });

  test('catalog/search/genre/ajax-chapters paths pinned', () {
    final js = File('providers/mangasushi.js').readAsStringSync();
    expect(js, contains('/manga-genre/'));
    expect(js, contains('post_type=wp-manga'));
    expect(js, contains('/ajax/chapters/'));
    expect(js, contains("method: 'POST'"));
    expect(js, contains('coverHeaders'));
    expect(js, contains('bad genre'));
  });

  test('typeOf/typeMapOf resolve mangasushi as manga with no repos', () {
    expect(registry.typeOf(SourceId('mangasushi')), 'manga');
    expect(registry.typeMapOf()['mangasushi'], 'manga');
    expect(registry.manifestMapsOf().types['mangasushi'], 'manga');
  });

  test('purgeBundled keeps all five shipped manga sources', () async {
    for (final name in [
      'mangadex',
      'mangakatana',
      'mangagoku',
      'mangapill',
      'mangasushi',
      'legacy'
    ]) {
      await registry.installFromBundled(name: name, jsSource: '// $name');
    }
    await registry.purgeBundled(keep: {
      'mangadex',
      'mangakatana',
      'mangagoku',
      'mangapill',
      'mangasushi'
    });
    final names = registry.getAll().map((e) => e.name).toList()..sort();
    expect(names,
        ['mangadex', 'mangagoku', 'mangakatana', 'mangapill', 'mangasushi']);
    expect(manager.loaded, isNot(contains('legacy')));
  });

  test('bundled mangasushi belongs to manga mode, not streaming', () {
    expect(
        sourceIdMatchesContentMode(
            SourceId('mangasushi'), ContentMode.manga),
        isTrue);
    expect(
        sourceIdMatchesContentMode(
            SourceId('mangasushi'), ContentMode.anime),
        isFalse);
    expect(
        sourceIdMatchesContentMode(
            SourceId('mangasushi'), ContentMode.novel),
        isFalse);
  });

  test('MediaDetail parses Sushi genres/status contract', () {
    final detail = MediaDetail.fromJson({
      'id': 'game-of-familia-kazoku-senki',
      'title': 'Game of Familia: Kazoku Senki',
      'url': 'game-of-familia-kazoku-senki',
      'status': 'ongoing',
      'genres': ['Action', 'Adventure', 'Isekai'],
      'studios': <dynamic>[],
      'score': null,
      'year': null,
      'type': 'manga',
      'sourceId': 'mangasushi',
      'episodes': <dynamic>[],
    });
    expect(detail.genres, hasLength(3));
    expect(detail.status, MediaStatus.ongoing);
  });
}
