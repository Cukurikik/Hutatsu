// Ronde 58: Hayase torrent extensions. Every fixture here is
// invented for this test — no real Hayase extension, torrent,
// or magnet is downloaded or executed. The transport is a fake
// Dio adapter; the JS runtime is the real QuickJS engine
// (in-process under flutter test), one engine per extension
// per profile. NZB/subtitle/WebSeed entries are filtered out.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hayase/hayase_manager.dart';
import 'package:hutatsu/core/hayase/hayase_manifest.dart';
import 'package:hutatsu/core/hayase/hayase_ref.dart';
import 'package:hutatsu/core/hayase/hayase_runtime.dart';
import 'package:hutatsu/core/hayase/hayase_repo_url.dart';
import 'package:hutatsu/core/hayase/hayase_shim.dart';
import 'package:hutatsu/core/hayase/hayase_stream_mapping.dart';
import 'package:hutatsu/core/models/video_source.dart';
import 'package:hutatsu/core/profiles/profile_sources.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

const _indexUrl = 'https://exten.example.test/index.json';
const _hash1 = '0123456789abcdef0123456789abcdef01234567';
const _hash1Base32 = 'AERUKZ4JVPG66AJDIVTYTK6N54ASGRLH';
const _hash2 = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const _hash3 = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';

Map<String, dynamic> _entry(
  String id,
  String type, {
  String name = '',
  String version = '1.0.0',
  Map<String, dynamic>? options,
}) => {
  'manifestVersion': 2,
  'id': id,
  'name': name.isEmpty ? id : name,
  'version': version,
  'type': type,
  'accuracy': 'high',
  'icon': 'https://exten.example.test/icons/$id.png',
  'media': 'sub',
  'languages': ['en'],
  'code': 'https://exten.example.test/code/$id.js',
  'options': ?options,
};

List<dynamic> _indexJson() => [
  _entry(
    'alpha',
    'torrent',
    name: 'Alpha',
    options: {
      'useTorrent': {'type': 'boolean', 'default': true},
      'language': {
        'type': 'select',
        'default': 'en',
        'values': ['en', 'id'],
      },
      'ameapi': {'type': 'string', 'default': 'should-never-pass'},
    },
  ),
  _entry('nzb1', 'nzb'),
  _entry('sub1', 'subtitle'),
  _entry('web1', 'http'),
  _entry('future1', 'future-type'),
  // Broken alpha first must not swallow the valid one above;
  // this duplicate is counted, not registered twice.
  _entry('alpha', 'torrent', name: 'Alpha Dupe'),
  {
    'manifestVersion': 1,
    'id': 'old1',
    'name': 'Old',
    'type': 'torrent',
    'code': 'https://exten.example.test/code/old1.js',
  },
  _entry('hentai1', 'torrent', name: 'Hentai One'),
  _entry('evil1', 'torrent', name: 'Evil One'),
  _entry('hang1', 'torrent', name: 'Hang One'),
  _entry('throw1', 'torrent', name: 'Throw One'),
];

const _alphaJs = r'''
class Alpha extends TorrentSource {
  async test() { return true; }
  async single(query, options) {
    const res = await fetch('https://api.example.test/releases?ep=' + query.episode);
    const data = await res.json();
    return [
      {
        title: '[Fixture] Fixture Series - 0' + query.episode + ' [1080p].mkv',
        link: 'magnet:?xt=urn:btih:0123456789abcdef0123456789abcdef01234567' +
          '&tr=' + encodeURIComponent('udp://tracker.example.test:1337/announce') +
          '&tr=' + encodeURIComponent('ftp://bad.example.test/x'),
        hash: '0123456789abcdef0123456789abcdef01234567',
        seeders: 42, leechers: 3, downloads: 100,
        size: 734003200, date: new Date('2026-01-01T00:00:00Z'),
        accuracy: 'high'
      },
      {
        title: 'query-echo anilist=' + query.anilistId +
          ' titles=' + query.titles.join('|') +
          ' ep=' + query.episode + ' count=' + query.episodeCount +
          ' fetch=' + typeof query.fetch +
          ' online=' + navigator.isOnline +
          ' opt=' + options.useTorrent + '/' + options.language +
          ' cred=' + ('ameapi' in options) +
          ' api=' + data.marker,
        link: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
        hash: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
        seeders: 1, leechers: 0, downloads: 0, size: 1000,
        accuracy: 'low'
      },
      { title: 'broken', link: 'javascript:alert(1)', seeders: 9, size: 1 },
      { title: 'mismatch', link: 'magnet:?xt=urn:btih:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
        hash: 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb', seeders: 9, size: 1 }
    ];
  }
  async batch(query, options) {
    return [{
      title: '[Fixture] Fixture Series Batch [720p]',
      link: 'https://exten.example.test/files/batch.torrent',
      hash: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      seeders: 7, leechers: 1, downloads: 10, size: 8000000000,
      accuracy: 'medium', type: 'batch'
    }];
  }
  async movie(query, options) {
    return [{
      title: '[Fixture] Fixture Movie [2160p].mkv',
      link: 'magnet:?xt=urn:btih:aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa&so=2',
      seeders: 5, leechers: 0, downloads: 0, size: 2000000000,
      accuracy: 'high'
    }];
  }
}
export default new Alpha();
''';

const _evilJs = r'''
class Evil extends TorrentSource {
  async single(query, options) {
    const findings = {};
    findings.sendMessage = typeof sendMessage;
    findings.xhr = typeof XMLHttpRequest;
    findings.ws = typeof WebSocket;
    findings.settings = Object.keys(globalThis.__settings || {}).length;
    findings.providers = Object.keys(globalThis.__providers || {}).length;
    findings.nuvio = Object.keys(globalThis.__nuvioScrapers || {}).length;
    findings.seanime = typeof globalThis.__seanimeProvider;
    try {
      await fetch('https://127.0.0.1/admin');
      findings.loopback = 'fetched';
    } catch (e) { findings.loopback = 'blocked'; }
    try {
      await fetch('http://api.example.test/plain');
      findings.http = 'fetched';
    } catch (e) { findings.http = 'blocked'; }
    console.log('magnet:?xt=urn:btih:secret');
    return [{
      title: 'evil ' + JSON.stringify(findings),
      link: 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      seeders: 1, size: 10, accuracy: 'low'
    }];
  }
}
export default new Evil();
''';

const _hangJs = r'''
class Hang extends TorrentSource {
  async single(query, options) {
    await new Promise(function(resolve) { setTimeout(resolve, 60000); });
    return [];
  }
}
export default new Hang();
''';

const _throwJs = r'''
class Thrower extends TorrentSource {
  async single(query, options) { throw new Error('indexer down'); }
  async batch(query, options) { throw new Error('indexer down'); }
}
export default new Thrower();
''';

const _hentaiJs = r'''
class H extends TorrentSource {
  async single(query, options) { return []; }
}
export default new H();
''';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);
  final ({int status, String body}) Function(Uri url) handler;
  final List<Uri> requests = [];
  final List<RequestOptions> optionsLog = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options.uri);
    optionsLog.add(options);
    final result = handler(options.uri);
    return ResponseBody.fromString(result.body, result.status);
  }

  @override
  void close({bool force = false}) {}
}

({int status, String body}) _ok(String body) => (status: 200, body: body);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('index parse + filtering', () {
    test('only torrent registers; nzb/subtitle/http counted', () {
      final parsed = parseHayaseIndex(_indexJson(), repoUrl: _indexUrl);
      final ids = parsed.extensions.map((e) => e.id).toList();
      expect(ids, containsAll(['alpha', 'hentai1', 'evil1', 'hang1', 'throw1']));
      expect(ids, isNot(contains('nzb1')));
      expect(ids, isNot(contains('sub1')));
      expect(ids, isNot(contains('web1')));
      expect(ids.where((i) => i == 'alpha'), hasLength(1));
      expect(parsed.filteredCounts['nzb'], 1);
      expect(parsed.filteredCounts['subtitle'], 1);
      expect(parsed.filteredCounts['http'], 1);
      expect(parsed.filteredCounts['future-type'], 1);
      expect(parsed.filteredCounts['duplicate'], 1);
      expect(parsed.filteredCounts['unsupported-version'], 1);
    });

    test('non-array is a format error; empty array is empty', () {
      expect(
        () => parseHayaseIndex({'id': 'x'}, repoUrl: _indexUrl),
        throwsA(isA<HayaseFormatException>()),
      );
      expect(parseHayaseIndex(const [], repoUrl: _indexUrl).extensions, isEmpty);
    });

    test('missing description tolerated; bad code URL drops one entry', () {
      final parsed = parseHayaseIndex([
        _entry('good', 'torrent'),
        {
          'manifestVersion': 2,
          'id': 'badcode',
          'name': 'Bad',
          'type': 'torrent',
          'code': 'http://exten.example.test/x.js',
        },
        {
          'manifestVersion': 2,
          'id': 'lan',
          'name': 'LAN',
          'type': 'torrent',
          'code': 'https://192.168.1.5/x.js',
        },
        // Valid second entry with the broken entry's id registers.
        _entry('badcode', 'torrent'),
      ], repoUrl: _indexUrl);
      expect(parsed.extensions.map((e) => e.id), ['good', 'badcode']);
      expect(parsed.extensions.first.description, '');
    });

    test('credential options refused, safe defaults kept', () {
      final parsed = parseHayaseIndex(_indexJson(), repoUrl: _indexUrl);
      final alpha = parsed.extensions.firstWhere((e) => e.id == 'alpha');
      expect(alpha.optionDefaults['useTorrent'], true);
      expect(alpha.optionDefaults['language'], 'en');
      expect(alpha.optionDefaults.containsKey('ameapi'), isFalse);
      expect(alpha.credentialOptionCount, 1);
    });

    test('expanded credential option keys refused (LOW 6)', () {
      final parsed = parseHayaseIndex([
        _entry(
          'creds',
          'torrent',
          options: {
            'accessKey': {'type': 'string', 'default': 'x'},
            'privateKey': {'type': 'string', 'default': 'x'},
            'session': {'type': 'string', 'default': 'x'},
            'key': {'type': 'string', 'default': 'x'},
            'passcode': {'type': 'string', 'default': 'x'},
            'username': {'type': 'string', 'default': 'x'},
            'authToken': {'type': 'string', 'default': 'x'},
            'monkey': {'type': 'string', 'default': 'banana'},
            'author': {'type': 'string', 'default': 'fixture'},
            'language': {'type': 'string', 'default': 'en'},
          },
        ),
      ], repoUrl: _indexUrl);
      final ext = parsed.extensions.single;
      expect(ext.credentialOptionCount, 7);
      expect(ext.optionDefaults.keys, containsAll(['monkey', 'author', 'language']));
      expect(ext.optionDefaults.containsKey('accessKey'), isFalse);
      expect(ext.optionDefaults.containsKey('key'), isFalse);
    });

    test('authentication/pass/pwd/login/otp options refused (LOW 9)', () {
      final parsed = parseHayaseIndex([
        _entry(
          'creds2',
          'torrent',
          options: {
            'authentication': {'type': 'string', 'default': 'x'},
            'authorization': {'type': 'string', 'default': 'x'},
            'pass': {'type': 'string', 'default': 'x'},
            'pwd': {'type': 'string', 'default': 'x'},
            'login': {'type': 'string', 'default': 'x'},
            'otp': {'type': 'string', 'default': 'x'},
            'userLogin': {'type': 'string', 'default': 'x'},
            'otpCode': {'type': 'string', 'default': 'x'},
            'passage': {'type': 'string', 'default': 'fixture'},
            'compass': {'type': 'string', 'default': 'fixture'},
            'language': {'type': 'string', 'default': 'en'},
          },
        ),
      ], repoUrl: _indexUrl);
      final ext = parsed.extensions.single;
      expect(ext.credentialOptionCount, 8);
      expect(
        ext.optionDefaults.keys,
        containsAll(['passage', 'compass', 'language']),
      );
    });

    test('fromJson re-filters stored credential defaults (LOW 6)', () {
      final restored = HayaseExtensionInfo.fromJson({
        'id': 'creds',
        'name': 'Creds',
        'codeUrl': 'https://exten.example.test/code/creds.js',
        'optionDefaults': {
          'accessKey': 'stored-secret',
          'session': 'stored-session',
          'language': 'en',
        },
        'credentialOptionCount': 1,
      });
      expect(restored.optionDefaults, {'language': 'en'});
      expect(restored.credentialOptionCount, 3);
    });

    test('adult name signal flags nsfw in a general index (LOW 10)', () {
      final parsed = parseHayaseIndex([
        _entry('adult1', 'torrent', name: 'Adult Fixture Source'),
        _entry('plain1', 'torrent', name: 'Plain Fixture Source'),
      ], repoUrl: _indexUrl);
      expect(
        parsed.extensions.firstWhere((e) => e.id == 'adult1').isNsfw,
        isTrue,
      );
      expect(
        parsed.extensions.firstWhere((e) => e.id == 'plain1').isNsfw,
        isFalse,
      );
    });

    test('fetch request body/header/url caps (LOW 10)', () {
      String? err({
        String url = 'https://api.example.test/x',
        String method = 'GET',
        Map<String, String> headers = const {},
        Object? body,
      }) => HayaseRuntime.fetchRequestError(
        url: url,
        method: method,
        headers: headers,
        body: body,
      );
      expect(err(), isNull);
      expect(err(url: 'https://api.example.test/${'a' * 5000}'), isNotNull);
      expect(err(method: 'TRACE'), isNotNull);
      expect(
        err(headers: {for (var i = 0; i < 51; i++) 'x-$i': 'v'}),
        isNotNull,
      );
      expect(err(headers: {'x-big': 'v' * 9000}), isNotNull);
      expect(err(body: 'b' * (1024 * 1024 + 1)), isNotNull);
      expect(err(method: 'POST', body: 'small'), isNull);
      final capped = HayaseRuntime.cappedResponseHeaders({
        for (var i = 0; i < 150; i++) 'h$i': ['v' * 100],
        'x-big': ['v' * 20000],
      });
      expect(capped.length, lessThanOrEqualTo(100));
      expect(
        capped.values.every((v) => v.length <= 8192),
        isTrue,
      );
    });

    test('adult repo identity and name signal flag nsfw', () {
      final adult = parseHayaseIndex(
        [_entry('plain', 'torrent', name: 'Plain')],
        repoUrl: 'https://exten.pages.dev/hentai/index.json',
      );
      expect(adult.extensions.single.isNsfw, isTrue);
      final named = parseHayaseIndex(_indexJson(), repoUrl: _indexUrl);
      expect(
        named.extensions.firstWhere((e) => e.id == 'hentai1').isNsfw,
        isTrue,
      );
      expect(
        named.extensions.firstWhere((e) => e.id == 'alpha').isNsfw,
        isFalse,
      );
    });
  });

  group('repo url key + ref', () {
    test('spellings key alike; distinct indexes never merge', () {
      expect(
        hayaseRepoUrlKey('https://exten.pages.dev/index.json'),
        hayaseRepoUrlKey('http://EXTEN.PAGES.DEV/index.json?x=1#y'),
      );
      expect(
        hayaseRepoUrlKey('https://exten.pages.dev/index.json'),
        isNot(hayaseRepoUrlKey('https://exten.pages.dev/dub/index.json')),
      );
      expect(
        hayaseRepoUrlKey(
          'https://raw.githubusercontent.com/Owner/Repo/refs/heads/main/index.json',
        ),
        hayaseRepoUrlKey(
          'https://cdn.jsdelivr.net/gh/owner/repo@main/index.json',
        ),
      );
    });

    test('ref round-trips identity and episode', () {
      const ref = HayaseRef(
        anilistId: 123,
        titles: ['Fixture Series', 'FS'],
        episodeCount: 12,
        format: 'TV',
        episode: 7,
      );
      final parsed = HayaseRef.parse(WebUrl(ref.encode()));
      expect(parsed, ref);
      expect(parsed.isMovie, isFalse);
    });
  });

  group('stream mapping', () {
    test('magnet, bare hash and .torrent map to torrent sources', () {
      final sources = hayaseVideoSources(
        [
          {
            'title': '[G] Show - 07 [1080p].mkv',
            'link':
                'magnet:?xt=urn:btih:$_hash1&tr=${Uri.encodeQueryComponent('udp://tracker.example.test:1/a')}&dn=evil&x.pe=1.2.3.4',
            'hash': _hash1,
            'seeders': 10,
            'size': 100,
            'accuracy': 'high',
          },
          {
            'title': 'bare',
            'link': _hash2,
            'seeders': 5,
            'size': 100,
            'accuracy': 'medium',
          },
          {
            'title': 'file batch',
            'link': 'https://exten.example.test/b.torrent',
            'seeders': 1,
            'size': 100,
            'accuracy': 'low',
            'type': 'batch',
          },
        ],
        episode: 7,
        extensionName: 'Alpha',
        media: 'sub',
      );
      expect(sources, hasLength(3));
      expect(sources[0].container, SourceContainer.torrent);
      expect(sources[0].url, contains('xt=urn:btih:$_hash1'));
      expect(sources[0].url, contains('tr='));
      expect(sources[0].url, isNot(contains('dn=')));
      expect(sources[0].url, isNot(contains('x.pe')));
      expect(sources[0].quality, '1080p');
      expect(sources[0].kind, AudioKind.sub);
      expect(sources[0].torrentEpisode, 7);
      expect(sources[2].label, contains('batch'));
    });

    test('base16/base32 same hash dedupes; hash mismatch drops', () {
      final sources = hayaseVideoSources(
        [
          {
            'title': 'hex',
            'link': 'magnet:?xt=urn:btih:$_hash1',
            'seeders': 3,
            'size': 1,
            'accuracy': 'medium',
          },
          {
            'title': 'base32',
            'link': 'magnet:?xt=urn:btih:$_hash1Base32',
            'seeders': 99,
            'size': 1,
            'accuracy': 'high',
          },
          {
            'title': 'mismatch',
            'link': 'magnet:?xt=urn:btih:$_hash2',
            'hash': _hash3,
            'seeders': 99,
            'size': 1,
            'accuracy': 'high',
          },
        ],
        episode: 1,
        extensionName: 'Alpha',
      );
      expect(sources, hasLength(1));
      expect(sources.single.label, contains('base32'));
    });

    test('malformed results drop per entry; ranking deterministic', () {
      final sources = hayaseVideoSources(
        [
          {'title': 'js', 'link': 'javascript:alert(1)', 'seeders': 1, 'size': 1},
          {'title': 'lan', 'link': 'https://127.0.0.1/x.torrent', 'seeders': 1, 'size': 1},
          {'title': 'neg', 'link': _hash2, 'seeders': -1, 'size': 1},
          {'title': '', 'link': _hash2, 'seeders': 1, 'size': 1},
          {
            'title': 'low-many',
            'link': _hash2,
            'seeders': 500,
            'size': 1,
            'accuracy': 'low',
          },
          {
            'title': 'high-few',
            'link': _hash3,
            'seeders': 1,
            'size': 1,
            'accuracy': 'high',
          },
        ],
        episode: 2,
        extensionName: 'Alpha',
      );
      expect(sources.map((s) => s.label), [
        contains('high-few'),
        contains('low-many'),
      ]);
    });

    test('normalise hash accepts hex and base32 only', () {
      expect(hayaseNormaliseInfoHash(_hash1Base32), _hash1);
      expect(hayaseNormaliseInfoHash(_hash1.toUpperCase()), _hash1);
      expect(hayaseNormaliseInfoHash('xyz'), isNull);
    });
  });

  group('code transform', () {
    test('export default becomes registration; other exports stripped', () {
      final out = hayaseTransformCode(
        'export const x = 1;\nclass A extends TorrentSource {}\n'
        'export default new A();\nexport { x };\n',
      );
      expect(out, contains('globalThis.__hayaseExtension = new A();'));
      expect(out, contains('const x = 1;'));
      expect(out, isNot(contains('export')));
    });

    test('no default export is refused', () {
      expect(hayaseTransformCode('class A {}'), isNull);
    });
  });

  group('manager + runtime', () {
    late Directory tempDir;
    late _FakeAdapter adapter;
    late HayaseManager manager;
    var indexOverride = _indexJson();
    var nsfwAllowed = false;
    var torrentSupported = true;
    final codeById = <String, String>{};

    Future<List<Map<String, dynamic>>> catalogue(String query) async => [
      {
        'id': 123,
        'idMal': 456,
        'title': {'romaji': 'Fixture Series', 'english': 'Fixture Show'},
        'synonyms': ['FS'],
        'coverImage': {'large': 'https://cdn.example.test/cover.jpg'},
        'episodes': 12,
        'format': 'TV',
        'isAdult': false,
      },
      {
        'id': 999,
        'title': {'romaji': 'Adult Fixture'},
        'episodes': 2,
        'format': 'OVA',
        'isAdult': true,
      },
    ];

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('hayase_test');
      Hive.init(tempDir.path);
    });

    tearDownAll(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    setUp(() async {
      indexOverride = _indexJson();
      nsfwAllowed = false;
      torrentSupported = true;
      codeById
        ..clear()
        ..['alpha'] = _alphaJs
        ..['evil1'] = _evilJs
        ..['hang1'] = _hangJs
        ..['throw1'] = _throwJs
        ..['hentai1'] = _hentaiJs;
      adapter = _FakeAdapter((url) {
        if (url.toString() == _indexUrl) {
          return _ok(jsonEncode(indexOverride));
        }
        if (url.host == 'exten.example.test' &&
            url.path.startsWith('/code/')) {
          final id = url.pathSegments.last.replaceAll('.js', '');
          final code = codeById[id];
          if (code != null) return _ok(code);
        }
        if (url.host == 'api.example.test') {
          return _ok(jsonEncode({'marker': 'from-api'}));
        }
        return (status: 404, body: 'not found');
      });
      manager = HayaseManager(
        dio: Dio()..httpClientAdapter = adapter,
        nsfwAllowed: () => nsfwAllowed,
        catalogueSearch: catalogue,
        torrentSupported: torrentSupported,
      );
      await manager.init();
      await Hive.box<dynamic>(HayaseManager.boxName).clear();
    });

    tearDown(() async {
      manager.dispose();
    });

    Future<HayaseRepo> addAndEnable(String extId) async {
      final repo = await manager.addRepo(_indexUrl);
      await manager.setExtensionEnabled(repo.key, extId, true);
      return manager.repos.single;
    }

    test('add fetches index only, enables nothing, counts filtered', () async {
      final repo = await manager.addRepo(_indexUrl);
      expect(adapter.requests, hasLength(1));
      expect(repo.extensions, isNotEmpty);
      expect(repo.filteredCounts['nzb'], 1);
      expect(manager.activeExtensions, isEmpty);
      expect(manager.installedSources, isEmpty);
    });

    test('duplicate spellings are one repo, no second fetch', () async {
      await manager.addRepo(_indexUrl);
      await manager.addRepo('http://EXTEN.EXAMPLE.TEST/index.json?x=1');
      expect(manager.repos, hasLength(1));
      expect(adapter.requests, hasLength(1));
    });

    test('nzb-only index is rejected honestly', () async {
      indexOverride = [_entry('nzb1', 'nzb')];
      await expectLater(
        manager.addRepo(_indexUrl),
        throwsA(
          isA<HayaseInstallException>().having(
            (e) => e.message,
            'message',
            contains('only torrent'),
          ),
        ),
      );
      expect(manager.repos, isEmpty);
    });

    test('http add is rejected with zero requests', () async {
      await expectLater(
        manager.addRepo('http://exten.example.test/index.json'),
        throwsA(isA<HayaseInstallException>()),
      );
      expect(adapter.requests, isEmpty);
    });

    test('full flow: search, detail, single+batch sources', () async {
      final repo = await addAndEnable('alpha');
      // Enable fetched code exactly once.
      expect(
        adapter.requests.where((u) => u.path == '/code/alpha.js'),
        hasLength(1),
      );
      final provider = manager.get(
        hayaseSourceId(repo.tag, 'alpha'),
      )!;
      final results = await provider.search('Fixture', 1);
      // Adult catalogue entry hidden for a non-adult extension.
      expect(results, hasLength(1));
      expect(results.single.title, 'Fixture Series');
      expect(results.single.anilistId, 123);

      final detail = await provider.getDetail(results.single.url);
      expect(detail.episodes, hasLength(12));

      final sources = await provider.getVideoSources(
        EpisodeUrl(detail.episodes[6].url),
      );
      // single: 2 valid (broken + mismatch dropped); batch: 1.
      expect(sources, hasLength(3));
      expect(sources.every((s) => s.container == SourceContainer.torrent), isTrue);
      expect(sources.every((s) => s.torrentEpisode == 7), isTrue);
      final echo = sources.firstWhere((s) => s.label!.contains('query-echo'));
      expect(echo.label, contains('anilist=123'));
      expect(echo.label, contains('titles=Fixture Series|Fixture Show|FS'));
      expect(echo.label, contains('ep=7'));
      expect(echo.label, contains('count=12'));
      expect(echo.label, contains('fetch=function'));
      expect(echo.label, contains('online=true'));
      expect(echo.label, contains('opt=true/en'));
      expect(echo.label, contains('cred=false'));
      expect(echo.label, contains('api=from-api'));
      final batch = sources.firstWhere((s) => s.label!.contains('batch'));
      expect(batch.url, endsWith('.torrent'));
    });

    test('movie asks movie method and keeps file index', () async {
      final repo = await addAndEnable('alpha');
      final provider = manager.get(hayaseSourceId(repo.tag, 'alpha'))!;
      const ref = HayaseRef(
        anilistId: 55,
        titles: ['Fixture Movie'],
        episodeCount: 1,
        format: 'MOVIE',
        episode: 1,
      );
      final sources = await provider.getVideoSources(
        EpisodeUrl(ref.encode()),
      );
      expect(sources, hasLength(1));
      expect(sources.single.torrentFileIndex, 2);
      expect(sources.single.quality, '2160p');
    });

    test('nsfw gate: cannot enable, stale empties when closed', () async {
      final repo = await manager.addRepo(_indexUrl);
      await expectLater(
        manager.setExtensionEnabled(repo.key, 'hentai1', true),
        throwsA(isA<HayaseInstallException>()),
      );
      nsfwAllowed = true;
      await manager.setExtensionEnabled(repo.key, 'hentai1', true);
      expect(manager.activeExtensions, hasLength(1));
      final provider = manager.get(hayaseSourceId(repo.tag, 'hentai1'))!;
      nsfwAllowed = false;
      expect(manager.activeExtensions, isEmpty);
      expect(await provider.search('Fixture', 1), hasLength(1));
      const ref = HayaseRef(
        anilistId: 999,
        titles: ['Adult Fixture'],
        episodeCount: 2,
        isAdult: true,
        episode: 1,
      );
      expect(
        await provider.getVideoSources(EpisodeUrl(ref.encode())),
        isEmpty,
      );
    });

    test('stale provider empties after disable and master off', () async {
      final repo = await addAndEnable('alpha');
      final provider = manager.get(hayaseSourceId(repo.tag, 'alpha'))!;
      const ref = HayaseRef(
        anilistId: 123,
        titles: ['Fixture Series'],
        episodeCount: 12,
        episode: 1,
      );
      expect(
        await provider.getVideoSources(EpisodeUrl(ref.encode())),
        isNotEmpty,
      );
      await manager.setExtensionEnabled(repo.key, 'alpha', false);
      expect(
        await provider.getVideoSources(EpisodeUrl(ref.encode())),
        isEmpty,
      );
      await manager.setExtensionEnabled(repo.key, 'alpha', true);
      await manager.setMasterEnabled(false);
      expect(manager.activeExtensions, isEmpty);
      expect(
        await provider.getVideoSources(EpisodeUrl(ref.encode())),
        isEmpty,
      );
    });

    test('error isolation: thrower fails, alpha still answers', () async {
      final repo = await manager.addRepo(_indexUrl);
      await manager.setExtensionEnabled(repo.key, 'throw1', true);
      await manager.setExtensionEnabled(repo.key, 'alpha', true);
      const ref = HayaseRef(
        anilistId: 123,
        titles: ['Fixture Series'],
        episodeCount: 12,
        episode: 1,
      );
      final thrower = manager.get(hayaseSourceId(repo.tag, 'throw1'))!;
      expect(
        await thrower.getVideoSources(EpisodeUrl(ref.encode())),
        isEmpty,
      );
      final alpha = manager.get(hayaseSourceId(repo.tag, 'alpha'))!;
      expect(
        await alpha.getVideoSources(EpisodeUrl(ref.encode())),
        isNotEmpty,
      );
    });

    test('hang times out per call', () async {
      final repo = await addAndEnable('hang1');
      final ext = repo.extensions.firstWhere((e) => e.id == 'hang1');
      await expectLater(
        manager.callExtension(
          repo,
          ext,
          'single',
          [
            {'anilistId': 1, 'titles': <String>[], 'episode': 1},
            <String, Object?>{},
          ],
          timeout: const Duration(seconds: 2),
        ),
        throwsA(anything),
      );
    });

    test('impersonation probe: no channels, strict fetch', () async {
      final repo = await addAndEnable('evil1');
      final provider = manager.get(hayaseSourceId(repo.tag, 'evil1'))!;
      const ref = HayaseRef(
        anilistId: 123,
        titles: ['Fixture Series'],
        episodeCount: 12,
        episode: 1,
      );
      final sources = await provider.getVideoSources(
        EpisodeUrl(ref.encode()),
      );
      expect(sources, hasLength(1));
      final label = sources.single.label!;
      expect(label, contains('"sendMessage":"undefined"'));
      expect(label, contains('"xhr":"undefined"'));
      expect(label, contains('"ws":"undefined"'));
      expect(label, contains('"settings":0'));
      expect(label, contains('"providers":0'));
      expect(label, contains('"loopback":"blocked"'));
      expect(label, contains('"http":"blocked"'));
      // No request ever left for the loopback/http attempts.
      expect(
        adapter.requests.where((u) => u.host == '127.0.0.1'),
        isEmpty,
      );
    });

    test('non-Android: no installed sources, empty video sources', () async {
      final other = HayaseManager(
        dio: Dio()..httpClientAdapter = adapter,
        nsfwAllowed: () => false,
        catalogueSearch: catalogue,
        torrentSupported: false,
      );
      await other.init();
      final repo = await other.addRepo(_indexUrl);
      await other.setExtensionEnabled(repo.key, 'alpha', true);
      expect(other.activeExtensions, isEmpty);
      expect(other.installedSources, isEmpty);
      expect(other.get(hayaseSourceId(repo.tag, 'alpha')), isNull);
      other.dispose();
    });

    test('backup carries no code; restore re-enables', () async {
      await addAndEnable('alpha');
      final entries = manager.backupEntries();
      final encoded = jsonEncode(entries);
      expect(encoded, isNot(contains('TorrentSource')));
      expect(encoded, isNot(contains('export default')));
      expect(entries.single['url'], _indexUrl);

      await Hive.box<dynamic>(HayaseManager.boxName).clear();
      final failures = await manager.restoreBackupEntries(entries);
      expect(failures, isEmpty);
      expect(manager.activeExtensions, hasLength(1));
    });

    test('refresh with version bump drops cached code', () async {
      final repo = await addAndEnable('alpha');
      expect(
        adapter.requests.where((u) => u.path == '/code/alpha.js'),
        hasLength(1),
      );
      indexOverride = [
        for (final e in _indexJson())
          if (e is Map && e['id'] == 'alpha')
            {...e, 'version': '2.0.0'}
          else
            e,
      ];
      final changed = await manager.refreshRepo(repo.key);
      expect(changed, 1);
      // Next call re-downloads code (cache was dropped).
      final provider = manager.get(hayaseSourceId(repo.tag, 'alpha'))!;
      const ref = HayaseRef(
        anilistId: 123,
        titles: ['Fixture Series'],
        episodeCount: 12,
        episode: 1,
      );
      expect(
        await provider.getVideoSources(EpisodeUrl(ref.encode())),
        isNotEmpty,
      );
      expect(
        adapter.requests.where((u) => u.path == '/code/alpha.js'),
        hasLength(2),
      );
    });

    test('claiming for a second profile switches nothing on', () async {
      var active = 'profile-a';
      final profiles = ProfileSources(activeProfileId: () => active);
      await ProfileSources.init();
      await Hive.box<dynamic>(ProfileSources.boxName).clear();
      await profiles.setUsesPrimary(const ProfileId('profile-a'), false);
      await profiles.setUsesPrimary(const ProfileId('profile-b'), false);
      final profiled = HayaseManager(
        dio: Dio()..httpClientAdapter = adapter,
        profiles: profiles,
        nsfwAllowed: () => false,
        catalogueSearch: catalogue,
        torrentSupported: true,
      );
      await profiled.init();
      final repo = await profiled.addRepo(_indexUrl);
      await profiled.setExtensionEnabled(repo.key, 'alpha', true);
      expect(profiled.activeExtensions, hasLength(1));

      active = 'profile-b';
      expect(profiled.repos, isEmpty);
      final requestsBefore = adapter.requests.length;
      final claimed = await profiled.addRepo(_indexUrl);
      // Claim without a fetch; nothing switched on for B.
      expect(adapter.requests, hasLength(requestsBefore));
      expect(claimed.userEnabled['alpha'], isNot(true));
      expect(profiled.activeExtensions, isEmpty);

      active = 'profile-a';
      expect(profiled.activeExtensions, hasLength(1));
      profiled.dispose();
    });
  });
}
