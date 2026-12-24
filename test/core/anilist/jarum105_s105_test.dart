import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/tracker/tracker.dart';

// Siklus105 jarum105: kind pending ber-spasi/kapital
// harus kanonik satu definisi mediaKindFromName
// (pola trackerEnumText S99 yang sudah dipakai hub).
// Sebelum fix: mediaKindFromName cocok persis saja,
// jadi baris lama kind ' Manga '/'MANGA' dibaca anime:
// dedupe queue manga gagal (dua baris) dan
// removePending manga gagal menghapusnya, replay
// flush/discard/adopt ikut salah daftar.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum105');
    Hive.init(dir.path);
    await AniListStore.init();
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('mediaKindFromName trim dan huruf kecil kanonik', () {
    expect(mediaKindFromName(' Manga '), MediaKind.manga);
    expect(mediaKindFromName('MANGA'), MediaKind.manga);
    expect(mediaKindFromName(' Tv '), MediaKind.tv);
    expect(mediaKindFromName('MOVIE'), MediaKind.movie);
    expect(mediaKindFromName(' Anime '), MediaKind.anime);
  });

  test('queue manga dedupe baris lama kind ber-spasi', () async {
    await Hive.box(AniListStore.boxName).put('pending', [
      {
        'malId': null,
        'title': 'Frieren',
        'episode': 3,
        'kind': ' Manga ',
        'novel': false,
      },
    ]);
    final store = AniListStore();
    await store.queueScrobble(
      title: 'Frieren',
      episode: 5,
      kind: MediaKind.manga,
    );
    final rows = store.pendingScrobbles;
    expect(rows, hasLength(1));
    expect(rows.single['episode'], 5);
    expect(rows.single['kind'], 'manga');
  });

  test('removePending manga menghapus baris kind kapital', () async {
    await Hive.box(AniListStore.boxName).put('pending', [
      {
        'malId': null,
        'title': 'Frieren',
        'episode': 3,
        'kind': 'MANGA',
        'novel': false,
      },
    ]);
    final store = AniListStore();
    await store.removePending(title: 'Frieren', kind: MediaKind.manga);
    expect(store.pendingScrobbles, isEmpty);
  });

  test('pin: null, kosong, tak dikenal tetap anime', () async {
    expect(mediaKindFromName(null), MediaKind.anime);
    expect(mediaKindFromName(''), MediaKind.anime);
    expect(mediaKindFromName('   '), MediaKind.anime);
    expect(mediaKindFromName('something-else'), MediaKind.anime);
    for (final k in MediaKind.values) {
      expect(mediaKindFromName(k.name), k, reason: k.name);
    }
    await Hive.box(AniListStore.boxName).put('pending', [
      {
        'malId': null,
        'title': 'Frieren',
        'episode': 3,
        'kind': 'something-else',
        'novel': false,
      },
    ]);
    final store = AniListStore();
    await store.removePending(title: 'Frieren', kind: MediaKind.anime);
    expect(store.pendingScrobbles, isEmpty);
  });
}
