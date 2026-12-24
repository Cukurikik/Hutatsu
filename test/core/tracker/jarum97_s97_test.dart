// S97 jarum97 sisa siklus96: (1) MAL subtitle media_type
// spasi; (2) MangaBaka start_date num karangan tanggal +
// canonical rusak memblokir read_link sah; (3) BetaSeries
// list poster rusak tanpa fallback show + entry title
// mentah; (4) Simkl ids simkl rusak memblokir simkl_id,
// total entry rusak memblokir media, title media kosong
// memblokir title entry; (5) binding set pin kosong jalur
// tulis menimpa pin sah; (6) retry args kunci nested
// bukan-String tabrakan stringify + nilai non-JSON throw.
// Fix satu definisi kanonik, pin valid utuh.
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
import 'package:hutatsu/core/tracker/tracker_binding_store.dart';
import 'package:hutatsu/core/tracker/tracker_retry_store.dart';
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
    dir = await Directory.systemTemp.createTemp('jarum97_s97');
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

  test('jarum97: MAL subtitle media_type spasi', () async {
    await Hive.box('mal').putAll({'accessToken': 'tok', 'viewerName': 'V'});
    await Hive.box('mal').put(
        'expiresAt', DateTime.now().millisecondsSinceEpoch + 3600000);
    final svc = MalService(dio);
    addTearDown(svc.dispose);
    Map<String, Object?> node(int id, Object? type) => {
          'node': {
            'id': id,
            'title': 'Judul$id',
            'num_episodes': 12,
            'media_type': type,
            'start_season': {'year': 2026, 'season': 'winter'},
          },
        };
    adapter.body = {
      'data': [node(1, '   '), node(2, ' tv '), node(3, 'tv'), node(4, 123)],
    };
    final found = await svc.searchEntries('q', kind: MediaKind.anime);
    expect(found.map((e) => e.subtitle).toList(),
        ['2026', 'TV · 2026', 'TV · 2026', '2026']);
  });

  test('jarum97: MangaBaka start_date num + read_link fallback', () async {
    await Hive.box(MangaBakaService.boxName).put('accessToken', 'tok');
    final svc = MangaBakaService(dio);
    addTearDown(svc.dispose);
    Map<String, Object?> row(int id, Object? start) => {
          'state': 'reading',
          'rating': 80,
          'progress_chapter': 3,
          'start_date': start,
          'Series': {'id': id, 'title': 'Judul$id', 'total_chapters': 100},
        };
    adapter.route = (uri) => {
          'data': [row(1, 20260101), row(2, {'x': 1}), row(3, '2026-01-02')],
        };
    final out = await svc.fetchList();
    expect(out.map((e) => e.updatedAt).toList(),
        [null, null, DateTime.parse('2026-01-02')]);

    Object? canonical;
    Object? readLink;
    adapter.route = (uri) => {
          'data': {
            'state': 'reading',
            'rating': 80,
            'progress_chapter': 3,
            'read_link': readLink,
            'Series': {
              'title': 'Judul',
              'total_chapters': 100,
              'canonical_url': canonical,
            },
          },
        };
    canonical = 'bukan-url';
    readLink = 'https://example.com/read/725';
    var e = await svc.fetchEntry(
        pinnedId: const EntityId('725'), kind: MediaKind.manga);
    expect('${e?.url}', 'https://example.com/read/725');
    canonical = 'https://mangabaka.org/series/725';
    e = await svc.fetchEntry(
        pinnedId: const EntityId('725'), kind: MediaKind.manga);
    expect('${e?.url}', 'https://mangabaka.org/series/725');
    canonical = null;
    readLink = 'javascript:alert(1)';
    e = await svc.fetchEntry(
        pinnedId: const EntityId('725'), kind: MediaKind.manga);
    expect('${e?.url}', '');
  });

  test('jarum97: BetaSeries list fallback show + entry title', () async {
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
            {
              'id': 1,
              'title': 'ShowFallback',
              'images': {
                'poster': 'bukan-url',
                'show': 'https://cdn.example/show1.jpg',
              },
            },
            {
              'id': 2,
              'title': 'ShowValid',
              'images': {'poster': 'https://cdn.example/p2.jpg'},
            },
          ],
        };
      }
      if (uri.path.contains('/movies/member')) {
        if (uri.queryParameters['state'] != '0') {
          return {'movies': <Object?>[]};
        }
        return {
          'movies': [
            {
              'id': 3,
              'title': 'MovieFallback',
              'images': {
                'poster': 'javascript:alert(1)',
                'show': 'https://cdn.example/movie3.jpg',
              },
            },
          ],
        };
      }
      if (uri.path.contains('/movies/movie')) {
        return {
          'movie': {
            'title': '  Judul Film  ',
            'user': {'state': 1},
          },
        };
      }
      if (uri.path.contains('/shows/display')) {
        return {
          'show': {'title': '   ', 'user': <String, Object?>{}},
        };
      }
      return {'movies': <Object?>[]};
    };
    final out = await svc.fetchList();
    expect(out.map((e) => '${e.item.cover}').toList(), [
      'https://cdn.example/show1.jpg',
      'https://cdn.example/p2.jpg',
      'https://cdn.example/movie3.jpg',
    ]);
    final movie = await svc.fetchEntry(
        pinnedId: const EntityId('3'), kind: MediaKind.movie);
    expect(movie?.title, 'Judul Film');
    final show = await svc.fetchEntry(
        pinnedId: const EntityId('1'), kind: MediaKind.anime);
    expect(show?.title, isNull);
  });

  test('jarum97: Simkl ids/total/title fallback terblokir rusak', () async {
    await Hive.box(SimklService.boxName)
        .putAll({'accessToken': 'tok', 'viewerName': 'S'});
    final svc = SimklService(dio);
    addTearDown(svc.dispose);
    adapter.body = {
      'anime': [
        {
          'status': 'watching',
          'user_rating': 8,
          'title': 'JudulSah',
          'total_episodes_count': 'rusak',
          'show': {
            'title': '   ',
            'poster': '20/abc',
            'total_episodes_count': 24,
            'ids': {'simkl': 'abc', 'simkl_id': 42, 'mal': 55},
          },
        },
        {
          'status': 'watching',
          'user_rating': 8,
          'show': {
            'title': 'Valid',
            'poster': '20/def',
            'ids': {'simkl': 7, 'mal': 56},
          },
        },
      ],
      'shows': [],
      'movies': [],
    };
    final out = await svc.fetchList();
    expect(out.map((e) => '${e.item.id}').toList(),
        ['tracker:simkl:42', 'tracker:simkl:7']);
    expect(out.first.item.title, 'JudulSah');
    expect(out.first.totalEpisodes, 24);
    expect(out.last.item.title, 'Valid');
  });

  test('jarum97: binding set pin kosong tidak menimpa pin sah', () async {
    final store = TrackerBindingStore();
    await store.set('src|url', 'Fake', const EntityId('725'));
    expect(store.get('src|url'), {'Fake': '725'});
    await store.set('src|url', 'Fake', const EntityId(''));
    await store.set('src|url', 'Fake', const EntityId('   '));
    await store.set('src|url', '', const EntityId('999'));
    await store.set('src|url', '   ', const EntityId('999'));
    expect(store.get('src|url'), {'Fake': '725'});
    await store.set('src|url', ' Lain ', const EntityId(' 88 '));
    expect(store.get('src|url'), {'Fake': '725', 'Lain': '88'});
  });

  test('jarum97: retry kunci nested bukan-String + nilai non-JSON',
      () async {
    TrackerQueuedWrite entry(Object? nested) => TrackerQueuedWrite(
          trackerName: 'Fake',
          op: 'updateEntry',
          args: {'malId': 55, 'extra': nested},
          auto: false,
          attempts: 0,
          enqueuedAtMs: 0,
          nextAttemptAtMs: 0,
        );
    final both = entry({1: 'a', '1': 'b'});
    final onlyString = entry({'1': 'b'});
    expect(both.dedupeKey, isNot(onlyString.dedupeKey));
    final encoded = jsonEncode(both.toMap());
    expect(encoded, contains('"a"'));
    expect(encoded, contains('"b"'));
    final q = TrackerRetryQueue(MemoryTrackerRetryStore());
    await q.enqueue(both);
    await q.enqueue(onlyString);
    expect(q.length, 2);
    // fromMap: kunci nested bukan-String dari Hive lama
    // tidak tabrakan dengan kunci String yang sama.
    final restored = TrackerQueuedWrite.fromMap({
      'trackerName': 'Fake',
      'op': 'updateEntry',
      'args': {
        'malId': 55,
        'extra': {1: 'a', '1': 'b'},
      },
      'auto': false,
      'attempts': 0,
      'enqueuedAtMs': 0,
      'nextAttemptAtMs': 0,
    });
    expect(restored, isNotNull);
    expect(restored!.dedupeKey, both.dedupeKey);
    // Nilai non-JSON tidak membunuh dedupe/toMap.
    final weird = entry(Object());
    expect(() => weird.dedupeKey, returnsNormally);
    expect(() => jsonEncode(weird.toMap()), returnsNormally);
  });
}
