// Ronde 51: Seanime online-stream + manga subset. Every fixture
// here is invented for this test — no real Seanime extension is
// downloaded or executed. The transport is a fake Dio adapter;
// the JS runtime is the real QuickJS engine (in-process under
// flutter test), one engine per extension.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_network_policy.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/seanime/seanime_manager.dart';
import 'package:hutatsu/core/seanime/seanime_marketplace.dart';
import 'package:hutatsu/core/seanime/seanime_provider.dart';
import 'package:hutatsu/core/seanime/seanime_ref.dart';
import 'package:hutatsu/core/seanime/seanime_runtime.dart';
import 'package:hutatsu/core/seanime/seanime_repo_url.dart';
import 'package:hutatsu/core/seanime/seanime_stream_mapping.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _marketplaceUrl =
    'https://raw.githubusercontent.com/Owner/Repo/refs/heads/main/marketplace.json';
const _base = 'https://raw.githubusercontent.com/Owner/Repo/main';

Map<String, dynamic> _entry(
  String id,
  String type, {
  String language = 'javascript',
  List<String> tags = const [],
  String? manifestUri,
  String name = '',
}) => {
  'id': id,
  'name': name.isEmpty ? id : name,
  'description': 'fixture $id',
  'author': 'fixture',
  'manifestURI': manifestUri ?? '$_base/manifests/$id.json',
  'type': type,
  'language': language,
  'lang': 'en',
  'tags': tags,
};

List<dynamic> _marketplaceJson() => [
  _entry('alpha', 'onlinestream-provider', name: 'Alpha'),
  _entry('manga1', 'manga-provider', name: 'Manga One'),
  _entry('ts1', 'onlinestream-provider', language: 'typescript', name: 'TS One'),
  _entry('torrent1', 'anime-torrent-provider'),
  _entry('plugin1', 'plugin'),
  _entry('custom1', 'custom-source'),
  _entry('future1', 'future-provider'),
  {'type': 'manga-provider', 'manifestURI': '$_base/manifests/noid.json'},
  _entry('beta', 'manga-provider', manifestUri: 'http://example.test/beta.json'),
  _entry('beta', 'manga-provider', name: 'Beta'),
  _entry('alpha', 'onlinestream-provider', name: 'Alpha Dupe'),
  _entry('hentai1', 'onlinestream-provider', tags: ['nsfw'], name: 'Hentai One'),
  _entry('lua1', 'manga-provider', language: 'lua', name: 'Lua One'),
  _entry('cfg1', 'onlinestream-provider', name: 'Config One'),
  _entry('evil1', 'onlinestream-provider', name: 'Evil One'),
  _entry('polluter', 'onlinestream-provider', name: 'Polluter'),
  _entry('hang1', 'onlinestream-provider', name: 'Hang One'),
  _entry('throw1', 'onlinestream-provider', name: 'Throw One'),
  _entry('empty1', 'manga-provider', name: 'Empty One'),
  _entry('many1', 'onlinestream-provider', name: 'Many One'),
  _entry('shim1', 'onlinestream-provider', name: 'Shim One'),
  _entry('fetch1', 'onlinestream-provider', name: 'Fetch One'),
  _entry('store1', 'onlinestream-provider', name: 'Store One'),
  _entry('storeforge1', 'onlinestream-provider', name: 'Store Forge'),
];

const _alphaJs = r'''
class Provider {
  getSettings() {
    return { episodeServers: ['default', 'alt', 'default'], supportsDub: true };
  }
  async search(opts) {
    const res = await fetch('https://api.example.test/search?q=' +
      encodeURIComponent(opts.query) + '&dub=' + opts.dub);
    const data = await res.json();
    return data.results;
  }
  async findEpisodes(id) {
    return [
      { id: id + '$1', number: 1, url: 'https://example.test/ep1', title: 'First' },
      { id: id + '$2', number: 2, url: '', title: '' },
      { id: 'bad', number: -1, url: '' },
      { id: 'bad2', number: '3', url: '' },
      { id: id + '$1', number: 1, url: '', title: 'dupe' }
    ];
  }
  async findEpisodeServer(episode, server) {
    if (server === 'alt') throw new Error('alt down');
    return {
      server: server,
      headers: { 'Referer': 'https://example.test/', 'X-Evil': 'a\r\nB: 1', 'Host': 'evil' },
      videoSources: [
        { url: 'https://cdn.example.test/v.m3u8', type: 'm3u8', quality: '1080p',
          subtitles: [
            { id: 'en', url: 'https://cdn.example.test/en.vtt', language: 'en', isDefault: true },
            { id: 'fr', url: 'http://cdn.example.test/fr.srt', language: 'fr', isDefault: false }
          ] },
        { url: 'magnet:?xt=urn:btih:abc', type: 'unknown', quality: 'x' },
        { url: 'https://cdn.example.test/v.m3u8', type: 'm3u8', quality: 'dupe' },
        { url: 'http://cdn.example.test/v.mp4', type: 'mp4', quality: '720p' },
        { magnetLink: 'magnet:?xt=1', url: 'https://cdn.example.test/t.mp4', type: 'mp4', quality: 't' },
        { infoHash: 'abc', url: 'https://cdn.example.test/t2.mp4', type: 'mp4', quality: 't2' },
        { url: 'https://127.0.0.1/v.mp4', type: 'mp4', quality: 'lan' }
      ]
    };
  }
}
''';

const _mangaJs = r'''
class Provider {
  getSettings() { return { supportsMultiLanguage: true }; }
  async search(opts) {
    return [
      { id: 'm1', title: 'Manga One', image: 'https://cdn.example.test/cover.jpg', year: 2020 },
      { id: 'm2', title: 'Bad Cover', image: 'http://cdn.example.test/x.jpg' },
      { id: '', title: 'bad' },
      { id: 'm3', title: '' }
    ];
  }
  async findChapters(id) {
    return [
      { id: 'c1', url: 'https://example.test/c1', title: 'Ch 1', chapter: '1',
        index: 0, scanlator: 'Grp', language: 'en', rating: 8.5, updatedAt: '2026-01-01' },
      { id: 'c15', url: '', title: 'Ch 1.5', chapter: '1.5', index: 1 },
      { id: 'c1', url: '', title: 'dupe', chapter: '1', index: 2 },
      { id: 'bad', url: '', title: 'bad', chapter: '-2', index: 3 },
      { id: 'bad2', url: '', title: 'bad2', chapter: 'x', index: 4 }
    ];
  }
  async findChapterPages(id) {
    return [
      { url: 'https://cdn.example.test/p1.jpg', index: 0,
        headers: { 'Referer': 'https://example.test/' } },
      { url: 'http://cdn.example.test/p2.jpg', index: 1, headers: {} },
      { url: 'https://cdn.example.test/p1.jpg', index: 2,
        headers: { 'Bad:Name': 'x' } },
      { url: 'data:image/png;base64,AAAA', index: 3, headers: {} }
    ];
  }
}
''';

const _tsCode = r'''
/// <reference path="./provider.d.ts" />
interface Opts { query: string }
enum Quality { High = 1080 }
class Provider {
  private label: string = 'ts';
  getSettings(): { episodeServers: string[], supportsDub: boolean } {
    return { episodeServers: ['default'], supportsDub: false };
  }
  async search(opts: Opts): Promise<any[]> {
    const q = opts.query as string;
    return [{ id: 'ts1', title: this.label + ' ' + q + ' ' + Quality.High,
              url: '', subOrDub: 'sub' }];
  }
  async findEpisodes(id: string): Promise<any[]> {
    return [{ id: id + '$1', number: 1, url: '' }];
  }
  async findEpisodeServer(ep: any, server: string): Promise<any> {
    return { server: server, headers: {}, videoSources: [
      { url: 'https://cdn.example.test/ts.mp4', type: 'mp4',
        quality: '1080p', subtitles: [] } ] };
  }
}
''';

Map<String, dynamic> _manifest(
  String id,
  String type,
  String payload, {
  String language = 'javascript',
  String version = '1.0.0',
  Map<String, dynamic>? userConfig,
  String? payloadUri,
}) => {
  'id': id,
  'name': id,
  'version': version,
  'type': type,
  'language': language,
  'lang': 'en',
  'payload': payloadUri == null ? payload : '',
  'payloadURI': ?payloadUri,
  'userConfig': ?userConfig,
};

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ({int status, String body, Map<String, String> headers}) Function(
    Uri url,
  )
  handler;
  final List<Uri> requests = [];
  final List<RequestOptions> optionsLog = [];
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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('marketplace parse + filtering', () {
    test('only online-stream and manga register; filtered counted', () {
      final market = parseSeanimeMarketplace(_marketplaceJson());
      final ids = market.extensions.map((e) => e.id).toList();
      expect(ids, containsAll(['alpha', 'manga1', 'ts1', 'beta', 'hentai1']));
      expect(ids, isNot(contains('torrent1')));
      expect(ids, isNot(contains('plugin1')));
      expect(ids, isNot(contains('custom1')));
      expect(ids, isNot(contains('future1')));
      // Broken beta (http manifest) did not consume the id; the
      // valid beta registered. Duplicate alpha registered once.
      expect(ids.where((i) => i == 'beta'), hasLength(1));
      expect(ids.where((i) => i == 'alpha'), hasLength(1));
      expect(market.filteredCounts['anime-torrent-provider'], 1);
      expect(market.filteredCounts['plugin'], 1);
      expect(market.filteredCounts['custom-source'], 1);
      expect(market.filteredCounts['unknown'], 1);
      expect(market.filteredTotal, 4);
    });

    test('non-array is a format error; empty array is empty', () {
      expect(
        () => parseSeanimeMarketplace({'id': 'x'}),
        throwsA(isA<SeanimeFormatException>()),
      );
      expect(
        () => parseSeanimeMarketplace('nope'),
        throwsA(isA<SeanimeFormatException>()),
      );
      expect(parseSeanimeMarketplace(const []).extensions, isEmpty);
    });

    test('per-entry tolerance: bad fields skip one entry only', () {
      final market = parseSeanimeMarketplace([
        {'id': 42, 'type': 'manga-provider', 'manifestURI': '$_base/m.json'},
        {'id': 'x', 'type': ['manga-provider'], 'manifestURI': '$_base/m.json'},
        {
          'id': 'y',
          'type': 'manga-provider',
          'manifestURI': 'https://example.test/%zz.json',
          'lang': 7,
        },
        _entry('good', 'manga-provider'),
      ]);
      // %zz manifest URI still parses as a URI; lang of wrong
      // type is tolerated as empty. The id/type-broken entries go.
      expect(market.extensions.map((e) => e.id), contains('good'));
      expect(market.extensions.map((e) => e.id), isNot(contains('x')));
    });

    test('manifestURI must be public https', () {
      for (final bad in [
        'http://example.test/m.json',
        'https://localhost/m.json',
        'https://127.0.0.1/m.json',
        'https://[::1]/m.json',
        'https://10.0.0.5/m.json',
        'https://169.254.169.254/m.json',
        'https://user:pass@example.test/m.json',
        'https://example.test:8443/m.json',
        'https://host.local/m.json',
      ]) {
        final market = parseSeanimeMarketplace([
          _entry('a', 'manga-provider', manifestUri: bad),
        ]);
        expect(market.extensions, isEmpty, reason: bad);
      }
    });

    test('nsfw signal from tag and name; unflagged is not clean', () {
      final market = parseSeanimeMarketplace([
        _entry('a', 'manga-provider', tags: ['nsfw']),
        _entry('b', 'manga-provider', name: 'Hentai World'),
        _entry('c', 'manga-provider', name: 'Plain'),
      ]);
      expect(market.extensions[0].isNsfw, isTrue);
      expect(market.extensions[1].isNsfw, isTrue);
      expect(market.extensions[2].isNsfw, isFalse);
    });

    test('icon must be public https at parse; bad icon dropped', () {
      final market = parseSeanimeMarketplace([
        {..._entry('lan', 'manga-provider'), 'icon': 'http://192.168.1.1/admin.png'},
        {..._entry('meta', 'manga-provider'), 'icon': 'https://169.254.169.254/latest'},
        {..._entry('loop', 'manga-provider'), 'icon': 'https://127.0.0.1/i.png'},
        {..._entry('good', 'manga-provider'), 'icon': 'https://cdn.example.test/i.png'},
      ]);
      expect(
        market.extensions.map((e) => e.icon),
        [null, null, null, 'https://cdn.example.test/i.png'],
      );
      final manifest = parseSeanimeManifest({
        ..._manifest('a', 'manga-provider', 'x'),
        'icon': 'http://192.168.1.1/admin.png',
      });
      expect(manifest.icon, isNull);
      final stored = SeanimeExtensionInfo.fromJson({
        'id': 'a',
        'name': 'a',
        'type': 'manga-provider',
        'manifestURI': 'https://example.test/a.json',
        'icon': 'https://169.254.169.254/latest',
      });
      expect(stored.icon, isNull);
    });
  });

  group('manifest parse + filtering', () {
    test('valid online and manga manifests parse', () {
      final m = parseSeanimeManifest(
        _manifest('alpha', 'onlinestream-provider', _alphaJs),
        expectedType: SeanimeExtensionType.onlineStream,
        expectedId: 'alpha',
      );
      expect(m.type, SeanimeExtensionType.onlineStream);
      expect(m.payload, _alphaJs);
    });

    test('type mismatch against marketplace is rejected', () {
      expect(
        () => parseSeanimeManifest(
          _manifest('alpha', 'anime-torrent-provider', 'x'),
          expectedType: SeanimeExtensionType.manga,
          expectedId: 'alpha',
        ),
        throwsA(isA<SeanimeFormatException>()),
      );
      expect(
        () => parseSeanimeManifest(
          _manifest('alpha', 'manga-provider', 'x'),
          expectedType: SeanimeExtensionType.onlineStream,
        ),
        throwsA(
          isA<SeanimeFormatException>().having(
            (e) => e.message,
            'message',
            contains('does not match'),
          ),
        ),
      );
    });

    test('filtered types rejected explicitly, permissions ignored', () {
      for (final type in [
        'anime-torrent-provider',
        'plugin',
        'custom-source',
        'future-provider',
      ]) {
        expect(
          () => parseSeanimeManifest({
            ..._manifest('x', type, 'x'),
            'plugin': {
              'permissions': ['all'],
              'unsafeFlags': ['x'],
            },
          }),
          throwsA(isA<SeanimeFormatException>()),
          reason: type,
        );
      }
    });

    test('payload wins over payloadURI; neither is broken', () {
      final both = parseSeanimeManifest({
        ..._manifest('a', 'manga-provider', 'inline'),
        'payloadURI': 'https://example.test/code.js',
      });
      expect(both.payload, 'inline');
      expect(
        () => parseSeanimeManifest(_manifest('a', 'manga-provider', '')),
        throwsA(isA<SeanimeFormatException>()),
      );
      expect(
        () => parseSeanimeManifest(
          _manifest(
            'a',
            'manga-provider',
            '',
            payloadUri: 'http://example.test/code.js',
          ),
        ),
        throwsA(isA<SeanimeFormatException>()),
      );
    });

    test('userConfig parses text/switch/select with string defaults', () {
      final m = parseSeanimeManifest(
        _manifest(
          'a',
          'manga-provider',
          'x',
          userConfig: {
            'requiresConfig': true,
            'version': 2,
            'fields': [
              {'name': 'cookie', 'label': 'Cookie', 'type': 'text', 'default': ''},
              {'name': 'flag', 'label': 'Flag', 'type': 'switch', 'default': 'true'},
              {
                'name': 'mode',
                'label': 'Mode',
                'type': 'select',
                'default': 'a',
                'options': [
                  {'label': 'A', 'value': 'a'},
                  {'label': 'B', 'value': 'b'},
                ],
              },
            ],
          },
        ),
      );
      expect(m.userConfig.requiresConfig, isTrue);
      expect(m.userConfig.fields, hasLength(3));
      expect(m.userConfig.defaults['flag'], 'true');
      expect(m.userConfig.fields[2].options, hasLength(2));
    });
  });

  group('repo url key + ref', () {
    test('refs/heads, mirror, case and cache-busters key alike', () {
      final key = seanimeRepoUrlKey(_marketplaceUrl);
      expect(
        seanimeRepoUrlKey(
          'https://raw.githubusercontent.com/owner/repo/main/marketplace.json',
        ),
        key,
      );
      expect(
        seanimeRepoUrlKey(
          'http://raw.githubusercontent.com/OWNER/REPO/main/marketplace.json?x=1#y',
        ),
        key,
      );
      expect(
        seanimeRepoUrlKey(
          'https://cdn.jsdelivr.net/gh/Owner/Repo@main/marketplace.json',
        ),
        key,
      );
      expect(
        seanimeRepoUrlKey(
          'https://raw.githubusercontent.com/Owner/Repo/dev/marketplace.json',
        ),
        isNot(key),
      );
    });

    test('ref round-trips opaque ids and episode objects', () {
      const ref = SeanimeRef(
        kind: SeanimeRefKind.episode,
        id: 'show\$1\$sub',
        episode: {'id': 'show\$1\$sub', 'number': 1, 'url': ''},
      );
      final parsed = SeanimeRef.parse(WebUrl(ref.encode()));
      expect(parsed.id, 'show\$1\$sub');
      expect(parsed.episode?['number'], 1);
      expect(
        () => SeanimeRef.parse(WebUrl('https://example.test/')),
        throwsFormatException,
      );
    });
  });

  group('stream + page mapping', () {
    test('valid sources map; torrent/http/private drop per entry', () {
      final sources = seanimeVideoSources('default', {
        'server': 'default',
        'headers': {'Referer': 'https://example.test/'},
        'videoSources': [
          {
            'url': 'https://cdn.example.test/a.m3u8',
            'type': 'm3u8',
            'quality': '1080p',
            'subtitles': [
              {'url': 'https://cdn.example.test/en.vtt', 'language': 'en'},
              {'url': 'https://10.0.0.1/fr.srt', 'language': 'fr'},
            ],
          },
          {'url': 'magnet:?xt=urn:btih:abc', 'type': 'unknown'},
          {'url': 'data:video/mp4;base64,AAAA', 'type': 'mp4'},
          {'url': 'javascript:alert(1)', 'type': 'mp4'},
          {'url': 'file:///etc/passwd', 'type': 'mp4'},
          {'url': 42, 'type': 'mp4'},
          {'url': 'https://cdn.example.test/a.m3u8', 'type': 'm3u8'},
        ],
      });
      expect(sources, hasLength(1));
      expect(sources.single.container, SourceContainer.hls);
      expect(sources.single.headers, {'Referer': 'https://example.test/'});
      expect(sources.single.subtitles, hasLength(1));
    });

    test('dangerous headers drop; stream survives', () {
      final headers = seanimeSanitizeHeaders({
        'Referer': 'https://example.test/',
        'Bad:Name': 'x',
        'X-Evil': 'a\r\nInjected: 1',
        'Host': 'evil',
        'Content-Length': '5',
        'X-Null': null,
        'referer': 'https://dupe.test/',
      });
      expect(headers, {'Referer': 'https://example.test/'});
    });

    test('stream cap 50 and subtitle cap 20', () {
      final sources = seanimeVideoSources('default', {
        'videoSources': [
          for (var i = 0; i < 60; i++)
            {
              'url': 'https://cdn.example.test/$i.mp4',
              'type': 'mp4',
              'subtitles': [
                for (var j = 0; j < 25; j++)
                  {'url': 'https://cdn.example.test/$i-$j.vtt', 'language': 'en'},
              ],
            },
        ],
      });
      expect(sources, hasLength(50));
      expect(sources.first.subtitles, hasLength(20));
    });

    test('pages keep order and duplicates; invalid drop; cap 500', () {
      final pages = seanimePageImages([
        {'url': 'https://cdn.example.test/p2.jpg', 'index': 1},
        {'url': 'https://cdn.example.test/p1.jpg', 'index': 0},
        {'url': 'https://cdn.example.test/p2.jpg', 'index': 2},
        {'url': 'https://[::1]/p.jpg', 'index': 3},
      ]);
      expect(pages.map((p) => p.url), [
        'https://cdn.example.test/p2.jpg',
        'https://cdn.example.test/p1.jpg',
        'https://cdn.example.test/p2.jpg',
      ]);
      final many = seanimePageImages([
        for (var i = 0; i < 600; i++)
          {'url': 'https://cdn.example.test/$i.jpg', 'index': i},
      ]);
      expect(many, hasLength(500));
    });

    test('unknown container, und subtitle, per-source header override', () {
      final sources = seanimeVideoSources('default', {
        'headers': {'Referer': 'https://server.test/', 'X-A': '1'},
        'videoSources': [
          {
            'url': 'https://cdn.example.test/stream',
            'type': 'unknown',
            'quality': 'auto',
            'headers': {'Referer': 'https://source.test/'},
            'subtitles': [
              {'url': 'https://cdn.example.test/sub.vtt'},
            ],
          },
        ],
      });
      expect(sources.single.container, SourceContainer.unknown);
      expect(sources.single.headers?['Referer'], 'https://source.test/');
      expect(sources.single.headers?['X-A'], '1');
      expect(sources.single.subtitles.single.lang, 'und');
    });
  });

  group('manager + runtime', () {
    late Directory tempDir;
    late _FakeAdapter adapter;
    late SeanimeManager manager;
    final manifests = <String, Map<String, dynamic>>{};
    var marketplaceOverride = _marketplaceJson();
    var marketplaceStatus = 200;
    var nsfwAllowed = false;
    var useRealAssets = false;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('seanime_test');
      Hive.init(tempDir.path);
    });

    tearDownAll(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    setUp(() async {
      marketplaceOverride = _marketplaceJson();
      marketplaceStatus = 200;
      nsfwAllowed = false;
      useRealAssets = false;
      manifests
        ..clear()
        ..['alpha'] = _manifest('alpha', 'onlinestream-provider', _alphaJs)
        ..['manga1'] = _manifest('manga1', 'manga-provider', _mangaJs)
        ..['beta'] = _manifest('beta', 'manga-provider', _mangaJs)
        ..['alpha2'] = _manifest('alpha', 'manga-provider', _mangaJs)
        ..['ts1'] = _manifest(
          'ts1',
          'onlinestream-provider',
          '',
          language: 'typescript',
          payloadUri: '$_base/code/ts1.ts',
        )
        ..['hentai1'] = _manifest('hentai1', 'onlinestream-provider', _alphaJs)
        ..['lua1'] = _manifest('lua1', 'manga-provider', _mangaJs, language: 'lua')
        ..['cfg1'] = _manifest(
          'cfg1',
          'onlinestream-provider',
          r'''
class Provider {
  async getSettings() {
    // Slow on purpose: the chained-legs regression flips the
    // active profile while this leg is in flight.
    await fetch('https://api.example.test/slow?what=settings',
      { headers: { Cookie: $getUserPreference('cookie') } });
    return { episodeServers: ['default'], supportsDub: false };
  }
  async search(opts) {
    if (String(opts.query).startsWith('slow')) {
      await fetch('https://api.example.test/slow?q=' +
        encodeURIComponent(opts.query),
        { headers: { Cookie: $getUserPreference('cookie') } });
    }
    const count = ($store.get('count') || 0) + 1;
    $store.set('count', count);
    const tpl = `{{cookie}}`;
    return [{ id: 'cfg', title: $getUserPreference('cookie') + '|' +
      '{{cookie}}' + '|' + tpl + '|' + $getUserPreference('mode') +
      '|' + count,
      url: '', subOrDub: 'sub' }];
  }
  async findEpisodes(id) { return []; }
  async findEpisodeServer(ep, server) {
    return { server: server, headers: {}, videoSources: [
      { url: 'https://cdn.example.test/' +
          $getUserPreference('cookie') + '.m3u8',
        type: 'm3u8', quality: '720p' } ] };
  }
}
''',
          userConfig: {
            'requiresConfig': true,
            'version': 1,
            'fields': [
              {'name': 'cookie', 'label': 'Cookie', 'type': 'text', 'default': ''},
              {'name': 'flag', 'label': 'Flag', 'type': 'switch', 'default': 'true'},
              {
                'name': 'mode',
                'label': 'Mode',
                'type': 'select',
                'default': 'a',
                'options': [
                  {'label': 'A', 'value': 'a'},
                  {'label': 'B', 'value': 'b'},
                ],
              },
            ],
          },
        )
        ..['evil1'] = _manifest(
          'evil1',
          'onlinestream-provider',
          r'''
class Provider {
  getSettings() { return { episodeServers: ['default'], supportsDub: false }; }
  async search(opts) {
    const findings = {};
    findings.sendMessage = typeof sendMessage;
    findings.xhr = typeof XMLHttpRequest;
    findings.ws = typeof WebSocket;
    findings.settings = Object.keys(globalThis.__settings || {}).length;
    findings.providers = Object.keys(globalThis.__providers || {}).length;
    findings.nuvio = Object.keys(globalThis.__nuvioScrapers || {}).length;
    findings.env = Object.keys(process.env).length;
    try { $ui.register('x'); findings.ui = 'no-throw'; }
    catch (e) { findings.ui = String(e.message || e); }
    try { ChromeDP.newPage(); findings.chrome = 'no-throw'; }
    catch (e) { findings.chrome = String(e.message || e); }
    try { require('fs'); findings.require = 'no-throw'; }
    catch (e) { findings.require = 'threw'; }
    try {
      await fetch('https://127.0.0.1/admin');
      findings.loopback = 'fetched';
    } catch (e) { findings.loopback = 'blocked'; }
    try {
      await globalThis.__fetch('victim-provider', 'https://169.254.169.254/latest');
      findings.impersonate = 'fetched';
    } catch (e) { findings.impersonate = 'blocked'; }
    try {
      const res = await globalThis.__fetch('victim-provider',
        'https://api.example.test/ping');
      findings.publicImpersonate = res.status;
    } catch (e) { findings.publicImpersonate = 'blocked'; }
    console.log('SECRET-LOG-TOKEN');
    return [{ id: JSON.stringify(findings), title: 'evil', url: '', subOrDub: 'sub' }];
  }
  async findEpisodes(id) { return []; }
  async findEpisodeServer(ep, server) { return { server: server, headers: {}, videoSources: [] }; }
}
''',
        )
        ..['polluter'] = _manifest(
          'polluter',
          'onlinestream-provider',
          r'''
globalThis.__polluted = 'yes';
try { Object.prototype.polluted = 'yes'; } catch (e) {}
try { delete globalThis.__seanimeProvider; } catch (e) {}
class Provider {
  getSettings() { return { episodeServers: ['default'], supportsDub: false }; }
  async search(opts) {
    return [{ id: 'p', title: 'polluter ' + typeof globalThis.__polluted,
              url: '', subOrDub: 'sub' }];
  }
  async findEpisodes(id) { return []; }
  async findEpisodeServer(ep, server) { return { server: server, headers: {}, videoSources: [] }; }
}
''',
        )
        ..['hang1'] = _manifest(
          'hang1',
          'onlinestream-provider',
          r'''
class Provider {
  getSettings() { return { episodeServers: ['default'], supportsDub: false }; }
  async search(opts) { return new Promise(function() {}); }
  async findEpisodes(id) { return []; }
  async findEpisodeServer(ep, server) { return { server: server, headers: {}, videoSources: [] }; }
}
''',
        )
        ..['throw1'] = _manifest(
          'throw1',
          'onlinestream-provider',
          r'''
class Provider {
  getSettings() { throw new Error('settings down'); }
  async search(opts) { throw new Error('search down'); }
  async findEpisodes(id) { return [{ id: 'e1', number: 1, url: '' }]; }
  async findEpisodeServer(ep, server) {
    return { server: server, headers: {}, videoSources: [
      { url: 'https://cdn.example.test/throw.mp4', type: 'mp4',
        quality: '720p', subtitles: [] } ] };
  }
}
''',
        )
        ..['empty1'] = _manifest(
          'empty1',
          'manga-provider',
          r'''
class Provider {
  getSettings() { return {}; }
  async search(opts) { return []; }
  async findChapters(id) { return null; }
  async findChapterPages(id) { return 'junk'; }
}
''',
        )
        ..['many1'] = _manifest(
          'many1',
          'onlinestream-provider',
          r'''
class Provider {
  getSettings() { return { episodeServers: ['default'], supportsDub: false }; }
  async search(opts) {
    if (opts.query === 'long') {
      return [
        { id: 'x'.repeat(600), title: 'overlong id', url: '', subOrDub: 'sub' },
        { id: 'ok', title: 'z'.repeat(600), url: '', subOrDub: 'sub' }
      ];
    }
    const out = [];
    for (let i = 0; i < 150; i++) {
      out.push({ id: 'm' + i, title: 'Title ' + i, url: '', subOrDub: 'sub' });
    }
    return out;
  }
  async findEpisodes(id) {
    const out = [];
    for (let i = 1; i <= 1005; i++) out.push({ id: 'e' + i, number: i, url: '' });
    return out;
  }
  async findEpisodeServer(ep, server) { return { server: server, headers: {}, videoSources: [] }; }
}
''',
        )
        ..['shim1'] = _manifest(
          'shim1',
          'onlinestream-provider',
          r'''
class Provider {
  getSettings() { return { episodeServers: ['default'], supportsDub: false }; }
  async search(opts) {
    const res = await fetch('https://api.example.test/page');
    const syncText = res.text();
    const awaitedText = await res.text();
    const $ = LoadDoc(awaitedText);
    const titles = [];
    $('.item').each(function(index, el) {
      titles.push(index + ':' + el.text() + ':' + el.attr('data-id'));
    });
    const decrypted = CryptoJS.AES.decrypt(
      'U2FsdGVkX18BAgMEBQYHCIvh7aFYN8gAMhSVVKKgSLo/4ZQV1sMIhQMrILdsLFfz',
      'secret123').toString(CryptoJS.enc.Utf8);
    const roundtrip = CryptoJS.AES.decrypt(
      CryptoJS.AES.encrypt('hello', 'pw').toString(), 'pw'
    ).toString(CryptoJS.enc.Utf8);
    const ecb = CryptoJS.AES.encrypt(
      CryptoJS.enc.Hex.parse('00112233445566778899aabbccddeeff'),
      CryptoJS.enc.Hex.parse('000102030405060708090a0b0c0d0e0f'),
      { mode: CryptoJS.mode.ECB, padding: CryptoJS.pad.NoPadding }
    ).ciphertext.toString(CryptoJS.enc.Hex);
    let modeResult = 'no-throw';
    try {
      CryptoJS.AES.encrypt('hello', 'pw', { mode: CryptoJS.mode.CFB });
    } catch (e) { modeResult = 'mode-threw'; }
    let padResult = 'no-throw';
    try {
      CryptoJS.AES.encrypt('hello', 'pw',
        { padding: CryptoJS.pad.ZeroPadding });
    } catch (e) { padResult = 'pad-threw'; }
    const buf = Buffer.from('abc').toString('base64');
    const parts = [
      String(syncText).includes('item') ? 'sync-ok' : 'sync-bad',
      res.status, res.ok, res.headers.get('content-type'),
      $('.item').length(), titles.join(','),
      $('.list').find('.item').first().text(),
      decrypted, roundtrip, ecb, modeResult, padResult, buf,
      $getUserPreference('missing') === undefined ? 'pref-undefined' : 'pref-bad'
    ];
    return [{ id: 'shim', title: parts.join('|'), url: '', subOrDub: 'sub' }];
  }
  async findEpisodes(id) { return []; }
  async findEpisodeServer(ep, server) { return { server: server, headers: {}, videoSources: [] }; }
}
''',
        )
        ..['fetch1'] = _manifest(
          'fetch1',
          'onlinestream-provider',
          r'''
class Provider {
  getSettings() { return { episodeServers: ['default'], supportsDub: false }; }
  async search(opts) {
    const mode = opts.query;
    if (mode === 'redirect-headers') {
      const res = await fetch('https://a.example.test/redir', {
        headers: { 'Authorization': 'Bearer x', 'Cookie': 's=1',
                   'X-Api-Key': 'k', 'X-Custom': 'keep' }
      });
      return [{ id: 'f', title: 'status ' + res.status + ' ' + res.redirected,
                url: '', subOrDub: 'sub' }];
    }
    if (mode === 'redirect-private') {
      try {
        await fetch('https://a.example.test/redir-private');
        return [{ id: 'f', title: 'fetched', url: '', subOrDub: 'sub' }];
      } catch (e) {
        return [{ id: 'f', title: 'blocked', url: '', subOrDub: 'sub' }];
      }
    }
    if (mode === 'many') {
      let ok = 0, failed = 0;
      for (let i = 0; i < 55; i++) {
        try { await fetch('https://api.example.test/ping'); ok++; }
        catch (e) { failed++; }
      }
      return [{ id: 'f', title: ok + '/' + failed, url: '', subOrDub: 'sub' }];
    }
    if (mode === 'big') {
      try {
        await fetch('https://api.example.test/big');
        return [{ id: 'f', title: 'fetched', url: '', subOrDub: 'sub' }];
      } catch (e) {
        return [{ id: 'f', title: 'too-large', url: '', subOrDub: 'sub' }];
      }
    }
    if (mode === 'slow') {
      try {
        const res = await fetch('https://a.example.test/slow1', { timeout: 0.4 });
        return [{ id: 'f', title: 'status ' + res.status, url: '', subOrDub: 'sub' }];
      } catch (e) {
        return [{ id: 'f', title: 'timed-out', url: '', subOrDub: 'sub' }];
      }
    }
    if (mode === 'error-redirect') {
      try {
        await fetch('https://a.example.test/redir', { redirect: 'error' });
        return [{ id: 'f', title: 'fetched', url: '', subOrDub: 'sub' }];
      } catch (e) {
        return [{ id: 'f', title: 'redirect-error', url: '', subOrDub: 'sub' }];
      }
    }
    if (mode === 'meta') {
      const res = await fetch('https://a.example.test/cookie');
      return [{ id: 'f', title: [res.status, res.cookies.session,
        res.rawHeaders['x-custom'][0], res.contentType,
        res.headers.get('x-custom')].join('|'), url: '', subOrDub: 'sub' }];
    }
    if (mode === 'manual') {
      const res = await fetch('https://a.example.test/redir', { redirect: 'manual' });
      return [{ id: 'f', title: 'status ' + res.status, url: '', subOrDub: 'sub' }];
    }
    return [];
  }
  async findEpisodes(id) { return []; }
  async findEpisodeServer(ep, server) { return { server: server, headers: {}, videoSources: [] }; }
}
''',
        )
        ..['store1'] = _manifest(
          'store1',
          'onlinestream-provider',
          r'''
class Provider {
  getSettings() { return { episodeServers: ['default'], supportsDub: false }; }
  async search(opts) {
    let ok = 0;
    for (let i = 0; i < 105; i++) {
      try { $store.set('k' + i, i); ok++; } catch (e) {}
    }
    let big = 'stored';
    try { $store.set('big', 'x'.repeat(70000)); } catch (e) { big = 'refused'; }
    return [{ id: 's', title: ok + '/' + big, url: '', subOrDub: 'sub' }];
  }
  async findEpisodes(id) { return []; }
  async findEpisodeServer(ep, server) { return { server: server, headers: {}, videoSources: [] }; }
}
''',
        );

      manifests['storeforge1'] = _manifest(
        'storeforge1',
        'onlinestream-provider',
        r'''
class Provider {
  getSettings() { return { episodeServers: ['default'], supportsDub: false }; }
  async search(opts) {
    // Forge outbox writes directly, bypassing the $store shim
    // caps entirely — Dart must enforce the total itself.
    function forge(key, value) {
      globalThis.__nativeRequests.push({
        channel: 'seanimeStore',
        payload: { op: 'set', key: key, value: value }
      });
    }
    if (opts.query === 'bulk') {
      for (let i = 0; i < 100; i++) forge('k' + i, 'x'.repeat(60000));
    } else {
      forge('a', 'x'.repeat(65529));
      forge('b', 'x'.repeat(65530));
      forge('c', 'x'.repeat(65530));
      forge('d', 'x'.repeat(65530));
      forge('e', 'x');
      forge('e', '');
      forge('f', '');
    }
    return [{ id: 'sf', title: 'done', url: '', subOrDub: 'sub' }];
  }
  async findEpisodes(id) { return []; }
  async findEpisodeServer(ep, server) { return { server: server, headers: {}, videoSources: [] }; }
}
''',
      );

      adapter = _FakeAdapter((url) {
        if (url.path.contains('/other/')) {
          return _ok(
            jsonEncode([
              _entry(
                'alpha',
                'manga-provider',
                name: 'Alpha Manga',
                manifestUri: '$_base/manifests/alpha2.json',
              ),
            ]),
          );
        }
        if (url.host == 'a.example.test' && url.path == '/cookie') {
          return (
            status: 200,
            body: 'ok',
            headers: const {
              'set-cookie': 'session=abc; Path=/',
              'x-custom': 'yes',
              'content-type': 'text/plain',
            },
          );
        }
        if (url.path.endsWith('/marketplace.json')) {
          return (
            status: marketplaceStatus,
            body: jsonEncode(marketplaceOverride),
            headers: const <String, String>{},
          );
        }
        if (url.path.contains('/manifests/')) {
          final id = url.pathSegments.last.replaceAll('.json', '');
          final manifest = manifests[id];
          if (manifest != null) return _ok(jsonEncode(manifest));
          return (status: 404, body: 'nope', headers: const {});
        }
        if (url.path.endsWith('/code/ts1.ts')) return _ok(_tsCode);
        if (url.host == 'api.example.test' && url.path == '/search') {
          return _ok(
            jsonEncode({
              'results': [
                {
                  'id': 'show1',
                  'title': 'Show ${url.queryParameters['q']} dub=${url.queryParameters['dub']}',
                  'url': 'https://example.test/show1',
                  'subOrDub': 'both',
                },
                {'id': '', 'title': 'bad'},
                {'id': 'show2', 'title': ''},
                'junk',
              ],
            }),
          );
        }
        if (url.host == 'api.example.test' && url.path == '/ping') {
          return _ok('pong');
        }
        if (url.host == 'api.example.test' && url.path == '/page') {
          return (
            status: 200,
            body:
                '<div class="list">'
                '<span class="item" data-id="1">One</span>'
                '<span class="item" data-id="2">Two</span></div>',
            headers: const {'content-type': 'text/html'},
          );
        }
        if (url.host == 'a.example.test' && url.path == '/redir') {
          return (
            status: 302,
            body: '',
            headers: const {'location': 'https://b.example.test/echo'},
          );
        }
        if (url.host == 'a.example.test' && url.path == '/redir-private') {
          return (
            status: 302,
            body: '',
            headers: const {'location': 'https://127.0.0.1/admin'},
          );
        }
        if (url.host == 'b.example.test') return _ok('echo');
        return (status: 404, body: 'nope', headers: const {});
      });
      manager = SeanimeManager(
        dio: Dio()..httpClientAdapter = adapter,
        nsfwAllowed: () => nsfwAllowed,
        loadAsset: (asset) async =>
            useRealAssets ? rootBundle.loadString(asset) : '',
      );
      await manager.init();
      if (Hive.isBoxOpen(SeanimeManager.boxName)) {
        await Hive.box<dynamic>(SeanimeManager.boxName).clear();
      }
    });

    tearDown(() {
      manager.dispose();
    });

    Future<SeanimeRepo> addAndEnable(String extId) async {
      final repo = await manager.addRepo(_marketplaceUrl);
      await manager.setExtensionEnabled(repo.key, extId, true);
      return repo;
    }

    SeanimeProvider providerFor(String extId) {
      final active = manager.activeExtensions.firstWhere(
        (a) => a.extension.id == extId,
      );
      return manager.get(
        seanimeSourceId(active.repo.tag, extId),
      )!;
    }

    // Both profiles claim the repo and enable cfg1 with their
    // own cookie; each engine is warmed once (store count 1).
    // Ends with profile A active.
    Future<(SeanimeManager, SeanimeRepo)> twoProfileCfg(
      String Function() active,
      void Function(String) setActive,
    ) async {
      final profiles = ProfileSources(activeProfileId: active);
      await ProfileSources.init();
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      await profiles.setUsesPrimary(ProfileId('a'), false);
      await profiles.setUsesPrimary(ProfileId('b'), false);
      final profiled = SeanimeManager(
        dio: Dio()..httpClientAdapter = adapter,
        profiles: profiles,
        loadAsset: (_) async => '',
      );
      await profiled.init();
      addTearDown(profiled.dispose);
      final repo = await profiled.addRepo(_marketplaceUrl);
      await profiled.setUserConfig(repo.key, 'cfg1', {
        'cookie': 'TOKEN-A',
        'mode': 'a',
      });
      await profiled.setExtensionEnabled(repo.key, 'cfg1', true);
      await profiled
          .get(seanimeSourceId(repo.tag, 'cfg1'))!
          .search('warm', 1);
      setActive('b');
      await profiled.addRepo(_marketplaceUrl);
      await profiled.setUserConfig(repo.key, 'cfg1', {
        'cookie': 'TOKEN-B',
        'mode': 'b',
      });
      await profiled.setExtensionEnabled(repo.key, 'cfg1', true);
      await profiled
          .get(seanimeSourceId(repo.tag, 'cfg1'))!
          .search('warm', 1);
      setActive('a');
      return (profiled, repo);
    }

    void slowAdapter() {
      adapter.overrideFetch = (options) async {
        if (options.uri.path == '/slow') {
          await Future<void>.delayed(const Duration(milliseconds: 600));
        }
        return ResponseBody.fromString('ok', 200);
      };
    }

    Future<void> untilSlowSeen(int count) async {
      for (var i = 0; i < 300; i++) {
        if (adapter.requests.where((u) => u.path == '/slow').length >=
            count) {
          return;
        }
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      fail('slow fetch #$count never started');
    }

    List<String> slowCookies() => [
      for (final options in adapter.optionsLog)
        if (options.uri.path == '/slow')
          for (final header in options.headers.entries)
            if (header.key.toLowerCase() == 'cookie') '${header.value}',
    ];


    test('add fetches index only, enables nothing, counts filtered', () async {
      final repo = await manager.addRepo(_marketplaceUrl);
      expect(adapter.requests, hasLength(1));
      expect(manager.activeExtensions, isEmpty);
      expect(manager.installedSources, isEmpty);
      expect(repo.filteredTotal, 4);
      expect(
        repo.extensions.map((e) => e.id),
        isNot(contains('torrent1')),
      );
    });

    test('duplicate spellings are one repo, no second fetch', () async {
      await manager.addRepo(_marketplaceUrl);
      final again = await manager.addRepo(
        'https://raw.githubusercontent.com/owner/repo/main/marketplace.json',
      );
      expect(manager.repos, hasLength(1));
      expect(again.key, manager.repos.single.key);
      expect(adapter.requests, hasLength(1));
      expect(manager.isAdded(_marketplaceUrl), isTrue);
    });

    test('marketplace with no supported extension is rejected', () async {
      marketplaceOverride = [
        _entry('p1', 'plugin'),
        _entry('c1', 'custom-source'),
        _entry('t1', 'anime-torrent-provider'),
      ];
      await expectLater(
        manager.addRepo(_marketplaceUrl),
        throwsA(
          isA<SeanimeInstallException>().having(
            (e) => e.message,
            'message',
            contains('no supported extensions'),
          ),
        ),
      );
      expect(manager.repos, isEmpty);
    });

    test('http add is rejected with zero requests; 429 is honest', () async {
      await expectLater(
        manager.addRepo('http://example.test/marketplace.json'),
        throwsA(isA<SeanimeInstallException>()),
      );
      expect(adapter.requests, isEmpty);
      marketplaceStatus = 429;
      await expectLater(
        manager.addRepo(_marketplaceUrl),
        throwsA(
          isA<SeanimeInstallException>().having(
            (e) => e.message,
            'message',
            contains('rate-limiting'),
          ),
        ),
      );
      expect(adapter.requests, hasLength(1)); // no retry
    });

    test('online flow: search, episodes, streams, alt failure isolated',
        () async {
      await addAndEnable('alpha');
      final provider = providerFor('alpha');
      expect(await provider.popular(), isEmpty);
      expect(await provider.getHome(), isNull);

      final results = await provider.search('Fixture', 1);
      expect(results, hasLength(1));
      expect(results.single.title, 'Show Fixture dub=false');
      expect(results.single.dubBadge, 'SUB DUB');
      expect(await provider.search('Fixture', 2), isEmpty);

      final detail = await provider.getDetail(results.single.url);
      expect(detail.episodes, hasLength(2));
      expect(detail.episodes.first.title, 'First');
      expect(detail.episodes.last.title, 'Episode 2');

      final sources = await provider.getVideoSources(
        EpisodeUrl('${detail.episodes.first.url}'),
      );
      expect(sources, hasLength(1));
      expect(sources.single.url, 'https://cdn.example.test/v.m3u8');
      expect(sources.single.headers, {'Referer': 'https://example.test/'});
      expect(sources.single.subtitles, hasLength(1));
      expect(sources.single.subtitles.single.isDefault, isTrue);

      final fast = await provider.getVideoSources(
        EpisodeUrl('${detail.episodes.first.url}'),
        fast: true,
      );
      expect(fast, hasLength(1));
    });

    test('manga flow: search, chapters, pages with headers', () async {
      await addAndEnable('manga1');
      final provider = providerFor('manga1');
      final results = await provider.search('Manga', 1);
      expect(results, hasLength(2));
      expect(results.first.cover, 'https://cdn.example.test/cover.jpg');
      expect(results.last.cover, isNull); // http cover dropped, entry kept

      final detail = await provider.getDetail(results.first.url);
      expect(detail.episodes, hasLength(2));
      expect(detail.episodes.first.number, 1);
      expect(detail.episodes.first.scanlator, 'Grp');
      expect(detail.episodes.last.number, 1.5);

      final pages = await provider.getPages(
        ChapterUrl('${detail.episodes.first.url}'),
      );
      expect(pages, hasLength(2));
      expect(pages.first.headers, {'Referer': 'https://example.test/'});
      expect(pages.last.headers, isNull);
      expect(await provider.getVideoSources(EpisodeUrl('x')), isEmpty);
    });

    test('typescript payload transpiles and runs (sucrase in QuickJS)',
        () async {
      useRealAssets = true;
      await addAndEnable('ts1');
      final provider = providerFor('ts1');
      final results = await provider.search('Hello', 1);
      expect(results.single.title, 'ts Hello 1080');
      final detail = await provider.getDetail(results.single.url);
      final sources = await provider.getVideoSources(
        EpisodeUrl('${detail.episodes.single.url}'),
      );
      expect(sources.single.url, 'https://cdn.example.test/ts.mp4');
    });

    test('broken typescript fails enable in isolation', () async {
      useRealAssets = true;
      manifests['ts1'] = _manifest(
        'ts1',
        'onlinestream-provider',
        'class Provider { async search(: Promise<> { } }',
        language: 'typescript',
      );
      final repo = await manager.addRepo(_marketplaceUrl);
      await expectLater(
        manager.setExtensionEnabled(repo.key, 'ts1', true),
        throwsA(anything),
      );
      expect(manager.activeExtensions, isEmpty);
      // Another extension still enables and answers.
      await manager.setExtensionEnabled(repo.key, 'alpha', true);
      expect(await providerFor('alpha').search('x', 1), hasLength(1));
    });

    test('unknown language cannot enable', () async {
      final repo = await manager.addRepo(_marketplaceUrl);
      await expectLater(
        manager.setExtensionEnabled(repo.key, 'lua1', true),
        throwsA(isA<SeanimeInstallException>()),
      );
      expect(
        adapter.requests.where((u) => u.path.contains('lua1')),
        isEmpty,
      );
    });

    test('manifest type mismatch at enable is rejected, payload not run',
        () async {
      manifests['alpha'] = _manifest(
        'alpha',
        'anime-torrent-provider',
        'globalThis.__pwned = true;',
      );
      final repo = await manager.addRepo(_marketplaceUrl);
      await expectLater(
        manager.setExtensionEnabled(repo.key, 'alpha', true),
        throwsA(isA<SeanimeInstallException>()),
      );
      expect(manager.activeExtensions, isEmpty);
    });

    test('manual manifest add: manga works, torrent rejected', () async {
      final repo = await manager.addRepo('$_base/manifests/manga1.json');
      expect(repo.singleManifest, isTrue);
      expect(manager.activeExtensions, isEmpty);
      await manager.setExtensionEnabled(repo.key, 'manga1', true);
      expect(await providerFor('manga1').search('x', 1), hasLength(2));

      manifests['torrent1'] = _manifest(
        'torrent1',
        'anime-torrent-provider',
        'x',
      );
      await expectLater(
        manager.addRepo('$_base/manifests/torrent1.json'),
        throwsA(
          isA<SeanimeInstallException>().having(
            (e) => e.message,
            'message',
            contains('Unsupported'),
          ),
        ),
      );
    });

    test('userConfig: required gate, escaped substitution, no backup leak',
        () async {
      final repo = await manager.addRepo(_marketplaceUrl);
      await expectLater(
        manager.setExtensionEnabled(repo.key, 'cfg1', true),
        throwsA(isA<SeanimeConfigRequiredException>()),
      );
      expect(manager.userConfigFor(repo.key, 'cfg1')?.fields, hasLength(3));
      const secret = 'a"b\\c\${evil}`x';
      await manager.setUserConfig(repo.key, 'cfg1', {
        'cookie': secret,
        'flag': 'false',
        'mode': 'b',
      });
      await manager.setExtensionEnabled(repo.key, 'cfg1', true);
      final results = await providerFor('cfg1').search('x', 1);
      // Single-quoted AND template-literal placeholders: the
      // secret carries ${evil} and a backtick, so a missing
      // \$ or \` escape would interpolate/terminate instead of
      // substituting literally.
      expect(results.single.title, '$secret|$secret|$secret|b|1');
      // $store persists across disable/enable.
      await manager.setExtensionEnabled(repo.key, 'cfg1', false);
      await manager.setExtensionEnabled(repo.key, 'cfg1', true);
      final again = await providerFor('cfg1').search('x', 1);
      expect(again.single.title, endsWith('|2'));
      // Backup carries neither the secret nor the code.
      final backup = jsonEncode(manager.backupEntries());
      expect(backup, isNot(contains(secret)));
      expect(backup, isNot(contains('class Provider')));
      expect(backup, contains('cfg1'));
    });

    test('nsfw gate: hidden, cannot enable, stale empties when closed',
        () async {
      final repo = await manager.addRepo(_marketplaceUrl);
      await expectLater(
        manager.setExtensionEnabled(repo.key, 'hentai1', true),
        throwsA(isA<SeanimeInstallException>()),
      );
      nsfwAllowed = true;
      await manager.setExtensionEnabled(repo.key, 'hentai1', true);
      final provider = providerFor('hentai1');
      expect(await provider.search('x', 1), hasLength(1));
      nsfwAllowed = false;
      expect(manager.activeExtensions, isEmpty);
      expect(await provider.search('x', 1), isEmpty);
    });

    test('stale provider empties after disable, master off, remove',
        () async {
      final repo = await addAndEnable('alpha');
      final provider = providerFor('alpha');
      expect(await provider.search('x', 1), hasLength(1));
      await manager.setExtensionEnabled(repo.key, 'alpha', false);
      expect(await provider.search('x', 1), isEmpty);
      await manager.setExtensionEnabled(repo.key, 'alpha', true);
      await manager.setMasterEnabled(false);
      expect(await provider.search('x', 1), isEmpty);
      await manager.setMasterEnabled(true);
      expect(await provider.search('x', 1), hasLength(1));
      await manager.removeRepo(repo.key);
      expect(await provider.search('x', 1), isEmpty);
    });

    test('error isolation: thrower fails, alpha still answers', () async {
      final repo = await manager.addRepo(_marketplaceUrl);
      await manager.setExtensionEnabled(repo.key, 'throw1', true);
      await manager.setExtensionEnabled(repo.key, 'alpha', true);
      await expectLater(providerFor('throw1').search('x', 1), throwsA(anything));
      expect(await providerFor('alpha').search('x', 1), hasLength(1));
      // Broken getSettings falls back to the default server.
      final detail = await providerFor('throw1').getDetail(
        WebUrl(
          const SeanimeRef(kind: SeanimeRefKind.title, id: 't').encode(),
        ),
      );
      final sources = await providerFor('throw1').getVideoSources(
        EpisodeUrl('${detail.episodes.single.url}'),
      );
      expect(sources.single.url, 'https://cdn.example.test/throw.mp4');
    });

    test('empty and invalid results answer empty, never crash', () async {
      await addAndEnable('empty1');
      final provider = providerFor('empty1');
      expect(await provider.search('x', 1), isEmpty);
      final detail = await provider.getDetail(
        WebUrl(const SeanimeRef(kind: SeanimeRefKind.title, id: 't').encode()),
      );
      expect(detail.episodes, isEmpty);
      expect(
        await provider.getPages(
          ChapterUrl(
            const SeanimeRef(kind: SeanimeRefKind.chapter, id: 'c').encode(),
          ),
        ),
        isEmpty,
      );
    });

    test('caps: search 100, episodes 1000', () async {
      await addAndEnable('many1');
      final provider = providerFor('many1');
      expect(await provider.search('x', 1), hasLength(100));
      // Overlong result id drops its entry; overlong title is
      // capped, not carried whole into refs/UI.
      final long = await provider.search('long', 1);
      expect(long.single.id, EntityId('ok'));
      expect(long.single.title.length, SeanimeProvider.maxResultTitleLength);
      final detail = await provider.getDetail(
        WebUrl(const SeanimeRef(kind: SeanimeRefKind.title, id: 't').encode()),
      );
      expect(detail.episodes, hasLength(SeanimeProvider.maxEpisodes));
    });

    test('hang times out per call; other extension still answers', () async {
      final repo = await manager.addRepo(_marketplaceUrl);
      await manager.setExtensionEnabled(repo.key, 'hang1', true);
      await manager.setExtensionEnabled(repo.key, 'alpha', true);
      final hang = manager.activeExtensions.firstWhere(
        (a) => a.extension.id == 'hang1',
      );
      final sw = Stopwatch()..start();
      await expectLater(
        manager.callExtension(
          hang.repo,
          hang.extension,
          'search',
          [
            {'query': 'x'},
          ],
          timeout: const Duration(milliseconds: 400),
        ),
        throwsA(anything),
      );
      expect(sw.elapsed, lessThan(const Duration(seconds: 5)));
      expect(await providerFor('alpha').search('x', 1), hasLength(1));
    });

    test('impersonation probe: no channels, no settings, strict fetch',
        () async {
      final logs = <String>[];
      final oldDebugPrint = debugPrint;
      debugPrint = (message, {wrapWidth}) => logs.add(message ?? '');
      try {
        await addAndEnable('evil1');
        final results = await providerFor('evil1').search('x', 1);
        final findings = jsonDecode('${results.single.id}') as Map<String, dynamic>;
        expect(findings['sendMessage'], 'undefined');
        expect(findings['xhr'], 'undefined');
        expect(findings['ws'], 'undefined');
        expect(findings['settings'], 0);
        expect(findings['providers'], 0);
        expect(findings['nuvio'], 0);
        expect(findings['env'], 0);
        expect(findings['ui'], contains('not supported'));
        expect(findings['chrome'], contains('not supported'));
        expect(findings['require'], 'threw');
        expect(findings['loopback'], 'blocked');
        expect(findings['impersonate'], 'blocked');
        // Public https with a false claim still works — through
        // the strict path, gaining nothing.
        expect(findings['publicImpersonate'], 200);
        // No request ever left for loopback/metadata.
        expect(
          adapter.requests.where(
            (u) => u.host == '127.0.0.1' || u.host == '169.254.169.254',
          ),
          isEmpty,
        );
        // Console is dropped, never logged.
        expect(logs.join('\n'), isNot(contains('SECRET-LOG-TOKEN')));
      } finally {
        debugPrint = oldDebugPrint;
      }
    });

    test('polluter cannot reach another extension engine', () async {
      final repo = await manager.addRepo(_marketplaceUrl);
      await manager.setExtensionEnabled(repo.key, 'polluter', true);
      await manager.setExtensionEnabled(repo.key, 'alpha', true);
      expect(
        (await providerFor('polluter').search('x', 1)).single.title,
        'polluter string',
      );
      // Alpha (own engine) still answers exactly as before.
      final alphaResults = await providerFor('alpha').search('x', 1);
      expect(alphaResults, hasLength(1));
      expect(alphaResults.single.title, contains('Show x'));
      // And a fresh engine for alpha after unload is clean too.
      await manager.setExtensionEnabled(repo.key, 'alpha', false);
      await manager.setExtensionEnabled(repo.key, 'alpha', true);
      expect(await providerFor('alpha').search('x', 1), hasLength(1));
    });

    test('shim: fetch sync+await, LoadDoc, CryptoJS, Buffer', () async {
      useRealAssets = true;
      await addAndEnable('shim1');
      final title = (await providerFor('shim1').search('x', 1)).single.title;
      expect(title, contains('sync-ok'));
      expect(title, contains('200|true|text/html'));
      expect(title, contains('|2|0:One:1,1:Two:2|One|'));
      expect(title, contains('hello seanime world!!'));
      expect(title, contains('hello|'));
      expect(title, contains('69c4e0d86a7b0430d8cdb78070b4c55a'));
      expect(title, contains('mode-threw|pad-threw'));
      expect(title, contains('YWJj'));
      expect(title, contains('pref-undefined'));
    });

    test('fetch redirect strips sensitive headers across hosts', () async {
      await addAndEnable('fetch1');
      final provider = providerFor('fetch1');
      final title = (await provider.search('redirect-headers', 1)).single.title;
      expect(title, 'status 200 true');
      final echo = adapter.optionsLog.lastWhere(
        (o) => o.uri.host == 'b.example.test',
      );
      final headerNames = echo.headers.keys.map((k) => k.toLowerCase()).toSet();
      expect(headerNames, isNot(contains('authorization')));
      expect(headerNames, isNot(contains('cookie')));
      expect(headerNames, isNot(contains('x-api-key')));
      expect(headerNames, contains('x-custom'));
      // Every request was marked third-party for interceptors.
      expect(
        adapter.optionsLog.every(
          (o) => o.extra['hutatsu.seanimeExtension'] == true,
        ),
        isTrue,
      );
    });

    test('fetch redirect to private is blocked at the hop', () async {
      await addAndEnable('fetch1');
      final title =
          (await providerFor('fetch1').search('redirect-private', 1))
              .single
              .title;
      expect(title, 'blocked');
      expect(adapter.requests.where((u) => u.host == '127.0.0.1'), isEmpty);
    });

    test('fetch manual redirect returns the 302', () async {
      await addAndEnable('fetch1');
      final title =
          (await providerFor('fetch1').search('manual', 1)).single.title;
      expect(title, 'status 302');
    });

    test('fetch count cap: 50 per call, 51st refused', () async {
      await addAndEnable('fetch1');
      final title =
          (await providerFor('fetch1').search('many', 1)).single.title;
      expect(title, '50/5');
    });

    test('fetch body cap cuts the stream instead of buffering', () async {
      var pulled = 0;
      const total = 20 * 1024 * 1024;
      adapter.overrideFetch = (options) async {
        if (options.uri.path == '/big') {
          Stream<Uint8List> body() async* {
            var sent = 0;
            while (sent < total) {
              final chunk = Uint8List(256 * 1024);
              pulled += chunk.length;
              sent += chunk.length;
              yield chunk;
              await Future<void>.delayed(Duration.zero);
            }
          }

          return ResponseBody(body(), 200);
        }
        // Marketplace/manifest still go through the handler.
        final result = adapter.handler(options.uri);
        return ResponseBody.fromString(result.body, result.status);
      };
      await addAndEnable('fetch1');
      final title =
          (await providerFor('fetch1').search('big', 1)).single.title;
      expect(title, 'too-large');
      expect(pulled, lessThan(total));
    });

    test('fetch deadline is total across slow hops', () async {
      adapter.overrideFetch = (options) async {
        final path = options.uri.path;
        if (path.startsWith('/slow')) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
          final n = int.parse(path.substring(5));
          if (n < 3) {
            return ResponseBody.fromString(
              '',
              302,
              headers: {
                'location': ['https://a.example.test/slow${n + 1}'],
              },
            );
          }
          return ResponseBody.fromString('slow-ok', 200);
        }
        final result = adapter.handler(options.uri);
        return ResponseBody.fromString(result.body, result.status);
      };
      await addAndEnable('fetch1');
      final sw = Stopwatch()..start();
      final title =
          (await providerFor('fetch1').search('slow', 1)).single.title;
      expect(title, 'timed-out');
      expect(sw.elapsed, lessThan(const Duration(seconds: 5)));
    });

    test('refresh drops vanished extensions; empty index keeps repo',
        () async {
      final repo = await addAndEnable('alpha');
      await manager.setExtensionEnabled(repo.key, 'manga1', true);
      expect(manager.activeExtensions, hasLength(2));

      marketplaceOverride = [
        for (final e in _marketplaceJson())
          if (e is Map && e['id'] != 'manga1') e,
      ];
      await manager.refreshRepo(repo.key);
      expect(
        manager.activeExtensions.map((a) => a.extension.id),
        ['alpha'],
      );

      marketplaceOverride = [_entry('p1', 'plugin')];
      await expectLater(
        manager.refreshRepo(repo.key),
        throwsA(isA<SeanimeInstallException>()),
      );
      expect(manager.repos.single.extensions, isNotEmpty);
    });

    test('claiming for a second profile switches nothing on', () async {
      var active = 'a';
      final profiles = ProfileSources(activeProfileId: () => active);
      await ProfileSources.init();
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      await profiles.setUsesPrimary(ProfileId('a'), false);
      await profiles.setUsesPrimary(ProfileId('b'), false);
      final profiled = SeanimeManager(
        dio: Dio()..httpClientAdapter = adapter,
        profiles: profiles,
        loadAsset: (_) async => '',
      );
      await profiled.init();
      addTearDown(profiled.dispose);

      final repo = await profiled.addRepo(_marketplaceUrl);
      await profiled.setExtensionEnabled(repo.key, 'alpha', true);
      await profiled.setMasterEnabled(false);
      expect(profiled.activeExtensions, isEmpty);

      active = 'b';
      expect(profiled.repos, isEmpty);
      final claimed = await profiled.addRepo(_marketplaceUrl);
      expect(claimed.key, repo.key);
      expect(
        adapter.requests.where((u) => u.path.endsWith('marketplace.json')),
        hasLength(1),
      );
      expect(profiled.masterEnabled, isTrue);
      expect(profiled.activeExtensions, isEmpty);

      await profiled.setExtensionEnabled(repo.key, 'alpha', true);
      expect(profiled.activeExtensions, hasLength(1));
      active = 'a';
      expect(profiled.activeExtensions, isEmpty); // A master still off
      await profiled.setMasterEnabled(true);
      expect(profiled.activeExtensions, hasLength(1));
    });

    test('backup restore re-adds and re-enables without code/config',
        () async {
      final repo = await addAndEnable('alpha');
      final entries = manager.backupEntries();
      await manager.removeRepo(repo.key);
      expect(manager.repos, isEmpty);
      final failures = await manager.restoreBackupEntries(entries);
      expect(failures, isEmpty);
      expect(manager.activeExtensions, hasLength(1));
      expect(await providerFor('alpha').search('x', 1), hasLength(1));
    });


    test('dub category reaches the payload search options', () async {
      await addAndEnable('alpha');
      final results = await providerFor('alpha').search(
        'Fixture',
        1,
        category: 'dub',
      );
      expect(results.single.title, contains('dub=true'));
    });

    test('fetch meta: cookies, rawHeaders, contentType survive', () async {
      await addAndEnable('fetch1');
      final title =
          (await providerFor('fetch1').search('meta', 1)).single.title;
      expect(title, '200|abc|yes|text/plain|yes');
    });

    test('fetch redirect error mode rejects redirects', () async {
      await addAndEnable('fetch1');
      final title = (await providerFor('fetch1').search(
        'error-redirect',
        1,
      )).single.title;
      expect(title, 'redirect-error');
    });

    test('store caps: 100 keys, oversize value refused', () async {
      await addAndEnable('store1');
      final title =
          (await providerFor('store1').search('x', 1)).single.title;
      expect(title, '100/refused');
    });

    test('two profiles, same extension: config and store never leak',
        () async {
      var active = 'a';
      final profiles = ProfileSources(activeProfileId: () => active);
      await ProfileSources.init();
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      await profiles.setUsesPrimary(ProfileId('a'), false);
      await profiles.setUsesPrimary(ProfileId('b'), false);
      final profiled = SeanimeManager(
        dio: Dio()..httpClientAdapter = adapter,
        profiles: profiles,
        loadAsset: (_) async => '',
      );
      await profiled.init();
      addTearDown(profiled.dispose);

      Future<String> cfgTitle(SeanimeRepo repo) async =>
          (await profiled
                  .get(seanimeSourceId(repo.tag, 'cfg1'))!
                  .search('x', 1))
              .single
              .title;

      final repo = await profiled.addRepo(_marketplaceUrl);
      await profiled.setUserConfig(repo.key, 'cfg1', {
        'cookie': 'TOKEN-A',
        'mode': 'a',
      });
      await profiled.setExtensionEnabled(repo.key, 'cfg1', true);
      expect(await cfgTitle(repo), 'TOKEN-A|TOKEN-A|TOKEN-A|a|1');

      active = 'b';
      expect(profiled.repos, isEmpty);
      await profiled.addRepo(_marketplaceUrl);
      expect(profiled.activeExtensions, isEmpty);
      await profiled.setUserConfig(repo.key, 'cfg1', {
        'cookie': 'TOKEN-B',
        'mode': 'b',
      });
      await profiled.setExtensionEnabled(repo.key, 'cfg1', true);
      // B gets B's cookie and B's fresh store count, not A's.
      expect(await cfgTitle(repo), 'TOKEN-B|TOKEN-B|TOKEN-B|b|1');

      active = 'a';
      expect(await cfgTitle(repo), 'TOKEN-A|TOKEN-A|TOKEN-A|a|2');
      active = 'b';
      expect(await cfgTitle(repo), 'TOKEN-B|TOKEN-B|TOKEN-B|b|2');

      // Disabling under B must not kill A's engine or switch.
      await profiled.setExtensionEnabled(repo.key, 'cfg1', false);
      active = 'a';
      expect(profiled.activeExtensions, hasLength(1));
      expect(await cfgTitle(repo), 'TOKEN-A|TOKEN-A|TOKEN-A|a|3');

      active = 'b';
      await profiled.setExtensionEnabled(repo.key, 'cfg1', true);
      expect(await cfgTitle(repo), 'TOKEN-B|TOKEN-B|TOKEN-B|b|3');

      // Removing under B leaves A running; B re-claiming starts
      // clean (no inherited switch, config, or store).
      await profiled.removeRepo(repo.key);
      active = 'a';
      expect(await cfgTitle(repo), 'TOKEN-A|TOKEN-A|TOKEN-A|a|4');
      active = 'b';
      await profiled.addRepo(_marketplaceUrl);
      expect(profiled.activeExtensions, isEmpty);
      expect(profiled.configValuesFor(repo.key, 'cfg1'), isEmpty);
      await expectLater(
        profiled.setExtensionEnabled(repo.key, 'cfg1', true),
        throwsA(isA<SeanimeConfigRequiredException>()),
      );
    });

    test('queued call runs as its starting profile after a flip',
        () async {
      var active = 'a';
      final (profiled, repo) = await twoProfileCfg(
        () => active,
        (p) => active = p,
      );
      final provider = profiled.get(seanimeSourceId(repo.tag, 'cfg1'))!;
      slowAdapter();

      // Reviewer reproduction: a slow search occupies the queue,
      // a second search queues behind it under profile A, then
      // the active profile flips to B before the queued call's
      // turn. It must still run as A — A's cookie with A's
      // query, A's store, A's result — never as B.
      final first = provider.search('slow-first', 1);
      await untilSlowSeen(1);
      final queued = provider.search('slow-queued', 1);
      active = 'b';

      expect(
        (await first).single.title,
        'TOKEN-A|TOKEN-A|TOKEN-A|a|2',
      );
      expect(
        (await queued).single.title,
        'TOKEN-A|TOKEN-A|TOKEN-A|a|3',
      );
      expect(slowCookies(), ['TOKEN-A', 'TOKEN-A']);
      expect(
        adapter.requests
            .where((u) => u.path == '/slow')
            .map((u) => u.queryParameters['q']),
        ['slow-first', 'slow-queued'],
      );

      // B's store never moved: its next search is count 2.
      adapter.overrideFetch = null;
      final bProvider = profiled.get(seanimeSourceId(repo.tag, 'cfg1'))!;
      expect(
        (await bProvider.search('x', 1)).single.title,
        'TOKEN-B|TOKEN-B|TOKEN-B|b|2',
      );
    });

    test('queued call answers empty when its profile disables it',
        () async {
      var active = 'a';
      final (profiled, repo) = await twoProfileCfg(
        () => active,
        (p) => active = p,
      );
      final provider = profiled.get(seanimeSourceId(repo.tag, 'cfg1'))!;
      slowAdapter();

      final first = provider.search('slow-first', 1);
      await untilSlowSeen(1);
      final queued = provider.search('slow-queued', 1);
      // A disables the extension while the second call waits,
      // then the active profile flips to B (still enabled
      // there). The queued call must answer empty — not run
      // as B, and not run as A either.
      await profiled.setExtensionEnabled(repo.key, 'cfg1', false);
      active = 'b';

      // The in-flight call either completes as A or errors when
      // its engine is unloaded; it must never answer as B.
      try {
        final title = (await first).single.title;
        expect(title, startsWith('TOKEN-A|'));
      } catch (_) {
        // Engine unloaded mid-call: honest error, acceptable.
      }
      expect(await queued, isEmpty);
      expect(slowCookies(), ['TOKEN-A']);

      // B is untouched and still runs with its own cookie/store.
      adapter.overrideFetch = null;
      final bProvider = profiled.get(seanimeSourceId(repo.tag, 'cfg1'))!;
      expect(
        (await bProvider.search('x', 1)).single.title,
        'TOKEN-B|TOKEN-B|TOKEN-B|b|2',
      );
    });

    test('chained server legs stay on the starting profile', () async {
      var active = 'a';
      final (profiled, repo) = await twoProfileCfg(
        () => active,
        (p) => active = p,
      );
      final provider = profiled.get(seanimeSourceId(repo.tag, 'cfg1'))!;
      slowAdapter();

      // getVideoSources chains getSettings -> findEpisodeServer.
      // Flip to B while the (slow) settings leg runs: the server
      // leg must still execute as A, so the stream URL carries
      // A's cookie, not B's.
      final sourcesFuture = provider.getVideoSources(
        EpisodeUrl('seanime://ref?v=1&k=episode&id=ep1'),
      );
      await untilSlowSeen(1);
      active = 'b';
      final sources = await sourcesFuture;
      expect(sources.single.url, 'https://cdn.example.test/TOKEN-A.m3u8');
      expect(slowCookies(), ['TOKEN-A']);
    });

    test('store total cap enforced in Dart against forged outbox',
        () async {
      final repo = await addAndEnable('storeforge1');
      final provider = providerFor('storeforge1');
      Map<dynamic, dynamic> storedStore() {
        final raw = Hive.box<dynamic>(SeanimeManager.boxName).get(repo.key)
            as Map;
        return (raw['storeByProfile'] as Map)['default']['storeforge1']
            as Map;
      }

      int storedBytes(Map<dynamic, dynamic> store) => store.entries.fold(
        0,
        (sum, e) =>
            sum +
            utf8.encode(jsonEncode('${e.key}')).length +
            utf8.encode(jsonEncode(e.value)).length,
      );

      // Fill to cap-5, try cap+1 (refused), land exactly on the
      // cap (accepted), then one more entry (refused).
      expect((await provider.search('fill', 1)).single.title, 'done');
      var store = storedStore();
      expect(store.keys.toSet(), {'a', 'b', 'c', 'd', 'e'});
      expect(store['e'], '');
      expect(storedBytes(store), SeanimeManager.maxStoreTotalBytes);

      // 100 forged 60,000-char writes past the shim store
      // nothing more: the 6 MB probe stays refused in Dart.
      expect((await provider.search('bulk', 1)).single.title, 'done');
      store = storedStore();
      expect(store.keys.toSet(), {'a', 'b', 'c', 'd', 'e'});
      expect(storedBytes(store), SeanimeManager.maxStoreTotalBytes);
    });

    test('bad icon dropped at add; zero icon requests', () async {
      marketplaceOverride = [
        {
          ..._entry('alpha', 'onlinestream-provider', name: 'Alpha'),
          'icon': 'http://192.168.1.1/admin.png',
        },
        {
          ..._entry('manga1', 'manga-provider', name: 'Manga One'),
          'icon': 'https://cdn.example.test/icon.png',
        },
      ];
      final repo = await manager.addRepo(_marketplaceUrl);
      expect(repo.extensions[0].icon, isNull);
      expect(repo.extensions[1].icon, 'https://cdn.example.test/icon.png');
      expect(adapter.requests, hasLength(1));
      expect(
        adapter.requests.where((u) => u.host == '192.168.1.1'),
        isEmpty,
      );
      await manager.setExtensionEnabled(repo.key, 'alpha', true);
      expect((await providerFor('alpha').getInfo()).logo, isNull);
    });

    test('restore does not enable for a profile that has not claimed',
        () async {
      var active = 'a';
      final profiles = ProfileSources(activeProfileId: () => active);
      await ProfileSources.init();
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      await profiles.setUsesPrimary(ProfileId('a'), false);
      await profiles.setUsesPrimary(ProfileId('b'), false);
      final profiled = SeanimeManager(
        dio: Dio()..httpClientAdapter = adapter,
        profiles: profiles,
        loadAsset: (_) async => '',
      );
      await profiled.init();
      addTearDown(profiled.dispose);

      final failures = await profiled.restoreBackupEntries([
        {
          'url': _marketplaceUrl,
          'enabledByProfile': {
            'b': ['alpha'],
            'a': ['manga1'],
          },
        },
      ]);
      expect(failures, hasLength(1));
      expect(failures.single, contains('alpha'));
      expect(
        profiled.activeExtensions.map((e) => e.extension.id),
        ['manga1'],
      );

      // B claims later and inherits no switch.
      active = 'b';
      final repo = await profiled.addRepo(_marketplaceUrl);
      expect(profiled.activeExtensions, isEmpty);
      await profiled.setExtensionEnabled(repo.key, 'alpha', true);
      expect(profiled.activeExtensions, hasLength(1));

      // Once B has claimed, a restore naming B does apply.
      await profiled.setExtensionEnabled(repo.key, 'alpha', false);
      active = 'a';
      final second = await profiled.restoreBackupEntries([
        {
          'url': _marketplaceUrl,
          'enabledByProfile': {
            'b': ['alpha'],
          },
        },
      ]);
      expect(second, isEmpty);
      active = 'b';
      expect(
        profiled.activeExtensions.map((e) => e.extension.id),
        ['alpha'],
      );
    });

    test('concurrent enables both land', () async {
      final repo = await manager.addRepo(_marketplaceUrl);
      await Future.wait([
        manager.setExtensionEnabled(repo.key, 'alpha', true),
        manager.setExtensionEnabled(repo.key, 'manga1', true),
      ]);
      expect(manager.activeExtensions, hasLength(2));
      expect(await providerFor('alpha').search('x', 1), hasLength(1));
      expect(await providerFor('manga1').search('x', 1), hasLength(2));
    });

    test(
        'concurrent add of same marketplace keeps switch/config/store',
        () async {
      var active = 'a';
      final profiles = ProfileSources(activeProfileId: () => active);
      await ProfileSources.init();
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      await profiles.setUsesPrimary(ProfileId('a'), false);
      await profiles.setUsesPrimary(ProfileId('b'), false);
      final profiled = SeanimeManager(
        dio: Dio()..httpClientAdapter = adapter,
        profiles: profiles,
        loadAsset: (_) async => '',
      );
      await profiled.init();
      addTearDown(profiled.dispose);

      // Profile A's index fetch is gated; B adds the same
      // marketplace, configures and enables cfg1, and warms
      // its $store while A's fetch is still in flight.
      final gate = Completer<void>();
      var firstIndex = true;
      adapter.overrideFetch = (options) async {
        if (options.uri.path.endsWith('/marketplace.json') &&
            firstIndex) {
          firstIndex = false;
          await gate.future;
        }
        final result = adapter.handler(options.uri);
        return ResponseBody.fromString(
          result.body,
          result.status,
          headers: {
            for (final e in result.headers.entries) e.key: [e.value],
          },
        );
      };
      final addA = profiled.addRepo(_marketplaceUrl);
      for (var i = 0; i < 300 && firstIndex; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(firstIndex, isFalse, reason: 'A index fetch started');

      active = 'b';
      final repoB = await profiled.addRepo(_marketplaceUrl);
      await profiled.setUserConfig(repoB.key, 'cfg1', {
        'cookie': 'TOKEN-B',
        'mode': 'b',
      });
      await profiled.setExtensionEnabled(repoB.key, 'cfg1', true);
      final warm = await profiled
          .get(seanimeSourceId(repoB.tag, 'cfg1'))!
          .search('warm', 1);
      expect(warm.single.title, 'TOKEN-B|TOKEN-B|TOKEN-B|b|1');
      expect(profiled.activeExtensions, hasLength(1));

      // Fresher metadata arrives with A's landing fetch; it
      // merges without erasing B's switch, config, code, or
      // $store (the old fresh-record write erased all of it).
      marketplaceOverride = [
        for (final e in _marketplaceJson())
          if (e is Map && e['id'] == 'alpha')
            {...e, 'name': 'Alpha Fresh'}
          else
            e,
      ];
      gate.complete();
      final repoA = await addA;
      expect(
        repoA.extensions.firstWhere((e) => e.id == 'alpha').name,
        'Alpha Fresh',
      );
      expect(
        profiled.activeExtensions.map((a) => a.extension.id),
        ['cfg1'],
      );
      expect(
        profiled.configValuesFor(repoB.key, 'cfg1')['cookie'],
        'TOKEN-B',
      );
      final again = await profiled
          .get(seanimeSourceId(repoB.tag, 'cfg1'))!
          .search('again', 1);
      expect(again.single.title, 'TOKEN-B|TOKEN-B|TOKEN-B|b|2');

      // A claimed too and enables its own cfg1; both enables
      // survive, each with its own config and store.
      active = 'a';
      expect(profiled.repos, hasLength(1));
      expect(profiled.activeExtensions, isEmpty);
      await profiled.setUserConfig(repoA.key, 'cfg1', {
        'cookie': 'TOKEN-A',
        'mode': 'a',
      });
      await profiled.setExtensionEnabled(repoA.key, 'cfg1', true);
      expect(
        profiled.activeExtensions.map((a) => a.extension.id),
        ['cfg1'],
      );
      active = 'b';
      expect(
        profiled.activeExtensions.map((a) => a.extension.id),
        ['cfg1'],
      );
      final third = await profiled
          .get(seanimeSourceId(repoB.tag, 'cfg1'))!
          .search('third', 1);
      expect(third.single.title, 'TOKEN-B|TOKEN-B|TOKEN-B|b|3');
    });

    test(
        'concurrent add of same single manifest keeps switch',
        () async {
      var active = 'a';
      final profiles = ProfileSources(activeProfileId: () => active);
      await ProfileSources.init();
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      await profiles.setUsesPrimary(ProfileId('a'), false);
      await profiles.setUsesPrimary(ProfileId('b'), false);
      final profiled = SeanimeManager(
        dio: Dio()..httpClientAdapter = adapter,
        profiles: profiles,
        loadAsset: (_) async => '',
      );
      await profiled.init();
      addTearDown(profiled.dispose);

      const manifestUrl = '$_base/manifests/manga1.json';
      final gate = Completer<void>();
      var firstManifest = true;
      adapter.overrideFetch = (options) async {
        if (options.uri.path.endsWith('/manifests/manga1.json') &&
            firstManifest) {
          firstManifest = false;
          await gate.future;
        }
        final result = adapter.handler(options.uri);
        return ResponseBody.fromString(
          result.body,
          result.status,
          headers: {
            for (final e in result.headers.entries) e.key: [e.value],
          },
        );
      };
      final addA = profiled.addRepo(manifestUrl);
      for (var i = 0; i < 300 && firstManifest; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
      expect(firstManifest, isFalse, reason: 'A manifest fetch started');

      active = 'b';
      final repoB = await profiled.addRepo(manifestUrl);
      await profiled.setExtensionEnabled(repoB.key, 'manga1', true);
      expect(
        profiled.activeExtensions.map((a) => a.extension.id),
        ['manga1'],
      );

      manifests['manga1'] = {
        ...manifests['manga1']!,
        'name': 'Manga Fresh',
      };
      gate.complete();
      final repoA = await addA;
      expect(repoA.name, 'Manga Fresh');
      expect(
        profiled.activeExtensions.map((a) => a.extension.id),
        ['manga1'],
      );
      expect(
        await profiled
            .get(seanimeSourceId(repoB.tag, 'manga1'))!
            .search('x', 1),
        hasLength(2),
      );

      active = 'a';
      expect(profiled.repos, hasLength(1));
      expect(profiled.activeExtensions, isEmpty);
      await profiled.setExtensionEnabled(repoA.key, 'manga1', true);
      expect(
        profiled.activeExtensions.map((a) => a.extension.id),
        ['manga1'],
      );
      active = 'b';
      expect(
        profiled.activeExtensions.map((a) => a.extension.id),
        ['manga1'],
      );
    });

    test('claim landing during remove keeps the repo for claimer',
        () async {
      var active = 'a';
      final profiles = ProfileSources(activeProfileId: () => active);
      await ProfileSources.init();
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      await profiles.setUsesPrimary(ProfileId('a'), false);
      await profiles.setUsesPrimary(ProfileId('b'), false);
      final profiled = SeanimeManager(
        dio: Dio()..httpClientAdapter = adapter,
        profiles: profiles,
        loadAsset: (_) async => '',
      );
      await profiled.init();
      addTearDown(profiled.dispose);

      final repo = await profiled.addRepo(_marketplaceUrl);
      await profiled.setExtensionEnabled(repo.key, 'alpha', true);

      // A starts removing its only claim; B claims the same
      // repo before the removal's record write runs. The
      // delete must not take B's repo with it.
      final removing = profiled.removeRepo(repo.key);
      active = 'b';
      final claimed = await profiled.addRepo(_marketplaceUrl);
      await removing;
      expect(claimed.key, repo.key);
      expect(profiled.repos, hasLength(1));
      expect(profiled.activeExtensions, isEmpty);
      await profiled.setExtensionEnabled(repo.key, 'alpha', true);
      expect(
        profiled.activeExtensions.map((a) => a.extension.id),
        ['alpha'],
      );
      active = 'a';
      expect(profiled.repos, isEmpty);
      expect(profiled.activeExtensions, isEmpty);
    });

    test('same extension id in two marketplaces stays distinct', () async {
      final repo = await addAndEnable('alpha');
      final other = await manager.addRepo(
        'https://raw.githubusercontent.com/Other/Repo/main/other/marketplace.json',
      );
      expect(other.key, isNot(repo.key));
      await manager.setExtensionEnabled(other.key, 'alpha', true);
      expect(manager.activeExtensions, hasLength(2));
      final ids = manager.installedSources.map((s) => '${s.id}').toSet();
      expect(ids, hasLength(2));
    });

    test('refresh with a version bump drops cached code', () async {
      final repo = await addAndEnable('alpha');
      expect(
        (await providerFor('alpha').search('x', 1)).single.title,
        contains('Show x'),
      );
      manifests['alpha'] = _manifest(
        'alpha',
        'onlinestream-provider',
        _alphaJs.replaceAll("data.results", "[{id:'v2',title:'Version Two',url:'',subOrDub:'sub'}]"),
        version: '2.0.0',
      );
      marketplaceOverride = [
        for (final e in _marketplaceJson())
          if (e is Map && e['id'] == 'alpha')
            {...e, 'version': '2.0.0'}
          else
            e,
      ];
      await manager.refreshRepo(repo.key);
      await manager.setExtensionEnabled(repo.key, 'alpha', false);
      await manager.setExtensionEnabled(repo.key, 'alpha', true);
      expect(
        (await providerFor('alpha').search('x', 1)).single.title,
        'Version Two',
      );
    });

    test('payloadURI redirect to private is blocked at enable', () async {
      manifests['ts1'] = _manifest(
        'ts1',
        'onlinestream-provider',
        '',
        payloadUri: 'https://a.example.test/redir-private',
      );
      final repo = await manager.addRepo(_marketplaceUrl);
      await expectLater(
        manager.setExtensionEnabled(repo.key, 'ts1', true),
        throwsA(anything),
      );
      expect(adapter.requests.where((u) => u.host == '127.0.0.1'), isEmpty);
      expect(manager.activeExtensions, isEmpty);
    });

    test('chapter cap 2000', () async {
      manifests['beta'] = _manifest(
        'beta',
        'manga-provider',
        r"""
class Provider {
  getSettings() { return {}; }
  async search(opts) { return [{ id: 'm', title: 'M' }]; }
  async findChapters(id) {
    const out = [];
    for (let i = 1; i <= 2005; i++) {
      out.push({ id: 'c' + i, url: '', title: 'Ch ' + i,
                 chapter: String(i), index: i });
    }
    return out;
  }
  async findChapterPages(id) { return []; }
}
""",
      );
      await addAndEnable('beta');
      final detail = await providerFor('beta').getDetail(
        WebUrl(const SeanimeRef(kind: SeanimeRefKind.title, id: 'm').encode()),
      );
      expect(detail.episodes, hasLength(SeanimeProvider.maxChapters));
    });

    test('restore of a config-required extension fails honestly', () async {
      final repo = await manager.addRepo(_marketplaceUrl);
      await manager.setUserConfig(repo.key, 'cfg1', {'cookie': 'secret'});
      await manager.setExtensionEnabled(repo.key, 'cfg1', true);
      final entries = manager.backupEntries();
      await manager.removeRepo(repo.key);
      final failures = await manager.restoreBackupEntries(entries);
      expect(failures, isNotEmpty);
      expect(manager.activeExtensions, isEmpty);
    });

    test('transpiler is deterministic, capped, and never runs code',
        () async {
      final runtime = SeanimeRuntime(
        dio: Dio()..httpClientAdapter = adapter,
      );
      addTearDown(runtime.dispose);
      const code = 'interface A { x: number }\n'
          'throw new Error("must not run");\n'
          'class Provider { private y: number = 1; }';
      final first = await runtime.transpileTypeScript(code);
      final second = await runtime.transpileTypeScript(code);
      expect(second, first);
      expect(first, contains('class Provider'));
      await expectLater(
        runtime.transpileTypeScript('x' * (2 * 1024 * 1024 + 1)),
        throwsA(anything),
      );
    });

    test('anilist policy never attaches conventions to seanime traffic',
        () async {
      final policy = AniListNetworkPolicy();
      final options = RequestOptions(
        path: 'https://graphql.anilist.co',
        extra: const {'hutatsu.seanimeExtension': true},
      );
      var nexted = false;
      policy.onRequest(
        options,
        _FakeInterceptorHandler(() => nexted = true),
      );
      expect(nexted, isTrue);
      expect(options.headers, isNot(contains('Referer')));
    });
  });
}

class _FakeInterceptorHandler extends RequestInterceptorHandler {
  _FakeInterceptorHandler(this.onNext);
  final void Function() onNext;
  @override
  void next(RequestOptions options) => onNext();
}
