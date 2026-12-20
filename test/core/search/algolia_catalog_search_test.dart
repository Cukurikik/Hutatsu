import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/search/algolia_catalog_search.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.handler);

  final Future<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, [int status = 200]) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

const _config = AlgoliaCatalogConfig(
  appId: 'ABC123XYZ9',
  searchOnlyKey: 'searchonlykey1234567890',
);

AlgoliaCatalogSearch _service(
  _Adapter adapter, {
  AlgoliaCatalogConfig config = _config,
  bool Function()? gate,
}) {
  final dio = Dio()..httpClientAdapter = adapter;
  return AlgoliaCatalogSearch(dio, config: config, gate: gate ?? () => true);
}

Map<String, Object?> _hit({
  String title = 'Frieren',
  bool adult = false,
  String url = 'zm://anime/mal:52991',
  String type = 'anime',
}) => {
  'objectID': 'zm/anime/mal%3A52991',
  'itemId': 'mal:52991',
  'title': title,
  'englishTitle': 'Frieren: Beyond Journey\'s End',
  'cover': 'https://cdn.example/cover.jpg',
  'url': url,
  'type': type,
  'sourceId': 'zm',
  'genres': ['Adventure', 'Drama'],
  'score': 91,
  'adult': adult,
};

void main() {
  group('config fail-closed', () {
    test('empty default build is unconfigured and makes no call', () async {
      final adapter = _Adapter((_) async => _json({'hits': []}));
      final service = _service(
        adapter,
        config: const AlgoliaCatalogConfig(appId: '', searchOnlyKey: ''),
      );
      final result = await service.search('frieren');
      expect(result.status, AlgoliaSearchStatus.notConfigured);
      expect(adapter.requests, isEmpty);
    });

    test('crafted app id cannot redirect the host', () async {
      final adapter = _Adapter((_) async => _json({'hits': []}));
      final service = _service(
        adapter,
        config: const AlgoliaCatalogConfig(
          appId: 'evil.example/x',
          searchOnlyKey: 'searchonlykey1234567890',
        ),
      );
      expect(
        (await service.search('frieren')).status,
        AlgoliaSearchStatus.notConfigured,
      );
      expect(adapter.requests, isEmpty);
    });

    test('malformed index and short key are unconfigured', () {
      expect(
        const AlgoliaCatalogConfig(
          appId: 'ABC123XYZ9',
          searchOnlyKey: 'searchonlykey1234567890',
          indexName: '../other',
        ).isConfigured,
        isFalse,
      );
      expect(
        const AlgoliaCatalogConfig(
          appId: 'ABC123XYZ9',
          searchOnlyKey: 'short',
        ).isConfigured,
        isFalse,
      );
      expect(_config.isConfigured, isTrue);
    });
  });

  group('gate', () {
    test('closed gate sends nothing', () async {
      final adapter = _Adapter((_) async => _json({'hits': [_hit()]}));
      final service = _service(adapter, gate: () => false);
      final result = await service.search('frieren');
      expect(result.status, AlgoliaSearchStatus.gated);
      expect(adapter.requests, isEmpty);
    });

    test('gate closing mid-flight drops the results', () async {
      var allowed = true;
      final adapter = _Adapter((_) async {
        allowed = false;
        return _json({'hits': [_hit()]});
      });
      final service = _service(adapter, gate: () => allowed);
      final result = await service.search('frieren');
      expect(result.status, AlgoliaSearchStatus.gated);
      expect(result.items, isEmpty);
    });

    test('short query is empty without a call', () async {
      final adapter = _Adapter((_) async => _json({'hits': []}));
      final result = await _service(adapter).search(' f ');
      expect(result.status, AlgoliaSearchStatus.emptyQuery);
      expect(adapter.requests, isEmpty);
    });
  });

  group('search', () {
    test('posts to the derived host with adult filter and headers', () async {
      final adapter = _Adapter((_) async => _json({'hits': [_hit()]}));
      final result = await _service(adapter).search('frieren', limit: 500);
      expect(result.status, AlgoliaSearchStatus.ok);
      expect(result.items.single.title, 'Frieren');
      expect(result.items.single.type, ProviderType.anime);
      expect(result.items.single.score, 91);
      expect(result.items.single.id, 'mal:52991');
      final request = adapter.requests.single;
      expect(request.uri.host, 'abc123xyz9.algolia.net');
      expect(request.uri.path, '/1/indexes/hutatsu_catalog/query');
      expect(request.headers['X-Algolia-Application-Id'], 'ABC123XYZ9');
      expect(request.headers['X-Algolia-API-Key'], isNotEmpty);
      final data = request.data as Map;
      expect(data['filters'], 'adult:false');
      expect(data['hitsPerPage'], AlgoliaCatalogSearch.maxHits);
    });

    test('adult, bad-scheme, and bad-type hits are dropped', () async {
      final adapter = _Adapter(
        (_) async => _json({
          'hits': [
            _hit(title: 'Adult', adult: true),
            _hit(title: 'Evil', url: 'javascript:alert(1)'),
            _hit(title: 'Odd', type: 'podcast'),
            _hit(),
          ],
        }),
      );
      final result = await _service(adapter).search('frieren');
      expect(result.items.map((i) => i.title), ['Frieren']);
    });

    test('non-200 and malformed bodies fail without throwing', () async {
      final denied = _Adapter((_) async => _json({'message': 'no'}, 403));
      expect(
        (await _service(denied).search('frieren')).status,
        AlgoliaSearchStatus.failed,
      );
      final malformed = _Adapter((_) async => _json({'hits': 'nope'}));
      expect(
        (await _service(malformed).search('frieren')).status,
        AlgoliaSearchStatus.failed,
      );
      final throwing = _Adapter((_) async => throw StateError('boom'));
      expect(
        (await _service(throwing).search('frieren')).status,
        AlgoliaSearchStatus.failed,
      );
    });

    test('query is capped before it leaves the device', () async {
      final adapter = _Adapter((_) async => _json({'hits': []}));
      await _service(adapter).search('a' * 500);
      final data = adapter.requests.single.data as Map;
      expect((data['query'] as String).length,
          AlgoliaCatalogSearch.maxQueryLength);
    });
  });

  group('index records', () {
    MediaItem item({bool adult = false, String title = 'Frieren'}) =>
        MediaItem(
          id: const EntityId('mal:52991'),
          title: title,
          cover: const ImageUrl('https://cdn.example/cover.jpg'),
          coverHeaders: const {'Authorization': 'Bearer secret'},
          url: const WebUrl('zm://anime/mal:52991'),
          type: ProviderType.anime,
          sourceId: const SourceId('zm'),
          genres: const ['Adventure'],
          score: 91,
          isAdult: adult,
        );

    test('record carries no headers or saved-list fields', () {
      final record = AlgoliaCatalogIndex.recordFor(item())!;
      expect(record['adult'], isFalse);
      expect(record['objectID'], 'zm/anime/mal%3A52991');
      expect(record['itemId'], 'mal:52991');
      expect(jsonEncode(record), isNot(contains('secret')));
      expect(record.keys, isNot(contains('coverHeaders')));
    });

    test('adult and untitled items are never indexed', () {
      expect(AlgoliaCatalogIndex.recordFor(item(adult: true)), isNull);
      expect(AlgoliaCatalogIndex.recordFor(item(title: '  ')), isNull);
    });

    test('settings keep adult filter-only', () {
      final settings = AlgoliaCatalogIndex.settings();
      expect(
        settings['attributesForFaceting'],
        contains('filterOnly(adult)'),
      );
      expect(settings['searchableAttributes'], isNot(contains('adult')));
    });
  });
}
