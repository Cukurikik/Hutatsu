import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus132 RB3 luna: description
// hadir string non-kosong non-adult
// memuat tag HTML tak tertutup
// (<i/<br/<a href=... tanpa >
// penutup sebelum tag berikutnya
// atau akhir) lolos
// _cleanDescription (regex
// <[^>]+> tidak menstrip) tampil
// mentah synopsis rusak senyap
// tanpa partial — description
// tag-lengkap/tag-saja siklus119,
// entity siklus126, markdown
// siklus127, FFFD siklus131 tidak
// mencakup tag tak tertutup, query
// selalu meminta
// description(asHtml: false), probe
// AniList nyata segar 23 Des dari
// luna (header produksi
// AniListGraphql, jendela
// 1797984000..1798588800): page1 50
// hasNext=true last=100 total=5000
// perPage=50 adult=6 format
// TV24/ONA12/TV_SHORT8/OVA6 cover50
// banner23 descStr49/null1
// descTag45 descUnclosed0
// titleStr86, page2 30
// hasNext=false last=2 total=80
// adult=0 format TV19/ONA9/
// TV_SHORT2 cover30 banner9
// descStr30 descTag28
// descUnclosed0 titleStr49, page3 0
// hasNext=false last=3 total=100.
// Entri tetap utuh synopsis apa
// adanya, partial fail-closed saja,
// request tidak ditambah.
// Description tag lengkap + <3 +
// a < b + null/absen pin tanpa
// partial baru, adult bertag tak
// tertutup tetap dibuang SFW tanpa
// partial.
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
  test('description tag tak tertutup utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, description: 'Sinopsis <i'),
      _entry(2, description: 'Sinopsis<br lanjut'),
      _entry(3, description: 'Sinopsis <a href="https://x"'),
      _entry(4, description: 'Sinopsis <i <b>tebal</b>'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 5);
    expect(out.map((e) => e.synopsis),
        contains('Sinopsis <i'));
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin tag lengkap + <3 + a < b + null/absen + adult '
      'tanpa partial', () async {
    final adapter = _Adapter([
      _entry(0,
          description: 'Café <i>Sinopsis</i><br>lanjut-2'),
      _entry(1, description: 'Suka <3 dan a < b'),
      _entry(2, description: null),
      _entry(3, omitDescription: true),
      _entry(4, description: 'Broken <i', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
