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
        fetchedAt: DateTime.utc(2026, 12, 21),
      );

  @override
  Future<void> remove(String name) async {}
}

/// P0 RB3 isi ulang 3: MangaKatana is the second built-in manga source
/// (studied live 2026-12-21: catalog/search/detail/chapter pages all
/// plain HTML). Same three seams as MangaDex: bundled asset, purge
/// keep-list, and type/mode resolution without a repo manifest.
void main() {
  late Directory tempDir;
  late _FakeManager manager;
  late ProviderRegistry registry;

  setUp(() async {
    tempDir =
        await Directory.systemTemp.createTemp('bundled_mangakatana_test');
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
    final js = File('providers/mangakatana.js').readAsStringSync();
    expect(js, contains("type: 'manga'"));
    expect(js, contains('function getPages'));
    expect(js, contains('function getChapters'));
    expect(js, contains('mangakatana.com'));
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- providers/mangakatana.js'));
  });

  test('typeOf/typeMapOf resolve mangakatana as manga with no repos', () {
    expect(registry.typeOf(SourceId('mangakatana')), 'manga');
    expect(registry.typeMapOf()['mangakatana'], 'manga');
    expect(registry.manifestMapsOf().types['mangakatana'], 'manga');
  });

  test('purgeBundled keeps both shipped manga sources', () async {
    await registry.installFromBundled(
      name: 'mangadex',
      jsSource: '// mangadex js',
      displayName: 'MangaDex',
    );
    await registry.installFromBundled(
      name: 'mangakatana',
      jsSource: '// mangakatana js',
      displayName: 'MangaKatana',
    );
    await registry.installFromBundled(name: 'legacy', jsSource: '// legacy');

    await registry.purgeBundled(keep: {'mangadex', 'mangakatana'});

    final names = registry.getAll().map((e) => e.name).toList()..sort();
    expect(names, ['mangadex', 'mangakatana']);
    expect(manager.loaded, containsAll(['mangadex', 'mangakatana']));
    expect(manager.loaded, isNot(contains('legacy')));
  });

  test('list parsing is scoped to #book_list, search paginates by path',
      () {
    // P0 RB3 isi ulang 8, studied live 2026-12-21: every list page
    // also carries #hot_update/#hot_book div.item blocks that repeat
    // verbatim on all pages (search "the": 55 items total, 20 real),
    // and search page N lives at /page/<n>?search=... while
    // &page=<n> is ignored by the site and repeats page 1.
    final js = File('providers/mangakatana.js').readAsStringSync();
    expect(js, contains('id="book_list"'));
    expect(js, contains('id="col_right"'));
    expect(js, contains("'/page/' + p + q"));
    expect(js, isNot(contains("'&page='")));
  });

  test('bundled mangakatana belongs to manga mode, not streaming', () {
    expect(
        sourceIdMatchesContentMode(
            SourceId('mangakatana'), ContentMode.manga),
        isTrue);
    expect(
        sourceIdMatchesContentMode(
            SourceId('mangakatana'), ContentMode.anime),
        isFalse);
    expect(
        sourceIdMatchesContentMode(
            SourceId('mangakatana'), ContentMode.novel),
        isFalse);
  });

  test('genre rows ride the row-id paging contract, no Dart genre API', () {
    // P0 RB3 isi ulang 11, studied live 2026-12-21: /genre/<slug>
    // serves the same #book_list (20 items, page 2 another 20 with
    // zero overlap for action/fantasy/romance/comedy, unknown slug
    // 404, 52 slugs in the site menu). Rows carry id 'genre:<slug>'
    // so See All pages through getHomePage; a failing genre row is
    // omitted instead of blanking the whole catalogue.
    final js = File('providers/mangakatana.js').readAsStringSync();
    expect(js, contains('GENRE_ROWS'));
    expect(js, contains("'genre:' + genre.slug"));
    expect(js, contains("indexOf('genre:')"));
    expect(js, contains('/genre/'));
    expect(js, contains('bad genre slug'));
    for (final slug in ['action', 'fantasy', 'romance', 'comedy']) {
      expect(js, contains("slug: '$slug'"), reason: slug);
    }
  });
}
