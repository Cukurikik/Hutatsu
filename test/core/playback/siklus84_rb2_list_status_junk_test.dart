// Siklus84 RB2 lime: junk di box list_status fail-closed.
// statusOf/statusOfKey dulu cast `as String?` sehingga junk
// non-string crash TypeError, nol guard box tertutup, dan
// setStatusRaw menyimpan nama junk/unknown apa pun.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';
import 'package:hutatsu/core/playback/list_status_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem _item() => MediaItem(
      id: const EntityId('id1'),
      sourceId: const SourceId('src'),
      title: 'Title',
      cover: const ImageUrl('cover.png'),
      url: const WebUrl('https://x/id1'),
      type: ProviderType.anime,
    );

void main() {
  late Directory dir;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('list_status_s84');
    Hive.init(dir.path);
    await ListStatusStore.init();
  });

  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('junk non-string dibaca null, bukan crash cast', () async {
    final store = ListStatusStore();
    final box = Hive.box(ListStatusStore.boxName);
    for (final junk in <Object?>[123, true, ['watching'], {'s': 1}]) {
      await box.put(store.keyOf(_item()), junk);
      expect(store.statusOf(_item()), isNull, reason: '$junk');
      await box.put('k', junk);
      expect(store.statusOfKey('k'), isNull, reason: '$junk');
    }
  });

  test('nama unknown/blank/padded di box dibaca null', () async {
    final store = ListStatusStore();
    final box = Hive.box(ListStatusStore.boxName);
    for (final junk in ['bogus', '', '   ', ' watching ', 'WATCHING']) {
      await box.put(store.keyOf(_item()), junk);
      expect(store.statusOf(_item()), isNull, reason: junk);
    }
  });

  test('setStatusRaw junk menghapus, padded sah dinormalisasi',
      () async {
    final store = ListStatusStore();
    final box = Hive.box(ListStatusStore.boxName);
    await store.setStatusRaw('k', 'watching');
    expect(box.get('k'), 'watching');
    await store.setStatusRaw('k', 'bogus');
    expect(box.get('k'), isNull);
    await store.setStatusRaw('k', '  completed  ');
    expect(box.get('k'), 'completed');
    expect(store.statusOfKey('k'), WatchStatus.completed);
    await store.setStatusRaw('k', '   ');
    expect(box.get('k'), isNull);
    await store.setStatusRaw('k', 'paused');
    await store.setStatusRaw('k', null);
    expect(box.get('k'), isNull);
  });

  test('box tertutup: baca null, tulis inert tanpa crash', () async {
    final store = ListStatusStore();
    await store.setStatus(_item(), WatchStatus.watching);
    final rev = store.revision.value;
    await Hive.box(ListStatusStore.boxName).close();
    expect(store.statusOf(_item()), isNull);
    expect(store.statusOfKey('k'), isNull);
    await store.setStatus(_item(), WatchStatus.completed);
    await store.setStatusKey('k', WatchStatus.completed);
    await store.remove(_item());
    await store.setStatusRaw('k', 'completed');
    expect(store.revision.value, rev);
  });

  test('status sah utuh persis + revision naik', () async {
    final store = ListStatusStore();
    await store.setStatus(_item(), WatchStatus.planning);
    expect(store.statusOf(_item()), WatchStatus.planning);
    expect(store.revision.value, 1);
    await store.setStatusKey('k2', WatchStatus.dropped);
    expect(store.statusOfKey('k2'), WatchStatus.dropped);
    expect(store.revision.value, 2);
    await store.remove(_item());
    expect(store.statusOf(_item()), isNull);
    expect(store.revision.value, 3);
  });
}
