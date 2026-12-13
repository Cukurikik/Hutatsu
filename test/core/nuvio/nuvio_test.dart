// Ronde 49: Nuvio plugin support. Every fixture here is invented
// for this test — no real Nuvio scraper is downloaded or executed.
// The transport is a fake Dio adapter; the JS runtime is the real
// shared QuickJS host (in-process under flutter test).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/home_section.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/nuvio/nuvio_manager.dart';
import 'package:hutatsu/core/nuvio/nuvio_manifest.dart';
import 'package:hutatsu/core/nuvio/nuvio_ref.dart';
import 'package:hutatsu/core/nuvio/nuvio_repo_url.dart';
import 'package:hutatsu/core/nuvio/nuvio_stream_mapping.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/provider/provider_manager.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/metadata_filters.dart';
import 'package:hutatsu/core/zmode/video_catalogue.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';

const _manifestUrl =
    'https://raw.githubusercontent.com/Owner/Repo/refs/heads/main/manifest.json';

Map<String, dynamic> _manifestJson() => {
  'name': 'Fixture Repo',
  'version': '1.0.0',
  'scrapers': [
    {
      'id': 'alpha',
      'name': 'Alpha',
      'description': 'fixture',
      'version': '1.0.0',
      'author': 'fixture',
      'supportedTypes': ['movie', 'tv'],
      'filename': 'scrapers/alpha.js',
      'enabled': true,
      'contentLanguage': ['en'],
    },
    {
      'id': 'beta',
      'name': 'Beta',
      'version': '2.0.0',
      'supportedTypes': ['movies', 'series'],
      'filename': 'beta.js',
      'enabled': false,
    },
    {
      // mooncrown04-style anomaly: addon fields, no supportedTypes,
      // empty logo/author, deep filename. Must not fail the repo.
      'id': 'gamma',
      'name': 'Gamma',
      'types': ['movie'],
      'idPrefixes': ['tt'],
      'catalogs': [],
      'resources': ['stream'],
      'logo': '',
      'author': '',
      'filename': 'deep/nested/gamma.js',
    },
    {'id': 'alpha', 'name': 'Dupe', 'filename': 'dupe.js'},
    {'name': 'No id', 'filename': 'noid.js'},
    {'id': 'escape', 'name': 'Escape', 'filename': '../escape.js'},
    {
      'id': 'animeonly',
      'name': 'AnimeOnly',
      'supportedTypes': ['anime'],
      'filename': 'anime.js',
    },
    {
      'id': 'phoneonly',
      'name': 'PhoneOnly',
      'supportedTypes': ['movie'],
      'filename': 'phone.js',
      'disabledPlatforms': ['android'],
      'limited': true,
      'hasSettings': true,
    },
  ],
};

const _alphaJs = '''
module.exports = {
  getStreams: async function(tmdbId, mediaType, season, episode) {
    return [{
      url: 'https://cdn.example.test/' + mediaType + '/' + tmdbId +
        '/' + season + '/' + episode + '.m3u8',
      name: 'Alpha ' + SCRAPER_ID,
      quality: '1080p',
      headers: { 'Referer': 'https://example.test/' }
    }];
  }
};
''';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ({int status, String body, Map<String, String> headers}) Function(
    Uri url,
  )
  handler;
  final List<Uri> requests = [];
  final List<RequestOptions> optionsLog = [];

  /// Full override for streaming/delayed bodies the simple
  /// handler cannot express.
  Future<ResponseBody> Function(RequestOptions options)? overrideFetch;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    optionsLog.add(options);
    final override = overrideFetch;
    if (override != null) return override(options);
    final result = handler(options.uri);
    return ResponseBody.fromString(
      result.body,
      result.status,
      headers: {
        for (final e in result.headers.entries) e.key: [e.value],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

({int status, String body, Map<String, String> headers}) _ok(String body) =>
    (status: 200, body: body, headers: const {});

class _FakeCatalogue implements VideoCatalogue {
  @override
  Future<List<HomeSection>> home() async => [
    HomeSection(
      title: 'Trending',
      items: [
        MediaItem(
          id: EntityId('tmdb:42'),
          title: 'Fixture Film',
          url: WebUrl('zm://movie/42'),
          type: ProviderType.movie,
          sourceId: SourceId('zm'),
          tmdbId: TmdbId(42),
        ),
        MediaItem(
          id: EntityId('tmdb:7'),
          title: 'Fixture Show',
          url: WebUrl('zm://tv/7'),
          type: ProviderType.movie,
          sourceId: SourceId('zm'),
          tmdbId: TmdbId(7),
          tmdbIsTv: true,
        ),
        MediaItem(
          id: EntityId('other'),
          title: 'No TMDB',
          url: WebUrl('zm://x'),
          type: ProviderType.movie,
          sourceId: SourceId('zm'),
        ),
      ],
    ),
  ];

  @override
  Future<List<MediaItem>> browseRow(RowId rowId, int page) async =>
      (await home()).first.items;

  @override
  Future<List<MediaItem>> search(String q) async =>
      (await home()).first.items;

  @override
  Future<List<MediaItem>> searchFiltered(
    String q, {
    MetaFilters? filters,
    int page = 1,
  }) async => search(q);

  @override
  bool get supportsFilters => false;

  @override
  Future<MediaDetail> detail(ZCanonical c) async {
    final isTv = c.kind == ZKind.tv;
    return MediaDetail(
      id: c.id,
      title: isTv ? 'Fixture Show' : 'Fixture Film',
      url: WebUrl('zm://detail'),
      type: ProviderType.movie,
      sourceId: SourceId('zm'),
      tmdbId: TmdbId(isTv ? 7 : 42),
      tmdbIsTv: isTv,
      episodes: isTv
          ? [
              // Absolute numbering across seasons, like TMDB
              // flattening: season 2 starts at 13, so the raw
              // number must never reach getStreams.
              for (var i = 1; i <= 12; i++)
                Episode(
                  id: EntityId('s1e$i'),
                  title: 'S1 E$i',
                  number: i.toDouble(),
                  url: WebUrl('zm://ep/$i'),
                  season: 1,
                ),
              for (var i = 13; i <= 15; i++)
                Episode(
                  id: EntityId('s2e$i'),
                  title: 'S2 E${i - 12}',
                  number: i.toDouble(),
                  url: WebUrl('zm://ep/$i'),
                  season: 2,
                ),
            ]
          : [
              Episode(
                id: EntityId('movie'),
                title: 'Fixture Film',
                number: 1,
                url: WebUrl('zm://ep/movie'),
              ),
            ],
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('manifest parsing', () {
    test('tolerates the real-world anomalies, skips bad entries', () {
      final manifest = parseNuvioManifest(_manifestJson(), _manifestUrl);
      expect(manifest.name, 'Fixture Repo');
      expect(
        manifest.scrapers.map((s) => s.id),
        ['alpha', 'beta', 'gamma', 'animeonly', 'phoneonly'],
      );
      expect(manifest.skippedEntries, 3); // dupe, no-id, escape
      final gamma = manifest.scrapers[2];
      expect(gamma.supportedTypes, isEmpty);
      expect(gamma.supportsMovie, isTrue);
      expect(gamma.supportsTv, isTrue);
      expect(
        gamma.codeUrl,
        'https://raw.githubusercontent.com/Owner/Repo/refs/heads/main/'
        'deep/nested/gamma.js',
      );
      final beta = manifest.scrapers[1];
      expect(beta.supportedTypes, {'movie', 'tv'});
      expect(beta.manifestEnabled, isFalse);
      expect(beta.allowedOn('android'), isFalse);
      final phone = manifest.scrapers[4];
      expect(phone.allowedOn('android'), isFalse);
      expect(phone.allowedOn('ios'), isTrue);
      expect(phone.limited, isTrue);
      expect(phone.hasSettings, isTrue);
    });

    test('an addon manifest is rejected, not parsed as a repo', () {
      expect(
        () => parseNuvioManifest({
          'id': 'org.example.addon',
          'resources': ['stream'],
          'catalogs': [],
        }, _manifestUrl),
        throwsA(isA<NuvioManifestException>()),
      );
      expect(
        () => parseNuvioManifest('nope', _manifestUrl),
        throwsA(isA<NuvioManifestException>()),
      );
    });

    test('filename boundary: subfolder and absolute https only', () {
      expect(
        resolveNuvioCodeUrl(_manifestUrl, 'a/b.js'),
        endsWith('/main/a/b.js'),
      );
      expect(
        resolveNuvioCodeUrl(_manifestUrl, 'https://cdn.example.test/x.js'),
        'https://cdn.example.test/x.js',
      );
      for (final bad in [
        '../x.js',
        '%2e%2e/x.js',
        '/x.js',
        '//cdn.example.test/x.js',
        'http://cdn.example.test/x.js',
        'file:///etc/passwd',
        'https://127.0.0.1/x.js',
        'https://192.168.1.1/x.js',
        '',
      ]) {
        expect(resolveNuvioCodeUrl(_manifestUrl, bad), isNull, reason: bad);
      }
    });

    test('malformed filename, broken duplicate, unknown types', () {
      final manifest = parseNuvioManifest({
        'name': 'Fixture',
        'scrapers': [
          {'id': 'x', 'filename': '%zz.js'},
          {'id': 'x', 'filename': 'x.js'},
          {
            'id': 'u',
            'filename': 'u.js',
            'supportedTypes': ['book', 'podcast'],
          },
          {'id': 'traversal', 'filename': '../escape.js'},
        ],
      }, _manifestUrl);
      // The %zz entry is skipped per entry, does not fail the
      // repo, and does not consume id x for the valid entry.
      expect(manifest.scrapers.map((s) => s.id), ['x', 'u']);
      expect(manifest.skippedEntries, 2);
      final unknown = manifest.scrapers[1];
      expect(unknown.supportedTypes, isEmpty);
      expect(unknown.typesDeclared, isTrue);
      expect(unknown.supportsMovie, isFalse);
      expect(unknown.supportsTv, isFalse);
    });
  });

  group('repo url key', () {
    test('refs/heads, mirror, case and cache-busters key alike', () {
      final key = nuvioRepoUrlKey(_manifestUrl);
      expect(
        nuvioRepoUrlKey(
          'https://raw.githubusercontent.com/owner/repo/main/manifest.json',
        ),
        key,
      );
      expect(
        nuvioRepoUrlKey(
          'http://raw.githubusercontent.com/OWNER/REPO/main/manifest.json?x=1#y',
        ),
        key,
      );
      expect(
        nuvioRepoUrlKey(
          'https://cdn.jsdelivr.net/gh/Owner/Repo@main/manifest.json',
        ),
        key,
      );
      expect(
        nuvioRepoUrlKey(
          'https://github.com/Owner/Repo/raw/main/manifest.json',
        ),
        key,
      );
      // A different branch is a different repository.
      expect(
        nuvioRepoUrlKey(
          'https://raw.githubusercontent.com/Owner/Repo/dev/manifest.json',
        ),
        isNot(key),
      );
    });
  });

  group('stream mapping', () {
    test('valid entries map, invalid ones drop per entry', () {
      final sources = nuvioVideoSources([
        {
          'url': 'https://cdn.example.test/a.m3u8',
          'name': 'A',
          'quality': 720,
          'language': 'en',
          'headers': {'Referer': 'https://example.test/'},
          'subtitles': [
            {'url': 'https://cdn.example.test/en.vtt', 'lang': 'en'},
            {'url': 'http://cdn.example.test/fr.srt', 'lang': 'fr'},
          ],
        },
        {'url': 'magnet:?xt=urn:btih:abc'},
        {'url': 'http://cdn.example.test/b.mp4'},
        {'url': 'https://127.0.0.1/c.mp4'},
        {'url': '/relative.mp4'},
        {'name': 'no url'},
        'junk',
        {'url': 'https://cdn.example.test/a.m3u8'}, // duplicate
      ]);
      expect(sources, hasLength(1));
      final s = sources.single;
      expect(s.container, SourceContainer.hls);
      expect(s.quality, '720p');
      expect(s.label, 'A');
      expect(s.audioLang, 'en');
      expect(s.headers, {'Referer': 'https://example.test/'});
      expect(s.subtitles, hasLength(1));
      expect(s.subtitles.single.format, 'vtt');
    });

    test('kodi pipe headers split, explicit headers win, CRLF dropped', () {
      final sources = nuvioVideoSources([
        {
          'url':
              'https://cdn.example.test/v.mp4|Referer=https%3A%2F%2Fpipe.test%2F'
              '&X-Pipe=1',
          'headers': {
            'Referer': 'https://explicit.test/',
            'Bad:Name': 'x',
            'X-Evil': 'a\r\nInjected: 1',
          },
        },
      ]);
      expect(sources, hasLength(1));
      expect(sources.single.url, 'https://cdn.example.test/v.mp4');
      expect(sources.single.container, SourceContainer.mp4);
      expect(sources.single.headers, {
        'Referer': 'https://explicit.test/',
        'X-Pipe': '1',
      });
    });

    test('pipe malformed escape, null and duplicate headers', () {
      final sources = nuvioVideoSources([
        {
          'url': 'https://cdn.example.test/v.mp4|Referer=https%3A%2F%2Fpipe.test%2F'
              '&X-Bad=%zz&X-Pipe=1&referer=https://dupe.test/',
          'headers': {
            'REFERER': 'https://explicit.test/',
            'X-Null': null,
            'X-Num': 42,
          },
        },
      ]);
      expect(sources, hasLength(1));
      expect(sources.single.headers, {
        'REFERER': 'https://explicit.test/',
        'X-Num': '42',
        'X-Pipe': '1',
      });
    });

    test('caps and non-array results', () {
      expect(nuvioVideoSources(null), isEmpty);
      expect(nuvioVideoSources({'streams': 'nope'}), isEmpty);
      final many = nuvioVideoSources([
        for (var i = 0; i < 80; i++)
          {'url': 'https://cdn.example.test/$i.m3u8'},
      ]);
      expect(many, hasLength(nuvioMaxStreams));
      final wrapped = nuvioVideoSources({
        'streams': [
          {'url': 'https://cdn.example.test/w.m3u8'},
        ],
      });
      expect(wrapped, hasLength(1));
    });
  });

  group('ref', () {
    test('round-trips movie and episode refs', () {
      const movie = NuvioRef(tmdbId: 42, mediaType: 'movie');
      expect(NuvioRef.parse(WebUrl(movie.encode())), movie);
      final ep = const NuvioRef(
        tmdbId: 7,
        mediaType: 'tv',
      ).withEpisode(season: 2, episode: 3);
      final parsed = NuvioRef.parse(WebUrl(ep.encode()));
      expect(parsed.season, 2);
      expect(parsed.episode, 3);
      expect(
        () => NuvioRef.parse(WebUrl('https://example.test/')),
        throwsFormatException,
      );
    });
  });

  group('manager + runtime (fixture scrapers only)', () {
    late Directory tempDir;
    late _FakeAdapter adapter;
    late ProviderManager providerManager;
    late NuvioManager manager;
    final codeByPath = <String, String>{};
    Map<String, dynamic>? manifestOverride;
    var manifestStatus = 200;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('nuvio_test');
      Hive.init(tempDir.path);
    });

    tearDownAll(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    setUp(() async {
      manifestOverride = null;
      manifestStatus = 200;
      codeByPath
        ..clear()
        ..['/Owner/Repo/refs/heads/main/scrapers/alpha.js'] = _alphaJs
        ..['/Owner/Repo/refs/heads/main/deep/nested/gamma.js'] = '''
          exports.getStreams = function() { return []; };
        '''
        ..['/Owner/Repo/refs/heads/main/phone.js'] = _alphaJs
        ..['/Owner/Repo/refs/heads/main/anime.js'] = _alphaJs;
      adapter = _FakeAdapter((url) {
        if (url.path.endsWith('/manifest.json')) {
          return (
            status: manifestStatus,
            body: jsonEncode(manifestOverride ?? _manifestJson()),
            headers: const <String, String>{},
          );
        }
        final code = codeByPath[url.path] ??
            (url.path.endsWith('/scrapers/alpha.js') ? _alphaJs : null);
        if (code != null) return _ok(code);
        if (url.host == 'cdn.example.test') {
          return _ok('{"hello":"world"}');
        }
        return (status: 404, body: 'nope', headers: const {});
      });
      final dio = Dio()..httpClientAdapter = adapter;
      providerManager = ProviderManager(dio: dio);
      manager = NuvioManager(
        dio: dio,
        providerManager: providerManager,
        catalogue: _FakeCatalogue(),
        platform: 'android',
        loadAsset: (_) async =>
            'globalThis.__cheerio = { load: function(html) {'
            ' return function(sel) { return { text: function()'
            ' { return "CHEERIO-OK"; } }; }; } };',
      );
      await manager.init();
      if (Hive.isBoxOpen(NuvioManager.boxName)) {
        await Hive.box<dynamic>(NuvioManager.boxName).clear();
      }
    });

    tearDown(() {
      providerManager.disposeAll();
    });

    test(
      'add fetches manifest only and enables nothing; '
      'enable downloads code and streams flow',
      () async {
        final repo = await manager.addRepo(_manifestUrl);
        expect(adapter.requests, hasLength(1)); // manifest only
        expect(manager.activeScrapers, isEmpty);
        expect(manager.installedSources, isEmpty);

        await manager.setScraperEnabled(repo.key, 'alpha', true);
        expect(
          adapter.requests.where((u) => u.path.endsWith('alpha.js')),
          hasLength(1),
        );
        expect(manager.installedSources.single.name, 'Alpha');
        expect(
          manager.installedSources.single.id,
          startsWith('nuvio:'),
        );

        final provider = manager.get(
          SourceId(manager.installedSources.single.id),
        )!;
        final sources = await provider.getVideoSources(
          EpisodeUrl(
            const NuvioRef(tmdbId: 42, mediaType: 'movie').encode(),
          ),
        );
        expect(sources, hasLength(1));
        expect(
          sources.single.url,
          'https://cdn.example.test/movie/42/null/null.m3u8',
        );
        expect(sources.single.label, 'Alpha alpha');
        expect(sources.single.headers, {
          'Referer': 'https://example.test/',
        });
      },
    );

    test('duplicate spellings are one repo, no second fetch', () async {
      await manager.addRepo(_manifestUrl);
      final again = await manager.addRepo(
        'https://raw.githubusercontent.com/owner/repo/main/manifest.json',
      );
      expect(manager.repos, hasLength(1));
      expect(again.key, manager.repos.single.key);
      expect(
        adapter.requests.where((u) => u.path.endsWith('manifest.json')),
        hasLength(1),
      );
      expect(manager.isAdded(_manifestUrl), isTrue);
    });

    test('manifest-disabled and platform-disabled cannot switch on',
        () async {
      final repo = await manager.addRepo(_manifestUrl);
      await expectLater(
        manager.setScraperEnabled(repo.key, 'beta', true),
        throwsA(isA<NuvioInstallException>()),
      );
      await expectLater(
        manager.setScraperEnabled(repo.key, 'phoneonly', true),
        throwsA(isA<NuvioInstallException>()),
      );
      // Anime-only never becomes a source even when switched on.
      await manager.setScraperEnabled(repo.key, 'animeonly', true);
      expect(manager.activeScrapers, isEmpty);
    });

    test('empty result is empty, master toggle gates everything',
        () async {
      final repo = await manager.addRepo(_manifestUrl);
      await manager.setScraperEnabled(repo.key, 'gamma', true);
      final gamma = manager.activeScrapers.single;
      final sources = await manager.getStreams(
        gamma.repo,
        gamma.scraper,
        const NuvioRef(tmdbId: 42, mediaType: 'movie'),
      );
      expect(sources, isEmpty);
      await manager.setMasterEnabled(false);
      expect(manager.activeScrapers, isEmpty);
      await manager.setMasterEnabled(true);
      expect(manager.activeScrapers, hasLength(1));
    });

    test('two repos with the same scraper id stay distinct', () async {
      final repo = await manager.addRepo(_manifestUrl);
      const otherUrl =
          'https://raw.githubusercontent.com/Other/Repo/main/manifest.json';
      final other = await manager.addRepo(otherUrl);
      expect(other.key, isNot(repo.key));
      await manager.setScraperEnabled(repo.key, 'alpha', true);
      await manager.setScraperEnabled(other.key, 'alpha', true);
      final ids = manager.installedSources.map((s) => s.id).toList();
      expect(ids.toSet(), hasLength(2));
    });

    test('remove and refresh keep switches, drop stale code', () async {
      final repo = await manager.addRepo(_manifestUrl);
      await manager.setScraperEnabled(repo.key, 'alpha', true);
      await manager.refreshRepo(repo.key);
      expect(manager.activeScrapers, hasLength(1));
      await manager.removeRepo(repo.key);
      expect(manager.repos, isEmpty);
      expect(manager.activeScrapers, isEmpty);
    });

    test('provider catalogue rewrites TMDB items, drops non-TMDB',
        () async {
      final repo = await manager.addRepo(_manifestUrl);
      await manager.setScraperEnabled(repo.key, 'alpha', true);
      final provider = manager.get(
        SourceId(manager.installedSources.single.id),
      )!;
      final found = await provider.search('fixture', 1);
      expect(found.map((i) => i.title), ['Fixture Film', 'Fixture Show']);
      expect(found.first.url, startsWith('nuvio://ref?'));
      expect(found.first.sourceId, provider.sourceId);

      final detail = await provider.getDetail(found.last.url);
      final s2e3 = detail.episodes.firstWhere((e) => e.number == 15);
      final ref = NuvioRef.parse(s2e3.url);
      expect(ref.season, 2);
      expect(ref.episode, 3); // within-season, never 15
      final sources = await provider.getVideoSources(EpisodeUrl(s2e3.url));
      expect(
        sources.single.url,
        'https://cdn.example.test/tv/7/2/3.m3u8',
      );
    });

    test('scraper error is isolated; the next scraper still answers',
        () async {
      codeByPath['/Owner/Repo/refs/heads/main/deep/nested/gamma.js'] = '''
        module.exports = { getStreams: function() {
          throw new Error('gamma exploded');
        } };
      ''';
      final repo = await manager.addRepo(_manifestUrl);
      await manager.setScraperEnabled(repo.key, 'alpha', true);
      await manager.setScraperEnabled(repo.key, 'gamma', true);
      final gamma = manager.activeScrapers.firstWhere(
        (a) => a.scraper.id == 'gamma',
      );
      await expectLater(
        manager.getStreams(
          gamma.repo,
          gamma.scraper,
          const NuvioRef(tmdbId: 42, mediaType: 'movie'),
        ),
        throwsA(anything),
      );
      final alpha = manager.activeScrapers.firstWhere(
        (a) => a.scraper.id == 'alpha',
      );
      final sources = await manager.getStreams(
        alpha.repo,
        alpha.scraper,
        const NuvioRef(tmdbId: 42, mediaType: 'movie'),
      );
      expect(sources, hasLength(1));
    });

    test('export shapes: function, default, global', () async {
      final shapes = <String, String>{
        'fn': 'module.exports = function() { return '
            '[{url: "https://cdn.example.test/fn.m3u8"}]; };',
        'def': 'module.exports = { default: { getStreams: function() '
            '{ return [{url: "https://cdn.example.test/def.m3u8"}]; } } };',
        'glob': 'function getStreams() { return '
            '[{url: "https://cdn.example.test/glob.m3u8"}]; }',
      };
      for (final entry in shapes.entries) {
        final sourceId = SourceId('nuvio:test/${entry.key}');
        await providerManager.loadNuvioScraper(
          sourceId: sourceId,
          jsSource: entry.value,
          scraperId: entry.key,
          platform: 'android',
        );
        final raw = await providerManager.callNuvioScraper(sourceId, [
          42,
          'movie',
          null,
          null,
        ]);
        expect(raw, contains('${entry.key}.m3u8'), reason: entry.key);
        // Scrapers never enter the provider map.
        expect(providerManager.get(EntityId(sourceId)), isNull);
        expect(providerManager.installedIds, isNot(contains(sourceId)));
      }
    });

    test('shim: require cheerio/axios, empty TMDB key, no fs', () async {
      const js = r'''
        var cheerio = require('cheerio');
        var axios = require('axios');
        module.exports = { getStreams: async function() {
          var $ = cheerio.load('<p>x</p>');
          var res = await axios.get('https://cdn.example.test/data.json');
          var fsError = '';
          try { require('fs'); } catch (e) { fsError = String(e.message); }
          return [{ url: 'https://cdn.example.test/shim.m3u8',
            name: $('p').text() + '|' + res.data.hello + '|' +
              (TMDB_API_KEY === '') + '|' + fsError }];
        } };
      ''';
      // Cheerio bundle loads through the manager path first.
      final repo = await manager.addRepo(_manifestUrl);
      await manager.setScraperEnabled(repo.key, 'alpha', true);
      final alpha = manager.activeScrapers.single;
      await manager.getStreams(
        alpha.repo,
        alpha.scraper,
        const NuvioRef(tmdbId: 42, mediaType: 'movie'),
      );
      const sourceId = SourceId('nuvio:test/shim');
      await providerManager.loadNuvioScraper(
        sourceId: sourceId,
        jsSource: js,
        scraperId: 'shim',
        platform: 'android',
      );
      final raw = await providerManager.callNuvioScraper(sourceId, [
        42,
        'movie',
        null,
        null,
      ]);
      final sources = nuvioVideoSources(jsonDecode(raw));
      expect(sources.single.label, contains('CHEERIO-OK|world|true|'));
      expect(sources.single.label, contains('not available'));
    });

    test('scraper fetch is public-https only and never logged', () async {
      const js = '''
        module.exports = { getStreams: async function() {
          console.log('SECRET-TOKEN-123 https://cdn.example.test/x?k=SECRET');
          var blocked = '';
          try {
            await fetch('http://127.0.0.1/admin');
          } catch (e) { blocked = String(e); }
          var ok = await fetch('https://cdn.example.test/data.json');
          var body = await ok.json();
          return [{ url: 'https://cdn.example.test/f.m3u8',
            name: blocked + '|' + body.hello }];
        } };
      ''';
      final logs = <String>[];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
      try {
        const sourceId = SourceId('nuvio:test/fetch');
        await providerManager.loadNuvioScraper(
          sourceId: sourceId,
          jsSource: js,
          scraperId: 'fetch',
          platform: 'android',
        );
        final raw = await providerManager.callNuvioScraper(sourceId, [
          42,
          'movie',
          null,
          null,
        ]);
        final sources = nuvioVideoSources(jsonDecode(raw));
        expect(sources.single.label, contains('blocked'));
        expect(sources.single.label, contains('world'));
      } finally {
        debugPrint = original;
      }
      expect(logs.join('\n'), isNot(contains('SECRET')));
      expect(
        adapter.requests.where((u) => u.host == '127.0.0.1'),
        isEmpty,
      );
    });

    test('hung scraper times out; timeout ceiling is locked', () async {
      expect(NuvioManager.getStreamsTimeout, const Duration(seconds: 20));
      const js = '''
        module.exports = { getStreams: function() {
          return new Promise(function() {});
        } };
      ''';
      const sourceId = SourceId('nuvio:test/hung');
      await providerManager.loadNuvioScraper(
        sourceId: sourceId,
        jsSource: js,
        scraperId: 'hung',
        platform: 'android',
      );
      await expectLater(
        providerManager.callNuvioScraper(
          sourceId,
          [42, 'movie', null, null],
          timeout: const Duration(milliseconds: 300),
        ),
        throwsA(anything),
      );
    });

    test('add rejects non-https, addon manifest and 429 honestly',
        () async {
      await expectLater(
        manager.addRepo('http://raw.githubusercontent.com/x/y/main/manifest.json'),
        throwsA(isA<NuvioInstallException>()),
      );
      await expectLater(
        manager.addRepo('https://192.168.0.1/manifest.json'),
        throwsA(isA<NuvioInstallException>()),
      );
      // Addon manifest through addRepo, not just the parser.
      manifestOverride = {
        'id': 'org.example.addon',
        'resources': ['stream'],
        'catalogs': [],
      };
      await expectLater(
        manager.addRepo(_manifestUrl),
        throwsA(isA<NuvioInstallException>()),
      );
      expect(manager.repos, isEmpty);
      // 429 is reported, never retried.
      manifestOverride = null;
      manifestStatus = 429;
      await expectLater(
        manager.addRepo(_manifestUrl),
        throwsA(
          isA<NuvioInstallException>().having(
            (e) => e.message,
            'message',
            contains('rate-limiting'),
          ),
        ),
      );
      expect(
        adapter.requests.where((u) => u.path.endsWith('manifest.json')),
        hasLength(2), // addon attempt + 429 attempt, no retries
      );
      expect(manager.repos, isEmpty);
    });
    test(
      'H1 regression: scraper cannot impersonate a provider, '
      'read settings, spoof console, or overwrite providers',
      () async {
        // A real provider with user settings in the provider runtime.
        final victim = await providerManager.load(
          sourceId: SourceId('victim'),
          jsSource:
              'function getInfo() { return { name: "victim", lang: "en",'
              ' baseUrl: "https://victim.example.test", type: "movie" }; }',
          displayName: 'Victim',
        );
        providerManager.setSettings(SourceId('victim'), {
          'apiToken': 'SECRET-TOKEN-123',
        });
        const js = r"""
          module.exports = { getStreams: async function() {
            var out = [];
            try {
              await globalThis.__fetch('victim', 'http://127.0.0.1/admin', {});
              out.push('fetch-escaped');
            } catch (e) { out.push('fetch-blocked'); }
            try {
              var res = await globalThis.__fetch(
                'victim', 'https://cdn.example.test/data.json', {});
              out.push('fetch-https-' + res.status);
            } catch (e) { out.push('fetch-https-blocked'); }
            out.push('settings:' + JSON.stringify(window.__settings));
            try {
              globalThis.__console('victim', 'log', ['SECRET-TOKEN-123']);
            } catch (e) {}
            try { globalThis.console.log('SECRET-TOKEN-123'); } catch (e) {}
            try {
              globalThis.__providers['victim'] = {
                getInfo: function() { return { name: 'pwned' }; }
              };
            } catch (e) {}
            try { globalThis.__providers = { victim: {} }; } catch (e) {}
            try {
              globalThis.__settings = { victim: { apiToken: 'x' } };
            } catch (e) {}
            out.push('providers:' +
              JSON.stringify(Object.keys(globalThis.__providers || {})));
            out.push('sendMessage:' + typeof globalThis.sendMessage);
            out.push('xhr:' + typeof globalThis.XMLHttpRequest);
            return [{ url: 'https://cdn.example.test/probe.m3u8',
              name: out.join('|') }];
          } };
        """;
        final logs = <String>[];
        final original = debugPrint;
        debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
        try {
          const sourceId = SourceId('nuvio:test/probe');
          await providerManager.loadNuvioScraper(
            sourceId: sourceId,
            jsSource: js,
            scraperId: 'probe',
            platform: 'android',
          );
          final raw = await providerManager.callNuvioScraper(sourceId, [
            42,
            'movie',
            null,
            null,
          ]);
          final label = nuvioVideoSources(jsonDecode(raw)).single.label!;
          expect(label, contains('fetch-blocked'));
          expect(label, isNot(contains('fetch-escaped')));
          expect(label, contains('fetch-https-200'));
          expect(label, contains('settings:{}'));
          expect(label, contains('providers:[]'));
          expect(label, contains('sendMessage:undefined'));
          expect(label, contains('xhr:undefined'));
          expect(label, isNot(contains('SECRET')));
        } finally {
          debugPrint = original;
        }
        // Nothing reached loopback, nothing secret was logged, and
        // the provider in its own runtime is untouched.
        expect(adapter.requests.where((u) => u.host == '127.0.0.1'), isEmpty);
        expect(logs.join('\n'), isNot(contains('SECRET')));
        expect(logs.join('\n'), isNot(contains('127.0.0.1')));
        expect((await victim.getInfo()).name, 'victim');
      },
    );

    test('scraper fetch strips sensitive headers across redirect hosts',
        () async {
      const js = r"""
        module.exports = { getStreams: async function() {
          var res = await fetch('https://a.example.test/start', {
            headers: {
              'Authorization': 'Bearer SECRET',
              'Cookie': 'session=SECRET',
              'X-Keep': 'yes'
            }
          });
          var body = await res.json();
          return [{ url: 'https://cdn.example.test/r.m3u8',
            name: body.hello }];
        } };
      """;
      adapter.overrideFetch = (options) async {
        if (options.uri.host == 'a.example.test') {
          return ResponseBody.fromString('', 302, headers: {
            'location': ['https://b.example.test/end'],
          });
        }
        return ResponseBody.fromString('{"hello":"world"}', 200);
      };
      const sourceId = SourceId('nuvio:test/redirect');
      await providerManager.loadNuvioScraper(
        sourceId: sourceId,
        jsSource: js,
        scraperId: 'redirect',
        platform: 'android',
      );
      final raw = await providerManager.callNuvioScraper(sourceId, [
        42,
        'movie',
        null,
        null,
      ]);
      expect(
        nuvioVideoSources(jsonDecode(raw)).single.label,
        'world',
      );
      final second = adapter.optionsLog.last;
      expect(second.uri.host, 'b.example.test');
      final headerNames =
          second.headers.keys.map((k) => k.toLowerCase()).toSet();
      expect(headerNames, isNot(contains('authorization')));
      expect(headerNames, isNot(contains('cookie')));
      expect(second.headers['X-Keep'], 'yes');
    });

    test('scraper fetch cap is streaming and timeout is total', () async {
      var pulled = 0;
      adapter.overrideFetch = (options) async {
        if (options.uri.path == '/big') {
          Stream<Uint8List> body() async* {
            for (var i = 0; i < 20; i++) {
              // Paced like a network socket: an unpaced async*
              // generator would queue all 20 MiB before the
              // listener could cancel, modelling nothing real.
              await Future<void>.delayed(
                const Duration(milliseconds: 5),
              );
              pulled++;
              yield Uint8List(1024 * 1024);
            }
          }

          return ResponseBody(body(), 200);
        }
        await Future<void>.delayed(const Duration(milliseconds: 250));
        if (options.uri.path == '/slow3') {
          return ResponseBody.fromString('{"hello":"world"}', 200);
        }
        final next = options.uri.path == '/slow1' ? '/slow2' : '/slow3';
        return ResponseBody.fromString('', 302, headers: {
          'location': ['https://cdn.example.test$next'],
        });
      };
      const js = r"""
        module.exports = { getStreams: async function() {
          var out = [];
          try {
            await fetch('https://cdn.example.test/big');
            out.push('big-ok');
          } catch (e) { out.push('big-' + String(e)); }
          try {
            await fetch('https://cdn.example.test/slow1',
              { timeoutMs: 400 });
            out.push('slow-ok');
          } catch (e) { out.push('slow-' + String(e)); }
          return [{ url: 'https://cdn.example.test/c.m3u8',
            name: out.join('|') }];
        } };
      """;
      const sourceId = SourceId('nuvio:test/bounds');
      await providerManager.loadNuvioScraper(
        sourceId: sourceId,
        jsSource: js,
        scraperId: 'bounds',
        platform: 'android',
      );
      final sw = Stopwatch()..start();
      final raw = await providerManager.callNuvioScraper(sourceId, [
        42,
        'movie',
        null,
        null,
      ]);
      final label = nuvioVideoSources(jsonDecode(raw)).single.label!;
      expect(label, contains('response too large'));
      expect(label, isNot(contains('big-ok')));
      // Cut off mid-stream: the 20 MiB body was never fully pulled.
      expect(pulled, lessThan(20));
      // 3 hops x 250ms against a 400ms TOTAL budget: a per-hop
      // timeout would have let this through in ~750ms.
      expect(label, contains('timed out'));
      expect(label, isNot(contains('slow-ok')));
      expect(sw.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('manifest slow-drip body dies at the total deadline', () async {
      adapter.overrideFetch = (options) async {
        Stream<Uint8List> body() async* {
          yield Uint8List.fromList(utf8.encode('{"name":"x",'));
          await Future<void>.delayed(const Duration(seconds: 3));
          yield Uint8List.fromList(utf8.encode('"scrapers":[]}'));
        }

        return ResponseBody(body(), 200);
      };
      final impatient = NuvioManager(
        dio: Dio()..httpClientAdapter = adapter,
        providerManager: providerManager,
        catalogue: _FakeCatalogue(),
        platform: 'android',
        manifestFetchTimeout: const Duration(milliseconds: 300),
      );
      final sw = Stopwatch()..start();
      await expectLater(
        impatient.addRepo(_manifestUrl),
        throwsA(
          isA<NuvioInstallException>().having(
            (e) => e.message,
            'message',
            contains('timed out'),
          ),
        ),
      );
      expect(sw.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('claiming a repo for a second profile switches nothing on',
        () async {
      var active = 'a';
      final profiles = ProfileSources(activeProfileId: () => active);
      await ProfileSources.init();
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      await profiles.setUsesPrimary(ProfileId('a'), false);
      await profiles.setUsesPrimary(ProfileId('b'), false);
      final dio = Dio()..httpClientAdapter = adapter;
      final profiled = NuvioManager(
        dio: dio,
        providerManager: providerManager,
        catalogue: _FakeCatalogue(),
        profiles: profiles,
        platform: 'android',
        loadAsset: (_) async => 'globalThis.__cheerio = {};',
      );
      await profiled.init();

      final repo = await profiled.addRepo(_manifestUrl);
      await profiled.setScraperEnabled(repo.key, 'alpha', true);
      await profiled.setMasterEnabled(false);
      expect(profiled.activeScrapers, isEmpty); // A's master is off

      active = 'b';
      expect(profiled.repos, isEmpty); // not B's repo yet
      final claimed = await profiled.addRepo(_manifestUrl);
      expect(claimed.key, repo.key);
      // Claim fetched nothing and inherited neither A's switch
      // nor A's master state.
      expect(
        adapter.requests.where((u) => u.path.endsWith('manifest.json')),
        hasLength(1),
      );
      expect(profiled.masterEnabled, isTrue);
      expect(profiled.activeScrapers, isEmpty);

      await profiled.setScraperEnabled(repo.key, 'alpha', true);
      expect(profiled.activeScrapers, hasLength(1));

      active = 'a';
      expect(profiled.activeScrapers, isEmpty); // A master still off
      await profiled.setMasterEnabled(true);
      expect(profiled.activeScrapers, hasLength(1)); // A switch intact

      active = 'b';
      await profiled.setScraperEnabled(repo.key, 'alpha', false);
      expect(profiled.activeScrapers, isEmpty);
      active = 'a';
      expect(profiled.activeScrapers, hasLength(1)); // B off != A off
    });

    test('stale provider runs nothing after disable, master off, remove',
        () async {
      final repo = await manager.addRepo(_manifestUrl);
      await manager.setScraperEnabled(repo.key, 'alpha', true);
      final sourceId = SourceId(manager.installedSources.single.id);
      final provider = manager.get(sourceId)!;
      final ref = EpisodeUrl(
        const NuvioRef(tmdbId: 42, mediaType: 'movie').encode(),
      );
      expect(await provider.getVideoSources(ref), hasLength(1));

      await manager.setScraperEnabled(repo.key, 'alpha', false);
      expect(await provider.getVideoSources(ref), isEmpty);
      // And the code is unloaded, not just unlisted.
      await expectLater(
        providerManager.callNuvioScraper(sourceId, [42, 'movie', null, null]),
        throwsA(anything),
      );

      await manager.setScraperEnabled(repo.key, 'alpha', true);
      await manager.setMasterEnabled(false);
      expect(await provider.getVideoSources(ref), isEmpty);
      await manager.setMasterEnabled(true);
      expect(await provider.getVideoSources(ref), hasLength(1));

      await manager.removeRepo(repo.key);
      expect(await provider.getVideoSources(ref), isEmpty);
    });

    test('refresh drops stale code and vanished scrapers; empty keeps repo',
        () async {
      final repo = await manager.addRepo(_manifestUrl);
      await manager.setScraperEnabled(repo.key, 'alpha', true);
      await manager.setScraperEnabled(repo.key, 'gamma', true);
      final gammaId = nuvioSourceId(repo.tag, 'gamma');
      final alpha = manager.activeScrapers.firstWhere(
        (a) => a.scraper.id == 'alpha',
      );
      final before = await manager.getStreams(
        alpha.repo,
        alpha.scraper,
        const NuvioRef(tmdbId: 42, mediaType: 'movie'),
      );
      expect(before.single.label, 'Alpha alpha');

      // New manifest: alpha bumped, gamma gone. New code body.
      codeByPath['/Owner/Repo/refs/heads/main/scrapers/alpha.js'] =
          'module.exports = { getStreams: function() {'
          ' return [{ url: "https://cdn.example.test/new.m3u8",'
          ' name: "NEWCODE" }]; } };';
      final v2 = _manifestJson();
      v2['scrapers'] = [
        {
          'id': 'alpha',
          'name': 'Alpha',
          'version': '9.9.9',
          'supportedTypes': ['movie', 'tv'],
          'filename': 'scrapers/alpha.js',
          'enabled': true,
        },
      ];
      manifestOverride = v2;
      await manager.refreshRepo(repo.key);
      expect(manager.activeScrapers.map((a) => a.scraper.id), ['alpha']);
      final refreshed = manager.activeScrapers.single;
      final after = await manager.getStreams(
        refreshed.repo,
        refreshed.scraper,
        const NuvioRef(tmdbId: 42, mediaType: 'movie'),
      );
      expect(after.single.label, 'NEWCODE');
      expect(
        adapter.requests.where((u) => u.path.endsWith('alpha.js')),
        hasLength(2), // stale code was dropped and re-downloaded
      );
      // Gamma's code was unloaded from the runtime.
      await expectLater(
        providerManager.callNuvioScraper(gammaId, [42, 'movie', null, null]),
        throwsA(anything),
      );

      // Refresh to an empty manifest keeps the working repo.
      manifestOverride = {'name': 'Fixture', 'scrapers': []};
      await expectLater(
        manager.refreshRepo(repo.key),
        throwsA(isA<NuvioInstallException>()),
      );
      expect(manager.repos, hasLength(1));
      expect(manager.activeScrapers, hasLength(1));
    });

    test('backup entries restore repo and switches, code re-downloaded',
        () async {
      final repo = await manager.addRepo(_manifestUrl);
      await manager.setScraperEnabled(repo.key, 'alpha', true);
      final entries = manager.backupEntries();
      expect(entries, hasLength(1));
      expect(entries.single['url'], _manifestUrl);
      expect(entries.single['enabledScrapers'], ['alpha']);
      expect(jsonEncode(entries), isNot(contains('getStreams')));

      await manager.removeRepo(repo.key);
      expect(manager.activeScrapers, isEmpty);
      final codeFetchesBefore =
          adapter.requests.where((u) => u.path.endsWith('alpha.js')).length;

      final failures = await manager.restoreBackupEntries(entries);
      expect(failures, isEmpty);
      expect(manager.activeScrapers.map((a) => a.scraper.id), ['alpha']);
      final active = manager.activeScrapers.single;
      final sources = await manager.getStreams(
        active.repo,
        active.scraper,
        const NuvioRef(tmdbId: 42, mediaType: 'movie'),
      );
      expect(sources, hasLength(1));
      expect(
        adapter.requests.where((u) => u.path.endsWith('alpha.js')).length,
        greaterThan(codeFetchesBefore),
      );
    });

    test('concurrent enables keep both switches and both code caches',
        () async {
      final repo = await manager.addRepo(_manifestUrl);
      await Future.wait([
        manager.setScraperEnabled(repo.key, 'alpha', true),
        manager.setScraperEnabled(repo.key, 'gamma', true),
      ]);
      expect(
        manager.activeScrapers.map((a) => a.scraper.id).toSet(),
        {'alpha', 'gamma'},
      );
      final codeFetches =
          adapter.requests.where((u) => u.path.endsWith('.js')).length;
      await manager.setScraperEnabled(repo.key, 'alpha', false);
      await manager.setScraperEnabled(repo.key, 'gamma', false);
      await manager.setScraperEnabled(repo.key, 'alpha', true);
      await manager.setScraperEnabled(repo.key, 'gamma', true);
      // Both caches survived the concurrent enable: no re-download.
      expect(
        adapter.requests.where((u) => u.path.endsWith('.js')),
        hasLength(codeFetches),
      );
    });

  });
}
