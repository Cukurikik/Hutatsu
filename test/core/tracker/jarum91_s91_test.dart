// S91 jarum91 sisa siklus90: (1) search id tracker lain pola
// sama belum divalidasi integral positif — MAL/BetaSeries
// (id as num?)?.toInt() memotong 12.5->12 entri salah,
// menerima -3/0, id String cast-throw membunuh SELURUH
// hasil search; Simkl _asInt memotong + menerima String/-3/0;
// (2) avatar host punycode xn-- / IDN non-ASCII lolos jadi
// URL avatar spoof; (3) cache map AniList int-saja:
// cachedMediaId/ByTitle/cachedEpisodes/scrobbledProgress
// menullkan double integral eksak dari box/import JSON.
// Fix: satu definisi trackerPositiveId, avatar host
// xn--/non-ASCII null, cache pakai _rowInt yang sama.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/tracker/betaseries_service.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/tracker/tracker_avatar_url.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Adapter implements HttpClientAdapter {
  Object body = {};
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromString(
        jsonEncode(body),
        200,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
        },
      );
}

const _badIds = [null, 12.5, -3, '55', 0, 11, 12.0];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Adapter adapter;
  late Dio dio;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum91_s91');
    Hive.init(dir.path);
    await AniListStore.init();
    await MalService.init();
    await SimklService.init();
    await BetaSeriesService.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('jarum91: search MAL id rusak dibuang, integral utuh',
      () async {
    await Hive.box('mal').put('accessToken', 'tok');
    await Hive.box('mal').put(
        'expiresAt', DateTime.now().millisecondsSinceEpoch + 3600000);
    final svc = MalService(dio);
    addTearDown(svc.dispose);
    adapter.body = {
      'data': [
        for (final id in _badIds)
          {
            'node': {'id': id, 'title': 'T$id'},
          },
      ],
    };
    final out = await svc.searchEntries('judul');
    expect(out.map((e) => '${e.id}').toList(), ['11', '12']);
  });

  test('jarum91: search Simkl id rusak dibuang, integral utuh',
      () async {
    final svc = SimklService(dio);
    addTearDown(svc.dispose);
    adapter.body = [
      for (final id in _badIds)
        {
          'ids': {'simkl_id': id},
          'title': 'T$id',
        },
    ];
    final out = await svc.searchEntries('judul');
    expect(out.map((e) => '${e.id}').toList(), ['11', '12']);
  });

  test('jarum91: search BetaSeries id rusak dibuang, integral utuh',
      () async {
    final svc = BetaSeriesService(
      dio,
      apiKey: 'test-key',
      identityLoaded: () => true,
      isKids: () => false,
      incognito: () => false,
      scopeKey: () => 'account-a|profile-1',
      exchangeCode: (code) async => 'token-for-$code',
      listenForLinks: false,
    );
    addTearDown(svc.dispose);
    await svc.importSession({'accessToken': 'tok', 'viewerName': 'B'});
    adapter.body = {
      'shows': [
        for (final id in _badIds) {'id': id, 'title': 'T$id'},
      ],
    };
    final out = await svc.searchEntries('judul');
    expect(out.map((e) => '${e.id}').toList(), ['11', '12']);
  });

  test('jarum91: avatar host punycode/IDN null, pin valid utuh', () {
    expect(
        cleanTrackerAvatarUrl('https://xn--cdn-2ya.example/a.png'),
        isNull);
    expect(
        cleanTrackerAvatarUrl('https://cdn.xn--nxasmq6b.example/a.png'),
        isNull);
    expect(cleanTrackerAvatarUrl('https://XN--CDN-2YA.example/a.png'),
        isNull);
    expect(cleanTrackerAvatarUrl('https://cdn.例子.example/a.png'),
        isNull);
    const ok = 'https://cdn.example/avatar.png';
    expect(cleanTrackerAvatarUrl(ok), ok);
    const okPath = 'https://cdn.example/xn--a.png';
    expect(cleanTrackerAvatarUrl(okPath), okPath);
  });

  test('jarum91: cache double integral pulih, non-integral null',
      () async {
    final box = Hive.box('anilist');
    await box.put('mal2al', {'21': 99.0, '22': 100.5});
    await box.put('title2al', {'judul': 77.0, 'pecah': 78.5});
    await box.put('mediaEps', {'99': 220.0, '98': 12.5});
    await box.put('scrobbled', {'99': 3.0, '98': 4.5});
    final store = AniListStore();
    expect(store.cachedMediaId(MalId(21)), 99);
    expect(store.cachedMediaId(MalId(22)), isNull);
    expect(store.cachedMediaIdByTitle('judul'), 77);
    expect(store.cachedMediaIdByTitle('pecah'), isNull);
    expect(store.cachedEpisodes(MediaId(99)), 220);
    expect(store.cachedEpisodes(MediaId(98)), isNull);
    expect(store.scrobbledProgress(MediaId(99)), 3);
    expect(store.scrobbledProgress(MediaId(98)), 0);
  });
}
