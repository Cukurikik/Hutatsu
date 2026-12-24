import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus93 RB2 lime: a foreign-typed open 'list_status' box must
// fail closed instead of crashing status reads/writes with a
// HiveError on the first list-status access.
MediaItem _item() => MediaItem(
      id: const EntityId('id1'),
      sourceId: const SourceId('src'),
      title: 'Title',
      cover: const ImageUrl('cover.png'),
      url: const WebUrl('https://x/id1'),
      type: ProviderType.anime,
    );

void main() {
  late Directory tempDir;
  late ListStatusStore store;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('list_status93_test');
    Hive.init(tempDir.path);
    store = ListStatusStore();
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: reads null, no crash', () async {
    await Hive.openBox<String>(ListStatusStore.boxName);
    expect(store.statusOf(_item()), isNull);
    expect(store.statusOfKey('k'), isNull);
  });

  test('foreign-typed open box: writes inert, box untouched', () async {
    final foreign = await Hive.openBox<String>(ListStatusStore.boxName);
    await foreign.put('keep', 'me');
    final before = store.revision.value;
    await store.setStatus(_item(), WatchStatus.watching);
    await store.setStatusKey('k', WatchStatus.completed);
    await store.remove(_item());
    await store.setStatusRaw('k', 'watching');
    await store.setStatusRaw('keep', null);
    expect(foreign.get('keep'), 'me');
    expect(foreign.length, 1);
    expect(store.revision.value, before);
  });

  test('foreign-typed open box: init does not crash or reopen', () async {
    final foreign = await Hive.openBox<String>(ListStatusStore.boxName);
    await foreign.put('keep', 'me');
    await ListStatusStore.init();
    expect(Hive.box<String>(ListStatusStore.boxName).get('keep'), 'me');
    expect(store.statusOf(_item()), isNull);
  });

  test('closed box: reads null, writes inert without reopen', () async {
    expect(store.statusOf(_item()), isNull);
    await store.setStatus(_item(), WatchStatus.watching);
    await store.remove(_item());
    await store.setStatusRaw('k', 'watching');
    expect(Hive.isBoxOpen(ListStatusStore.boxName), isFalse);
  });

  test('normal box: set and read still work', () async {
    await ListStatusStore.init();
    await store.setStatus(_item(), WatchStatus.watching);
    expect(store.statusOf(_item()), WatchStatus.watching);
  });
}
