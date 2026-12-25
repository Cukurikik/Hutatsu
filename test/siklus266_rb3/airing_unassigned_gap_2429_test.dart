import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus266 RB3 luna: title romaji/english atau description
// hadir string non-kosong non-adult memuat unassigned
// gap Cn U+2429 tunggal tampil mentah glyph hilang
// rusak senyap tanpa partial - Cn terverifikasi
// unicodedata luna (grep implementasi 2429
// nol sebelum kode hanya komentar residual siklus265+pin kontrol;
// tetangga U+2426 So sah/U+2427-U+2428 Cn sudah siklus264-265 + U+243A Cn residual belum diambil dikecualikan
// eksplisit titik persis), probe AniList nyata segar
// luna jendela 1798131174..1799340774 p1 50
// kelas2429=0 hasNext true, p2 50 kelas2429=0
// hasNext true total100.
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
  test('unassigned gap U+2429 utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u2429rusak'),
      _entry(2, english: 'Title\u2429 rusak'),
      _entry(3, description: 'Sinopsis\u2440rusak'),
      _entry(4, romaji: '\u2426Judul\u2440'),
      _entry(5, description: 'Sinopsis\u2429rusak'),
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
              '\u2426\u2440',
          english: 'Title \u{1F3AC} (2026) \u2440'),
      _entry(1,
          description:
              'Sinopsis\u00a0\u{1F600} caf\u00e9 \uE000 soft\u00adhyphen '
              '\u2426\u2440 caf\u00e9'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\u2429', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
