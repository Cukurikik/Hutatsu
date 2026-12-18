import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/anime_catalog_seam.dart';

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.body, {this.statusCode = 200});

  final String body;
  final int statusCode;
  RequestOptions? lastRequest;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    lastRequest = options;
    return ResponseBody.fromString(
      body,
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _openGate = HutatsuCatalogGate(
  identityLoaded: true,
  kidsMode: false,
  incognito: false,
  adultContentEnabled: false,
);
const _adultGate = HutatsuCatalogGate(
  identityLoaded: true,
  kidsMode: false,
  incognito: false,
  adultContentEnabled: true,
);

String _kitsuBody() => jsonEncode({
      'data': [
        {
          'id': '1',
          'type': 'anime',
          'attributes': {
            'canonicalTitle': 'Safe Show',
            'ageRating': 'PG',
            'nsfw': false,
            'averageRating': '85.5',
            'episodeCount': 12,
            'startDate': '2024-04-01',
            'synopsis': 'A safe synopsis.',
          },
        },
        {
          'id': '2',
          'type': 'anime',
          'attributes': {
            'canonicalTitle': 'Adult Show',
            'ageRating': 'R18',
            'nsfw': true,
          },
        },
        {
          'id': '3',
          'type': 'anime',
          'attributes': {'canonicalTitle': 'Unknown Show'},
        },
      ],
    });

Map<String, dynamic> _jikanJson({String? rating = 'PG-13 - Teens 13 or older'}) {
  return {
    'mal_id': 52991,
    'url': 'https://example.invalid/anime/52991',
    'images': {
      'jpg': {'large_image_url': 'https://example.invalid/poster.jpg'},
    },
    'trailer': {'url': null},
    'title': 'Safe MAL Show',
    'title_synonyms': <String>[],
    'type': 'TV',
    'source': 'Manga',
    'episodes': 28,
    'status': 'Finished Airing',
    'airing': false,
    'aired': {'string': 'Oct 2023'},
    'rating': rating,
    'score': 9.28,
    'year': 2023,
    'synopsis': 'Synopsis.',
    'producers': <dynamic>[],
    'licensors': <dynamic>[],
    'studios': <dynamic>[],
    'genres': <dynamic>[],
    'explicit_genres': <dynamic>[],
    'themes': <dynamic>[],
    'demographics': <dynamic>[],
  };
}

void main() {
  group('searchKitsu', () {
    test('gate tertutup tidak menyentuh network', () async {
      final adapter = _FakeAdapter(_kitsuBody());
      final seam = HutatsuAnimeCatalogSeam(
        dio: Dio()..httpClientAdapter = adapter,
      );
      for (final gate in const [
        HutatsuCatalogGate(
          identityLoaded: false,
          kidsMode: false,
          incognito: false,
          adultContentEnabled: true,
        ),
        HutatsuCatalogGate(
          identityLoaded: true,
          kidsMode: true,
          incognito: false,
          adultContentEnabled: true,
        ),
        HutatsuCatalogGate(
          identityLoaded: true,
          kidsMode: false,
          incognito: true,
          adultContentEnabled: true,
        ),
      ]) {
        final outcome = await seam.searchKitsu(gate: gate, query: 'safe');
        expect(outcome.status, HutatsuCatalogStatus.blockedByGate);
        expect(outcome.items, isEmpty);
      }
      expect(adapter.calls, 0);
    });

    test('query kosong/terlalu panjang ditolak tanpa network', () async {
      final adapter = _FakeAdapter(_kitsuBody());
      final seam = HutatsuAnimeCatalogSeam(
        dio: Dio()..httpClientAdapter = adapter,
      );
      expect(
        (await seam.searchKitsu(gate: _openGate, query: '   ')).status,
        HutatsuCatalogStatus.invalidInput,
      );
      expect(
        (await seam.searchKitsu(gate: _openGate, query: 'x' * 121)).status,
        HutatsuCatalogStatus.invalidInput,
      );
      expect(adapter.calls, 0);
    });

    test('tanpa toggle 18+ hanya item aman yang lolos, tanpa kredensial',
        () async {
      final adapter = _FakeAdapter(_kitsuBody());
      final dio = Dio()..httpClientAdapter = adapter;
      dio.options.headers['Authorization'] = 'Bearer should-not-leak';
      final seam = HutatsuAnimeCatalogSeam(dio: dio);
      final outcome = await seam.searchKitsu(gate: _openGate, query: 'show');
      expect(outcome.status, HutatsuCatalogStatus.ok);
      expect(outcome.items.map((item) => item.title), ['Safe Show']);
      expect(outcome.items.single.source, 'kitsu');
      expect(outcome.items.single.score, 8.55);
      expect(outcome.items.single.year, 2024);
      final request = adapter.lastRequest!;
      expect(request.uri.host, 'kitsu.io');
      expect(request.headers.containsKey('Authorization'), isFalse);
      expect(
        request.queryParameters.values.join(','),
        contains('G,PG'),
      );
    });

    test('toggle 18+ meloloskan dewasa dan rating tak diketahui', () async {
      final adapter = _FakeAdapter(_kitsuBody());
      final seam = HutatsuAnimeCatalogSeam(
        dio: Dio()..httpClientAdapter = adapter,
      );
      final outcome = await seam.searchKitsu(gate: _adultGate, query: 'show');
      expect(outcome.status, HutatsuCatalogStatus.ok);
      expect(outcome.items, hasLength(3));
      expect(
        outcome.items.firstWhere((item) => item.id == 2).isAdult,
        isTrue,
      );
    });

    test('429 dilaporkan jujur sebagai rateLimited', () async {
      final adapter = _FakeAdapter('{}', statusCode: 429);
      final seam = HutatsuAnimeCatalogSeam(
        dio: Dio()..httpClientAdapter = adapter,
      );
      final outcome = await seam.searchKitsu(gate: _openGate, query: 'show');
      expect(outcome.status, HutatsuCatalogStatus.rateLimited);
      expect(adapter.calls, 1);
    });

    test('respons melebihi cap ditolak', () async {
      final big = jsonEncode({
        'data': [
          {
            'id': '1',
            'type': 'anime',
            'attributes': {
              'canonicalTitle': 'Big',
              'ageRating': 'G',
              'nsfw': false,
              'synopsis': 'x' * (HutatsuAnimeCatalogSeam.maxResponseBytes + 1),
            },
          },
        ],
      });
      final adapter = _FakeAdapter(big);
      final seam = HutatsuAnimeCatalogSeam(
        dio: Dio()..httpClientAdapter = adapter,
      );
      final outcome = await seam.searchKitsu(gate: _openGate, query: 'big');
      expect(outcome.status, HutatsuCatalogStatus.failed);
      expect(outcome.items, isEmpty);
    });
  });

  group('parseJikanAnime', () {
    final seam = HutatsuAnimeCatalogSeam(
      dio: Dio()..httpClientAdapter = _FakeAdapter('{}'),
    );

    test('entri aman terparse tanpa memutasi masukan', () {
      final json = _jikanJson();
      final outcome = seam.parseJikanAnime(gate: _openGate, json: json);
      expect(outcome.status, HutatsuCatalogStatus.ok);
      expect(outcome.items.single.source, 'jikan');
      expect(outcome.items.single.id, 52991);
      expect(outcome.items.single.score, 9.28);
      expect(json.containsKey('image_url'), isFalse);
    });

    test('rating dewasa dan tak diketahui tertahan tanpa toggle 18+', () {
      expect(
        seam
            .parseJikanAnime(
              gate: _openGate,
              json: _jikanJson(rating: 'Rx - Hentai'),
            )
            .status,
        HutatsuCatalogStatus.blockedByGate,
      );
      expect(
        seam.parseJikanAnime(gate: _openGate, json: _jikanJson(rating: null)).status,
        HutatsuCatalogStatus.blockedByGate,
      );
      expect(
        seam
            .parseJikanAnime(
              gate: _adultGate,
              json: _jikanJson(rating: 'Rx - Hentai'),
            )
            .items
            .single
            .isAdult,
        isTrue,
      );
    });

    test('gate Kids/incognito/identitas menutup parsing', () {
      const gate = HutatsuCatalogGate(
        identityLoaded: true,
        kidsMode: true,
        incognito: false,
        adultContentEnabled: true,
      );
      expect(
        seam.parseJikanAnime(gate: gate, json: _jikanJson()).status,
        HutatsuCatalogStatus.blockedByGate,
      );
    });

    test('bentuk JSON rusak ditolak jujur, bukan crash', () {
      expect(
        seam.parseJikanAnime(gate: _openGate, json: {'mal_id': 1}).status,
        HutatsuCatalogStatus.invalidInput,
      );
    });
  });
}
