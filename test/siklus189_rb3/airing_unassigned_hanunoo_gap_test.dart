import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus189 RB3 luna: title
// romaji/english atau description
// hadir string non-kosong non-adult
// memuat unassigned Hanunoo gap
// tampil mentah glyph hilang rusak
// senyap tanpa partial - grep
// hanunoo nol airing_service
// sebelum kode, Cn terverifikasi
// unicodedata 15.0.0 luna (9 gap
// U+1737-U+173F; tetangga sah
// U+1736 Po/U+1740 Lo
// dikecualikan eksplisit rentang
// persis), probe AniList nyata
// segar 24 Des dari luna (header
// produksi AniListGraphql persis,
// query produksi, jendela
// 1798038000..1798642800):
// p1 50 hasNext=true last=100
// total=5000 perPage=50 adult=6
// format TV23/ONA12/TV_SHORT9/
// OVA6 cover50 banner22 descStr49
// titleStr84 kelasTarget=0, p2 28
// hasNext=false last=2 total=78
// adult=0 format TV18/ONA10
// cover28 banner9 descStr28
// titleStr48 kelasTarget=0, p3 0
// hasNext=false last=3 total=100
// kelasTarget=0. Entri utuh,
// partial fail-closed saja,
// hasNext tidak diubah, request
// tidak ditambah. Tetangga sah/
// emoji/private-use/NBSP/soft-hyphen
// + english null/absen + adult
// ber-kelas tanpa partial baru.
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
  Object? description = 'Sinopsis',
  bool omitEnglish = false,
  bool adult = false,
}) =>
    {
      'episode': 3,
      'airingAt': 1798077600 + i * 60,
      'media': {
        'idMal': 3000 + i,
        'title': {
          'romaji': romaji == 'Romaji' ? 'Romaji$i' : romaji,
          if (!omitEnglish)
            'english': english == 'English' ? 'English$i' : english,
        },
        'coverImage': {'large': 'https://x/c.jpg'},
        'bannerImage': 'https://x/b.jpg',
        'description': description,
        'format': 'TV',
        'isAdult': adult,
      },
    };




void main() {
  test('unassigned Hanunoo gap utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u1737rusak'),
      _entry(2, english: 'Title\u1738 rusak'),
      _entry(3, description: 'Sinopsis\u1739rusak'),
      _entry(4, romaji: '\u173aJudul'),
      _entry(5, english: 'Title\u173b rusak'),
      _entry(6, description: 'Sinopsis\u173c rusak'),
      _entry(7, romaji: 'Judul\u173drusak2'),
      _entry(8, english: 'Title\u1737 rusak2'),
      _entry(9, description: 'Sinopsis\u173erusak'),
      _entry(10, romaji: 'Judul\u173frusak'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 11);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin tetangga sah + emoji + private-use + NBSP '
      '+ soft-hyphen + english null/absen + adult tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0,
          romaji: 'Caf\u00e9\u00a0Judul \u{1F600} '
              '\u1736\u1740\u1720\u1734',
          english: 'Title \u{1F3AC} (2026) '
              '\u1736\u1740\u1720\u1734'),
      _entry(1,
          description:
              'Sinopsis\u00a0\u{1F600} caf\u00e9 \uE000 soft\u00adhyphen '
              '\u1736\u1740\u1720\u1734'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\u1737', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
