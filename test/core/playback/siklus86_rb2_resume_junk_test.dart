// Siklus86 RB2 lime: ResumeStore fail-closed junk + box
// tertutup. get() dulu cast `as num?` crash pada junk
// non-num/NaN di box resume_positions (korup/penulis asing/
// backup-transfer), Map.from crash kunci non-string, dan
// Hive.box<Map> polos crash HiveError saat box tertutup di
// detail episode list/player. Baca junk harus 0/fail-closed,
// tulis box tertutup inert, nilai sah utuh persis.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  const src = SourceId('src86');
  const show = ShowId('show86');
  const ep = EpisodeId('ep86');

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('resume_s86');
    Hive.init(dir.path);
    await ResumeStore.init();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('nilai sah utuh: save/get/setWatched/restoreMark', () async {
    final store = ResumeStore();
    expect(store.get(src, show, ep), isNull);
    await store.save(src, show, ep, const Duration(seconds: 30),
        const Duration(seconds: 100));
    var mark = store.get(src, show, ep)!;
    expect(mark.position, const Duration(seconds: 30));
    expect(mark.duration, const Duration(seconds: 100));
    expect(mark.finished, isFalse);
    await store.setWatched(src, show, ep, watched: true);
    mark = store.get(src, show, ep)!;
    expect(mark.markedWatched, isTrue);
    expect(mark.position, const Duration(seconds: 30));
    await store.restoreMark(src, show, ep, null);
    expect(store.get(src, show, ep), isNull);
  });

  test('junk non-num fail-closed 0, bukan crash', () async {
    final store = ResumeStore();
    await store.save(src, show, ep, const Duration(seconds: 30),
        const Duration(seconds: 100));
    final box = Hive.box<Map>(ResumeStore.boxName);
    final key = box.keys.single;
    await box.put(key, <String, Object?>{
      'positionMs': 'tiga puluh',
      'durationMs': true,
      'markedWatched': 'yes',
    });
    final mark = store.get(src, show, ep)!;
    expect(mark.position, Duration.zero);
    expect(mark.duration, Duration.zero);
    expect(mark.markedWatched, isFalse);
    expect(mark.finished, isFalse);
  });

  test('NaN/Infinity/negatif/huge fail-closed terbatas', () async {
    final store = ResumeStore();
    await store.save(src, show, ep, const Duration(seconds: 30),
        const Duration(seconds: 100));
    final box = Hive.box<Map>(ResumeStore.boxName);
    final key = box.keys.single;
    for (final junk in <num>[double.nan, double.infinity, -5000]) {
      await box.put(key, <String, Object?>{
        'positionMs': junk,
        'durationMs': junk,
      });
      final mark = store.get(src, show, ep)!;
      expect(mark.position, Duration.zero, reason: '$junk');
      expect(mark.duration, Duration.zero, reason: '$junk');
    }
    await box.put(key, <String, Object?>{
      'positionMs': 1e30,
      'durationMs': 1e30,
    });
    final huge = store.get(src, show, ep)!;
    expect(huge.position.inMilliseconds, lessThanOrEqualTo(2592000000));
    expect(huge.duration.inMilliseconds, lessThanOrEqualTo(2592000000));
  });

  test('kunci non-string diabaikan, field sah terbaca', () async {
    final store = ResumeStore();
    await store.save(src, show, ep, const Duration(seconds: 30),
        const Duration(seconds: 100));
    final box = Hive.box<Map>(ResumeStore.boxName);
    final key = box.keys.single;
    await box.put(key, <Object?, Object?>{
      1: 'asing',
      'positionMs': 5000,
      'durationMs': 10000,
    });
    final mark = store.get(src, show, ep)!;
    expect(mark.position, const Duration(seconds: 5));
    expect(mark.duration, const Duration(seconds: 10));
    // setWatched di atas junk kunci non-string juga tidak crash
    // dan mempertahankan angka sah.
    await store.setWatched(src, show, ep, watched: true);
    final after = store.get(src, show, ep)!;
    expect(after.markedWatched, isTrue);
    expect(after.position, const Duration(seconds: 5));
  });

  test('box tertutup: baca null, tulis inert, nilai lama utuh',
      () async {
    final store = ResumeStore();
    await store.save(src, show, ep, const Duration(seconds: 30),
        const Duration(seconds: 100));
    await Hive.box<Map>(ResumeStore.boxName).close();
    expect(store.get(src, show, ep), isNull);
    await store.save(src, show, ep, const Duration(seconds: 90),
        const Duration(seconds: 100));
    await store.setWatched(src, show, ep, watched: true);
    await store.restoreMark(src, show, ep, null);
    await ResumeStore.init();
    final mark = store.get(src, show, ep)!;
    expect(mark.position, const Duration(seconds: 30));
    expect(mark.markedWatched, isFalse);
  });

  test('save negatif disimpan 0, bukan posisi negatif', () async {
    final store = ResumeStore();
    await store.save(src, show, ep, const Duration(seconds: -5),
        const Duration(seconds: -1));
    final mark = store.get(src, show, ep)!;
    expect(mark.position, Duration.zero);
    expect(mark.duration, Duration.zero);
    expect(mark.finished, isFalse);
  });
}
