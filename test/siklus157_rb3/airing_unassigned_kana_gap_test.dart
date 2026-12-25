import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus157 RB3 luna: title
// romaji/english atau description
// hadir string non-kosong non-adult
// memuat unassigned kana/bopomofo/
// hangul/enclosed gap U+3040 +
// U+3097-U+3098 + U+3100-U+3104 +
// U+3130 + U+318F + U+321F tampil
// mentah glyph hilang rusak senyap
// tanpa partial — grep 3040/3097/
// 3100/3130/318f/321f nol
// airing_service+test siklus*_rb3
// sebelum kode, Cn terverifikasi
// unicodedata luna (tetangga
// U+303F/U+3041/U+3096/U+3099/
// U+30FF/U+3105/U+312F/U+3131/
// U+318E/U+3190/U+321E/U+3220
// sah), probe AniList nyata segar
// 23 Des dari luna (header produksi
// AniListGraphql persis, query
// produksi, jendela
// 1797984000..1798588800):
// p1 50 hasNext=true last=100
// total=5000 perPage=50 adult=6
// format TV24/ONA12/TV_SHORT8/OVA6
// cover50 banner23 descStr49/null1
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
  test('unassigned kana/bopomofo/hangul gap utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u3040rusak'),
      _entry(2, english: 'Title\u3097 rusak'),
      _entry(3, description: 'Sinopsis\u3102rusak'),
      _entry(4, romaji: '\u3130Judul'),
      _entry(5, english: 'Title\u318f rusak'),
      _entry(6, description: 'Sinopsis\u321frusak'),
      _entry(7, romaji: 'Judul\u3098rusak'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 8);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin tetangga sah + emoji + private-use + NBSP '
      '+ soft-hyphen + english null/absen + adult tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0,
          romaji: 'Café\u00a0Judul 😀 \u3041\u3096\u30ff\u3105',
          english: 'Title 🎬 (2026) \u3131\u318e'),
      _entry(1,
          description:
              'Sinopsis\u00a0😀 café \uE000 soft\u00adhyphen '
              '\u303f\u3099\u312f\u3190\u321e\u3220'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\u3040', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
