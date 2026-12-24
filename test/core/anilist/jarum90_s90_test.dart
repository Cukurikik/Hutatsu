// S90 jarum90 sisa siklus89: (1) avatar AniList vs tracker
// dua file definisi identik, celah bidi/format tak terlihat
// 2061-206F (2066-2069 saja lama), FFF9-FFFB, tag
// E0001/E0020-E007F, 200C/200D lolos jadi URL avatar;
// (2) search id stringify '${m['id']}' anilist+mangabaka
// tanpa validasi integral: null/12.5/-3/'55' jadi EntityId
// sampah 'null'/'12.5'/'-3'; (3) episode/malId double
// integral (5.0/21.0 dari box/import JSON) dinullkan
// _cleanPendingRow / dibuang corrupt _heldByOwner padahal
// eksak. Fix: satu definisi avatar bersama fail-closed,
// search id hanya integral positif (pola _svcId/_id),
// double integral dipulihkan int, non-integral tetap null.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_avatar_url.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';
import 'package:hutatsu/core/tracker/tracker_avatar_url.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Adapter implements HttpClientAdapter {
  Map<String, dynamic> body = {};
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    jsonEncode(body),
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Adapter adapter;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum90_s90');
    Hive.init(dir.path);
    await AniListStore.init();
    adapter = _Adapter();
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('jarum90: avatar bidi/format/tag null dua definisi, '
      'pin valid utuh', () {
    const bad = [
      '\u2061',
      '\u206A',
      '\u206F',
      '\uFFF9',
      '\uFFFB',
      '\u200C',
      '\u200D',
      '\u{E0001}',
      '\u{E0041}',
      '\u{E007F}',
    ];
    for (final c in bad) {
      final u = 'https://cdn.example/a${c}b.png';
      expect(
        cleanAniListAvatarUrl(u),
        isNull,
        reason: 'anilist U+${c.runes.first.toRadixString(16)}',
      );
      expect(
        cleanTrackerAvatarUrl(u),
        isNull,
        reason: 'tracker U+${c.runes.first.toRadixString(16)}',
      );
    }
    const ok = 'https://cdn.example/avatar.png';
    expect(cleanAniListAvatarUrl(ok), ok);
    expect(cleanTrackerAvatarUrl(ok), ok);
  });

  test('jarum90: search anilist id rusak dibuang, '
      'integral utuh', () async {
    final store = AniListStore();
    await store.saveSession(token: 'tok', expiresAt: 0);
    await store.saveViewer(id: EntityNumericId(1), name: 'Ani');
    final svc = AniListService(Dio()..httpClientAdapter = adapter);
    addTearDown(svc.dispose);
    adapter.body = {
      'data': {
        'Page': {
          'media': [
            {
              'id': null,
              'title': {'romaji': 'Null'},
            },
            {
              'id': 12.5,
              'title': {'romaji': 'Pecahan'},
            },
            {
              'id': -3,
              'title': {'romaji': 'Negatif'},
            },
            {
              'id': '55',
              'title': {'romaji': 'String'},
            },
            {
              'id': 0,
              'title': {'romaji': 'Nol'},
            },
            {
              'id': 11,
              'title': {'romaji': 'Valid'},
            },
            {
              'id': 12.0,
              'title': {'romaji': 'DoubleIntegral'},
            },
          ],
        },
      },
    };
    final out = await svc.searchEntries('judul');
    expect(out.map((e) => '${e.id}').toList(), ['11', '12']);
    expect(out.map((e) => e.title).toList(), ['Valid', 'DoubleIntegral']);
  });

  test('jarum90: search mangabaka id rusak dibuang, '
      'integral utuh', () async {
    final svc = MangaBakaService(Dio()..httpClientAdapter = adapter);
    addTearDown(svc.dispose);
    adapter.body = {
      'data': [
        {'id': null, 'title': 'Null'},
        {'id': 12.5, 'title': 'Pecahan'},
        {'id': -3, 'title': 'Negatif'},
        {'id': '55', 'title': 'String'},
        {'id': 0, 'title': 'Nol'},
        {'id': 11, 'title': 'Valid'},
        {'id': 12.0, 'title': 'DoubleIntegral'},
      ],
    };
    final out = await svc.searchEntries('judul');
    expect(out.map((e) => '${e.id}').toList(), ['11', '12']);
  });

  test('jarum90: pending double integral pulih int, '
      'non-integral null', () async {
    await Hive.box('anilist').put('pending', [
      {
        'malId': 21.0,
        'title': 'Valid',
        'episode': 5.0,
        'kind': 'anime',
        'novel': false,
      },
      {
        'malId': 22.5,
        'title': 'Pecahan',
        'episode': 5.5,
        'kind': 'anime',
        'novel': false,
      },
    ]);
    final rows = AniListStore().pendingScrobbles;
    expect(rows.length, 2);
    expect(rows[0]['malId'], 21);
    expect(rows[0]['malId'], isA<int>());
    expect(rows[0]['episode'], 5);
    expect(rows[0]['episode'], isA<int>());
    expect(rows[1]['malId'], isNull);
    expect(rows[1]['episode'], isNull);
  });
}
