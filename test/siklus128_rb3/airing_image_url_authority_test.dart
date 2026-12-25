import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';

// Siklus128 RB3 luna: coverImage.large/
// bannerImage hadir string non-kosong
// non-adult URL http/https berhost tapi
// ber-userinfo, port eksplisit bukan
// default skema, host IP literal v4/v6,
// atau localhost lolos sebagai
// coverUrl/bannerUrl rusak senyap tanpa
// partial — imageUrlBroken siklus117
// hanya skema/host/whitespace, query
// selalu meminta keduanya, probe AniList
// nyata segar 23 Des dari luna (header
// produksi AniListGraphql, jendela
// 1797984000..1798588800): page1 50
// hasNext=true last=100 total=5000
// perPage=50 adult=6 format
// TV24/ONA12/TV_SHORT8/OVA6 cover50
// host s4.anilist.co userinfo0 port0
// ip0 banner23 host s4.anilist.co
// userinfo0 port0 ip0 bannerNull27
// descStr49/null1, page2 30
// hasNext=false last=2 total=80 adult=0
// format TV19/ONA9/TV_SHORT2 cover30
// banner9 host s4.anilist.co
// userinfo/port/ip0 bannerNull21
// descStr30, page3 0 hasNext=false
// last=3 total=100. Entri tetap utuh
// URL apa adanya, partial fail-closed
// saja, request tidak ditambah.
// https://x + http://x + port default +
// null/absen pin lama tanpa partial
// baru, adult rusak tetap dibuang SFW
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
  Object? cover = 'https://x/c.jpg',
  Object? banner = 'https://x/b.jpg',
  bool omitBanner = false,
  bool adult = false,
}) =>
    {
      'episode': 3,
      'airingAt': 1797991200 + i * 60,
      'media': {
        'idMal': 3000 + i,
        'title': {'romaji': 'Romaji$i', 'english': 'English$i'},
        'coverImage': {'large': cover},
        if (!omitBanner) 'bannerImage': banner,
        'description': 'Sinopsis',
        'format': 'TV',
        'isAdult': adult,
      },
    };

void main() {
  test('cover/banner userinfo/port/IP/localhost utuh + partial',
      () async {
    final adapter = _Adapter([
      _entry(0),
      _entry(1, cover: 'https://user:pass@x/c.jpg'),
      _entry(2, banner: 'https://x:8443/b.jpg'),
      _entry(3, cover: 'http://127.0.0.1/c.jpg'),
      _entry(4, banner: 'https://[::1]/b.jpg'),
      _entry(5, cover: 'https://localhost/c.jpg'),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 6);
    expect(out.map((e) => e.coverUrl.toString()),
        contains('https://user:pass@x/c.jpg'));
    expect(svc.lastFetchPartial, isTrue);
  });

  test('pin https/http x + port default + null/absen + adult '
      'tanpa partial', () async {
    final adapter = _Adapter([
      _entry(0, cover: 'http://x/c.jpg', banner: 'http://x:80/b.jpg'),
      _entry(1, cover: 'https://x:443/c.jpg', banner: null),
      _entry(2, omitBanner: true),
      _entry(3, cover: 'https://user@x/c.jpg', adult: true),
    ]);
    final svc = AiringService(Dio()..httpClientAdapter = adapter);
    final out = await svc.weekAiring(now: DateTime(2026, 12, 23, 12));
    expect(adapter.requested, [1]);
    expect(out.length, 3);
    expect(svc.lastFetchPartial, isFalse);
  });
}
