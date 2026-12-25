// Siklus132: box resume_positions terbuka tipe lain jalur
// lain tidak boleh abort save/get/setWatched/restoreMark;
// tipe asing fail-closed utuh, Box<dynamic> berisi Map
// tetap terbaca + tertulis, junk bukan Map dilewati.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rs132');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  final src = SourceId('src');
  final show = ShowId('show-1');
  final ep = EpisodeId('ep-1');

  test('siklus132 resume box String fail-closed utuh', () async {
    final foreign = await Hive.openBox<String>(ResumeStore.boxName);
    await foreign.put('asing', 'tetap');
    final store = ResumeStore();
    expect(store.get(src, show, ep), isNull);
    await store.save(
      src,
      show,
      ep,
      const Duration(seconds: 90),
      const Duration(minutes: 24),
    );
    await store.setWatched(src, show, ep, watched: true);
    await store.setWatched(src, show, ep, watched: false);
    await store.restoreMark(src, show, ep, null);
    expect(store.get(src, show, ep), isNull);
    expect(foreign.get('asing'), 'tetap');
    expect(foreign.length, 1);
  });

  test('siklus132 resume box dynamic terbaca+tertulis junk dilewati',
      () async {
    final dyn = await Hive.openBox<dynamic>(ResumeStore.boxName);
    await dyn.put('junk', 'bukan-map');
    final store = ResumeStore();
    await store.save(
      src,
      show,
      ep,
      const Duration(seconds: 90),
      const Duration(minutes: 24),
    );
    final mark = store.get(src, show, ep);
    expect(mark, isNotNull);
    expect(mark!.position.inSeconds, 90);
    expect(dyn.get('junk'), 'bukan-map');
  });
}
