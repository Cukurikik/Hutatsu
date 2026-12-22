import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/episode.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Round 25: extension types for ID/URL fields. The compile-time half of
// the guarantee (a SourceId cannot be passed where a ShowUrl is expected,
// a raw String cannot be passed where a SourceId is expected) is proven
// by `flutter analyze` over the whole migrated tree; these tests pin the
// runtime half: values are the raw String/int, so disk and wire formats
// are byte-identical to before the migration.
void main() {
  group('construction and unwrap', () {
    test('wrapped value is the raw string at runtime', () {
      const sourceId = SourceId('aniyomi:123');
      expect(sourceId.value, 'aniyomi:123');
      expect(sourceId, 'aniyomi:123');
      expect(sourceId.hashCode, 'aniyomi:123'.hashCode);
      final Object rawSource = sourceId;
      expect(rawSource is String, isTrue);
      expect(sourceId.runtimeType, String);
      expect(sourceId.length, 11);
      expect('$sourceId', 'aniyomi:123');
    });

    test('wrapped int id is the raw int at runtime', () {
      const malId = MalId(5114);
      expect(malId.value, 5114);
      expect(malId, 5114);
      final Object rawMal = malId;
      expect(rawMal is int, isTrue);
      expect(malId.runtimeType, int);
      expect(malId + 1, 5115);
    });

    test('fromNullable maps null to null and wraps otherwise', () {
      expect(SourceId.fromNullable(null), isNull);
      expect(SourceId.fromNullable('x'), 'x');
      expect(MalId.fromNullable(null), isNull);
      expect(MalId.fromNullable(7), 7);
    });

    test('operator + keeps the role (concat and increment)', () {
      expect(const ShowUrl('https://e.test') + '/ep/1',
          'https://e.test/ep/1');
      var sessionId = const SessionId(1);
      sessionId++;
      expect(sessionId, 2);
    });

    test('typed values work as map keys and set members by raw value', () {
      final bySource = <SourceId, int>{const SourceId('a'): 1};
      expect(bySource[const SourceId('a')], 1);
      expect(<String>{const SourceId('a')}.contains('a'), isTrue);
      expect(<SourceId>{const SourceId('a')}.contains(const SourceId('a')),
          isTrue);
    });
  });

  group('wire and disk formats are unchanged', () {
    test('jsonEncode of typed values is identical to raw values', () {
      final typed = jsonEncode({
        'sourceId': const SourceId('src-1'),
        'showUrl': const ShowUrl('https://e.test/show'),
        'malId': const MalId(5114),
        'profileId': ProfileId.fromNullable(null),
      });
      final raw = jsonEncode({
        'sourceId': 'src-1',
        'showUrl': 'https://e.test/show',
        'malId': 5114,
        'profileId': null,
      });
      expect(typed, raw);
    });

    test('MediaItem JSON round-trip keeps raw keys and values', () {
      final raw = <String, dynamic>{
        'id': 'show-1',
        'title': 'Example',
        'englishTitle': null,
        'cover': 'https://e.test/cover.jpg',
        'coverHeaders': null,
        'banner': null,
        'url': 'https://e.test/show-1',
        'type': 'anime',
        'sourceId': 'src-1',
        'dubBadge': null,
        'subCount': null,
        'dubCount': null,
        'malId': 5114,
        'anilistId': 16498,
        'tmdbId': 1396,
        'tmdbIsTv': true,
        'imdbId': 'tt0903747',
        'savedFrom': null,
        'savedAtMs': null,
        'releaseYear': null,
        'genres': <String>[],
        'status': null,
        'score': null,
        'isAdult': false,
      };
      final item = MediaItem.fromJson(raw);
      expect(item.id, 'show-1');
      expect(item.sourceId, 'src-1');
      expect(item.url, 'https://e.test/show-1');
      expect(item.cover, 'https://e.test/cover.jpg');
      expect(item.malId, 5114);
      expect(item.imdbId, 'tt0903747');
      // The raw row predates releaseYear (Koleksi Cerdas v2) and
      // tags/creators (AY11): it reads as unknown year with no
      // tags/creators, and writing it back adds exactly those
      // new keys (null year, empty lists) — nothing else moves.
      expect(item.releaseYear, isNull);
      expect(item.tags, isEmpty);
      expect(item.creators, isEmpty);
      final written = <String, dynamic>{};
      for (final e in raw.entries) {
        if (e.key == 'isAdult') written['releaseYear'] = null;
        written[e.key] = e.value;
        if (e.key == 'genres') {
          written['tags'] = <String>[];
          written['creators'] = <String>[];
        }
      }
      expect(item.toJson(), written);
      expect(jsonEncode(item.toJson()), jsonEncode(written));
    });

    test('Episode JSON round-trip keeps raw keys and values', () {
      final raw = <String, dynamic>{
        'id': 'ep-1',
        'title': 'Episode 1',
        'number': 1.0,
        'url': 'https://e.test/ep-1',
        'date': null,
        'thumbnail': 'https://e.test/thumb.jpg',
        'filler': false,
      };
      final episode = Episode.fromJson(raw);
      expect(episode.id, 'ep-1');
      expect(episode.url, 'https://e.test/ep-1');
      expect(episode.thumbnail, 'https://e.test/thumb.jpg');
      expect(episode.toJson(), raw);
    });

    test('tracker ids spelled as JSON doubles still read as ints', () {
      // Pre-extension-type generated code cast these via `(num?)?.toInt()`;
      // a JS provider payload spelling an id `5114.0` must not throw.
      final item = MediaItem.fromJson(<String, dynamic>{
        'id': 'show-3',
        'title': 'Double ids',
        'url': 'https://e.test/show-3',
        'type': 'anime',
        'sourceId': 'src-3',
        'malId': 5114.0,
        'anilistId': 16498.0,
        'tmdbId': 1396.0,
      });
      expect(item.malId, 5114);
      expect(item.anilistId, 16498);
      expect(item.tmdbId, 1396);
      expect(item.toJson()['malId'], 5114);

      final detail = MediaDetail.fromJson(<String, dynamic>{
        'id': 'show-3',
        'title': 'Double ids',
        'url': 'https://e.test/show-3',
        'type': 'anime',
        'sourceId': 'src-3',
        'malId': 5114.0,
        'tmdbId': 1396.0,
      });
      expect(detail.malId, 5114);
      expect(detail.tmdbId, 1396);
    });

    test('typed constructor values serialize to the raw map', () {
      const item = MediaItem(
        id: EntityId('show-2'),
        title: 'Typed',
        url: WebUrl('https://e.test/show-2'),
        type: ProviderType.manga,
        sourceId: SourceId('src-2'),
        malId: MalId(1),
      );
      final json = item.toJson();
      expect(json['id'], 'show-2');
      expect(json['url'], 'https://e.test/show-2');
      expect(json['sourceId'], 'src-2');
      expect(json['malId'], 1);
      expect(json['type'], 'manga');
    });
  });
}
