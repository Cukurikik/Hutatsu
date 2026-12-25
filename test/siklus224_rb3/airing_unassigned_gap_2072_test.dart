import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus224 RB3 luna: title romaji/english atau description
// hadir string non-kosong non-adult memuat unassigned
// gap Cn U+2072 tunggal tampil mentah glyph hilang
// rusak senyap tanpa partial - Cn terverifikasi
// unicodedata 15.0.0 luna (U+2065 sudah tuntas
// siklus150 unassigned2065Contradiction, tetangga
// U+2064/U+2066 Cf pemicu partial kelas lain, jadi
// seam digeser ke Cn belum tercakup berikutnya
// U+2072, grep 2072 nol sebelum kode; tetangga
// sah U+2071 Lm/U+2074 No dikecualikan eksplisit
// titik persis, U+2073 Cn berikutnya belum dinilai),
// probe AniList nyata segar luna jendela
// 1798085572..1798690372 p1 50 kelas2065=0
// kelas2072=0 hasNext true, p2 28 kelas2065=0
// kelas2072=0 hasNext false total78.
// Entri utuh, partial fail-closed saja, hasNext tidak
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
      'airingAt': 1798080000 + i * 60,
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
  test('unassigned gap U+2072 utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u2072rusak'),
      _entry(2, english: 'Title\u2072 rusak'),
      _entry(3, description: 'Sinopsis\u2072rusak'),
      _entry(4, romaji: '\u2071Judul'),
      _entry(5, description: 'Sinopsis\u2074rusak'),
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
              '\u2071\u2074',
          english: 'Title \u{1F3AC} (2026) \u2071'),
      _entry(1,
          description:
              'Sinopsis\u00a0\u{1F600} caf\u00e9 \uE000 soft\u00adhyphen '
              '\u2071\u2074 caf\u00e9'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\u2072', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
