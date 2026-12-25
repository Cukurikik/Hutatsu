import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus110 RB2 lime: a foreign-typed or closed 'read_positions'
// box must fail closed (empty reads, inert writes, box untouched)
// instead of crashing with a HiveError from Hive.box<Map>.
void main() {
  late Directory tempDir;
  final src = SourceId('js:m');
  final show = ShowId('show1');
  final ch = ChapterId('ch1');

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('read110_test');
    Hive.init(tempDir.path);
    IncognitoMode.notifier.value = false;
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: reads empty, no crash', () async {
    await Hive.openBox<int>(ReadStore.boxName);
    final s = ReadStore();
    expect(s.get(src, show, ch), isNull);
    expect(s.sentenceIndex(src, show, ch), isNull);
    expect(s.finished(src, show, ch), isFalse);
    expect(s.isBookmarked(src, show, ch), isFalse);
    expect(s.snapshot(src, show, ch).existed, isFalse);
  });

  test('foreign-typed open box: writes inert, box untouched', () async {
    final foreign = await Hive.openBox<int>(ReadStore.boxName);
    await foreign.put('keep', 7);
    final s = ReadStore();
    await s.save(src, show, ch, pos: 3, total: 20);
    await s.setRead(src, show, ch, read: true);
    await s.setBookmarked(src, show, ch, bookmarked: true);
    await s.restoreSnapshot(
      src,
      show,
      ch,
      const ReadMarkSnapshot(existed: true, pos: 1, total: 2, read: false),
    );
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(ReadStore.boxName), isTrue);
  });

  test('closed box: reads empty, write reopen persists (semantik siklus202)', () async {
    final s = ReadStore();
    expect(s.get(src, show, ch), isNull);
    expect(s.finished(src, show, ch), isFalse);
    await s.save(src, show, ch, pos: 3, total: 20);
    await s.setBookmarked(src, show, ch, bookmarked: true);
    expect(Hive.isBoxOpen(ReadStore.boxName), isTrue);
    expect(s.get(src, show, ch), (pos: 3, total: 20));
    expect(s.isBookmarked(src, show, ch), isTrue);
  });

  test('normal box: save/get/bookmark/read round-trip still works', () async {
    await ReadStore.init();
    final s = ReadStore();
    await s.save(src, show, ch, pos: 3, total: 20, sentenceIndex: 5);
    expect(s.get(src, show, ch), (pos: 3, total: 20));
    expect(s.sentenceIndex(src, show, ch), 5);
    await s.setBookmarked(src, show, ch, bookmarked: true);
    expect(s.isBookmarked(src, show, ch), isTrue);
    await s.setRead(src, show, ch, read: true);
    expect(s.finished(src, show, ch), isTrue);
    expect(s.snapshot(src, show, ch).existed, isTrue);
  });
}
