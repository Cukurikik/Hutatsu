import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus178 RB3 luna: title
// romaji/english atau description
// hadir string non-kosong non-adult
// memuat unassigned Sinhala gap
// tampil mentah glyph hilang rusak
// senyap tanpa partial - grep
// sinhala nol airing_service
// sebelum kode, Cn terverifikasi
// unicodedata 15.0.0 luna (37 gap
// U+0D80, U+0D84, U+0D97-U+0D99,
// U+0DB2, U+0DBC, U+0DBE-U+0DBF,
// U+0DC7-U+0DC9, U+0DCB-U+0DCE,
// U+0DD5, U+0DD7, U+0DE0-U+0DE5,
// U+0DF0-U+0DF1, U+0DF5-U+0DFF;
// tetangga sah U+0D81 Mn/U+0D83 Mc/
// U+0D85 Lo/U+0D96 Lo/U+0D9A Lo/
// U+0DB1 Lo/U+0DB3 Lo/U+0DBB Lo/
// U+0DBD Lo/U+0DC0 Lo/U+0DC6 Lo/
// U+0DCA Mn/U+0DCF Mc/U+0DD4 Mn/
// U+0DD6 Mn/U+0DD8 Mc/U+0DDF Mc/
// U+0DE6 Nd/U+0DEF Nd/U+0DF2 Mc/
// U+0DF4 Po dikecualikan eksplisit
// rentang persis), probe AniList
// nyata segar 24 Des dari luna
// (header produksi AniListGraphql
// persis, query produksi, jendela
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
  test('unassigned Sinhala gap utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u0d80rusak'),
      _entry(2, english: 'Title\u0d84 rusak'),
      _entry(3, description: 'Sinopsis\u0d97rusak'),
      _entry(4, romaji: '\u0db2Judul'),
      _entry(5, english: 'Title\u0dcb rusak'),
      _entry(6, description: 'Sinopsis\u0dff rusak'),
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
          romaji: 'Caf\u00e9\u00a0Judul \u{1F600} \u0d81\u0d83\u0d85\u0d96\u0d9a\u0db1\u0db3\u0dbb\u0dbd\u0dc0\u0dc6\u0dca\u0dcf\u0dd4\u0dd6\u0dd8\u0ddf\u0de6\u0def\u0df2\u0df4',
          english: 'Title \u{1F3AC} (2026) \u0d81\u0d83\u0d85\u0d96\u0d9a\u0db1\u0db3\u0dbb\u0dbd\u0dc0\u0dc6\u0dca\u0dcf\u0dd4\u0dd6\u0dd8\u0ddf\u0de6\u0def\u0df2\u0df4'),
      _entry(1,
          description:
              'Sinopsis\u00a0\u{1F600} caf\u00e9 \uE000 soft\u00adhyphen '
              '\u0d81\u0d83\u0d85\u0d96\u0d9a\u0db1\u0db3\u0dbb\u0dbd\u0dc0\u0dc6\u0dca\u0dcf\u0dd4\u0dd6\u0dd8\u0ddf\u0de6\u0def\u0df2\u0df4'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\u0d80', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
