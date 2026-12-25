import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus90 RB2 lime: a foreign-typed open 'source_health' box must fail
// closed instead of crashing search ordering / skip checks with a
// HiveError on the first health access.
void main() {
  late Directory tempDir;
  late SourceHealthStore store;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('health90_test');
    Hive.init(tempDir.path);
    store = SourceHealthStore();
  });

  tearDown(() async {
    store.dispose();
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: reads fail closed, no crash', () async {
    await Hive.openBox<String>(SourceHealthStore.boxName);
    expect(store.recordOf(EntityId('src-a')), isNull);
    expect(store.statusOf(EntityId('src-a')), SourceHealth.ok);
    expect(store.isSkippable(EntityId('src-a')), isFalse);
    expect(store.playbackFailures(EntityId('src-a')), 0);
  });

  test('foreign-typed open box: writes inert, box untouched', () async {
    final foreign = await Hive.openBox<String>(SourceHealthStore.boxName);
    await foreign.put('keep', 'me');
    var notified = 0;
    store.addListener(() => notified++);
    await store.record(EntityId('src-a'), SourceOutcome.error);
    await store.recordPlayback(EntityId('src-a'), 'title-1', ok: false);
    await store.recordPlayback(EntityId('src-a'), 'title-1', ok: true);
    expect(notified, 0);
    expect(foreign.get('keep'), 'me');
    expect(foreign.length, 1);
  });

  test('foreign-typed open box: init does not crash or reopen', () async {
    final foreign = await Hive.openBox<String>(SourceHealthStore.boxName);
    await foreign.put('keep', 'me');
    await SourceHealthStore.init();
    expect(Hive.box<String>(SourceHealthStore.boxName).get('keep'), 'me');
    expect(store.statusOf(EntityId('src-a')), SourceHealth.ok);
  });

  test('closed box: reads fail closed, write reopens (siklus200) and persists',
      () async {
    expect(store.recordOf(EntityId('src-a')), isNull);
    expect(store.statusOf(EntityId('src-a')), SourceHealth.ok);
    expect(store.isSkippable(EntityId('src-a')), isFalse);
    await store.record(EntityId('src-a'), SourceOutcome.error);
    expect(Hive.isBoxOpen(SourceHealthStore.boxName), isTrue);
  });

  test('normal box: error record and playback strike still work', () async {
    await SourceHealthStore.init();
    await store.record(EntityId('src-a'), SourceOutcome.error);
    expect(store.statusOf(EntityId('src-a')), SourceHealth.dead);
    expect(store.isSkippable(EntityId('src-a')), isTrue);
    await store.recordPlayback(EntityId('src-a'), 'title-1', ok: false);
    expect(store.playbackFailures(EntityId('src-a')), 1);
  });
}
