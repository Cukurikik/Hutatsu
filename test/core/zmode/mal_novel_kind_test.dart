// MAL has no novel endpoint: /manga/ranking answers for manga AND light
// novels, and only `media_type` says which came back. The old mapper stamped
// every item with the kind that was REQUESTED, so novel mode listed manga
// labelled as novels.

import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/zmode/mal_catalogue.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Map<String, dynamic> _node(
  EntityNumericId id,
  String title,
  String mediaType, {
  String? startDate,
  int? seasonYear,
  String? nsfw,
}) => {
  'node': {
    'id': id,
    'title': title,
    'media_type': mediaType,
    'main_picture': {'large': 'https://x/$id.jpg'},
    'start_date': ?startDate,
    if (seasonYear != null)
      'start_season': {'year': seasonYear, 'season': 'spring'},
    'nsfw': ?nsfw,
  },
};

void main() {
  late List<Map<String, dynamic>> lastQuery;

  MalCatalogue catalogue() {
    lastQuery = [];
    final dio = Dio()
      ..httpClientAdapter = _Adapter((q) {
        lastQuery.add(q);
        return {
          'data': [
            _node(EntityNumericId(1), 'A Manga', 'manga',
                startDate: '1997-07-22'),
            _node(EntityNumericId(2), 'A Light Novel', 'light_novel',
                seasonYear: 2010),
            _node(EntityNumericId(3), 'A Novel', 'novel'),
            _node(EntityNumericId(4), 'A Manhwa', 'manhwa'),
          ],
        };
      });
    return MalCatalogue(dio);
  }

  test('novel mode returns only novels', () async {
    final rows = await catalogue().home(ZKind.novel);

    final titles = rows.expand((r) => r.items).map((i) => i.title).toSet();
    expect(titles, {'A Light Novel', 'A Novel'});
    expect(titles, isNot(contains('A Manga')),
        reason: 'this is the bug: manga showing up under Novel');
  });

  test('manga mode returns no novels', () async {
    final rows = await catalogue().home(ZKind.manga);

    final titles = rows.expand((r) => r.items).map((i) => i.title).toSet();
    expect(titles, contains('A Manga'));
    expect(titles, isNot(contains('A Light Novel')));
  });

  test('items carry their real type, not the requested one', () async {
    final rows = await catalogue().home(ZKind.novel);
    final types = rows.expand((r) => r.items).map((i) => i.type).toSet();

    expect(types, {ProviderType.novel});
  });

  test('list rows carry the release year MAL states', () async {
    // Manga states it through start_date, start_season when present.
    final manga = await catalogue().search('a', ZKind.manga);
    expect(manga.first.title, 'A Manga');
    expect(manga.first.releaseYear, 1997);
    final novels = await catalogue().search('a', ZKind.novel);
    expect(
      novels.firstWhere((i) => i.title == 'A Light Novel').releaseYear,
      2010,
    );
    // And the fields are actually requested.
    expect(lastQuery.first['fields'], contains('start_season,start_date'));
  });

  test('list rows carry the nsfw adult mark, and ask for it', () async {
    final dio = Dio()
      ..httpClientAdapter = _Adapter((q) {
        lastQuery.add(q);
        return {
          'data': [
            _node(EntityNumericId(1), 'Gray', 'manga', nsfw: 'gray'),
            _node(EntityNumericId(2), 'Black', 'manga', nsfw: 'black'),
            _node(EntityNumericId(3), 'White', 'manga', nsfw: 'white'),
            _node(EntityNumericId(4), 'Unmarked', 'manga'),
            // Unknown / capitalised buckets fail closed: only the
            // exact 'white' spelling is safe, null stays unmarked.
            _node(EntityNumericId(5), 'Unknown', 'manga', nsfw: 'unknown'),
            _node(EntityNumericId(6), 'Capital', 'manga', nsfw: 'WHITE'),
            _node(EntityNumericId(7), 'GrayCap', 'manga', nsfw: 'Gray'),
          ],
        };
      });
    lastQuery = [];
    final rows = await MalCatalogue(dio).search('a', ZKind.manga);
    expect(rows.map((i) => i.isAdult), [
      true,
      true,
      false,
      false,
      true,
      true,
      true,
    ]);
    expect(lastQuery.first['fields'], contains('nsfw'));
  });

  test('detail carries the nsfw adult mark for enrich', () async {
    final dio = Dio()
      ..httpClientAdapter = _Adapter((q) {
        lastQuery.add(q);
        return {
          'id': 9,
          'title': 'Adult Detail',
          'media_type': 'manga',
          'nsfw': 'black',
          'start_date': '2020-01-01',
        };
      });
    lastQuery = [];
    final detail = await MalCatalogue(dio).detail(
      const ZCanonical(ZKind.manga, EntityId('mal:9')),
    );
    expect(detail.isAdult, isTrue);
    expect(lastQuery.first['fields'], contains('nsfw'));
  });

  test('a filtered kind asks for more than it needs', () async {
    await catalogue().home(ZKind.novel);

    // Roughly a third of a manga page is novels, so a page of 30 would leave
    // a row with about eight entries.
    expect(lastQuery.first['limit'], greaterThan(30));
  });
}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);
  final Map<String, dynamic> Function(Map<String, dynamic>) respond;

  @override
  Future<ResponseBody> fetch(RequestOptions options, _, _) async {
    final body = respond(Map<String, dynamic>.from(options.queryParameters));
    return ResponseBody.fromString(
      _encode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

String _encode(Object o) => const JsonEncoder().convert(o);
