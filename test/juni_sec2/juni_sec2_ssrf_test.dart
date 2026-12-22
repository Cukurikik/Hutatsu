import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:hutatsu/core/cache/index_cache.dart';
import 'package:hutatsu/core/network/guarded_http_fetch.dart';
import 'package:hutatsu_source_bridge/hutatsu_source_bridge.dart';

class _ScriptedAdapter implements HttpClientAdapter {
  _ScriptedAdapter(this.handler);
  final ResponseBody Function(RequestOptions options) handler;
  final List<Uri> seen = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    seen.add(options.uri);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _body(String text, int status, [Map<String, List<String>>? h]) =>
    ResponseBody.fromString(text, status, headers: h ?? const {});

void main() {
  group('JUNI-SEC2 dioIndexFetcher policy', () {
    test('blockPrivateHosts refuses private initial URL unread', () async {
      final adapter = _ScriptedAdapter((_) => _body('SECRET', 200));
      final fetcher = dioIndexFetcher(
        dio: Dio()..httpClientAdapter = adapter,
        blockPrivateHosts: true,
      );
      await expectLater(
        fetcher(Uri.parse('https://127.0.0.1/index.json'), const {}),
        throwsA(isA<IndexCacheException>()),
      );
      expect(adapter.seen, isEmpty);
    });

    test('blockPrivateHosts refuses redirect to private unread', () async {
      final adapter = _ScriptedAdapter(
        (o) => o.uri.host == 'example.com'
            ? _body('', 302, {
                'location': ['https://169.254.169.254/latest/meta-data/'],
              })
            : _body('SECRET', 200),
      );
      final fetcher = dioIndexFetcher(
        dio: Dio()..httpClientAdapter = adapter,
        blockPrivateHosts: true,
      );
      await expectLater(
        fetcher(Uri.parse('https://example.com/index.json'), const {}),
        throwsA(isA<IndexCacheException>()),
      );
      expect(adapter.seen.map((u) => u.host), ['example.com']);
    });

    test('blockPrivateRedirects: LAN initial ok, private hop blocked',
        () async {
      final adapter = _ScriptedAdapter(
        (o) => o.uri.host == '192.168.1.10'
            ? _body('', 302, {
                'location': ['http://10.0.0.5/admin'],
              })
            : _body('SECRET', 200),
      );
      final fetcher = dioIndexFetcher(
        dio: Dio()..httpClientAdapter = adapter,
        blockPrivateRedirects: true,
      );
      await expectLater(
        fetcher(Uri.parse('http://192.168.1.10/manifest.json'), const {}),
        throwsA(isA<IndexCacheException>()),
      );
      expect(adapter.seen.map((u) => u.host), ['192.168.1.10']);
    });

    test('blockPrivateRedirects: same-host LAN redirect still works',
        () async {
      final adapter = _ScriptedAdapter(
        (o) => o.uri.path == '/manifest.json'
            ? _body('', 302, {
                'location': ['/v2/manifest.json'],
              })
            : _body('{"id":"x"}', 200),
      );
      final fetcher = dioIndexFetcher(
        dio: Dio()..httpClientAdapter = adapter,
        blockPrivateRedirects: true,
      );
      final res = await fetcher(
        Uri.parse('http://192.168.1.10/manifest.json'),
        const {},
      );
      expect(res.status, 200);
      expect(utf8.decode(res.bytes), contains('"id"'));
    });
  });

  group('JUNI-SEC2 Stremio redirect', () {
    test('public addon redirect to loopback is not read', () async {
      final seen = <Uri>[];
      final client = StremioClient(
        allowHttp: true,
        httpClient: MockClient((req) async {
          seen.add(req.url);
          if (req.url.host == 'example.com') {
            return http.Response(
              '',
              302,
              headers: {'location': 'http://127.0.0.1:11470/manifest.json'},
            );
          }
          return http.Response('{"id":"secret"}', 200);
        }),
      );
      await expectLater(
        client.manifest(Uri.parse('https://example.com')),
        throwsA(isA<StremioFailure>()),
      );
      expect(seen.map((u) => u.host), ['example.com']);
    });

    test('LAN addon same-host redirect still works', () async {
      final client = StremioClient(
        allowHttp: true,
        httpClient: MockClient((req) async {
          if (req.url.path == '/manifest.json') {
            return http.Response(
              '',
              302,
              headers: {'location': '/v2/manifest.json'},
            );
          }
          return http.Response(
            '{"id":"lan","name":"LAN","resources":[]}',
            200,
          );
        }),
      );
      final manifest = await client.manifest(
        Uri.parse('http://192.168.1.10:7000'),
      );
      expect(manifest.id, 'lan');
    });
  });

  group('JUNI-SEC2 Mangayomi bridge', () {
    test('fetchIndex refuses private https repository unread', () async {
      final seen = <Uri>[];
      final dir = await Directory.systemTemp.createTemp('juni_sec2');
      addTearDown(() => dir.delete(recursive: true));
      final service = MangayomiExtensionService(
        dir,
        client: MockClient((req) async {
          seen.add(req.url);
          return http.Response('[]', 200);
        }),
      );
      await expectLater(
        service.fetchIndex(Uri.parse('https://192.168.1.10/index.json')),
        throwsA(anything),
      );
      expect(seen, isEmpty);
    });

    test('install refuses private codeUrl from index unread', () async {
      final seen = <Uri>[];
      final dir = await Directory.systemTemp.createTemp('juni_sec2');
      addTearDown(() => dir.delete(recursive: true));
      final service = MangayomiExtensionService(
        dir,
        client: MockClient((req) async {
          seen.add(req.url);
          return http.Response('SECRET-CODE', 200);
        }),
      );
      final source = MangayomiSource(
        repository: Uri.parse('https://example.com/index.json'),
        key: 'k1',
        id: 1,
        name: 'Evil',
        baseUrl: Uri.parse('https://example.com'),
        codeUrl: Uri.parse('http://169.254.169.254/latest/meta-data/'),
        version: '1',
        contentType: MangayomiContentType.manga,
        codeLanguage: MangayomiCodeLanguage.javascript,
        language: 'en',
      );
      await expectLater(service.install(source), throwsA(anything));
      expect(seen, isEmpty);
    });

    test('download redirect to private https is not read', () async {
      final seen = <Uri>[];
      final dir = await Directory.systemTemp.createTemp('juni_sec2');
      addTearDown(() => dir.delete(recursive: true));
      final service = MangayomiExtensionService(
        dir,
        client: MockClient((req) async {
          seen.add(req.url);
          if (req.url.host == 'example.com') {
            return http.Response(
              '',
              302,
              headers: {'location': 'https://10.0.0.5/index.json'},
            );
          }
          return http.Response('[]', 200);
        }),
      );
      await expectLater(
        service.fetchIndex(Uri.parse('https://example.com/index.json')),
        throwsA(anything),
      );
      expect(seen.map((u) => u.host), ['example.com']);
    });
  });

  group('JUNI-SEC2 LNReader guarded fetch', () {
    test('private initial URL refused unread', () async {
      final adapter = _ScriptedAdapter((_) => _body('SECRET', 200));
      final dio = Dio()..httpClientAdapter = adapter;
      await expectLater(
        guardedPublicHttpFetch(dio, 'http://127.0.0.1:8080/admin'),
        throwsA(isA<StateError>()),
      );
      expect(adapter.seen, isEmpty);
    });

    test('redirect to private refused unread, public works', () async {
      final adapter = _ScriptedAdapter(
        (o) => o.uri.host == 'example.com'
            ? _body('', 302, {
                'location': ['http://192.168.1.1/admin'],
              })
            : _body('SECRET', 200),
      );
      final dio = Dio()..httpClientAdapter = adapter;
      await expectLater(
        guardedPublicHttpFetch(dio, 'https://example.com/novel'),
        throwsA(isA<StateError>()),
      );
      expect(adapter.seen.map((u) => u.host), ['example.com']);
    });
  });
}
