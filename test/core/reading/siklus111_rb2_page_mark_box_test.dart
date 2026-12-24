import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/reading/page_mark_store.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus111 RB2 lime: a foreign-typed or closed shared
// 'read_positions' box must fail closed (empty reads, inert
// writes, box untouched) instead of crashing with a HiveError
// from Hive.box<Map> in PageMarkStore.
void main() {
  late Directory tempDir;
  final src = SourceId('js:m');
  final show = ShowId('show1');
  final ch = ChapterId('ch1');

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pagemark111_test');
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
    final s = PageMarkStore();
    expect(s.marksFor(src, show, ch), isEmpty);
  });

  test('foreign-typed open box: writes inert, box untouched', () async {
    final foreign = await Hive.openBox<int>(ReadStore.boxName);
    await foreign.put('keep', 7);
    final s = PageMarkStore();
    expect(await s.toggleBookmark(src, show, ch, 3, nowMs: 1), isFalse);
    expect(await s.setNote(src, show, ch, 3, 'note', nowMs: 2), isFalse);
    expect(await s.removeMark(src, show, ch, 3), isFalse);
    expect(foreign.get('keep'), 7);
    expect(foreign.length, 1);
    expect(Hive.isBoxOpen(ReadStore.boxName), isTrue);
  });

  test('closed box: reads empty, writes inert, no reopen', () async {
    final s = PageMarkStore();
    expect(s.marksFor(src, show, ch), isEmpty);
    expect(await s.toggleBookmark(src, show, ch, 3, nowMs: 1), isFalse);
    expect(await s.setNote(src, show, ch, 3, 'note', nowMs: 2), isFalse);
    expect(Hive.isBoxOpen(ReadStore.boxName), isFalse);
  });

  test('normal box: bookmark/note round-trip still works', () async {
    await ReadStore.init();
    final s = PageMarkStore();
    expect(await s.toggleBookmark(src, show, ch, 7, nowMs: 1), isTrue);
    expect(await s.setNote(src, show, ch, 2, 'hello', nowMs: 2), isTrue);
    final marks = s.marksFor(src, show, ch);
    expect(marks.map((m) => m.page), [2, 7]);
    expect(marks[0].note, 'hello');
    expect(marks[1].bookmarked, isTrue);
    expect(await s.removeMark(src, show, ch, 7), isTrue);
    expect(s.marksFor(src, show, ch).map((m) => m.page), [2]);
  });
}
