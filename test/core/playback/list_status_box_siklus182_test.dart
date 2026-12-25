import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('list182'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign typed list_status fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(ListStatusStore.boxName);
    await foreign.put('k', 'v');
    final store = ListStatusStore();
    expect(store.statusOfKey('k'), isNull);
    await store.setStatusKey('k', WatchStatus.watching);
    await store.setStatusRaw('k', null);
    expect(store.revision.value, 0);
    expect(foreign.length, 1); expect(foreign.get('k'), 'v');
  });
  test('closed and mistyped list_status fail closed then overwrite', () async {
    final store = ListStatusStore();
    expect(store.statusOfKey('k'), isNull);
    await store.setStatusKey('k', WatchStatus.watching);
    expect(store.revision.value, 0);
    final box = await Hive.openBox<dynamic>(ListStatusStore.boxName);
    await box.put('k', 42);
    expect(store.statusOfKey('k'), isNull);
    await store.setStatusKey('k', WatchStatus.watching);
    expect(store.statusOfKey('k'), WatchStatus.watching);
    expect(store.revision.value, 1);
  });
  test('Object list_status write read clear', () async {
    await Hive.openBox<Object>(ListStatusStore.boxName);
    final store = ListStatusStore();
    await store.setStatusKey('k', WatchStatus.watching);
    expect(store.statusOfKey('k'), WatchStatus.watching);
    await store.setStatusRaw('k', null);
    expect(store.statusOfKey('k'), isNull);
  });
  test('Object? list_status write read remove', () async {
    await Hive.openBox<Object?>(ListStatusStore.boxName);
    final store = ListStatusStore();
    await store.setStatusRaw('k', WatchStatus.watching.name);
    expect(store.statusOfKey('k'), WatchStatus.watching);
    await store.setStatusRaw('k', null);
    expect(store.statusOfKey('k'), isNull);
  });
}
