import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus172 RB3 luna: title
// romaji/english atau description
// hadir string non-kosong non-adult
// memuat unassigned Gujarati gap
// tampil mentah glyph hilang rusak
// senyap tanpa partial - grep
// gujarati/0a80/0a84/0af2 nol
// airing_service sebelum kode, Cn
// terverifikasi unicodedata 15.0.0
// luna (gap persis U+0A80, U+0A84,
// U+0A8E, U+0A92, U+0AA9, U+0AB1,
// U+0AB4, U+0ABA-U+0ABB, U+0AC6,
// U+0ACA, U+0ACE-U+0ACF,
// U+0AD1-U+0ADF, U+0AE4-U+0AE5,
// U+0AF2-U+0AF8; tetangga sah mis.
// U+0A81/U+0AE6/U+0AF1/U+0AF9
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
  test('unassigned Gujarati gap utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u0a80rusak'),
      _entry(2, english: 'Title\u0a84 rusak'),
      _entry(3, description: 'Sinopsis\u0a8erusak'),
      _entry(4, romaji: '\u0ad1Judul'),
      _entry(5, english: 'Title\u0af2 rusak'),
      _entry(6, description: 'Sinopsis\u0aba rusak'),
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
          romaji: 'Caf\u00e9\u00a0Judul \u{1F600} \u0a81\u0ae6\u0af1\u0af9',
          english: 'Title \u{1F3AC} (2026) \u0a81\u0ae6\u0af1\u0af9'),
      _entry(1,
          description:
              'Sinopsis\u00a0\u{1F600} caf\u00e9 \uE000 soft\u00adhyphen '
              '\u0a81\u0ae6\u0af1\u0af9'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\u0a80', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
