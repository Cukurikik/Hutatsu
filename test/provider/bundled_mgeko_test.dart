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

/// P0 RB3 isi ulang 24: Mgeko is the eighth built-in manga
/// source (studied live 2026-12-21 from plantain: JSON catalog
/// API 24/page of 7723, search astral 3 / no-match 0 honestly,
/// unknown slug is HTTP 404, all-chapters Astral Pet Store 233
/// chapters 0..232, reader chapter 1 carries 23 page images in
/// one fetch, bare image GET 200 JPEG 90350 bytes). Same seams
/// as the other seven: bundled asset, purge keep-list,
/// type/mode resolution with no manifest.
void main() {
  late Directory tempDir;
  late _FakeManager manager;
  late ProviderRegistry registry;

  setUp(() async {
    tempDir =
        await Directory.systemTemp.createTemp('bundled_mgeko_test');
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
    final js = File('providers/mgeko.js').readAsStringSync();
    expect(js, contains("type: 'manga'"));
    expect(js, contains('function getPages'));
    expect(js, contains('function getChapters'));
    expect(js, contains('www.mgeko.cc'));
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- providers/mgeko.js'));
  });

  test('catalog/search/genre/chapter paths pinned', () {
    final js = File('providers/mgeko.js').readAsStringSync();
    expect(js, contains('/browse-comics/ink/'));
    expect(js, contains('include_genres'));
    expect(js, contains('/all-chapters/'));
    expect(js, contains('/reader/en/'));
    expect(js, contains('mgr-page'));
    expect(js, contains('coverHeaders'));
    expect(js, contains('bad genre'));
    expect(js, contains('detail not found'));
  });

  test('typeOf/typeMapOf resolve mgeko as manga with no repos', () {
    expect(registry.typeOf(SourceId('mgeko')), 'manga');
    expect(registry.typeMapOf()['mgeko'], 'manga');
    expect(registry.manifestMapsOf().types['mgeko'], 'manga');
  });

  test('purgeBundled keeps all eight shipped manga sources', () async {
    for (final name in [
      'mangadex',
      'mangakatana',
      'mangagoku',
      'mangapill',
      'mangasushi',
      'mangaread',
      'mangafreak',
      'mgeko',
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
      'mgeko'
    });
    final names = registry.getAll().map((e) => e.name).toList()..sort();
    expect(names,
        ['mangadex', 'mangafreak', 'mangagoku', 'mangakatana', 'mangapill', 'mangaread', 'mangasushi', 'mgeko']);
    expect(manager.loaded, isNot(contains('legacy')));
  });

  test('bundled mgeko belongs to manga mode, not streaming', () {
    expect(
        sourceIdMatchesContentMode(
            SourceId('mgeko'), ContentMode.manga),
        isTrue);
    expect(
        sourceIdMatchesContentMode(
            SourceId('mgeko'), ContentMode.anime),
        isFalse);
    expect(
        sourceIdMatchesContentMode(
            SourceId('mgeko'), ContentMode.novel),
        isFalse);
  });

  test('MediaDetail parses Mgeko genres/status contract', () {
    final detail = MediaDetail.fromJson({
      'id': 'astral-pet-store',
      'title': 'Astral Pet Store',
      'url': 'astral-pet-store',
      'status': 'ongoing',
      'genres': ['Action', 'Fantasy', 'Manhua'],
      'studios': <dynamic>[],
      'score': null,
      'year': null,
      'type': 'manga',
      'sourceId': 'mgeko',
      'episodes': <dynamic>[],
    });
    expect(detail.genres, hasLength(3));
    expect(detail.status, MediaStatus.ongoing);
  });
}
