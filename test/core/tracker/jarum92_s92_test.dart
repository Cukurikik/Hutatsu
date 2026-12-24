// S92 jarum92 sisa siklus91: (1) MAL search total/year/
// media_type/main_picture cast mentah — String membunuh
// SELURUH hasil (catch []), pecahan dipotong, negatif
// lolos ke subtitle; (2) Simkl fetchList id _asInt
// menerima pecahan dipotong/-3/0/'+55'/'0x10' + fallback
// out.length mengarang id, search total/year pola sama
// (string digit kanonik ids.mal "16498" NYATA terdokumentasi
// tetap diterima); (3) MangaBaka resolve tryParse
// stringify menerima pinned/server '-3'/'+55'/'0x10'/0
// jadi tulis/baca entri salah; (4) avatar host
// underscore/trailing-dot/label kosong/IP-literal lolos;
// (5) cache AniList nilai negatif episodes/scrobbled/id
// lolos. Fix: satu definisi longgar kanonik + guard
// per-reader, pin valid utuh.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_avatar_url.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Adapter implements HttpClientAdapter {
  Object body = {};
  Object searchBody = {};
  final List<String> paths = [];
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.uri.path);
    final b = options.uri.path.endsWith('/series/search')
        ? searchBody
        : options.uri.path.contains('/my/library/')
            ? {
                'data': {'state': 'reading', 'progress_chapter': 3},
              }
            : body;
    return ResponseBody.fromString(
      jsonEncode(b),
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late _Adapter adapter;
  late Dio dio;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum92_s92');
    Hive.init(dir.path);
    await AniListStore.init();
    await MalService.init();
    await SimklService.init();
    await MangaBakaService.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('jarum92: MAL search total/year/pic rusak tidak bunuh hasil',
      () async {
    await Hive.box('mal').put('accessToken', 'tok');
    await Hive.box('mal').put(
        'expiresAt', DateTime.now().millisecondsSinceEpoch + 3600000);
    final svc = MalService(dio);
    addTearDown(svc.dispose);
    adapter.body = {
      'data': [
        {
          'node': {
            'id': 11,
            'title': 'A',
            'num_episodes': '24',
            'media_type': 123,
            'start_season': 'x',
            'main_picture': 'x',
          },
        },
        {
          'node': {
            'id': 12,
            'title': 'B',
            'num_episodes': 12.5,
            'media_type': 'tv',
            'start_season': {'year': 2024.5},
          },
        },
        {
          'node': {
            'id': 13,
            'title': 'C',
            'num_episodes': '+24',
            'start_season': {'year': -1},
          },
        },
        {
          'node': {
            'id': 14,
            'title': 'D',
            'num_episodes': 24.0,
            'media_type': 'tv',
            'start_season': {'year': 2024},
            'main_picture': {'medium': 'https://cdn.example/d.jpg'},
          },
        },
      ],
    };
    final out = await svc.searchEntries('judul');
    expect(out.map((e) => '${e.id}').toList(), ['11', '12', '13', '14']);
    expect(out[0].maxEpisodes, 24);
    expect(out[0].subtitle, isNull);
    expect(out[0].cover, isNull);
    expect(out[1].maxEpisodes, isNull);
    expect(out[1].subtitle, 'TV');
    expect(out[2].maxEpisodes, isNull);
    expect(out[2].subtitle, isNull);
    expect(out[3].maxEpisodes, 24);
    expect(out[3].subtitle, 'TV · 2024');
    expect('${out[3].cover}', 'https://cdn.example/d.jpg');
  });

  test('jarum92: Simkl fetchList id rusak dibuang, string kanonik utuh',
      () async {
    await Hive.box(SimklService.boxName)
        .putAll({'accessToken': 'tok', 'viewerName': 'S'});
    final svc = SimklService(dio);
    addTearDown(svc.dispose);
    adapter.body = {
      'anime': [
        {
          'status': 'watching',
          'show': {
            'title': 'Valid',
            'ids': {'simkl': 100, 'mal': '16498'},
          },
        },
        {
          'status': 'watching',
          'show': {
            'title': 'PecahanNegatif',
            'ids': {'simkl': 12.5, 'mal': '-3'},
          },
        },
        {
          'status': 'watching',
          'show': {
            'title': 'HexPlus',
            'ids': {'simkl': '0x10', 'mal': '+55'},
          },
        },
        {
          'status': 'watching',
          'show': {
            'title': 'Nol',
            'ids': {'simkl': 0, 'mal': 0},
          },
        },
      ],
      'shows': [
        {
          'status': 'watching',
          'show': {
            'title': 'ShowStringTmdb',
            'ids': {'simkl': 200, 'tmdb': '42'},
          },
        },
      ],
    };
    final out = await svc.fetchList();
    expect(out.map((e) => e.item.title).toList(),
        ['Valid', 'ShowStringTmdb']);
    expect(out[0].item.malId, 16498);
    expect(out[1].item.tmdbId, 42);
  });

  test('jarum92: Simkl search total/year rusak null, kanonik utuh',
      () async {
    final svc = SimklService(dio);
    addTearDown(svc.dispose);
    adapter.body = [
      {
        'ids': {'simkl_id': 11},
        'title': 'A',
        'total_episodes': 12.5,
        'year': '2024',
      },
      {
        'ids': {'simkl_id': 12},
        'title': 'B',
        'total_episodes': '24',
        'year': -3,
      },
      {
        'ids': {'simkl_id': 13},
        'title': 'C',
        'total_episodes': 24,
        'year': 2024,
      },
    ];
    final out = await svc.searchEntries('judul');
    expect(out.map((e) => '${e.id}').toList(), ['11', '12', '13']);
    expect(out[0].maxEpisodes, isNull);
    expect(out[0].subtitle, '2024');
    expect(out[1].maxEpisodes, 24);
    expect(out[1].subtitle, isNull);
    expect(out[2].maxEpisodes, 24);
    expect(out[2].subtitle, '2024');
  });

  test('jarum92: MangaBaka pinned/server id rusak tidak resolve',
      () async {
    await Hive.box(MangaBakaService.boxName).put('accessToken', 'tok');
    final svc = MangaBakaService(dio);
    addTearDown(svc.dispose);
    for (final pinned in ['-3', '+55', '0x10', '0']) {
      adapter.paths.clear();
      final entry = await svc.fetchEntry(
        pinnedId: EntityId(pinned),
        kind: MediaKind.manga,
      );
      expect(entry, isNull, reason: 'pinned $pinned');
      expect(adapter.paths, isEmpty, reason: 'pinned $pinned');
    }
    adapter.searchBody = {
      'data': [
        {'id': '-3', 'title': 'Judul', 'type': 'manga'},
      ],
    };
    adapter.paths.clear();
    expect(
      await svc.fetchEntry(title: 'Judul', kind: MediaKind.manga),
      isNull,
    );
    expect(adapter.paths.where((p) => p.contains('/my/library/')), isEmpty);
    adapter.searchBody = {
      'data': [
        {'id': '55', 'title': 'Judul', 'type': 'manga'},
      ],
    };
    adapter.paths.clear();
    expect(
      await svc.fetchEntry(title: 'Judul', kind: MediaKind.manga),
      isNotNull,
    );
    expect(adapter.paths, contains(endsWith('/my/library/55')));
  });

  test('jarum92: avatar host underscore/dot/IP null, pin valid utuh', () {
    for (final u in [
      'https://evil_example.com/a.png',
      'https://example.com./a.png',
      'https://example..com/a.png',
      'https://127.0.0.1/a.png',
      'https://[::1]/a.png',
      'https://2130706433/a.png',
      'https://0x7f.1/a.png',
      'https://-cdn.example/a.png',
      'https://cdn-.example/a.png',
    ]) {
      expect(cleanTrackerAvatarUrl(u), isNull, reason: u);
    }
    const ok = 'https://cdn-1.example/127.0.0.1.png';
    expect(cleanTrackerAvatarUrl(ok), ok);
  });

  test('jarum92: cache negatif/nol null, pin valid utuh', () async {
    final box = Hive.box('anilist');
    await box.put('mal2al', {'21': -99, '22': 99});
    await box.put('title2al', {'negatif': -7, 'valid': 77});
    await box.put('mediaEps', {'99': -5, '98': 0, '97': 220});
    await box.put('scrobbled', {'99': -3, '98': 3});
    final store = AniListStore();
    expect(store.cachedMediaId(MalId(21)), isNull);
    expect(store.cachedMediaId(MalId(22)), 99);
    expect(store.cachedMediaIdByTitle('negatif'), isNull);
    expect(store.cachedMediaIdByTitle('valid'), 77);
    expect(store.cachedEpisodes(MediaId(99)), isNull);
    expect(store.cachedEpisodes(MediaId(98)), isNull);
    expect(store.cachedEpisodes(MediaId(97)), 220);
    expect(store.scrobbledProgress(MediaId(99)), 0);
    expect(store.scrobbledProgress(MediaId(98)), 3);
  });
}
