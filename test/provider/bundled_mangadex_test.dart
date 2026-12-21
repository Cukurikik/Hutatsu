import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/provider/provider_downloader.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/provider/provider_registry.dart';
import 'package:hutatsu/core/mode/content_mode.dart';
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

/// P0 RB3: MangaDex ships in the app so a fresh install shows manga with
/// zero input. These pin the three seams that used to make that
/// impossible: no bundled asset, purgeBundled deleting it at boot, and
/// type resolution (manifest-only) bucketing it as anime.
void main() {
  late Directory tempDir;
  late _FakeManager manager;
  late ProviderRegistry registry;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('bundled_mangadex_test');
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
    final js = File('providers/mangadex.js').readAsStringSync();
    expect(js, contains("type: 'manga'"));
    expect(js, contains('function getPages'));
    expect(js, contains('function getChapters'));
    expect(js, contains('api.mangadex.org'));
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('- providers/mangadex.js'));
  });

  test('chapter feed paginates past the old 1000-offset cap', () {
    // Live 2026-12-21: Meitantei Conan en+id feed total is 2605 rows
    // (chapters to 1170) and One Piece Official Colored 1356; the old
    // maxOffset 1000 stopped at chapter ~547, so the newest chapters
    // never reached Detail/Reader. API window is from+size <= 10000,
    // hence 9900, with remaining pages fetched in parallel batches.
    final js = File('providers/mangadex.js').readAsStringSync();
    expect(js, contains("_collectChapters(mangaId, ['en', 'id'], 9900)"));
    expect(js, contains('_collectChapters(mangaId, [], 9900)'));
    expect(js, isNot(contains(', 1000)')));
    expect(js, isNot(contains(', 500)')));
    expect(js, contains('o <= maxOffset'));
    expect(js, contains('Promise.all(slice.map'));
  });

  test('catalog lists every rating and en+id, no rating gate', () {
    final js = File('providers/mangadex.js').readAsStringSync();
    // Live 2026-12-21 isi ulang 10: safe+suggestive/en hid 20235
    // en titles (49580 vs 69815) and en-only hid 745 more
    // (70560 en+id); the chapter feed already served all ratings.
    // Both _list and _feedPage must carry all four ratings.
    expect("['contentRating[]', 'erotica']".allMatches(js), hasLength(2));
    expect(
      "['contentRating[]', 'pornographic']".allMatches(js),
      hasLength(2),
    );
    expect(js, contains("['availableTranslatedLanguage[]', 'en']"));
    expect(js, contains("['availableTranslatedLanguage[]', 'id']"));
    // Adult-ness is reported as metadata, never used to hide rows.
    expect(js, contains("a.contentRating === 'erotica'"));
    expect(js, contains("a.contentRating === 'pornographic'"));
  });

  test('typeOf/typeMapOf resolve mangadex as manga with no repos', () {
    expect(registry.typeOf(SourceId('mangadex')), 'manga');
    expect(registry.typeMapOf()['mangadex'], 'manga');
    expect(registry.manifestMapsOf().types['mangadex'], 'manga');
    expect(registry.typeOf(SourceId('unknown-source')), isNull);
  });

  test('purgeBundled keeps the shipped source, drops legacy bundled',
      () async {
    await registry.installFromBundled(
      name: 'mangadex',
      jsSource: '// mangadex js',
      displayName: 'MangaDex',
    );
    await registry.installFromBundled(name: 'legacy', jsSource: '// legacy');

    await registry.purgeBundled(keep: {'mangadex'});

    final names = registry.getAll().map((e) => e.name).toList();
    expect(names, ['mangadex']);
    expect(manager.loaded, contains('mangadex'));
    expect(manager.loaded, isNot(contains('legacy')));
  });

  test('bundled mangadex belongs to manga mode, not streaming', () {
    // Home manga (noSourceForMode), source catalogue, search and the
    // mode-switch fallback all gate on this ID-only check. The bundled
    // source has no mihon:/kota: prefix, so without an explicit entry
    // a fresh install shows the install guide in Manga mode despite
    // MangaDex being seeded and enabled.
    expect(
        sourceIdMatchesContentMode(SourceId('mangadex'), ContentMode.manga),
        isTrue);
    expect(
        sourceIdMatchesContentMode(SourceId('mangadex'), ContentMode.anime),
        isFalse);
    expect(
        sourceIdMatchesContentMode(SourceId('mangadex'), ContentMode.novel),
        isFalse);
  });

  test('re-seeding preserves a user disabled toggle', () async {
    await registry.installFromBundled(name: 'mangadex', jsSource: '// v1');
    final key =
        ProviderRegistry.providerKey(kBundledRepoUrl, SourceId('mangadex'));
    await registry.setEnabled(key, false);

    await registry.installFromBundled(name: 'mangadex', jsSource: '// v2');

    expect(registry.getAll().single.enabled, isFalse);
  });
}
