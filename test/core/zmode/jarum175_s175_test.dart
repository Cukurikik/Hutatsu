import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/source_score_store.dart';

void main() {
  late Directory dir;
  late SourceScoreStore store;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum175');
    Hive.init(dir.path);
    store = await SourceScoreStore.open();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('jarum175 corrupt negative tally reads as zero and heals on bump',
      () async {
    await Hive.box<int>(SourceScoreStore.boxName).put('hianime', -5);
    expect(store.plays(EntityId('hianime')), 0);
    await store.bump(EntityId('hianime'));
    expect(store.plays(EntityId('hianime')), 1);
  });

  test('jarum175 blank source id never enters the shared bucket', () async {
    await store.bump(EntityId(''));
    await store.bump(EntityId('  '));
    expect(store.plays(EntityId('')), 0);
    expect(store.plays(EntityId('  ')), 0);
    expect(Hive.box<int>(SourceScoreStore.boxName).isEmpty, isTrue);
  });

  test('jarum175 legit tallies are preserved exactly', () async {
    await store.bump(EntityId('hianime'));
    await store.bump(EntityId('hianime'));
    await store.bump(EntityId('animecube'));
    expect(store.plays(EntityId('hianime')), 2);
    expect(store.plays(EntityId('animecube')), 1);
    expect(store.plays(EntityId('never-used')), 0);
  });
}
