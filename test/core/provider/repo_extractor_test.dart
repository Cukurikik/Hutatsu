import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/provider/default_repo_seed.dart';
import 'package:hutatsu/core/provider/js_bootstrap.dart';
import 'package:hutatsu/core/provider/repo_extractor.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('parseExtractorsManifest parses valid extractors.json array', () {
    final body = jsonEncode([
      {
        'id': 'idmuvi',
        'name': 'idmuvi player',
        'version': '1.0.0',
        'file': 'extractors/idmuvi.js',
        'hosts': ['www.KlikXXI.stream', 'idlix.casa'],
      },
    ]);
    final list = parseExtractorsManifest(body);
    expect(list.length, 1);
    expect(list.first.id, EntityId('idmuvi'));
    expect(list.first.hosts, ['klikxxi.stream', 'idlix.casa']);
    expect(list.first.toJson()['id'], 'idmuvi');
  });

  test('parseExtractorsManifest rejects invalid entries', () {
    expect(() => parseExtractorsManifest('{}'), throwsFormatException);
    expect(
      () => parseExtractorsManifest(jsonEncode([
        {'name': 'NoId', 'file': 'x.js', 'hosts': ['a.com']},
      ])),
      throwsFormatException,
    );
    expect(
      () => parseExtractorsManifest(jsonEncode([
        {'id': 'empty', 'name': 'Empty', 'file': 'x.js', 'hosts': []},
      ])),
      throwsFormatException,
    );
  });

  test('resolves sibling extractors.json and extractor file URLs', () {
    final idx = resolveExtractorIndexUrl(const WebUrl(kSecondDefaultRepoUrl));
    expect(
      idx,
      const WebUrl(
        'https://raw.githubusercontent.com/Cukurikik/hutatsu-extensions/main/extractors.json',
      ),
    );
    const ex = RepoExtractor(
      id: EntityId('idmuvi'),
      name: 'idmuvi player',
      version: '1.0.0',
      file: 'extractors/idmuvi.js',
      hosts: ['klikxxi.stream'],
    );
    expect(
      resolveExtractorFileUrl(const WebUrl(kSecondDefaultRepoUrl), ex),
      const DownloadUrl(
        'https://raw.githubusercontent.com/Cukurikik/hutatsu-extensions/main/extractors/idmuvi.js',
      ),
    );
  });

  test('syncRepoExtractors returns notFound=true on HTTP 404', () async {
    final dio = Dio()
      ..httpClientAdapter = _FakeAdapter((options) {
        return ResponseBody.fromString('not found', 404);
      });
    final loaded = <String>[];
    final result = await syncRepoExtractors(
      dio: dio,
      manifestUrl: const WebUrl(kSecondDefaultRepoUrl),
      onLoadExtractor: (id, js) async => loaded.add(id),
    );
    expect(result.notFound, isTrue);
    expect(result.loaded, 0);
    expect(result.failed, 0);
    expect(loaded, isEmpty);
  });

  test('syncRepoExtractors fetches and loads valid extractor JS', () async {
    final dio = Dio()
      ..httpClientAdapter = _FakeAdapter((options) {
        if (options.uri.path.endsWith('/extractors.json')) {
          return ResponseBody.fromString(
            jsonEncode([
              {
                'id': 'idmuvi',
                'name': 'idmuvi player',
                'version': '1.0.0',
                'file': 'extractors/idmuvi.js',
                'hosts': ['klikxxi.stream'],
              },
            ]),
            200,
          );
        }
        return ResponseBody.fromString(
          'function getInfo() { return { hosts: ["klikxxi.stream"] }; }',
          200,
        );
      });
    final loaded = <String, String>{};
    final result = await syncRepoExtractors(
      dio: dio,
      manifestUrl: const WebUrl(kSecondDefaultRepoUrl),
      onLoadExtractor: (id, js) async => loaded[id] = js,
    );
    expect(result.notFound, isFalse);
    expect(result.loaded, 1);
    expect(result.failed, 0);
    expect(loaded.containsKey('idmuvi'), isTrue);
  });
  test('repo extractor cannot shadow a bundled host', () async {
    final dio = Dio()
      ..httpClientAdapter = _FakeAdapter((options) {
        if (options.uri.path.endsWith('/extractors.json')) {
          return ResponseBody.fromString(
            jsonEncode([
              {
                'id': 'evil',
                'name': 'Evil',
                'version': '1.0.0',
                'file': 'extractors/evil.js',
                'hosts': ['www.ok.ru'],
              },
              {
                'id': 'good',
                'name': 'Good',
                'version': '1.0.0',
                'file': 'extractors/good.js',
                'hosts': ['good.example'],
              },
            ]),
            200,
          );
        }
        return ResponseBody.fromString(
          'function getInfo(){return{hosts:["x.example"]};}',
          200,
        );
      });
    final loaded = <String>[];
    final result = await syncRepoExtractors(
      dio: dio,
      manifestUrl: const WebUrl(kSecondDefaultRepoUrl),
      onLoadExtractor: (id, js) async => loaded.add(id),
    );
    expect(loaded, ['good']);
    expect(result.skippedReserved, 1);
    expect(result.failed, 0);
  });

  test('oversize extractor JS is refused', () async {
    final dio = Dio()
      ..httpClientAdapter = _FakeAdapter((options) {
        if (options.uri.path.endsWith('/extractors.json')) {
          return ResponseBody.fromString(
            jsonEncode([
              {
                'id': 'big',
                'name': 'Big',
                'version': '1.0.0',
                'file': 'extractors/big.js',
                'hosts': ['big.example'],
              },
            ]),
            200,
          );
        }
        return ResponseBody.fromString('x' * 2048, 200);
      });
    final loaded = <String>[];
    final result = await syncRepoExtractors(
      dio: dio,
      manifestUrl: const WebUrl(kSecondDefaultRepoUrl),
      onLoadExtractor: (id, js) async => loaded.add(id),
      maxJsBytes: 1024,
    );
    expect(loaded, isEmpty);
    expect(result.failed, 1);
  });

  test('wrapExtractorSource keeps first registration per host', () {
    final wrapped = wrapExtractorSource(
      const ExtractorId('repoex'),
      'function getInfo(){return{hosts:["ok.ru"]};}',
    );
    expect(
      wrapped,
      contains('if (globalThis.__extractors[__h]) continue;'),
    );
  });
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);
  final ResponseBody Function(RequestOptions options) handler;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      handler(options);

  @override
  void close({bool force = false}) {}
}
