import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus199 RB3 luna: title romaji/english atau description
// hadir string non-kosong non-adult memuat unassigned
// Tai Tham gap tampil mentah glyph hilang rusak senyap
// tanpa partial - Cn terverifikasi unicodedata 15.0.0
// luna (17 gap 5 run U+1A5F/U+1A7D-U+1A7E/
// U+1A8A-U+1A8F/U+1A9A-U+1A9F/U+1AAE-U+1AAF;
// tetangga sah U+1A5E/U+1A60/U+1A7C/U+1A7F Mn,
// U+1A89/U+1A90/U+1A99 Nd, U+1AA0/U+1AAD Po,
// U+1AB0 Mn dikecualikan eksplisit rentang persis),
// probe AniList nyata segar luna jendela
// 1797984000..1798588800 p1 50 kelasTarget=0
// p2 31 kelasTarget=0. Entri utuh, partial
// fail-closed saja, hasNext tidak diubah, request
// tidak ditambah. Tetangga sah/emoji/private-use/
// NBSP/soft-hyphen + english null/absen + adult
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
  test('unassigned Tai Tham gap utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u1a5frusak'),
      _entry(2, english: 'Title\u1a7e rusak'),
      _entry(3, description: 'Sinopsis\u1a8frusak'),
      _entry(4, romaji: '\u1a9aJudul'),
      _entry(5, description: 'Sinopsis\u1aae rusak'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 6);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin tetangga sah + emoji + private-use + NBSP '
      '+ soft-hyphen + english null/absen + adult tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0,
          romaji: 'Caf\u00e9\u00a0Judul \u{1F600} '
              '\u1a5e\u1a60\u1a7c\u1a7f\u1a89',
          english: 'Title \u{1F3AC} (2026) '
              '\u1a90\u1a99\u1aa0\u1aad\u1ab0'),
      _entry(1,
          description:
              'Sinopsis\u00a0\u{1F600} caf\u00e9 \uE000 soft\u00adhyphen '
              '\u1a5e\u1a60\u1a7c\u1a7f\u1a89\u1a90\u1a99\u1aa0'
              '\u1aad\u1ab0'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\u1a5f', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
