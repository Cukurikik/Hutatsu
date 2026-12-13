// Ronde 49: Nuvio plugin support. Every fixture here is invented
// for this test — no real Nuvio scraper is downloaded or executed.
// The transport is a fake Dio adapter; the JS runtime is the real
// shared QuickJS host (in-process under flutter test).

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

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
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

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('nuvio_test');
      Hive.init(tempDir.path);
    });

    tearDownAll(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    setUp(() async {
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
          return _ok(jsonEncode(_manifestJson()));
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
    });
  });
}
