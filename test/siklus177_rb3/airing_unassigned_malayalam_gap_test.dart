import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus177 RB3 luna: title
// romaji/english atau description
// hadir string non-kosong non-adult
// memuat unassigned Malayalam gap
// tampil mentah glyph hilang rusak
// senyap tanpa partial - grep
// malayalam nol airing_service
// sebelum kode, Cn terverifikasi
// unicodedata 15.0.0 luna (10 gap
// U+0D0D, U+0D11, U+0D45, U+0D49,
// U+0D50-U+0D53, U+0D64-U+0D65;
// tetangga sah U+0D00 Mn/U+0D05 Lo/
// U+0D0C Lo/U+0D0E Lo/U+0D44 Mn/
// U+0D46 Mc/U+0D4F So/U+0D54 Lo/
// U+0D63 Mn/U+0D66 Nd/U+0D7A Lo
// dikecualikan eksplisit rentang
// persis), probe AniList nyata
// segar 24 Des dari luna (header
// produksi AniListGraphql persis,
// query produksi, jendela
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
  test('unassigned Malayalam gap utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u0d0drusak'),
      _entry(2, english: 'Title\u0d11 rusak'),
      _entry(3, description: 'Sinopsis\u0d45rusak'),
      _entry(4, romaji: '\u0d49Judul'),
      _entry(5, english: 'Title\u0d50 rusak'),
      _entry(6, description: 'Sinopsis\u0d65 rusak'),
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
          romaji: 'Caf\u00e9\u00a0Judul \u{1F600} \u0d00\u0d05\u0d0c\u0d0e\u0d44\u0d46\u0d4f\u0d54\u0d63\u0d66\u0d7a',
          english: 'Title \u{1F3AC} (2026) \u0d00\u0d05\u0d0c\u0d0e\u0d44\u0d46\u0d4f\u0d54\u0d63\u0d66\u0d7a'),
      _entry(1,
          description:
              'Sinopsis\u00a0\u{1F600} caf\u00e9 \uE000 soft\u00adhyphen '
              '\u0d00\u0d05\u0d0c\u0d0e\u0d44\u0d46\u0d4f\u0d54\u0d63\u0d66\u0d7a'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\u0d0d', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
