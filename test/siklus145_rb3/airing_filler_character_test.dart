import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus145 RB3 luna: title
// romaji/english atau description
// hadir string non-kosong non-adult
// memuat karakter filler/joiner
// tak-terlihat U+034F/U+115F/
// U+1160/U+17B4/U+17B5/U+FFA0
// tampil mentah judul/altTitle/
// synopsis rusak senyap tanpa
// partial — kelas belum tercakup
// siklus77-144, query selalu
// meminta title { romaji english }
// + description(asHtml: false),
// probe AniList nyata segar
// 23 Des dari luna (header produksi
// AniListGraphql, jendela
// 1797984000..1798588800): page1 50
// hasNext=true last=100 total=5000
// perPage=50 adult=6 format
// TV24/ONA12/TV_SHORT8/OVA6 cover50
// banner23 descStr49/null1
// titleStr86 kelasFiller=0, page2
// 30 hasNext=false last=2 total=80
// adult=0 format TV19/ONA9/
// TV_SHORT2 cover30 banner9
// descStr30 titleStr49 kelas=0,
// page3 0 hasNext=false last=3
// total=100. Entri tetap utuh apa
// adanya, partial fail-closed saja,
// request tidak ditambah. NBSP/
// unicode/emoji/private-use E000/
// soft-hyphen sah + english
// null/absen + adult ber-filler
// tetap tanpa partial baru.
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
      'airingAt': 1797991200 + i * 60,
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
  test('karakter filler/joiner utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul\u034frusak'),
      _entry(2, english: 'Title\u115frusak'),
      _entry(3, description: 'Sinopsis\u1160rusak'),
      _entry(4, romaji: 'Judul\u17b4rusak'),
      _entry(5, english: 'Title\u17b5rusak'),
      _entry(6, description: 'Sinopsis\uffa0rusak'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 7);
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin NBSP + unicode + emoji + private-use + soft-hyphen '
      '+ english null/absen + adult tanpa partial', () async {
    final adapter = _Adapter([
      _entry(0, romaji: 'Café\u00a0Judul 😀', english: 'Title 🎬 (2026)'),
      _entry(1, description: 'Sinopsis\u00a0😀 café \uE000 soft\u00adhyphen'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken\u034f', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
