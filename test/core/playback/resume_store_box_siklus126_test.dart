// Siklus126: box resume_positions terbuka tipe lain jalur
// lain tidak boleh abort get/save/setWatched; tipe asing
// fail-closed utuh, Box<dynamic> Map tetap terbaca.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/resume_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const src = SourceId('src');
  const show = ShowId('show');
  const ep = EpisodeId('ep1');

  test('siklus126 resume box String fail-closed utuh', () async {
    final dir = await Directory.systemTemp.createTemp('rs126s');
    Hive.init(dir.path);
    final foreign = await Hive.openBox<String>(ResumeStore.boxName);
    await foreign.put('asing', 'tetap');
    final store = ResumeStore();
    expect(store.get(src, show, ep), isNull);
    await store.save(src, show, ep, const Duration(seconds: 5),
        const Duration(minutes: 1));
    await store.setWatched(src, show, ep, watched: true);
    expect(foreign.get('asing'), 'tetap');
    expect(foreign.length, 1);
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('siklus126 resume box dynamic Map terbaca+tertulis', () async {
    final dir = await Directory.systemTemp.createTemp('rs126d');
    Hive.init(dir.path);
    final dyn = await Hive.openBox<dynamic>(ResumeStore.boxName);
    await dyn.put('junk', 'bukan-map');
    final store = ResumeStore();
    await store.save(src, show, ep, const Duration(seconds: 30),
        const Duration(minutes: 1));
    expect(store.get(src, show, ep)?.position,
        const Duration(seconds: 30));
    await Hive.close();
    await dir.delete(recursive: true);
  });
}
