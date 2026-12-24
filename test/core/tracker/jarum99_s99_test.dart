// S99 jarum99 sisa siklus97: (1) MAL media_type novel
// spasi/case jatuh ke manga + title list mentah; (2)
// MangaBaka type novel spasi + title spasi lolos +
// statusFrom stringify bukan-String; (3) BetaSeries
// title list mentah; (4) Simkl status case/spasi entri
// dibuang senyap + poster entry tidak jadi fallback;
// (5) binding get kunci legacy spasi + remove nama
// spasi tidak menghapus pin; (6) retry penanda
// unsupported/nonfinite tabrakan string sah + fromMap
// penanda nested tidak stabil roundtrip.
// Fix satu definisi kanonik, pin valid utuh.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/tracker/betaseries_service.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/tracker/tracker_binding_store.dart';
import 'package:hutatsu/core/tracker/tracker_retry_store.dart';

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
    dir = await Directory.systemTemp.createTemp('jarum99_s99');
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

  test('jarum99: MAL novel spasi/case + title list trim', () {
    Map<String, Object?> row(int id, Object? type, Object? title) => {
          'node': {'id': id, 'title': title, 'media_type': type},
          'list_status': {'status': 'reading', 'score': 8},
        };
    final out = parseMalListPage({
      'data': [
        row(1, ' novel ', '  Judul1  '),
        row(2, 'LIGHT_NOVEL', 'Judul2'),
        row(3, 'manga', '   '),
        row(4, null, 'Judul4'),
      ],
    }, MediaKind.manga);
    expect(out.map((e) => e.item.type).toList(), [
      ProviderType.novel,
      ProviderType.novel,
      ProviderType.manga,
      ProviderType.manga,
    ]);
    expect(out.map((e) => e.item.title).toList(),
        ['Judul1', 'Judul2', '', 'Judul4']);
  });

  test('jarum99: MangaBaka type/title/status kanonik', () async {
    await Hive.box(MangaBakaService.boxName).put('accessToken', 'tok');
    final svc = MangaBakaService(dio);
    addTearDown(svc.dispose);
    Map<String, Object?> row(int id, Object? type, Object? title) => {
          'state': ' Reading ',
          'rating': 80,
          'progress_chapter': 3,
          'Series': {
            'id': id,
            'title': title,
            'type': type,
            'total_chapters': 100,
          },
        };
    adapter.route = (uri) => {
          'data': [
            row(1, ' novel ', '  Judul1  '),
            row(2, 'Novel', 'Judul2'),
            row(3, 'manga', '   '),
            row(4, 'manhwa', 'Judul4'),
          ],
        };
    final out = await svc.fetchList();
    expect(out.map((e) => e.item.type).toList(),
        [ProviderType.novel, ProviderType.novel, ProviderType.manga]);
    expect(out.map((e) => e.item.title).toList(),
        ['Judul1', 'Judul2', 'Judul4']);
    expect(out.first.status, WatchStatus.watching);
    expect(MangaBakaService.statusFrom(['reading']),
        WatchStatus.planning);
    expect(MangaBakaService.statusFrom(123), WatchStatus.planning);
    expect(MangaBakaService.statusFrom(' Completed '),
        WatchStatus.completed);
  });

  test('jarum99: BetaSeries title list trim', () async {
    final svc =
        BetaSeriesService(dio, apiKey: 'test-key', listenForLinks: false);
    addTearDown(svc.dispose);
    await svc.importSession({
      'accessToken': 'seed-token',
      'viewerName': 'viewer7',
      'viewerAvatar': null,
    });
    adapter.route = (uri) {
      if (uri.path.contains('/shows/member')) {
        return {
          'shows': [
            {'id': 1, 'title': '  ShowSatu  ', 'user': <String, Object?>{}},
            {'id': 2, 'title': '   ', 'user': <String, Object?>{}},
          ],
        };
      }
      if (uri.path.contains('/movies/member')) {
        if (uri.queryParameters['state'] != '0') {
          return {'movies': <Object?>[]};
        }
        return {
          'movies': [
            {'id': 3, 'title': '  FilmTiga  '},
          ],
        };
      }
      return {'movies': <Object?>[]};
    };
    final out = await svc.fetchList();
    expect(out.map((e) => e.item.title).toList(),
        ['ShowSatu', '', 'FilmTiga']);
  });

  test('jarum99: Simkl status case/spasi + poster fallback', () async {
    await Hive.box(SimklService.boxName)
        .putAll({'accessToken': 'tok', 'viewerName': 'S'});
    final svc = SimklService(dio);
    addTearDown(svc.dispose);
    adapter.body = {
      'anime': [
        {
          'status': ' Watching ',
          'user_rating': 8,
          'poster': '20/entry1',
          'show': {
            'title': 'Satu',
            'poster': 'bukan poster',
            'ids': {'simkl': 1},
          },
        },
        {
          'status': 'COMPLETED',
          'user_rating': 9,
          'show': {
            'title': 'Dua',
            'poster': '20/dua',
            'ids': {'simkl': 2},
          },
        },
        {
          'status': 'aneh',
          'show': {
            'title': 'Tiga',
            'ids': {'simkl': 3},
          },
        },
      ],
      'shows': [],
      'movies': [],
    };
    final out = await svc.fetchList();
    expect(out.map((e) => e.item.title).toList(), ['Satu', 'Dua']);
    expect(out.map((e) => e.status).toList(),
        [WatchStatus.watching, WatchStatus.completed]);
    expect('${out.first.item.cover}', contains('entry1'));
    expect('${out.last.item.cover}', contains('dua'));
  });

  test('jarum99: binding kunci legacy spasi + remove trim', () async {
    final store = TrackerBindingStore();
    await Hive.box(TrackerBindingStore.boxName)
        .put('src|url', {' Fake ': '725', 'Lain': '88'});
    expect(store.get('src|url'), {'Fake': '725', 'Lain': '88'});
    await store.remove('src|url', ' Lain ');
    expect(store.get('src|url'), {'Fake': '725'});
    await store.remove('src|url', '   ');
    expect(store.get('src|url'), {'Fake': '725'});
    await store.remove('src|url', 'Fake');
    expect(store.get('src|url'), <String, String>{});
  });

  test('jarum99: retry penanda tabrakan + roundtrip stabil', () {
    TrackerQueuedWrite entry(Object? extra) => TrackerQueuedWrite(
          trackerName: 'Fake',
          op: 'updateEntry',
          args: {'malId': 55, 'extra': extra},
          auto: false,
          attempts: 0,
          enqueuedAtMs: 0,
          nextAttemptAtMs: 0,
        );
    expect(entry(Object()).dedupeKey,
        isNot(entry('unsupported:Object').dedupeKey));
    expect(entry(double.nan).dedupeKey,
        isNot(entry('nonfinite:NaN').dedupeKey));
    expect(entry('#s:unsupported:Object').dedupeKey,
        isNot(entry('unsupported:Object').dedupeKey));
    final original = entry({
      1: 'a',
      '#int:1': 'b',
      'x': 'unsupported:Object',
      'y': double.nan,
      'z': Object(),
      'w': '#s:halo',
    });
    final restored = TrackerQueuedWrite.fromMap(original.toMap());
    expect(restored, isNotNull);
    expect(restored!.dedupeKey, original.dedupeKey);
    expect(() => jsonEncode(original.toMap()), returnsNormally);
  });
}
