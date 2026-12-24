// S100 jarum100 sisa siklus99: (1) MAL status list
// case/spasi entri dibuang senyap; (2) MangaBaka rating
// string numerik score hilang + cover x1 spasi tepi
// kosong; (3) BetaSeries archived 1/'true' tetap
// watching; (4) Simkl user_rating '8e0'/'+8' longgar;
// (5) binding keyOf/kunci spasi beda pin; (6) BetaSeries
// search title mentah spasi. Fix satu definisi kanonik,
// pin valid utuh.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/tracker/betaseries_service.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_binding_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _Adapter implements HttpClientAdapter {
  Object body = {};
  Object Function(Uri uri)? route;
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return ResponseBody.fromString(
      jsonEncode(route?.call(options.uri) ?? body),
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
    dir = await Directory.systemTemp.createTemp('jarum100_s100');
    Hive.init(dir.path);
    await MalService.init();
    await SimklService.init();
    await MangaBakaService.init();
    await BetaSeriesService.init();
    await TrackerBindingStore.init();
    adapter = _Adapter();
    dio = Dio()..httpClientAdapter = adapter;
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('jarum100: MAL status case/spasi tidak dibuang', () {
    Map<String, Object?> row(int id, Object? status) => {
          'node': {'id': id, 'title': 'Judul$id'},
          'list_status': {'status': status, 'score': 8},
        };
    final out = parseMalListPage({
      'data': [
        row(1, ' Watching '),
        row(2, 'COMPLETED'),
        row(3, ' Plan_To_Watch '),
        row(4, 'on_hold'),
        row(5, 'aneh'),
      ],
    }, MediaKind.anime);
    expect(out.map((e) => e.status).toList(), [
      WatchStatus.watching,
      WatchStatus.completed,
      WatchStatus.planning,
      WatchStatus.paused,
    ]);
    expect(malWatchStatus(' Reading '), WatchStatus.watching);
    expect(malWatchStatus(null), isNull);
  });

  test('jarum100: MangaBaka cover spasi, rating string pin S95', () async {
    await Hive.box(MangaBakaService.boxName).put('accessToken', 'tok');
    final svc = MangaBakaService(dio);
    addTearDown(svc.dispose);
    Map<String, Object?> row(int id, Object? rating) => {
          'state': 'reading',
          'rating': rating,
          'progress_chapter': 3,
          'Series': {
            'id': id,
            'title': 'Judul$id',
            'type': 'manga',
            'total_chapters': 100,
            'cover': {
              'x350': {'x1': ' https://cdn.example/x$id.jpg '},
            },
          },
        };
    adapter.route = (uri) => {
          'data': [row(1, '80'), row(2, 85), row(3, '8e1'), row(4, 90)],
        };
    final out = await svc.fetchList();
    // Pin S95 utuh: rating string rusak score null.
    expect(out.map((e) => e.score).toList(), [null, 8.5, null, 9.0]);
    expect('${out.first.item.cover}', 'https://cdn.example/x1.jpg');
  });

  test('jarum100: BetaSeries archived varian sah', () async {
    final svc =
        BetaSeriesService(dio, apiKey: 'test-key', listenForLinks: false);
    addTearDown(svc.dispose);
    await svc.importSession({
      'accessToken': 'seed-token',
      'viewerName': 'viewer7',
      'viewerAvatar': null,
    });
    Map<String, Object?> show(int id, Object? archived) => {
          'id': id,
          'title': 'Show$id',
          'user': {'archived': archived},
        };
    adapter.route = (uri) {
      if (uri.path.contains('/shows/member')) {
        return {
          'shows': [
            show(1, 1),
            show(2, 'true'),
            show(3, '1'),
            show(4, 0),
            show(5, 'false'),
            show(6, true),
          ],
        };
      }
      return {'movies': <Object?>[]};
    };
    final out = await svc.fetchList();
    expect(out.map((e) => e.status).toList(), [
      WatchStatus.dropped,
      WatchStatus.dropped,
      WatchStatus.dropped,
      WatchStatus.watching,
      WatchStatus.watching,
      WatchStatus.dropped,
    ]);
  });

  test('jarum100: Simkl rating string ketat kanonik', () async {
    await Hive.box(SimklService.boxName)
        .putAll({'accessToken': 'tok', 'viewerName': 'S'});
    final svc = SimklService(dio);
    addTearDown(svc.dispose);
    Map<String, Object?> row(int id, Object? rating) => {
          'status': 'watching',
          'user_rating': rating,
          'show': {
            'title': 'Judul$id',
            'ids': {'simkl': id},
          },
        };
    adapter.body = {
      'anime': [
        row(1, '8'),
        row(2, '8.5'),
        row(3, '8e0'),
        row(4, '+8'),
        row(5, ' 9 '),
      ],
      'shows': [],
      'movies': [],
    };
    final out = await svc.fetchList();
    expect(out.map((e) => e.score).toList(), [8.0, 8.5, null, null, 9.0]);
  });

  test('jarum100: binding keyOf + kunci spasi satu pin', () async {
    final store = TrackerBindingStore();
    expect(
      TrackerBindingStore.keyOf(
          SourceId(' src '), ShowUrl(' https://x.example/y ')),
      'src|https://x.example/y',
    );
    await store.set(' src|url ', 'Fake', EntityId('725'));
    expect(store.get('src|url'), {'Fake': '725'});
    expect(store.get(' src|url '), {'Fake': '725'});
    await store.remove(' src|url ', 'Fake');
    expect(store.get('src|url'), <String, String>{});
    await store.set('src|url', 'Fake', EntityId('725'));
    await store.clear(' src|url ');
    expect(store.get('src|url'), <String, String>{});
  });

  test('jarum100: BetaSeries search title trim', () async {
    final svc =
        BetaSeriesService(dio, apiKey: 'test-key', listenForLinks: false);
    addTearDown(svc.dispose);
    await svc.importSession({
      'accessToken': 'seed-token',
      'viewerName': 'viewer7',
      'viewerAvatar': null,
    });
    adapter.route = (uri) => {
          'shows': [
            {'id': 1, 'title': '  JudulSatu  '},
            {'id': 2, 'title': '   '},
            {'id': 3, 'title': 123},
          ],
        };
    final out = await svc.searchEntries('Judul');
    expect(out.map((e) => e.title).toList(), ['JudulSatu', '', '']);
  });
}
