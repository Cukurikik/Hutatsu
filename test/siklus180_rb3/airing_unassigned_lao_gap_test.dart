import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus180 RB3 luna: title
// romaji/english atau description
// hadir string non-kosong non-adult
// memuat unassigned Lao gap
// tampil mentah glyph hilang rusak
// senyap tanpa partial - grep
// lao nol airing_service
// sebelum kode, Cn terverifikasi
// unicodedata 15.0.0 luna (45 gap
// U+0E80, U+0E83, U+0E85, U+0E8B,
// U+0EA4, U+0EA6, U+0EBE-U+0EBF,
// U+0EC5, U+0EC7, U+0ECF,
// U+0EDA-U+0EDB, U+0EE0-U+0EFF;
// tetangga sah U+0E81 Lo/U+0E82
// Lo/U+0E84 Lo/U+0E86 Lo/U+0EC6
// Lm/U+0EC8 Mn/U+0ED0 Nd/U+0EDF
// Lo/U+0F00 Lo dikecualikan
// eksplisit rentang persis), probe
// AniList nyata segar 24 Des dari
// luna (header produksi
// AniListGraphql persis, query
// produksi, jendela
// 1798041600..1798646400):
// p1 50 hasNext=true last=100
// total=5000 perPage=50 adult=6
// format TV22/ONA13/TV_SHORT9/
// OVA6 cover50 banner21 descStr49
// titleStr83 kelasTarget=0, p2 26
// hasNext=false last=2 total=76
// adult=0 format TV16/ONA10
// cover26 banner8 descStr26
// titleStr45 kelasTarget=0, p3 0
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
  test('unassigned Lao gap utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u0e80rusak'),
      _entry(2, english: 'Title\u0e83 rusak'),
      _entry(3, description: 'Sinopsis\u0e85rusak'),
      _entry(4, romaji: '\u0e8bJudul'),
      _entry(5, english: 'Title\u0eff rusak'),
      _entry(6, description: 'Sinopsis\u0ee0 rusak'),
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
          romaji: 'Caf\u00e9\u00a0Judul \u{1F600} \u0e81\u0e82\u0e84\u0e86\u0ec6\u0ec8\u0ed0\u0edf\u0f00',
          english: 'Title \u{1F3AC} (2026) \u0e81\u0e82\u0e84\u0e86\u0ec6\u0ec8\u0ed0\u0edf\u0f00'),
      _entry(1,
          description:
              'Sinopsis\u00a0\u{1F600} caf\u00e9 \uE000 soft\u00adhyphen '
              '\u0e81\u0e82\u0e84\u0e86\u0ec6\u0ec8\u0ed0\u0edf\u0f00'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\u0e80', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
