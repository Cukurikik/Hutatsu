import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus161 RB3 luna: title
// romaji/english atau description
// hadir string non-kosong non-adult
// memuat unassigned Greek gap
// U+0378-U+0383/U+038B/U+038D/
// U+03A2 tampil mentah glyph
// hilang rusak senyap tanpa
// partial - grep 0378/03a2 nol
// airing_service+test siklus*_rb3
// sebelum kode, Cn terverifikasi
// unicodedata 15.0.0 luna
// (tetangga U+0377 Ll/U+0384 Sk/
// U+038A Lu/U+038C Lu/U+038E Lu/
// U+03A1 Lu/U+03A3 Lu sah),
// probe AniList nyata segar 24 Des
// dari luna (header produksi
// AniListGraphql persis, query
// produksi, jendela
// 1798038000..1798642800):
// p1 50 hasNext=true last=100
// total=5000 perPage=50 adult=6
// format TV23/ONA12/TV_SHORT9/OVA6
// cover50 banner22 descStr49
// titleStr84 kelasTarget=0, p2 28
// hasNext=false last=2 total=78
// adult=0 format TV18/ONA10 cover28
// banner9 descStr28 titleStr48
// kelasTarget=0, p3 0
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
  test('unassigned Greek gap utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u0378rusak'),
      _entry(2, english: 'Title\u0383 rusak'),
      _entry(3, description: 'Sinopsis\u03a2rusak'),
      _entry(4, romaji: '\u038bJudul'),
      _entry(5, english: 'Title\u038d rusak'),
      _entry(6, description: 'Sinopsis\u0380rusak'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 7);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin tetangga sah + emoji + private-use + NBSP '
      '+ soft-hyphen + english null/absen + adult tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0,
          romaji: 'Café\u00a0Judul 😀 \u0377\u0384\u038a\u038c\u038e\u03a1\u03a3',
          english: 'Title 🎬 (2026) \u0377\u0384\u038a\u038c\u038e\u03a1\u03a3'),
      _entry(1,
          description:
              'Sinopsis\u00a0😀 café \uE000 soft\u00adhyphen '
              '\u0377\u0384\u038a\u038c\u038e\u03a1\u03a3'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\u0378', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
