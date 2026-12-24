import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/tracker/tracker.dart';

// Siklus104 jarum104: identitas title pending scrobble
// harus kanonik — spasi tepi/saja bukan identitas beda.
// Sebelum fix: _cleanPendingRow menyimpan title mentah
// dan _pendingKey hanya lowercase, jadi 'Yuru Camp' vs
// '  yuru camp  ' jadi dua baris, removePending judul
// bersih gagal menghapus baris ber-spasi, dan title
// spasi-saja beda kunci dari title null.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum104');
    Hive.init(dir.path);
    await AniListStore.init();
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('queue title ber-spasi tepi dedupe dengan judul bersih', () async {
    final store = AniListStore();
    await store.queueScrobble(title: 'Yuru Camp', episode: 3);
    await store.queueScrobble(title: '  yuru camp  ', episode: 5);
    final rows = store.pendingScrobbles;
    expect(rows, hasLength(1));
    expect(rows.single['episode'], 5);
    expect(rows.single['title'], 'yuru camp');
  });

  test('removePending judul bersih menghapus baris ber-spasi lama', () async {
    await Hive.box(AniListStore.boxName).put('pending', [
      {'malId': null, 'title': '  Yuru Camp  ', 'episode': 3, 'kind': 'anime', 'novel': false},
    ]);
    final store = AniListStore();
    await store.removePending(title: 'yuru camp', kind: MediaKind.anime);
    expect(store.pendingScrobbles, isEmpty);
  });

  test('title spasi-saja dibaca null dan sekunci dengan title null', () async {
    await Hive.box(AniListStore.boxName).put('pending', [
      {'malId': null, 'title': '   ', 'episode': 3, 'kind': 'anime', 'novel': false},
    ]);
    final store = AniListStore();
    expect(store.pendingScrobbles.single['title'], isNull);
    await store.queueScrobble(title: null, episode: 7);
    final rows = store.pendingScrobbles;
    expect(rows, hasLength(1));
    expect(rows.single['episode'], 7);
  });

  test('pin: judul bersih dan malId utuh tidak berubah', () async {
    final store = AniListStore();
    await store.queueScrobble(title: 'Frieren', episode: 2);
    await store.queueScrobble(title: 'Frieren', episode: 1);
    var rows = store.pendingScrobbles;
    expect(rows, hasLength(1));
    expect(rows.single['episode'], 2);
    expect(rows.single['title'], 'Frieren');
    await store.removePending(title: 'Frieren', kind: MediaKind.anime);
    expect(store.pendingScrobbles, isEmpty);
    rows = store.pendingScrobbles;
    expect(rows, isEmpty);
  });
}
