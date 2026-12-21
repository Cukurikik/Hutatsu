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

/// P0 RB3 isi ulang 16: MangaPill is the fourth built-in manga
/// source (studied live 2026-12-21 from plantain: SSR catalog
/// /mangas/new 50 cards, genre /search?genre= 50 cards page 2
/// disjoint, search /search?q= no-match 0 honestly, detail SSR
/// carries all 405 Berserk chapters, chapter page images are
/// 403 without Referer and 200 JPEG with it). Same seams as the
/// other three: bundled asset, purge keep-list, type/mode
/// resolution with no manifest.
void main() {
  late Directory tempDir;
  late _FakeManager manager;
  late ProviderRegistry registry;

  setUp(() async {
    tempDir =
        await Directory.systemTemp.createTemp('bundled_mangapill_test');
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
    final js = File('providers/mangapill.js').readAsStringSync();
    expect(js, contains("type: 'manga'"));
    expect(js, contains('function getPages'));
    expect(js, contains('function getChapters'));
    expect(js, contains('mangapill.com'));
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- providers/mangapill.js'));
  });

  test('catalog/search/genre paths, images carry Referer', () {
    final js = File('providers/mangapill.js').readAsStringSync();
    expect(js, contains('/mangas/new'));
    expect(js, contains('/search?genre='));
    expect(js, contains('/search?q='));
    expect(js, contains('coverHeaders'));
    expect(js, contains("'Referer': SITE + '/'"));
    expect(js, contains('bad genre'));
  });

  test('typeOf/typeMapOf resolve mangapill as manga with no repos', () {
    expect(registry.typeOf(SourceId('mangapill')), 'manga');
    expect(registry.typeMapOf()['mangapill'], 'manga');
    expect(registry.manifestMapsOf().types['mangapill'], 'manga');
  });

  test('purgeBundled keeps all four shipped manga sources', () async {
    for (final name in [
      'mangadex',
      'mangakatana',
      'mangagoku',
      'mangapill',
      'legacy'
    ]) {
      await registry.installFromBundled(name: name, jsSource: '// $name');
    }
    await registry.purgeBundled(
        keep: {'mangadex', 'mangakatana', 'mangagoku', 'mangapill'});
    final names = registry.getAll().map((e) => e.name).toList()..sort();
    expect(names, ['mangadex', 'mangagoku', 'mangakatana', 'mangapill']);
    expect(manager.loaded, isNot(contains('legacy')));
  });

  test('bundled mangapill belongs to manga mode, not streaming', () {
    expect(
        sourceIdMatchesContentMode(SourceId('mangapill'), ContentMode.manga),
        isTrue);
    expect(
        sourceIdMatchesContentMode(SourceId('mangapill'), ContentMode.anime),
        isFalse);
    expect(
        sourceIdMatchesContentMode(SourceId('mangapill'), ContentMode.novel),
        isFalse);
  });

  test('MediaDetail parses Pill genres/status/year contract', () {
    final detail = MediaDetail.fromJson({
      'id': '1/berserk',
      'title': 'Berserk',
      'url': '1/berserk',
      'status': 'ongoing',
      'genres': ['Action', 'Adventure', 'Demons'],
      'studios': <dynamic>[],
      'score': null,
      'year': '1989',
      'type': 'manga',
      'sourceId': 'mangapill',
      'episodes': <dynamic>[],
    });
    expect(detail.genres, hasLength(3));
    expect(detail.year, '1989');
  });
}
