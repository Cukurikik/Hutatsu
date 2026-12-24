// S87 jarum87: cast mentah anilist_service jalur mediaEntry
// (fetchEntry airingAt/score/status/progress/episodes/chapters/
// nextAiringEpisode `as num?`/`as String?`), search (cover medium
// `as String?`, episodes/format/seasonYear) dan _resolveByTitle
// novel (top id `as num` non-null + chapters `as num?`) — sisa
// siklus86. Nilai non-tipe dari GraphQL tidak boleh TypeError
// meruntuhkan sync sheet / match-fixer / resolusi novel;
// fail-closed per-field memakai helper _svc* siklus86 satu
// definisi, data valid tidak berubah (pin valid tiap jalur).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_service.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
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
  ) async {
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
  late AniListService svc;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum87_s87');
    Hive.init(dir.path);
    await AniListStore.init();
    adapter = _Adapter();
    final dio = Dio()..httpClientAdapter = adapter;
    final store = AniListStore();
    await store.saveSession(token: 'tok', expiresAt: 0);
    await store.saveViewer(id: EntityNumericId(1), name: 'Ani');
    svc = AniListService(dio);
  });

  tearDown(() async {
    svc.dispose();
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('S87 fetchEntry cast rusak fail-closed, valid utuh', () async {
    adapter.body = {
      'data': {
        'Media': {
          'title': {'romaji': 'Judul'},
          'episodes': '12',
          'chapters': '24',
          'nextAiringEpisode': {'episode': '4', 'airingAt': 'x'},
          'mediaListEntry': {'status': 7, 'progress': '3', 'score': '9'},
        },
      },
    };
    final bad = await svc.fetchEntry(pinnedId: EntityId('7'));
    expect(bad, isNotNull);
    expect(bad!.onList, isTrue);
    expect(bad.title, 'Judul');
    expect(bad.status, isNull);
    expect(bad.score, isNull);
    expect(bad.progress, isNull);
    expect(bad.maxEpisodes, isNull);
    expect(bad.chapters, isNull);
    expect(bad.nextAiringEpisode, isNull);
    expect(bad.nextAiringAt, isNull);

    adapter.body = {
      'data': {
        'Media': {
          'title': {'romaji': 'Judul'},
          'episodes': 12,
          'nextAiringEpisode': {'episode': 4, 'airingAt': 1700000000},
          'mediaListEntry': {'status': 'CURRENT', 'progress': 3, 'score': 9},
        },
      },
    };
    final ok = await svc.fetchEntry(pinnedId: EntityId('7'));
    expect(ok!.status, WatchStatus.watching);
    expect(ok.score, 9.0);
    expect(ok.progress, 3);
    expect(ok.maxEpisodes, 12);
    expect(ok.nextAiringEpisode, 4);
    expect(ok.nextAiringAt,
        DateTime.fromMillisecondsSinceEpoch(1700000000 * 1000));
  });

  test('S87 searchEntries cast rusak fail-closed, valid utuh', () async {
    adapter.body = {
      'data': {
        'Page': {
          'media': [
            {
              'id': 10,
              'title': {'romaji': 'Rusak'},
              'coverImage': {'medium': 7},
              'episodes': '12',
              'format': 7,
              'seasonYear': '2020',
            },
            {
              'id': 11,
              'title': {'romaji': 'Valid'},
              'coverImage': {'medium': 'https://img.example/11.jpg'},
              'episodes': 12,
              'format': 'TV_SPECIAL',
              'seasonYear': 2020,
            },
          ],
        },
      },
    };
    final out = await svc.searchEntries('judul');
    expect(out.length, 2);
    expect(out[0].cover, isNull);
    expect(out[0].maxEpisodes, isNull);
    expect(out[0].subtitle, isNull);
    expect(out[1].cover, 'https://img.example/11.jpg');
    expect(out[1].maxEpisodes, 12);
    expect(out[1].subtitle, 'TV SPECIAL · 2020');
  });

  test('S87 resolve novel top id rusak fail-closed null', () async {
    adapter.body = {
      'data': {
        'Page': {
          'media': [
            {'id': '55', 'chapters': '5'},
          ],
        },
      },
    };
    final out = await svc.fetchEntry(
      title: 'Novel Judul',
      kind: MediaKind.manga,
      novel: true,
    );
    expect(out, isNull);
  });
}
