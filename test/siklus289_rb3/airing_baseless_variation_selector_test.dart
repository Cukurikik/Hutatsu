import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus289 RB3 luna: blok Cn selesai (U+2440 So sah
// bukan gap, tidak dipaksa); seam bebas lain title
// romaji/english atau description hadir string
// non-kosong non-adult memuat variation selector Mn
// tanpa basis (U+FE00-U+FE0F + astral
// U+E0100-U+E01EF di awal string atau sesudah
// whitespace) tampil mentah glyph hilang rusak
// senyap tanpa partial — unicodedata 15.0.0 luna,
// grep implementasi variationSelector nol sebelum
// kode, probe basis288 4 bentuk baseless
// partial=false, AniList nyata segar jendela
// 1798162455..1798767255 p1 50 hasNext true p2 19
// hasNext false total69 non-adult vs_total=0
// baseless=0. Entri utuh, partial fail-closed saja,
// hasNext tidak diubah, request tidak ditambah.
// VS berbasis (hati+FE0F, CJK+astral VS), emoji,
// NBSP, private-use, english null/absen + adult
// ber-baseless-VS tanpa partial baru.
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
  test('baseless variation selector utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: '\uFE0FJudul'),
      _entry(2, english: 'Title \uFE00 rusak'),
      _entry(3, description: 'Sinopsis \u{E0100}rusak'),
      _entry(4, romaji: 'Judul \uFE0F\uFE0E'),
      _entry(5, description: '\u{E01EF}Sinopsis'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 6);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin VS berbasis + emoji + NBSP + private-use '
      '+ english null/absen + adult tanpa partial', () async {
    final adapter = _Adapter([
      _entry(0,
          romaji: 'Judul \u2764\uFE0F \u{1F600}',
          english: 'Title \u{1F3AC} (2026)'),
      _entry(1,
          description:
              'Sinopsis\u00A0\u{1F600} caf\u00E9 \uE000 '
              '\u6F22\u{E0100} caf\u00E9'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: '\uFE0FBroken', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 24, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
