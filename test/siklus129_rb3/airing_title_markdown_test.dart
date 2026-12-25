import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus129 RB3 luna: title romaji/
// english hadir string non-kosong
// non-adult memuat markdown
// (**bold**/[link](url)/~~strike~~/
// ~!spoiler!~/`code`) tampil mentah
// judul/altTitle rusak senyap tanpa
// partial — sekelas description
// markdown siklus127, title markup/
// entitas siklus125 belum markdown,
// query selalu meminta title plain,
// probe AniList nyata segar 23 Des
// dari luna (header produksi
// AniListGraphql, jendela
// 1797984000..1798588800): page1 50
// hasNext=true last=100 total=5000
// perPage=50 adult=6 format
// TV24/ONA12/TV_SHORT8/OVA6 cover50
// banner23 bannerNull27 descStr49/
// null1 titleStr86 titleMarkdown0,
// page2 30 hasNext=false last=2
// total=80 adult=0 format
// TV19/ONA9/TV_SHORT2 cover30
// banner9 bannerNull21 descStr30
// titleStr49 titleMarkdown0
// descWsEdge1, page3 0
// hasNext=false last=3 total=100.
// Entri tetap utuh judul apa adanya,
// partial fail-closed saja, request
// tidak ditambah. Title bintang/
// underscore telanjang + english
// null/absen pin lama tanpa partial
// baru, adult ber-markdown tetap
// dibuang SFW tanpa partial.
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
  Object? romaji,
  Object? english,
  bool omitEnglish = false,
  bool adult = false,
}) =>
    {
      'episode': 3,
      'airingAt': 1797991200 + i * 60,
      'media': {
        'idMal': 3000 + i,
        'title': {
          'romaji': romaji ?? 'Romaji$i',
          if (!omitEnglish) 'english': english ?? 'English$i',
        },
        'coverImage': {'large': 'https://x/c.jpg'},
        'bannerImage': 'https://x/b.jpg',
        'description': 'Sinopsis',
        'format': 'TV',
        'isAdult': adult,
      },
    };

void main() {
  test('title markdown utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, english: '**Bold** Title'),
      _entry(2, romaji: '[Link](https://x)'),
      _entry(3, english: '~~Strike~~'),
      _entry(4, romaji: '~!Spoiler!~'),
      _entry(5, english: '`Code`'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 6);
    expect(out.map((e) => e.title), contains('**Bold** Title'));
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin bintang telanjang + null/absen + adult tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0, english: 'Star * Title_2'),
      _entry(1, english: null),
      _entry(2, omitEnglish: true),
      _entry(3, english: '**Bold**', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 3);
    expect(svc.lastFetchPartial, isFalse);
  });
}
