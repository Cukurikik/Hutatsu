import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus123 RB3 luna: media.title.romaji/
// english hadir string non-kosong non-adult
// tapi memuat karakter kontrol C0/DEL atau
// zero-width/bidi format sebelumnya degrade
// judul/altTitle rusak senyap tanpa partial
// — query selalu meminta
// title { romaji english }, probe AniList
// nyata segar 23 Des dari luna (header
// produksi AniListGraphql, jendela
// 1797984000..1798588800): page1 50
// hasNext=true last=100 total=5000
// perPage=50 adult=6 format TV24/ONA12/
// TV_SHORT8/OVA6 romaji str50 english
// str36/null14 ctrl0/zwbidi0/dblspace0/
// htmltag0/tabnl0 desc str49/null1 cover
// str50 banner str23/null27, page2 30
// hasNext=false last=2 total=80 adult=0
// format TV19/ONA9/TV_SHORT2 romaji str30
// english str19/null11 anomali0 desc str30
// cover str30 banner str9/null21, page3 0
// last=3 total=100. Entri tetap utuh judul
// apa adanya, partial fail-closed saja,
// request tidak ditambah. Null/absen pin
// siklus116 tanpa partial baru, title
// unicode/punct normal utuh, adult
// ber-kontrol tetap dibuang SFW tanpa
// partial.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.entries);
  final List<Map<String, Object?>> entries;
  final requested = <int>[];

  @override
  void close({bool force = false}) {}

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<List<int>>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final vars = (options.data as Map)['variables'] as Map;
    final page = vars['page'] as int;
    requested.add(page);
    final body = {
      'data': {
        'Page': {
          'pageInfo': {
            'hasNextPage': false,
            'currentPage': page,
            'lastPage': 1,
            'total': entries.length,
            'perPage': 50,
          },
          'airingSchedules': entries,
        },
      },
    };
    return ResponseBody.fromString(
      jsonEncode(body),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

Map<String, Object?> _entry(
  int i, {
  Object? romaji = 'Romaji',
  Object? english = 'English',
  bool adult = false,
  bool omitEnglish = false,
}) =>
    {
      'episode': 3,
      'airingAt': 1797991200 + i * 60,
      'media': {
        'idMal': 3000 + i,
        'title': {
          'romaji': romaji,
          if (!omitEnglish) 'english': english,
        },
        'coverImage': {'large': 'https://x/c.jpg'},
        'bannerImage': 'https://x/b.jpg',
        'description': 'Sinopsis',
        'format': 'TV',
        'isAdult': adult,
      },
    };

void main() {
  test('title kontrol/format tak-terlihat utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, english: 'Eng\u0001lish'),
      _entry(2, romaji: 'Roma\u200bji', english: null),
      _entry(3, romaji: 'Romaji\u202e', english: 'English\u007f'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(out.map((e) => e.title), contains('English'));
    expect(out.map((e) => e.title), contains('Eng\u0001lish'));
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin unicode/punct + null/absen + adult tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0, romaji: 'アニメ 2!', english: 'English: Part 3'),
      _entry(1, english: null),
      _entry(2, omitEnglish: true),
      _entry(3,
          romaji: 'Roma\u0001ji', english: 'Eng\u200blish', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 3);
    expect(svc.lastFetchPartial, isFalse);
  });
}
