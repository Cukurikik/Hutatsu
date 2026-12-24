// S102 jarum102 sisa siklus101: judul search/fetch
// spasi-saja menutupi fallback + spasi tepi mentah di
// MAL/Simkl/MangaBaka search + MangaBaka fetchEntry
// seriesTitle (trackerTitleText mentah / isNotEmpty
// mentah). BetaSeries search sudah kanonik S100.
// Fix satu definisi trackerEntryTitleText S97,
// pin valid utuh (non-String tetap Unknown/dibuang).
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/tracker/mal_service.dart';
import 'package:hutatsu/core/tracker/mangabaka_service.dart';
import 'package:hutatsu/core/tracker/simkl_service.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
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
  late Dio dio;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum102_s102');
    Hive.init(dir.path);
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

  test('jarum102: MAL search title spasi kanonik', () async {
    await Hive.box('mal').putAll({'accessToken': 'tok', 'viewerName': 'V'});
    await Hive.box('mal').put(
        'expiresAt', DateTime.now().millisecondsSinceEpoch + 3600000);
    final svc = MalService(dio);
    addTearDown(svc.dispose);
    adapter.body = {
      'data': [
        {
          'node': {'id': 1, 'title': '   '}
        },
        {
          'node': {'id': 2, 'title': '  Judul  '}
        },
        {
          'node': {'id': 3, 'title': 123}
        },
      ],
    };
    final out = await svc.searchEntries('judul');
    expect(out.map((e) => e.title).toList(), ['Unknown', 'Judul', 'Unknown']);
  });

  test('jarum102: Simkl search title spasi kanonik', () async {
    await Hive.box(SimklService.boxName)
        .putAll({'accessToken': 'tok', 'viewerName': 'S'});
    final svc = SimklService(dio);
    addTearDown(svc.dispose);
    adapter.body = [
      {
        'title': '   ',
        'ids': {'simkl_id': 1}
      },
      {
        'title': '  Judul  ',
        'ids': {'simkl_id': 2}
      },
      {
        'title': 123,
        'ids': {'simkl_id': 3}
      },
    ];
    final out = await svc.searchEntries('judul');
    expect(out.map((e) => e.title).toList(), ['Unknown', 'Judul', 'Unknown']);
  });

  test('jarum102: MangaBaka search title spasi kanonik', () async {
    final svc = MangaBakaService(dio);
    addTearDown(svc.dispose);
    adapter.body = {
      'data': [
        {'id': 1, 'title': '   '},
        {'id': 2, 'title': '  Judul  '},
        {'id': 3, 'title': ''},
        {'id': 4, 'title': 123},
      ],
    };
    final out = await svc.searchEntries('judul', kind: MediaKind.manga);
    expect(out.map((e) => e.title).toList(), ['Judul']);
    expect(out.map((e) => '${e.id}').toList(), ['2']);
  });

  test('jarum102: MangaBaka fetchEntry seriesTitle spasi kanonik', () async {
    await Hive.box(MangaBakaService.boxName).put('accessToken', 'tok');
    final svc = MangaBakaService(dio);
    addTearDown(svc.dispose);
    adapter.body = {
      'data': {
        'state': 'reading',
        'progress_chapter': 3,
        'Series': {'id': 11, 'title': '   '},
      },
    };
    final blank = await svc.fetchEntry(
        pinnedId: const EntityId('11'), kind: MediaKind.manga);
    expect(blank, isNotNull);
    expect(blank!.title, '');
    adapter.body = {
      'data': {
        'state': 'reading',
        'progress_chapter': 3,
        'Series': {'id': 11, 'title': '  Judul  '},
      },
    };
    final ok = await svc.fetchEntry(
        pinnedId: const EntityId('11'), kind: MediaKind.manga);
    expect(ok!.title, 'Judul');
  });
}
