import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus171 RB3 luna: title
// romaji/english atau description
// hadir string non-kosong non-adult
// memuat unassigned Gurmukhi gap
// tampil mentah glyph hilang rusak
// senyap tanpa partial - grep
// gurmukhi/0a00/0a04/0a77 nol
// airing_service sebelum kode, Cn
// terverifikasi unicodedata 15.0.0
// luna (gap persis U+0A00, U+0A04,
// U+0A0B-U+0A0E, U+0A11-U+0A12,
// U+0A29, U+0A31, U+0A34, U+0A37,
// U+0A3A-U+0A3B, U+0A3D,
// U+0A43-U+0A46, U+0A49-U+0A4A,
// U+0A4E-U+0A50, U+0A52-U+0A58,
// U+0A5D, U+0A5F-U+0A65,
// U+0A77-U+0A7F; tetangga sah mis.
// U+0A01/U+0A05/U+0A66/U+0A76
// dikecualikan eksplisit), probe
// AniList nyata segar 24 Des dari
// luna (header produksi
// AniListGraphql persis, query
// produksi, jendela
// 1797984000..1798588800):
// p1 50 hasNext=true last=100
// total=5000 perPage=50 adult=6
// format TV24/ONA12/TV_SHORT8/
// OVA6 cover50 banner23 descStr49
// titleStr86 kelasTarget=0, p2 31
// hasNext=false last=2 total=81
// adult=0 format TV19/ONA10/
// TV_SHORT2 cover31 banner10
// descStr31 titleStr51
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
  test('unassigned Gurmukhi gap utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u0a00rusak'),
      _entry(2, english: 'Title\u0a04 rusak'),
      _entry(3, description: 'Sinopsis\u0a0brusak'),
      _entry(4, romaji: '\u0a43Judul'),
      _entry(5, english: 'Title\u0a77 rusak'),
      _entry(6, description: 'Sinopsis\u0a5f rusak'),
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
          romaji: 'Caf\u00e9\u00a0Judul \u{1F600} \u0a01\u0a05\u0a66\u0a76',
          english: 'Title \u{1F3AC} (2026) \u0a01\u0a05\u0a66\u0a76'),
      _entry(1,
          description:
              'Sinopsis\u00a0\u{1F600} caf\u00e9 \uE000 soft\u00adhyphen '
              '\u0a01\u0a05\u0a66\u0a76'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\u0a00', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
