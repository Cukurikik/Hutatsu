// S93 jarum93 sisa siklus92: (1) MAL parseMalListPage
// cast mentah node/list_status/id/status/pic/score/
// progress/total — String membunuh SELURUH halaman,
// pecahan dipotong, negatif/nol id lolos; (2) MAL
// fetchEntry pinned tryParse '+55'/'0x10'/'-3' baca
// entri salah + field rusak membunuh entry (catch null);
// (3) Simkl progress/total _asInt negatif/pecahan/'+3'
// lolos; (4) BetaSeries poster cast membunuh shows +
// pinned tryParse pola sama; (5) MangaBaka _sourceId
// tryParse stringify '+55'/'0x10'/12.5 jadi cross-id
// salah; (6) avatar port non-443/localhost
// lolos. Fix satu definisi kanonik + guard per-reader,
// pin valid utuh (progress 0, string digit Simkl/
// MangaBaka, avatar :443).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/betaseries_service.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_avatar_url.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Adapter implements HttpClientAdapter {
  Object body = {};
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
    return ResponseBody.fromString(
      jsonEncode(body),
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
    dir = await Directory.systemTemp.createTemp('jarum93_s93');
    Hive.init(dir.path);
    await MalService.init();
    await SimklService.init();
    await MangaBakaService.init();
    await BetaSeriesService.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('jarum93: MAL list page rusak per-baris, pin valid utuh', () {
    Map<String, Object?> row(Object? node, Object? ls) =>
        {'node': node, 'list_status': ls};
    Map<String, Object?> node(Object? id, [Map<String, Object?> extra = const {}]) =>
        {'id': id, 'title': 'T$id', 'num_episodes': 24, ...extra};
    final out = parseMalListPage({
      'data': [
        row(node(11, {
          'main_picture': {'large': 'https://cdn.example/a.jpg'}
        }), {
          'status': 'watching',
          'score': 8,
          'num_episodes_watched': 3,
        }),
        row('x', {'status': 'watching'}),
        row(node(12), 'x'),
        row(node('12'), {'status': 'watching'}),
        row(node(12.5), {'status': 'watching'}),
        row(node(-3), {'status': 'watching'}),
        row(node(0), {'status': 'watching'}),
        row(node(13), {'status': 123}),
        row(
            node(14, {
              'num_episodes': '-5',
              'media_type': 123,
              'main_picture': 'x',
            }),
            {
              'status': 'watching',
              'score': '8',
              'num_episodes_watched': '+3',
            }),
        row(node(15, {'num_episodes': 0}), {
          'status': 'watching',
          'score': 0,
          'num_episodes_watched': 0,
        }),
      ],
    }, MediaKind.anime);
    expect(out.map((e) => e.item.title).toList(), ['T11', 'T14', 'T15']);
    expect(out[0].progress, 3);
    expect(out[0].totalEpisodes, 24);
    expect(out[0].score, 8);
    expect('${out[0].item.cover}', 'https://cdn.example/a.jpg');
    expect(out[1].progress, isNull);
    expect(out[1].totalEpisodes, isNull);
    expect(out[1].score, isNull);
    expect(out[1].item.cover, isNull);
    expect(out[2].progress, 0);
    expect(out[2].totalEpisodes, isNull);
    expect(out[2].score, isNull);
  });

  test('jarum93: MAL fetchEntry pinned kanonik + field rusak', () async {
    await Hive.box('mal').putAll({'accessToken': 'tok', 'viewerName': 'V'});
    await Hive.box('mal').put(
        'expiresAt', DateTime.now().millisecondsSinceEpoch + 3600000);
    final svc = MalService(dio);
    addTearDown(svc.dispose);
    for (final pinned in ['+55', '0x10', '-3', '0']) {
      adapter.paths.clear();
      expect(await svc.fetchEntry(pinnedId: EntityId(pinned)), isNull,
          reason: pinned);
      expect(adapter.paths, isEmpty, reason: pinned);
    }
    adapter.body = {
      'title': 123,
      'num_episodes': '24',
      'my_list_status': 'x',
    };
    final a = await svc.fetchEntry(pinnedId: EntityId('55'));
    expect(a, isNotNull);
    expect(a!.title, isNull);
    expect(a.maxEpisodes, 24);
    expect(a.progress, isNull);
    expect(a.onList, isFalse);
    adapter.body = {
      'title': ' Judul ',
      'num_episodes': -5,
      'my_list_status': {
        'status': 123,
        'score': '8',
        'num_episodes_watched': 2.5,
      },
    };
    final b = await svc.fetchEntry(pinnedId: EntityId('55'));
    expect(b, isNotNull);
    expect(b!.title, 'Judul');
    expect(b.status, isNull);
    expect(b.score, isNull);
    expect(b.progress, isNull);
    expect(b.maxEpisodes, isNull);
    expect(b.onList, isTrue);
  });

  test('jarum93: Simkl progress/total rusak null, kanonik utuh', () async {
    await Hive.box(SimklService.boxName)
        .putAll({'accessToken': 'tok', 'viewerName': 'S'});
    final svc = SimklService(dio);
    addTearDown(svc.dispose);
    Map<String, Object?> e(int id, Object? prog, Object? total) => {
          'status': 'watching',
          'watched_episodes_count': prog,
          'total_episodes_count': total,
          'show': {
            'title': 'T$id',
            'ids': {'simkl': id},
          },
        };
    adapter.body = {
      'anime': [
        e(1, -3, -5),
        e(2, 2.5, 12.5),
        e(3, '+3', '0x10'),
        e(4, '3', '24'),
        e(5, 0, 0),
      ],
      'shows': [],
      'movies': [],
    };
    final out = await svc.fetchList();
    expect(out.length, 5);
    expect(out.map((x) => x.progress).toList(), [null, null, null, 3, 0]);
    expect(out.map((x) => x.totalEpisodes).toList(),
        [null, null, null, 24, null]);
  });

  test('jarum93: BetaSeries poster rusak + pinned kanonik', () async {
    final svc = BetaSeriesService(dio,
        apiKey: 'test-key', listenForLinks: false);
    addTearDown(svc.dispose);
    await svc.importSession({
      'accessToken': 'seed-token',
      'viewerName': 'viewer7',
      'viewerAvatar': null,
    });
    adapter.body = {
      'shows': [
        {
          'id': 11,
          'title': 'Rusak',
          'images': {'poster': 123},
          'user': {'archived': false},
        },
        {
          'id': 12,
          'title': 'Valid',
          'images': {'poster': 'https://cdn.example/b.jpg'},
          'user': {'archived': false},
        },
      ],
      'movies': [],
    };
    final out = await svc.fetchList();
    expect(out.map((e) => e.item.title).toList(), ['Rusak', 'Valid']);
    expect(out[0].item.cover, isNull);
    expect('${out[1].item.cover}', 'https://cdn.example/b.jpg');
    for (final pinned in ['+55', '0x10', '-3', '0']) {
      adapter.paths.clear();
      expect(await svc.fetchEntry(pinnedId: EntityId(pinned)), isNull,
          reason: pinned);
      expect(adapter.paths, isEmpty, reason: pinned);
    }
  });

  test('jarum93: MangaBaka source id rusak null, kanonik utuh', () async {
    await Hive.box(MangaBakaService.boxName).put('accessToken', 'tok');
    final svc = MangaBakaService(dio);
    addTearDown(svc.dispose);
    Map<String, Object?> row(int id, Object? mal, Object? al) => {
          'state': 'reading',
          'series': {
            'id': id,
            'title': 'T$id',
            'type': 'manga',
            'source': {
              'my_anime_list': {'id': mal},
              'anilist': {'id': al},
            },
          },
        };
    adapter.body = {
      'data': [
        row(1, '+55', '0x10'),
        row(2, -3, 12.5),
        row(3, '55', 66),
      ],
    };
    final out = await svc.fetchList();
    expect(out.length, 3);
    expect(out[0].item.malId, isNull);
    expect(out[0].item.anilistId, isNull);
    expect(out[1].item.malId, isNull);
    expect(out[1].item.anilistId, isNull);
    expect(out[2].item.malId, 55);
    expect(out[2].item.anilistId, 66);
  });

  test('jarum93: avatar port/localhost null, pin utuh', () {
    for (final u in [
      'https://cdn.example:8443/a.png',
      'https://cdn.example:80/a.png',
      'https://localhost/a.png',
    ]) {
      expect(cleanTrackerAvatarUrl(u), isNull, reason: u);
    }
    const ok = 'https://cdn.example:443/a.png';
    expect(cleanTrackerAvatarUrl(ok), ok);
    const ok2 = 'https://cdn-1.example/a.png';
    expect(cleanTrackerAvatarUrl(ok2), ok2);
  });
}
