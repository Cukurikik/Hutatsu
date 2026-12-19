// Audit Skills B2 sisa — permukaan metadata Jikan/Kitsu baca-saja.
// Payloads are trimmed copies of the public response shapes (Jikan v4
// search, Kitsu JSON:API search); no live network in tests.
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/jikan_kitsu_metadata.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final ({int status, Object? body}) Function(Uri uri) respond;
  final seen = <Uri>[];

  @override
  Future<ResponseBody> fetch(RequestOptions o, _, _) async {
    seen.add(o.uri);
    final r = respond(o.uri);
    return ResponseBody.fromString(
      jsonEncode(r.body ?? const <String, dynamic>{}),
      r.status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio _dio(_Adapter adapter) => Dio()..httpClientAdapter = adapter;

const _jikanCowboy = {
  'data': [
    {
      'mal_id': 1,
      'title': 'Cowboy Bebop',
      'title_english': 'Cowboy Bebop',
      'synopsis': 'Bounty hunters in space.',
      'score': 8.75,
      'episodes': 26,
      'year': 1998,
      'rating': 'R - 17+ (violence & profanity)',
      'images': {
        'jpg': {'large_image_url': 'https://cdn.myanimelist.net/bebop.jpg'},
      },
      'genres': [
        {'name': 'Action'},
        {'name': 'Sci-Fi'},
      ],
    },
  ],
};

const _kitsuCowboy = {
  'data': [
    {
      'id': '1',
      'type': 'anime',
      'attributes': {
        'canonicalTitle': 'Cowboy Bebop',
        'titles': {'en': 'Cowboy Bebop', 'en_jp': 'Cowboy Bebop'},
        'synopsis': 'Bounty hunters in space.',
        'averageRating': '82.27',
        'episodeCount': 26,
        'startDate': '1998-04-03',
        'nsfw': false,
        'posterImage': {'large': 'https://media.kitsu.app/bebop.jpg'},
      },
    },
  ],
};

void main() {
  group('parsers', () {
    test('jikan summary is sanitised and score normalised', () {
      final items = JikanKitsuMetadataClient.parseJikanSearch(_jikanCowboy);
      expect(items, hasLength(1));
      final item = items.single;
      expect(item.source, AnimeMetadataSource.jikan);
      expect(item.malId, 1);
      expect(item.scorePercent, closeTo(87.5, 0.001));
      expect(item.year, 1998);
      expect(item.genres, ['Action', 'Sci-Fi']);
      expect(item.isAdult, isFalse);
    });

    test('jikan hostile fields degrade instead of leaking', () {
      final items = JikanKitsuMetadataClient.parseJikanSearch({
        'data': [
          {
            'mal_id': 2,
            'title': 'x' * 500,
            'score': 99,
            'episodes': -3,
            'year': 1200,
            'images': {
              'jpg': {'large_image_url': 'http://evil.example/a.jpg'},
            },
          },
          {'mal_id': 'nope', 'title': 'Bad id'},
          {'mal_id': 2, 'title': 'Dupe'},
          'garbage',
        ],
      });
      expect(items, hasLength(1));
      expect(items.single.title.length, 200);
      expect(items.single.scorePercent, isNull);
      expect(items.single.episodes, isNull);
      expect(items.single.year, isNull);
      expect(items.single.coverUrl, isNull);
    });

    test('jikan adult rating and genre are flagged', () {
      final items = JikanKitsuMetadataClient.parseJikanSearch({
        'data': [
          {'mal_id': 3, 'title': 'A', 'rating': 'Rx - Hentai'},
          {
            'mal_id': 4,
            'title': 'B',
            'genres': [
              {'name': 'Hentai'},
            ],
          },
        ],
      });
      expect(items.map((e) => e.isAdult), [true, true]);
    });

    test('kitsu JSON:API summary parses string rating', () {
      final items = JikanKitsuMetadataClient.parseKitsuSearch(_kitsuCowboy);
      expect(items, hasLength(1));
      final item = items.single;
      expect(item.source, AnimeMetadataSource.kitsu);
      expect(item.malId, isNull);
      expect(item.scorePercent, closeTo(82.27, 0.001));
      expect(item.year, 1998);
      expect(item.coverUrl, 'https://media.kitsu.app/bebop.jpg');
    });

    test('kitsu wrong type and nsfw are handled', () {
      final items = JikanKitsuMetadataClient.parseKitsuSearch({
        'data': [
          {
            'id': '9',
            'type': 'manga',
            'attributes': {'canonicalTitle': 'Manga'},
          },
          {
            'id': '10',
            'type': 'anime',
            'attributes': {'canonicalTitle': 'Adult', 'nsfw': true},
          },
        ],
      });
      expect(items, hasLength(1));
      expect(items.single.isAdult, isTrue);
    });

    test('non-map bodies parse to empty', () {
      expect(JikanKitsuMetadataClient.parseJikanSearch(null), isEmpty);
      expect(JikanKitsuMetadataClient.parseKitsuSearch('x'), isEmpty);
      expect(
        JikanKitsuMetadataClient.parseJikanSearch({'data': 'x'}),
        isEmpty,
      );
    });
  });

  group('client', () {
    test('closed gate means no request at all', () async {
      final adapter = _Adapter((_) => (status: 200, body: _jikanCowboy));
      final client = JikanKitsuMetadataClient(
        _dio(adapter),
        gate: () => false,
      );
      expect(await client.searchAnime('Cowboy Bebop'), isEmpty);
      expect(adapter.seen, isEmpty);
    });

    test('no gate supplied fails closed', () async {
      final adapter = _Adapter((_) => (status: 200, body: _jikanCowboy));
      final client = JikanKitsuMetadataClient(_dio(adapter));
      expect(await client.searchAnime('Cowboy Bebop'), isEmpty);
      expect(adapter.seen, isEmpty);
    });

    test('jikan hit asks sfw and does not call kitsu', () async {
      final adapter = _Adapter((_) => (status: 200, body: _jikanCowboy));
      final client = JikanKitsuMetadataClient(_dio(adapter), gate: () => true);
      final items = await client.searchAnime('Cowboy Bebop');
      expect(items.single.malId, 1);
      expect(adapter.seen, hasLength(1));
      expect(adapter.seen.single.host, 'api.jikan.moe');
      expect(adapter.seen.single.queryParameters['sfw'], 'true');
    });

    test('jikan failure falls back to kitsu', () async {
      final adapter = _Adapter(
        (uri) => uri.host == 'api.jikan.moe'
            ? (status: 500, body: null)
            : (status: 200, body: _kitsuCowboy),
      );
      final client = JikanKitsuMetadataClient(_dio(adapter), gate: () => true);
      final items = await client.searchAnime('Cowboy Bebop');
      expect(items.single.source, AnimeMetadataSource.kitsu);
      expect(adapter.seen.map((u) => u.host), ['api.jikan.moe', 'kitsu.app']);
      expect(
        adapter.seen.last.queryParameters['filter[text]'],
        'Cowboy Bebop',
      );
    });

    test('adult results are dropped unless explicitly allowed', () async {
      final adult = {
        'data': [
          {'mal_id': 3, 'title': 'Adult', 'rating': 'Rx - Hentai'},
        ],
      };
      final adapter = _Adapter(
        (uri) => uri.host == 'api.jikan.moe'
            ? (status: 200, body: adult)
            : (status: 200, body: {'data': []}),
      );
      final client = JikanKitsuMetadataClient(_dio(adapter), gate: () => true);
      expect(await client.searchAnime('Adult'), isEmpty);
      final allowed = await client.searchAnime('Adult', allowAdult: true);
      expect(allowed.single.isAdult, isTrue);
    });

    test('answers are cached, empty answers only briefly', () async {
      var now = DateTime(2026, 12, 19, 12);
      final adapter = _Adapter((_) => (status: 200, body: _jikanCowboy));
      final client = JikanKitsuMetadataClient(
        _dio(adapter),
        gate: () => true,
        now: () => now,
      );
      await client.searchAnime('Cowboy Bebop');
      await client.searchAnime('cowboy bebop');
      expect(adapter.seen, hasLength(1));
      now = now.add(const Duration(hours: 7));
      await client.searchAnime('Cowboy Bebop');
      expect(adapter.seen, hasLength(2));
    });

    test('429 cools jikan down instead of retrying it', () async {
      final adapter = _Adapter(
        (uri) => uri.host == 'api.jikan.moe'
            ? (status: 429, body: null)
            : (status: 200, body: _kitsuCowboy),
      );
      final client = JikanKitsuMetadataClient(_dio(adapter), gate: () => true);
      await client.searchAnime('Cowboy Bebop');
      await client.searchAnime('Trigun');
      final jikanCalls = adapter.seen
          .where((u) => u.host == 'api.jikan.moe')
          .length;
      expect(jikanCalls, 1);
    });

    test('gate closing mid-flight discards the answer', () async {
      var open = true;
      final adapter = _Adapter((_) {
        open = false;
        return (status: 200, body: _jikanCowboy);
      });
      final client = JikanKitsuMetadataClient(
        _dio(adapter),
        gate: () => open,
      );
      expect(await client.searchAnime('Cowboy Bebop'), isEmpty);
    });
  });

  group('confident MAL id', () {
    AnimeMetadataSummary summary(int malId, String title, int? year) =>
        AnimeMetadataSummary(
          source: AnimeMetadataSource.jikan,
          externalId: '$malId',
          malId: malId,
          title: title,
          year: year,
        );

    test('exact title plus year within one resolves', () {
      expect(
        JikanKitsuMetadataClient.pickConfidentMalId('Cowboy Bebop', 1999, [
          summary(1, 'Cowboy Bebop', 1998),
          summary(2, 'Cowboy Bebop: The Movie', 2001),
        ]),
        1,
      );
    });

    test('prefix-only and wrong-year matches never resolve', () {
      expect(
        JikanKitsuMetadataClient.pickConfidentMalId('Monster', 2004, [
          summary(19, 'Monster Musume', 2015),
        ]),
        isNull,
      );
      expect(
        JikanKitsuMetadataClient.pickConfidentMalId('Cowboy Bebop', 2010, [
          summary(1, 'Cowboy Bebop', 1998),
        ]),
        isNull,
      );
    });

    test('without year, ambiguous exact matches do not resolve', () {
      expect(
        JikanKitsuMetadataClient.pickConfidentMalId('Hunter x Hunter', null, [
          summary(136, 'Hunter x Hunter', 1999),
          summary(11061, 'Hunter x Hunter', 2011),
        ]),
        isNull,
      );
      expect(
        JikanKitsuMetadataClient.pickConfidentMalId('Trigun', null, [
          summary(6, 'Trigun', 1998),
        ]),
        6,
      );
    });
  });
}
