import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory tmp;
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('resume_test');
    Hive.init(tmp.path);
    await ResumeStore.init();
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    await tmp.delete(recursive: true);
  });

  test('save then get round-trips a position', () async {
    final store = ResumeStore();
    await store.save(SourceId('allanime'), ShowId('show-1'), EpisodeId('ep-1'), const Duration(seconds: 90), const Duration(minutes: 24));
    final mark = store.get(SourceId('allanime'), ShowId('show-1'), EpisodeId('ep-1'));
    expect(mark, isNotNull);
    expect(mark!.position.inSeconds, 90);
    expect(mark.duration.inMinutes, 24);
    expect(mark.finished, false);
  });

  test('manual watched marks survive progress saves and explicit unwatch clears them', () async {
    final store = ResumeStore();
    await store.setWatched(SourceId('source'), ShowId('show'), EpisodeId('episode'), watched: true);
    await store.save(SourceId('source'), ShowId('show'), EpisodeId('episode'), const Duration(minutes: 3), const Duration(minutes: 24));
    expect(store.get(SourceId('source'), ShowId('show'), EpisodeId('episode'))!.markedWatched, isTrue);
    expect(store.get(SourceId('source'), ShowId('show'), EpisodeId('episode'))!.position.inMinutes, 3);
    await store.setWatched(SourceId('source'), ShowId('show'), EpisodeId('episode'), watched: false);
    expect(store.get(SourceId('source'), ShowId('show'), EpisodeId('episode')), isNull);
    await store.save(SourceId('source'), ShowId('show'), EpisodeId('episode'), const Duration(minutes: 3), const Duration(minutes: 24));
    expect(store.get(SourceId('source'), ShowId('show'), EpisodeId('episode'))!.finished, isFalse);
  });

  test('get returns null for unknown episode', () {
    expect(ResumeStore().get(SourceId('allanime'), ShowId('show-1'), EpisodeId('nope')), isNull);
  });

  test('same episode id in a different show does not collide', () async {
    final store = ResumeStore();
    await store.save(SourceId('allanime'), ShowId('show-A'), EpisodeId('S1E1'), const Duration(seconds: 90), const Duration(minutes: 24));
    // Same source + episode id, different show — must be a separate position.
    expect(store.get(SourceId('allanime'), ShowId('show-B'), EpisodeId('S1E1')), isNull);
    expect(store.get(SourceId('allanime'), ShowId('show-A'), EpisodeId('S1E1'))!.position.inSeconds, 90);
  });

  test('finished is true when near the end (>92%)', () async {
    final store = ResumeStore();
    await store.save(SourceId('allanime'), ShowId('show-1'), EpisodeId('ep-2'), const Duration(minutes: 23, seconds: 30),
        const Duration(minutes: 24));
    expect(store.get(SourceId('allanime'), ShowId('show-1'), EpisodeId('ep-2'))!.finished, true);
  });
}
