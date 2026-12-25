import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus195 RB3 luna: title romaji/english atau description
// hadir string non-kosong non-adult memuat unassigned
// Limbu gap tampil mentah glyph hilang rusak senyap
// tanpa partial - Cn terverifikasi unicodedata 15.0.0
// luna (12 gap U+191F+U+192C-U+192F+U+193C-U+193F+
// U+1941-U+1943; tetangga sah U+191E/U+1920/U+192B/
// U+1930/U+193B/U+1940/U+1944/U+1900/U+194F/U+1950
// dikecualikan eksplisit rentang persis), probe AniList
// nyata segar luna jendela 1798060958..1798665758
// p1 50 kelasTarget=0 p2 26 kelasTarget=0. Entri
// utuh, partial fail-closed saja, hasNext tidak
// diubah, request tidak ditambah. Tetangga sah/emoji/
// private-use/NBSP/soft-hyphen + english null/absen +
// adult ber-kelas tanpa partial baru.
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
  test('unassigned Limbu gap utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u191frusak'),
      _entry(2, english: 'Title\u192d rusak'),
      _entry(3, description: 'Sinopsis\u193erusak'),
      _entry(4, romaji: '\u1942Judul'),
      _entry(5, description: 'Sinopsis\u1943 rusak'),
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
              '\u191e\u1920\u192b\u1930\u193b\u1940\u1944',
          english: 'Title \u{1F3AC} (2026) '
              '\u1900\u194f\u1950'),
      _entry(1,
          description:
              'Sinopsis\u00a0\u{1F600} caf\u00e9 \uE000 soft\u00adhyphen '
              '\u191e\u1940\u1944\u1950'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\u191f', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
