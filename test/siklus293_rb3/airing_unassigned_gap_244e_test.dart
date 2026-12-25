import 'dart:convert';

// Siklus293 RB3 luna: seam bebas lain title
// romaji/english atau description hadir string
// non-kosong non-adult memuat unassigned gap Cn
// U+244E (sesudah Cn U+244B/U+244C tertutup siklus290/291,
// sebelum circled digit No U+2460) tampil mentah
// glyph hilang rusak senyap tanpa partial —
// unicodedata 15.0.0 luna, grep implementasi
// 244e hanya komentar residual, probe basis292
// romaji/english/description partial=false,
// AniList nyata segar jendela
// 1798156800..1798761600 p1 50 hasNext true p2 19
// hasNext false total69 non-adult kelas244E=0.
// Entri utuh, partial fail-closed saja, hasNext
// tidak diubah, request tidak ditambah. OCR So
// U+2440/U+244A, circled No U+2460, emoji, NBSP,
// private-use, english null/absen + adult
// ber-244E tanpa partial baru.
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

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
  test('unassigned gap 244E utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u244E'),
      _entry(2, english: 'Title\u244E'),
      _entry(3, description: 'Sinopsis\u244E'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin OCR So + circled No + emoji + NBSP '
      '+ private-use + english null/absen + adult '
      'tanpa partial', () async {
    final adapter = _Adapter([
      _entry(0,
          romaji: 'Judul \u2440\u244A\u2460 \u{1F600}',
          english: 'Title \u{1F3AC} (2026)'),
      _entry(1,
          description:
              'Sinopsis\u00A0\u{1F600} caf\u00E9 \uE000'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Judul\u244E', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
