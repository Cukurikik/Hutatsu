import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_restoration.dart';

DetailRestorationSnapshot _snap() => const DetailRestorationSnapshot(
  tab: 1,
  season: 2,
  category: 'dub',
  episodeId: 'ep-7',
  scrollFraction: 0.42,
  isAdult: false,
  updatedAtMs: 1800000000000,
);

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('detail_box242');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  test('siklus242 box dynamic/Object?/Object: snapshot terbaca+tertulis+clear', () async {
    final url = WebUrl('https://example.com/title/1');
    for (final open in <Future<void> Function()>[
      () async => Hive.openBox<dynamic>(DetailRestorationStore.boxName),
      () async => Hive.openBox<Object?>(DetailRestorationStore.boxName),
      () async => Hive.openBox<Object>(DetailRestorationStore.boxName),
    ]) {
      await open();
      final store = DetailRestorationStore();
      await store.write(null, SourceId('src'), url, _snap());
      expect(store.read(null, SourceId('src'), url)?.episodeId, 'ep-7');
      expect(store.read('lain', SourceId('src'), url), isNull);
      await store.clear(null, SourceId('src'), url);
      expect(store.read(null, SourceId('src'), url), isNull);
      await Hive.deleteFromDisk();
      Hive.init(dir.path);
    }
  });

  test('siklus242 box asing String inert zero-write utuh', () async {
    final box = await Hive.openBox<String>(DetailRestorationStore.boxName);
    await box.put('asing', 'tetap');
    final store = DetailRestorationStore();
    final url = WebUrl('https://example.com/title/1');
    expect(store.read(null, SourceId('src'), url), isNull);
    await store.write(null, SourceId('src'), url, _snap());
    await store.clear(null, SourceId('src'), url);
    expect(box.length, 1);
    expect(box.get('asing'), 'tetap');
  });

  test('siklus242 box tertutup inert tanpa reopen', () async {
    final store = DetailRestorationStore();
    final url = WebUrl('https://example.com/title/1');
    expect(store.read(null, SourceId('src'), url), isNull);
    await store.write(null, SourceId('src'), url, _snap());
    await store.clear(null, SourceId('src'), url);
    expect(Hive.isBoxOpen(DetailRestorationStore.boxName), isFalse);
  });

  test('siklus242 junk non-Map null lalu tertimpa sah', () async {
    final box = await Hive.openBox<dynamic>(DetailRestorationStore.boxName);
    final store = DetailRestorationStore();
    final url = WebUrl('https://example.com/title/1');
    await store.write(null, SourceId('src'), url, _snap());
    // Timpa nilai sah dengan junk lewat box mentah: baca null.
    final key = box.keys.single;
    await box.put(key, 'junk');
    expect(store.read(null, SourceId('src'), url), isNull);
    await store.write(null, SourceId('src'), url, _snap());
    expect(store.read(null, SourceId('src'), url)?.episodeId, 'ep-7');
  });
}
