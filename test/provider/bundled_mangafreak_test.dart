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

/// P0 RB3 isi ulang 22: MangaFreak is the seventh built-in manga
/// source (studied live 2026-12-21 from plantain: SSR catalog
/// 30 cards, genre rows 15, search one piece 7 / no-match 0
/// honestly, unknown slug redirects home so detail throws,
/// chapters in the detail fetch - One Piece 1208 incl. letter
/// suffixes, chapter 1 carries 54 page images in one fetch,
/// bare image GET 200 JPEG 169378 bytes). Same seams as the
/// other six: bundled asset, purge keep-list, type/mode
/// resolution with no manifest.
void main() {
  late Directory tempDir;
  late _FakeManager manager;
  late ProviderRegistry registry;

  setUp(() async {
    tempDir =
        await Directory.systemTemp.createTemp('bundled_mangafreak_test');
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
    final js = File('providers/mangafreak.js').readAsStringSync();
    expect(js, contains("type: 'manga'"));
    expect(js, contains('function getPages'));
    expect(js, contains('function getChapters'));
    expect(js, contains('ww3.mangafreak.me'));
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- providers/mangafreak.js'));
  });

  test('catalog/search/genre/chapter paths pinned', () {
    final js = File('providers/mangafreak.js').readAsStringSync();
    expect(js, contains('/Latest_Releases'));
    expect(js, contains('/Genre/'));
    expect(js, contains('/Find/'));
    expect(js, contains('/Manga/'));
    expect(js, contains('images.mangafreak.me'));
    expect(js, contains('coverHeaders'));
    expect(js, contains('bad genre'));
    expect(js, contains('detail not found'));
  });

  test('typeOf/typeMapOf resolve mangafreak as manga with no repos', () {
    expect(registry.typeOf(SourceId('mangafreak')), 'manga');
    expect(registry.typeMapOf()['mangafreak'], 'manga');
    expect(registry.manifestMapsOf().types['mangafreak'], 'manga');
  });

  test('purgeBundled keeps all seven shipped manga sources', () async {
    for (final name in [
      'mangadex',
      'mangakatana',
      'mangagoku',
      'mangapill',
      'mangasushi',
      'mangaread',
      'mangafreak',
      'legacy'
    ]) {
      await registry.installFromBundled(name: name, jsSource: '// $name');
    }
    await registry.purgeBundled(keep: {
      'mangadex',
      'mangakatana',
      'mangagoku',
      'mangapill',
      'mangasushi',
      'mangaread',
      'mangafreak'
    });
    final names = registry.getAll().map((e) => e.name).toList()..sort();
    expect(names,
        ['mangadex', 'mangafreak', 'mangagoku', 'mangakatana', 'mangapill', 'mangaread', 'mangasushi']);
    expect(manager.loaded, isNot(contains('legacy')));
  });

  test('bundled mangafreak belongs to manga mode, not streaming', () {
    expect(
        sourceIdMatchesContentMode(
            SourceId('mangafreak'), ContentMode.manga),
        isTrue);
    expect(
        sourceIdMatchesContentMode(
            SourceId('mangafreak'), ContentMode.anime),
        isFalse);
    expect(
        sourceIdMatchesContentMode(
            SourceId('mangafreak'), ContentMode.novel),
        isFalse);
  });

  test('MediaDetail parses Freak genres/status contract', () {
    final detail = MediaDetail.fromJson({
      'id': 'One_Piece',
      'title': 'One Piece',
      'url': 'One_Piece',
      'status': 'ongoing',
      'genres': ['Action', 'Adventure', 'Shounen'],
      'studios': <dynamic>[],
      'score': null,
      'year': null,
      'type': 'manga',
      'sourceId': 'mangafreak',
      'episodes': <dynamic>[],
    });
    expect(detail.genres, hasLength(3));
    expect(detail.status, MediaStatus.ongoing);
  });
}
