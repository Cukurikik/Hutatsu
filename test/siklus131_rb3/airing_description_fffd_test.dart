import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus131 RB3 luna: description
// hadir string non-kosong non-adult
// memuat U+FFFD replacement-char
// (mojibake/decode rusak) tampil
// mentah synopsis rusak senyap
// tanpa partial — sekelas title
// FFFD siklus130, description
// control/format siklus124, entity
// siklus126, markdown siklus127
// yang tidak mencakup FFFD,
// _cleanDescription tidak membuang
// FFFD, query selalu meminta
// description(asHtml: false), probe
// AniList nyata segar 23 Des dari
// luna (header produksi
// AniListGraphql, jendela
// 1797984000..1798588800): page1 50
// hasNext=true last=100 total=5000
// perPage=50 adult=6 format
// TV24/ONA12/TV_SHORT8/OVA6 cover50
// banner23 descStr49/null1
// descFFFD0 titleStr86 titleFFFD0,
// page2 30 hasNext=false last=2
// total=80 adult=0 format
// TV19/ONA9/TV_SHORT2 cover30
// banner9 descStr30 descFFFD0
// titleStr49, page3 0
// hasNext=false last=3 total=100.
// Entri tetap utuh synopsis apa
// adanya, partial fail-closed saja,
// request tidak ditambah.
// Description unicode/tag biasa +
// null/absen pin tanpa partial
// baru, adult ber-FFFD tetap
// dibuang SFW tanpa partial.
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
  Object? description = 'Sinopsis',
  bool omitDescription = false,
  bool adult = false,
}) =>
    {
      'episode': 3,
      'airingAt': 1797991200 + i * 60,
      'media': {
        'idMal': 3000 + i,
        'title': {
          'romaji': 'Romaji$i',
          'english': 'English$i',
        },
        'coverImage': {'large': 'https://x/c.jpg'},
        'bannerImage': 'https://x/b.jpg',
        if (!omitDescription) 'description': description,
        'format': 'TV',
        'isAdult': adult,
      },
    };

void main() {
  test('description FFFD utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, description: 'Broken \uFFFD Synopsis'),
      _entry(2, description: 'Sinopsis\uFFFD2'),
      _entry(3, description: 'Synopsis\uFFFD'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(
        out.map((e) => e.synopsis), contains('Broken \uFFFD Synopsis'));
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin unicode/tag + null/absen + adult tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0, description: 'Caf\u00E9 \u2603 <i>Sinopsis</i>-2'),
      _entry(1, description: null),
      _entry(2, omitDescription: true),
      _entry(3, description: 'Broken \uFFFD', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 3);
    expect(svc.lastFetchPartial, isFalse);
  });
}
