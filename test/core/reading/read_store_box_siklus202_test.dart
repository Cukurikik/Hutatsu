import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  late ReadStore store;
  var profile = 'default';
  final src = SourceId('js:m');
  final show = ShowId('show1');
  final ch = ChapterId('ch1');

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('read202');
    Hive.init(dir.path);
    profile = 'default';
    IncognitoMode.notifier.value = false;
    store = ReadStore(currentProfileId: () => profile);
  });

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed read_positions fails closed zero-write', () async {
    final foreign = await Hive.openBox<int>(ReadStore.boxName);
    await foreign.put('other', 7);
    await ReadStore.init();
    expect(store.get(src, show, ch), isNull);
    expect(store.sentenceIndex(src, show, ch), isNull);
    expect(store.finished(src, show, ch), isFalse);
    expect(store.isBookmarked(src, show, ch), isFalse);
    expect(store.snapshot(src, show, ch).existed, isFalse);
    await store.save(src, show, ch, pos: 3, total: 20);
    await store.setRead(src, show, ch, read: true);
    await store.setBookmarked(src, show, ch, bookmarked: true);
    await store.restoreSnapshot(
      src,
      show,
      ch,
      const ReadMarkSnapshot(existed: true, pos: 1, total: 20, read: true),
    );
    expect(store.get(src, show, ch), isNull);
    expect(foreign.length, 1);
    expect(foreign.get('other'), 7);
  });

  test('mistyped read record defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(ReadStore.boxName);
    await store.save(src, show, ch, pos: 3, total: 20);
    expect(store.get(src, show, ch), (pos: 3, total: 20));
    final key = box.keys.firstWhere((k) => '$k'.contains('show1'));
    await box.put(key, 'rusak');
    expect(store.get(src, show, ch), isNull);
    expect(store.finished(src, show, ch), isFalse);
    expect(store.snapshot(src, show, ch).existed, isFalse);
    await store.save(src, show, ch, pos: 5, total: 20);
    expect(store.get(src, show, ch), (pos: 5, total: 20));
  });

  test('Object read_positions write read delete, profile isolated',
      () async {
    await Hive.openBox<Object>(ReadStore.boxName);
    await store.save(src, show, ch, pos: 19, total: 20, sentenceIndex: 4);
    expect(store.get(src, show, ch), (pos: 19, total: 20));
    expect(store.sentenceIndex(src, show, ch), 4);
    expect(store.finished(src, show, ch), isTrue);
    profile = 'lain';
    expect(store.get(src, show, ch), isNull);
    profile = 'default';
    final snap = store.snapshot(src, show, ch);
    expect(snap.existed, isTrue);
    await store.setRead(src, show, ch, read: false);
    expect(store.finished(src, show, ch), isFalse);
    await store.restoreSnapshot(src, show, ch, snap);
    expect(store.get(src, show, ch), (pos: 19, total: 20));
    await store.setBookmarked(src, show, ch, bookmarked: true);
    expect(store.isBookmarked(src, show, ch), isTrue);
    await store.setBookmarked(src, show, ch, bookmarked: false);
    expect(store.isBookmarked(src, show, ch), isFalse);
  });

  test('Object? read_positions write read, incognito save skipped',
      () async {
    await Hive.openBox<Object?>(ReadStore.boxName);
    IncognitoMode.notifier.value = true;
    await store.save(src, show, ch, pos: 3, total: 20);
    expect(store.get(src, show, ch), isNull);
    IncognitoMode.notifier.value = false;
    await store.save(src, show, ch, pos: 3, total: 20);
    expect(store.get(src, show, ch), (pos: 3, total: 20));
    await store.setRead(src, show, ch, read: true);
    expect(store.finished(src, show, ch), isTrue);
  });

  test('closed read_positions reopened on write and persists', () async {
    expect(store.get(src, show, ch), isNull);
    expect(store.finished(src, show, ch), isFalse);
    await store.save(src, show, ch, pos: 3, total: 20);
    expect(Hive.isBoxOpen(ReadStore.boxName), isTrue);
    expect(store.get(src, show, ch), (pos: 3, total: 20));
    await Hive.box<Map>(ReadStore.boxName).close();
    expect(store.get(src, show, ch), isNull);
    await ReadStore.init();
    expect(store.get(src, show, ch), (pos: 3, total: 20));
  });
}
