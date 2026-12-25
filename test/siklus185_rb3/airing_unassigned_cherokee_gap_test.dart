import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus185 RB3 luna: title
// romaji/english atau description
// hadir string non-kosong non-adult
// memuat unassigned Cherokee gap
// tampil mentah glyph hilang rusak
// senyap tanpa partial - grep
// cherokee nol airing_service
// sebelum kode, Cn terverifikasi
// unicodedata 15.0.0 luna (4 gap
// U+13F6-U+13F7/U+13FE-U+13FF;
// tetangga sah U+13F5 Lu/U+13F8 Ll/
// U+13FD Ll/U+1400 Pd dikecualikan
// eksplisit rentang persis), probe
// AniList nyata segar 24 Des dari
// luna (header produksi
// AniListGraphql persis, query
// produksi, jendela
// 1798070400..1798675200):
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
  test('unassigned Cherokee gap utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u13f6rusak'),
      _entry(2, english: 'Title\u13f7 rusak'),
      _entry(3, description: 'Sinopsis\u13ferusak'),
      _entry(4, romaji: '\u13ffJudul'),
      _entry(5, english: 'Title\u13f6 rusak'),
      _entry(6, description: 'Sinopsis\u13ff rusak'),
      _entry(7, romaji: 'Judul\u13f7rusak2'),
      _entry(8, english: 'Title\u13fe rusak2'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 9);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin tetangga sah + emoji + private-use + NBSP '
      '+ soft-hyphen + english null/absen + adult tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0,
          romaji: 'Caf\u00e9\u00a0Judul \u{1F600} '
              '\u13f5\u13f8\u13fd\u1400\u13a0',
          english: 'Title \u{1F3AC} (2026) '
              '\u13f5\u13f8\u13fd\u1400\u13a0'),
      _entry(1,
          description:
              'Sinopsis\u00a0\u{1F600} caf\u00e9 \uE000 soft\u00adhyphen '
              '\u13f5\u13f8\u13fd\u1400\u13a0'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\u13f6', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
