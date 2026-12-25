import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/sync/detail_handoff.dart';

DetailHandoff _h() => const DetailHandoff(
  profileId: null,
  sourceId: 's1',
  itemId: 'i1',
  itemUrl: 'https://example.com/i1',
  title: 'T',
  type: 'anime',
  isAdult: false,
  episodeId: null,
  episodeNumber: null,
  season: 1,
  category: 'sub',
  tab: 0,
  scrollFraction: 0,
  originDeviceId: 'dev1',
  origin: DetailHandoffOrigin.phone,
  updatedAtMs: 123,
);

void main() {
  late Directory dir;
  final store = HiveDetailHandoffDismissals();

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('rb5s215plum');
    Hive.init(dir.path);
  });

  tearDown(() async {
    await Hive.close();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  test('pin215 box Object? sah terbaca-tertulis persisten', () async {
    final box = await Hive.openBox<Object?>(
      HiveDetailHandoffDismissals.boxName,
    );
    expect(await store.isDismissed(_h()), isFalse);
    await store.dismiss(_h());
    expect(await store.isDismissed(_h()), isTrue);
    expect(box.values, contains(true));
  });

  test('pin215 box Object sah terbaca-tertulis', () async {
    await Hive.openBox<Object>(HiveDetailHandoffDismissals.boxName);
    await store.dismiss(_h());
    expect(await store.isDismissed(_h()), isTrue);
  });

  test('pin215 box asing int default zero-write utuh', () async {
    final box = await Hive.openBox<int>(HiveDetailHandoffDismissals.boxName);
    await box.put('sentinel', 7);
    expect(await store.isDismissed(_h()), isFalse);
    await store.dismiss(_h());
    expect(box.get('sentinel'), 7);
    expect(box.length, 1);
  });

  test('pin215 mistyped default lalu tertimpa', () async {
    final box = await Hive.openBox(HiveDetailHandoffDismissals.boxName);
    await box.put('|dev1|123', 'yes');
    expect(await store.isDismissed(_h()), isFalse);
    await store.dismiss(_h());
    expect(await store.isDismissed(_h()), isTrue);
  });
}
