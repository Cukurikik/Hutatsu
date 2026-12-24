// S89 jarum89: map caches anilist_store `as Map?`
// (213/224/231/242/249/260/267/273) + customListNames
// Viewer `as Map?` anilist_api:172. Nilai non-Map di
// box/import (List/String/int/bool) = TypeError di
// reader DAN writer cache, meracuni cache selamanya
// (penulisnya sendiri ikut cast); Map berkunci non-String
// = TypeError di Map<String,dynamic>.from writer.
// Viewer non-Map dari GraphQL = TypeError lolos dari
// customListNames/addCustomList, bukan [] fail-closed
// seperti opts/list/names di bawahnya yang sudah is-Map.
// Fix: satu definisi _cacheMap fail-closed di batas
// baca box (non-Map = cache kosong, kunci non-String
// dibuang, entri valid utuh) + guard is-Map Viewer.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_api.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

class _QueueAdapter implements HttpClientAdapter {
  _QueueAdapter(this.queue);
  final List<Object?> queue;
  @override
  void close({bool force = false}) {}
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async =>
      ResponseBody.fromString(
        jsonEncode({'data': queue.removeAt(0)}),
        200,
        headers: {
          'content-type': ['application/json'],
        },
      );
}

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum89_test');
    Hive.init(dir.path);
    await AniListStore.init();
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('jarum89: cache non-Map reader null/0, writer pulih, '
      'pin valid utuh', () async {
    final box = Hive.box('anilist');
    await box.put('mal2al', ['rusak']);
    await box.put('title2al', 'rusak');
    await box.put('mediaEps', 7);
    await box.put('scrobbled', true);
    final store = AniListStore();
    expect(store.cachedMediaId(MalId(21)), isNull);
    expect(store.cachedMediaIdByTitle('Naruto'), isNull);
    expect(store.cachedEpisodes(MediaId(99)), isNull);
    expect(store.scrobbledProgress(MediaId(99)), 0);
    // Writer tidak ikut TypeError: cache korup diganti bersih.
    await store.cacheMediaId(MalId(21), MediaId(99));
    await store.cacheMediaIdByTitle('Naruto', MediaId(99));
    await store.cacheEpisodes(MediaId(99), 220);
    await store.setScrobbledProgress(MediaId(99), 3);
    expect(store.cachedMediaId(MalId(21)), 99);
    expect(store.cachedMediaIdByTitle('Naruto'), 99);
    expect(store.cachedEpisodes(MediaId(99)), 220);
    expect(store.scrobbledProgress(MediaId(99)), 3);
    // Pin valid: entri lama utuh saat writer menambah.
    await store.cacheMediaId(MalId(22), MediaId(100));
    expect(store.cachedMediaId(MalId(21)), 99);
    expect(store.cachedMediaId(MalId(22)), 100);
  });

  test('jarum89: kunci non-String dibuang fail-closed, '
      'entri String utuh', () async {
    await Hive.box('anilist').put('mal2al', {21: 99, '22': 100});
    final store = AniListStore();
    expect(store.cachedMediaId(MalId(22)), 100);
    expect(store.cachedMediaId(MalId(21)), isNull);
    await store.cacheMediaId(MalId(23), MediaId(101));
    expect(store.cachedMediaId(MalId(22)), 100);
    expect(store.cachedMediaId(MalId(23)), 101);
  });

  test('jarum89: Viewer non-Map customListNames [] '
      'fail-closed, pin valid utuh', () async {
    final api = AniListApi(
      Dio()
        ..httpClientAdapter = _QueueAdapter([
          {'Viewer': 'rusak'},
          {'Viewer': [1, 2]},
          {
            'Viewer': {
              'mediaListOptions': {
                'animeList': {
                  'customLists': ['Favorit', 7, 'Selesai'],
                },
              },
            },
          },
        ]),
      () => 't',
    );
    expect(
      await api.customListNames(MediaKind.anime, stillCurrent: () => true),
      isEmpty,
    );
    expect(
      await api.customListNames(MediaKind.anime, stillCurrent: () => true),
      isEmpty,
    );
    // Pin valid: nama String utuh berurutan, non-String dibuang.
    expect(
      await api.customListNames(MediaKind.anime, stillCurrent: () => true),
      ['Favorit', 'Selesai'],
    );
  });
}
