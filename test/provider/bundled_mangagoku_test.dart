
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
    expect(js, contains("'/api/manga/' + slug + '/chapters?limit=500&offset='"));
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

  // P0 RB3 isi ulang 13: the chapters API pages at 50 by default
  // (one-piece total 1389, only newest 50 returned, chapters
  // 0..1153 unreachable) and the detail page's genre links are the
  // 57-entry site menu. Live on plantain 2026-12-21: following
  // limit=500&offset collected all 1389 One Piece chapters
  // (ch0..1202, ch1 = 54 pages, page 1 HTTP 200 webp 144228 bytes
  // with Referer) and the JSON-LD Book block gave real metadata
  // (A Match with Me genres Drama/Action/School life/Shounen/Manga,
  // author MIMIC, rating 4.90/5 -> score 98; Solo Leveling 260
  // chapters, 19 genres, 3 authors, score 96).
  test('chapter list follows API pagination past the newest 50', () {
    final js = File('providers/mangagoku.js').readAsStringSync();
    expect(js, contains('data.pagination'));
    expect(js, contains('offset < total'));
    expect(js, contains('_chapterPage(slug, offset)'));
  });

  test('detail metadata comes from JSON-LD Book, never the site menu', () {
    final js = File('providers/mangagoku.js').readAsStringSync();
    expect(js, contains("d['@type'] === 'Book'"));
    expect(js, contains('genres: _bookGenres(book)'));
    expect(js, contains('studios: _bookAuthors(book)'));
    expect(js, contains('score: _bookScore(book)'));
    // Organization/WebPage author is the site itself.
    expect(js, contains("name !== 'MangaGoku'"));
  });

  test('MediaDetail parses Goku genres/studios/score contract', () {
    final detail = MediaDetail.fromJson({
      'id': 'a-match-with-me',
      'title': 'A Match with Me',
      'url': 'a-match-with-me',
      'status': 'ongoing',
      'genres': ['Drama', 'Action', 'School life', 'Shounen', 'Manga'],
      'studios': ['MIMIC'],
      'score': 98,
      'type': 'manga',
      'sourceId': 'mangagoku',
      'episodes': <dynamic>[],
    });
    expect(detail.genres, hasLength(5));
    expect(detail.studios, ['MIMIC']);
    expect(detail.score, 98);
  });
}
