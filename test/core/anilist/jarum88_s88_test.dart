import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/anilist/anilist_store.dart';
import 'package:hutatsu/core/tracker/tracker.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// S88 jarum88: box rows pendingScrobbles cast mentah
// (episode/malId/title/kind/novel as int?/String?/bool? di
// service flush/discard + store queue/remove, pending
// non-List `as List?`). Satu baris korup di box/import =
// TypeError meracuni flushPending/queueScrobble/
// removePending selamanya (penghapusan barisnya sendiri
// ikut cast). Fix: sanitasi fail-closed per-field satu
// definisi di batas pendingScrobbles, pola _heldByOwner
// S70; baris valid tidak berubah.
void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum88_test');
    Hive.init(dir.path);
    await AniListStore.init();
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('jarum88: field korup jadi null/false per-field, '
      'baris valid utuh', () async {
    await Hive.box('anilist').put('pending', [
      {
        'malId': '21',
        'title': 7,
        'episode': '3',
        'kind': 9,
        'novel': 'yes',
      },
      {
        'malId': 21,
        'title': 'Naruto',
        'episode': 3,
        'kind': 'manga',
        'novel': true,
      },
    ]);
    final rows = AniListStore().pendingScrobbles;
    expect(rows, hasLength(2));
    expect(rows[0]['malId'], isNull);
    expect(rows[0]['title'], isNull);
    expect(rows[0]['episode'], isNull);
    expect(rows[0]['kind'], isNull);
    expect(rows[0]['novel'], isFalse);
    // Pin valid: tidak berubah sama sekali.
    expect(rows[1], {
      'malId': 21,
      'title': 'Naruto',
      'episode': 3,
      'kind': 'manga',
      'novel': true,
    });
  });

  test('jarum88: queue/remove di atas baris korup tidak '
      'TypeError, baris korup bisa dibuang', () async {
    await Hive.box('anilist').put('pending', [
      {
        'malId': '21',
        'title': 7,
        'episode': '3',
        'kind': 9,
        'novel': 'yes',
      },
    ]);
    final store = AniListStore();
    await store.queueScrobble(malId: MalId(5), episode: 1);
    expect(store.pendingScrobbles, hasLength(2));
    // Identitas tersanitasi baris korup: malId/title null,
    // kind null dibaca anime (semantik lama), novel false.
    await store.removePending(kind: MediaKind.anime);
    final rows = store.pendingScrobbles;
    expect(rows, hasLength(1));
    expect(rows.single['malId'], 5);
    expect(rows.single['episode'], 1);
  });

  test('jarum88: pending non-List jadi antrean kosong, '
      'bukan TypeError', () async {
    await Hive.box('anilist').put('pending', {'malId': 21});
    final store = AniListStore();
    expect(store.pendingScrobbles, isEmpty);
    await Hive.box('anilist').put('pending', 'korup');
    expect(store.pendingScrobbles, isEmpty);
    await store.queueScrobble(malId: MalId(5), episode: 2);
    expect(store.pendingScrobbles.single['episode'], 2);
  });
}
