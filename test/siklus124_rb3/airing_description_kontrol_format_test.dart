import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus124 RB3 luna: media.description
// hadir string non-kosong non-adult tapi
// memuat karakter kontrol C0 selain
// tab/newline/CR atau DEL atau
// zero-width/bidi format sebelumnya
// degrade synopsis rusak senyap tanpa
// partial — query selalu meminta
// description(asHtml: false), probe
// AniList nyata segar 23 Des dari luna
// (header produksi AniListGraphql,
// jendela 1797984000..1798588800):
// page1 50 hasNext=true last=100
// total=5000 perPage=50 adult=6 format
// TV24/ONA12/TV_SHORT8/OVA6 descStr49/
// descNull1 descCtrlExclTabNlCr0
// descZwBidi0 descNl38, page2 30
// hasNext=false last=2 total=80 adult=0
// format TV19/ONA9/TV_SHORT2 descStr30
// descCtrlExclTabNlCr0 descZwBidi0
// descNl20, page3 0 hasNext=false
// last=3 total=100. Entri tetap utuh
// synopsis apa adanya, partial
// fail-closed saja, request tidak
// ditambah. Null/absen pin siklus115
// tanpa partial baru, description
// newline/tab/unicode normal utuh,
// adult ber-kontrol tetap dibuang SFW
// tanpa partial.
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
  bool adult = false,
  bool omitDescription = false,
}) =>
    {
      'episode': 3,
      'airingAt': 1797991200 + i * 60,
      'media': {
        'idMal': 3000 + i,
        'title': {'romaji': 'Romaji', 'english': 'English'},
        'coverImage': {'large': 'https://x/c.jpg'},
        'bannerImage': 'https://x/b.jpg',
        if (!omitDescription) 'description': description,
        'format': 'TV',
        'isAdult': adult,
      },
    };

void main() {
  test('description kontrol/format tak-terlihat utuh + partial',
      () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, description: 'Sino\u0001psis'),
      _entry(2, description: 'Sinopsis\u200b'),
      _entry(3, description: '\u202eSinopsis\u007f'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(out.map((e) => e.synopsis), contains('Sinopsis'));
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin newline/tab/unicode + null/absen + adult tanpa partial',
      () async {
    final adapter = _Adapter([
      _entry(0, description: 'Baris satu\nBaris\tdua アニメ 2!'),
      _entry(1, description: null),
      _entry(2, omitDescription: true),
      _entry(3, description: 'Sino\u0001psis\u200b', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 3);
    expect(svc.lastFetchPartial, isFalse);
  });
}
