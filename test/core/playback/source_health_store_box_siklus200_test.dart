import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/source_health_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
void main() {
  late Directory dir;
  const id = EntityId('src200');
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('health200');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });
  test('foreign int source_health defaults zero-write no notify', () async {
    final foreign = await Hive.openBox<int>(SourceHealthStore.boxName);
    await foreign.put('k', 7);
    final store = SourceHealthStore();
    var notified = 0;
    store.addListener(() => notified++);
    expect(store.recordOf(id), isNull);
    expect(store.statusOf(id), SourceHealth.ok);
    expect(store.playbackFailures(id), 0);
    await store.record(id, SourceOutcome.error);
    await store.recordPlayback(id, 't1', ok: false);
    await store.clear(id);
    await store.clearPlayback(id);
    expect(foreign.length, 1);
    expect(foreign.get('k'), 7);
    expect(notified, 0);
  });
  test('foreign bool source_health defaults zero-write', () async {
    final foreign = await Hive.openBox<bool>(SourceHealthStore.boxName);
    await foreign.put('src200', true);
    final store = SourceHealthStore();
    expect(store.recordOf(id), isNull);
    await store.record(id, SourceOutcome.ok);
    expect(foreign.length, 1);
    expect(foreign.get('src200'), isTrue);
  });
  test('mistyped dynamic defaults, overwrite and clear work', () async {
    final box = await Hive.openBox<dynamic>(SourceHealthStore.boxName);
    await box.put('src200', 'dead');
    final store = SourceHealthStore();
    expect(store.recordOf(id), isNull);
    expect(store.statusOf(id), SourceHealth.ok);
    await store.record(id, SourceOutcome.error);
    expect(store.statusOf(id), SourceHealth.dead);
    expect(store.isSkippable(id), isTrue);
    await store.clear(id);
    expect(store.recordOf(id), isNull);
  });
  test('Object source_health read write delete round-trip', () async {
    await Hive.openBox<Object>(SourceHealthStore.boxName);
    final store = SourceHealthStore();
    await store.record(id, SourceOutcome.ok);
    expect(store.recordOf(id), isNotNull);
    await store.recordPlayback(id, 't1', ok: false);
    expect(store.playbackFailures(id), 1);
    await store.clearPlayback(id);
    expect(store.playbackFailures(id), 0);
    await store.clear(id);
    expect(store.recordOf(id), isNull);
  });
  test('Object? source_health read write round-trip', () async {
    await Hive.openBox<Object?>(SourceHealthStore.boxName);
    final store = SourceHealthStore();
    await store.record(id, SourceOutcome.error);
    expect(store.statusOf(id), SourceHealth.dead);
    await store.record(id, SourceOutcome.ok);
    expect(store.statusOf(id), SourceHealth.ok);
  });
  test('closed source_health reopened on write and persists', () async {
    await SourceHealthStore.init();
    final store = SourceHealthStore();
    await store.record(id, SourceOutcome.error);
    await Hive.box<dynamic>(SourceHealthStore.boxName).close();
    expect(store.recordOf(id), isNull);
    await store.record(id, SourceOutcome.ok);
    expect(store.recordOf(id), isNotNull);
    await Hive.box<dynamic>(SourceHealthStore.boxName).close();
    await SourceHealthStore.init();
    expect(store.statusOf(id), SourceHealth.ok);
    expect(store.recordOf(id), isNotNull);
  });
}
