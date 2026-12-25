// Siklus238 RB5 plum: last-source box tipe asing inert
// (cermin box1 siklus216, belum ada di lineage plum).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/source_transparency.dart';
import 'package:hutatsu/core/time/clock.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  late LastSuccessfulSourceStore store;
  const titleKey = 'title238';
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('srctr238');
    Hive.init(dir.path);
    store = LastSuccessfulSourceStore(
      clock: FakeClock(DateTime(2026, 12, 24, 12)),
    );
  });
  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<void> record() => store.record(
        'owner:default',
        const ProfileId('default'),
        titleKey,
        LastSuccessfulSource(
          sourceId: EntityId('a'),
          name: 'Source A',
          quality: '1080p',
          at: DateTime(2026, 12, 24, 11),
        ),
      );

  test('foreign String box: read null, record inert, row intact', () async {
    final box = await Hive.openBox<String>(LastSuccessfulSourceStore.boxName);
    await box.put('keep', 'v');
    expect(store.read('owner:default', const ProfileId('default'), titleKey),
        isNull);
    await record();
    expect(box.get('keep'), 'v');
    expect(box.length, 1);
  });

  test('Object box: record+read round-trip', () async {
    await Hive.openBox<Object>(LastSuccessfulSourceStore.boxName);
    await record();
    expect(
        store.read('owner:default', const ProfileId('default'), titleKey)?.name,
        'Source A');
  });

  test('Object? box: record+read round-trip', () async {
    await Hive.openBox<Object?>(LastSuccessfulSourceStore.boxName);
    await record();
    expect(
        store.read('owner:default', const ProfileId('default'), titleKey)?.name,
        'Source A');
  });

  test('closed box: read null, record inert, no reopen', () async {
    expect(store.read('owner:default', const ProfileId('default'), titleKey),
        isNull);
    await record();
    expect(Hive.isBoxOpen(LastSuccessfulSourceStore.boxName), isFalse);
  });
}
