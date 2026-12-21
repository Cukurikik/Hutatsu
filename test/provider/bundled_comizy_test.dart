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

/// P0 RB3 isi ulang 26: Comizy is the ninth built-in manga
/// source (studied live 2026-12-21 from plantain: Next.js SSR
/// /latest 24/page of >=10000, /genres/genre-slug 24, search astral
/// pet store first hit / no-match 0 honestly, unknown slug is
/// HTTP 404, detail Astral Pet Store 284 chapters via the site
/// API, reader chapter 1 carries 17 page images in one fetch,
/// page image 403 bare / 200 webp with Referer). Same seams as
/// the other eight: bundled asset, purge keep-list, type/mode
/// resolution with no manifest.
void main() {
  late Directory tempDir;
  late _FakeManager manager;
  late ProviderRegistry registry;

  setUp(() async {
    tempDir =
        await Directory.systemTemp.createTemp('bundled_comizy_test');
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
    final js = File('providers/comizy.js').readAsStringSync();
    expect(js, contains("type: 'manga'"));
    expect(js, contains('function getPages'));
    expect(js, contains('function getChapters'));
    expect(js, contains('comizy.io'));
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- providers/comizy.js'));
  });

  test('catalog/search/genre/chapter paths pinned', () {
    final js = File('providers/comizy.js').readAsStringSync();
    expect(js, contains('/latest?page='));
    expect(js, contains('/genres/'));
    expect(js, contains('/search?q='));
    expect(js, contains('__NEXT_DATA__'));
    expect(js, contains('api.comizy.io'));
    expect(js, contains('/titles/'));
    expect(js, contains('coverHeaders'));
    expect(js, contains('bad genre'));
    expect(js, contains('detail not found'));
  });

  test('typeOf/typeMapOf resolve comizy as manga with no repos', () {
    expect(registry.typeOf(SourceId('comizy')), 'manga');
    expect(registry.typeMapOf()['comizy'], 'manga');
    expect(registry.manifestMapsOf().types['comizy'], 'manga');
  });

  test('purgeBundled keeps all nine shipped manga sources', () async {
    for (final name in [
      'mangadex',
      'mangakatana',
      'mangagoku',
      'mangapill',
      'mangasushi',
      'mangaread',
      'mangafreak',
      'mgeko',
      'comizy',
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
      'mangafreak',
      'mgeko',
      'comizy'
    });
    final names = registry.getAll().map((e) => e.name).toList()..sort();
    expect(names,
        ['comizy', 'mangadex', 'mangafreak', 'mangagoku', 'mangakatana', 'mangapill', 'mangaread', 'mangasushi', 'mgeko']);
    expect(manager.loaded, isNot(contains('legacy')));
  });

  test('bundled comizy belongs to manga mode, not streaming', () {
    expect(
        sourceIdMatchesContentMode(
            SourceId('comizy'), ContentMode.manga),
        isTrue);
    expect(
        sourceIdMatchesContentMode(
            SourceId('comizy'), ContentMode.anime),
        isFalse);
    expect(
        sourceIdMatchesContentMode(
            SourceId('comizy'), ContentMode.novel),
        isFalse);
  });

  test('MediaDetail parses Comizy genres/status contract', () {
    final detail = MediaDetail.fromJson({
      'id': 'astral-pet-store',
      'title': 'Astral Pet Store',
      'url': 'astral-pet-store',
      'status': 'ongoing',
      'genres': ['Action', 'Fantasy', 'Manhua'],
      'studios': <dynamic>[],
      'score': null,
      'year': '2022',
      'type': 'manga',
      'sourceId': 'comizy',
      'episodes': <dynamic>[],
    });
    expect(detail.genres, hasLength(3));
    expect(detail.status, MediaStatus.ongoing);
  });
}
