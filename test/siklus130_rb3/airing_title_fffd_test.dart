import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus130 RB3 luna: title romaji/
// english hadir string non-kosong
// non-adult memuat U+FFFD
// replacement-char (mojibake/decode
// rusak) tampil mentah judul/altTitle
// rusak senyap tanpa partial —
// sekelas title control/format
// siklus123 yang tidak mencakup
// FFFD, query selalu meminta title
// plain, probe AniList nyata segar
// 23 Des dari luna (header produksi
// AniListGraphql, jendela
// 1797984000..1798588800): page1 50
// hasNext=true last=100 total=5000
// perPage=50 adult=6 format
// TV24/ONA12/TV_SHORT8/OVA6 cover50
// banner23 bannerNull27 descStr49/
// null1 titleStr86 titleFFFD0
// descFFFD0 titleMarkdown0, page2 30
// hasNext=false last=2 total=80
// adult=0 format TV19/ONA9/
// TV_SHORT2 cover30 banner9
// bannerNull21 descStr30 titleStr49
// titleFFFD0 descFFFD0, page3 0
// hasNext=false last=3 total=100.
// Entri tetap utuh judul apa adanya,
// partial fail-closed saja, request
// tidak ditambah. Title unicode/
// tanda-baca normal + english
// null/absen pin lama tanpa partial
// baru, adult ber-FFFD tetap dibuang
// SFW tanpa partial, description
// FFFD sisa berikutnya dinyatakan.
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
  test('title FFFD utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, english: 'Broken \uFFFD Title'),
      _entry(2, romaji: 'Romaji\uFFFD2'),
      _entry(3, english: 'Title\uFFFD'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(out.map((e) => e.title), contains('Broken \uFFFD Title'));
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin unicode normal + null/absen + adult tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0, english: 'Caf\u00E9 \u2603 Title-2'),
      _entry(1, english: null),
      _entry(2, omitEnglish: true),
      _entry(3, english: 'Broken \uFFFD', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 3);
    expect(svc.lastFetchPartial, isFalse);
  });
}
