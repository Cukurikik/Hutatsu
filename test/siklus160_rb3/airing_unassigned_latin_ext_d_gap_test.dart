import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus160 RB3 luna: title
// romaji/english atau description
// hadir string non-kosong non-adult
// memuat unassigned Latin
// Extended-D gap U+A7CB-U+A7CF/
// U+A7D2/U+A7D4/U+A7DA-U+A7F1
// tampil mentah glyph hilang rusak
// senyap tanpa partial - grep
// a7cb/a7d2 nol airing_service+
// test siklus*_rb3 sebelum kode, Cn
// terverifikasi unicodedata 15.0.0
// luna (tetangga U+A7CA Ll/U+A7D0
// Lu/U+A7D1 Ll/U+A7D3 Ll/U+A7D5
// Ll/U+A7D9 Ll/U+A7F2 Lm sah),
// probe AniList nyata segar 23 Des
// dari luna (header produksi
// AniListGraphql persis, query
// produksi, jendela
// 1797984000..1798588800):
// p1 50 hasNext=true last=100
// total=5000 perPage=50 adult=6
// format TV24/ONA12/TV_SHORT8/OVA6
// cover50 banner23 descStr49
// titleStr86 kelasTarget=0, p2 31
// hasNext=false last=2 total=81
// adult=0 format TV19/ONA10/
// TV_SHORT2 cover31 banner10
// descStr31 titleStr51 kelasTarget=0,
// p3 0 hasNext=false last=3
// total=100 kelasTarget=0. Entri
// utuh, partial fail-closed saja,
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
      'airingAt': 1797991200 + i * 60,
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
  test('unassigned Latin Extended-D gap utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\ua7cbrusak'),
      _entry(2, english: 'Title\ua7d2 rusak'),
      _entry(3, description: 'Sinopsis\ua7f1rusak'),
      _entry(4, romaji: '\ua7d4Judul'),
      _entry(5, english: 'Title\ua7da rusak'),
      _entry(6, description: 'Sinopsis\ua7cfrusak'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 7);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin tetangga sah + emoji + private-use + NBSP '
      '+ soft-hyphen + english null/absen + adult tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0,
          romaji: 'Café\u00a0Judul 😀 \ua7ca\ua7d0\ua7d1\ua7d3\ua7d5\ua7d9\ua7f2',
          english: 'Title 🎬 (2026) \ua7ca\ua7d0\ua7d1\ua7d3\ua7d5\ua7d9\ua7f2'),
      _entry(1,
          description:
              'Sinopsis\u00a0😀 café \uE000 soft\u00adhyphen '
              '\ua7ca\ua7d0\ua7d1\ua7d3\ua7d5\ua7d9\ua7f2'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\ua7cb', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
