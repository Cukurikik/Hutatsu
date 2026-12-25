import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus133 RB3 luna: title
// romaji/english hadir string
// non-kosong non-adult memuat tag
// HTML tak tertutup (<i/<br/
// <a href=... tanpa > penutup
// sebelum tag berikutnya atau
// akhir) tampil mentah judul/
// altTitle rusak senyap tanpa
// partial — title markup lengkap
// siklus125 dan description tak
// tertutup siklus132 tidak
// mencakup title tak tertutup,
// query selalu meminta title
// { romaji english } plain,
// probe AniList nyata segar
// 23 Des dari luna (header
// produksi AniListGraphql,
// jendela 1797984000..1798588800):
// page1 50 hasNext=true last=100
// total=5000 perPage=50 adult=6
// format TV24/ONA12/TV_SHORT8/
// OVA6 cover50 banner23
// descStr49/null1 titleStr86
// titleUnclosed0 titleAngle0,
// page2 30 hasNext=false last=2
// total=80 adult=0 format
// TV19/ONA9/TV_SHORT2 cover30
// banner9 descStr30 titleStr49
// titleUnclosed0, page3 0
// hasNext=false last=3 total=100.
// Entri tetap utuh judul apa
// adanya, partial fail-closed
// saja, request tidak ditambah.
// Title unicode/tanda-baca + <3 +
// a < b + english null/absen pin
// tanpa partial baru, adult
// bertitle tak tertutup tetap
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
    Future<void> ? cancelFuture,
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
        'description': 'Sinopsis',
        'format': 'TV',
        'isAdult': adult,
      },
    };

void main() {
  test('title tag tak tertutup utuh + partial', () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, romaji: 'Judul <i'),
      _entry(2, english: 'Title<br lanjut'),
      _entry(3, romaji: 'Judul <a href="https://x"'),
      _entry(4, english: 'Title <i <b bold'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 5);
    expect(out.map((e) => e.title), contains('Title<br lanjut'));
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin unicode/tanda-baca + <3 + a < b + english null/absen + adult '
      'tanpa partial', () async {
    final adapter = _Adapter([
      _entry(0, romaji: 'Café Judul: Bagian-2', english: 'Title (2026)'),
      _entry(1, romaji: 'Suka <3', english: 'a < b'),
      _entry(2, english: null),
      _entry(3, omitEnglish: true),
      _entry(4, romaji: 'Broken <i', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 4);
    expect(svc.lastFetchPartial, isFalse);
  });
}
