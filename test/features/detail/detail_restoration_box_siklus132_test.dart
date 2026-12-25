// Siklus132: box detail_restoration terbuka Box<dynamic>
// berisi Map sah harus terbaca + tertulis + ter-clear;
// tipe asing fail-closed utuh, junk bukan Map dilewati.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_restoration.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('dr132');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    if (dir.existsSync()) await dir.delete(recursive: true);
  });

  final snap = DetailRestorationSnapshot(
    tab: 1,
    season: 2,
    category: 'dub',
    episodeId: 'ep-7',
    scrollFraction: 0.42,
    isAdult: false,
    updatedAtMs: DateTime.now().millisecondsSinceEpoch,
  );
  final src = SourceId('src');
  final url = WebUrl('https://example.invalid/title-1');

  test('siklus132 restoration box String fail-closed utuh', () async {
    final foreign =
        await Hive.openBox<String>(DetailRestorationStore.boxName);
    await foreign.put('asing', 'tetap');
    final store = DetailRestorationStore();
    expect(store.read(null, src, url), isNull);
    await store.write(null, src, url, snap);
    await store.clear(null, src, url);
    expect(store.read(null, src, url), isNull);
    expect(foreign.get('asing'), 'tetap');
    expect(foreign.length, 1);
  });

  test('siklus132 restoration box dynamic terbaca+tertulis junk dilewati',
      () async {
    final dyn =
        await Hive.openBox<dynamic>(DetailRestorationStore.boxName);
    await dyn.put('junk', 'bukan-map');
    final store = DetailRestorationStore();
    await store.write(null, src, url, snap);
    final read = store.read(null, src, url);
    expect(read, isNotNull);
    expect(read!.tab, 1);
    expect(read.episodeId, 'ep-7');
    await store.clear(null, src, url);
    expect(store.read(null, src, url), isNull);
    expect(dyn.get('junk'), 'bukan-map');
  });
}
