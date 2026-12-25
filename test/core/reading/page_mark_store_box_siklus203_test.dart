import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/reading/page_mark_store.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  var profile = 'first';

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('pagemark203');
    Hive.init(dir.path);
    profile = 'first';
    IncognitoMode.notifier.value = false;
  });

  tearDown(() async {
    IncognitoMode.notifier.value = false;
    await Hive.close();
    await dir.delete(recursive: true);
  });

  final src = SourceId('js:m');
  final show = ShowId('show1');
  final ch = ChapterId('ch1');

  PageMarkStore store() => PageMarkStore(currentProfileId: () => profile);

  test('foreign typed read_positions fails closed zero-write', () async {
    final foreign = await Hive.openBox<int>(ReadStore.boxName);
    await foreign.put('other', 7);
    final s = store();
    expect(s.marksFor(src, show, ch), isEmpty);
    expect(await s.toggleBookmark(src, show, ch, 3), isFalse);
    expect(await s.setNote(src, show, ch, 3, 'catatan'), isFalse);
    expect(await s.removeMark(src, show, ch, 3), isFalse);
    expect(foreign.length, 1);
    expect(foreign.get('other'), 7);
  });

  test('mistyped record defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(ReadStore.boxName);
    final s = store();
    expect(await s.toggleBookmark(src, show, ch, 4, nowMs: 1), isTrue);
    expect(s.marksFor(src, show, ch).single.page, 4);
    final key = box.keys.single;
    await box.put(key, 'rusak');
    expect(s.marksFor(src, show, ch), isEmpty);
    expect(await s.setNote(src, show, ch, 4, 'pulih', nowMs: 2), isTrue);
    final marks = s.marksFor(src, show, ch);
    expect(marks.single.page, 4);
    expect(marks.single.note, 'pulih');
  });

  test('Object read_positions write read delete, profile gate', () async {
    await Hive.openBox<Object>(ReadStore.boxName);
    final s = store();
    expect(await s.toggleBookmark(src, show, ch, 2, nowMs: 1), isTrue);
    expect(s.marksFor(src, show, ch).single.bookmarked, isTrue);
    profile = 'second';
    expect(s.marksFor(src, show, ch), isEmpty);
    profile = 'first';
    expect(await s.removeMark(src, show, ch, 2), isTrue);
    expect(s.marksFor(src, show, ch), isEmpty);
  });

  test('Object? read_positions write read, incognito gate', () async {
    await Hive.openBox<Object?>(ReadStore.boxName);
    final s = store();
    expect(await s.setNote(src, show, ch, 1, 'halo', nowMs: 1), isTrue);
    expect(s.marksFor(src, show, ch).single.note, 'halo');
    IncognitoMode.notifier.value = true;
    expect(await s.toggleBookmark(src, show, ch, 5), isFalse);
    IncognitoMode.notifier.value = false;
    expect(s.marksFor(src, show, ch).map((m) => m.page), [1]);
  });

  test('closed read_positions defaults, reopened via init persists',
      () async {
    final s = store();
    expect(s.marksFor(src, show, ch), isEmpty);
    expect(await s.toggleBookmark(src, show, ch, 6), isFalse);
    await ReadStore.init();
    expect(await s.toggleBookmark(src, show, ch, 6, nowMs: 1), isTrue);
    expect(s.marksFor(src, show, ch).single.page, 6);
    await Hive.box<Map>(ReadStore.boxName).close();
    expect(s.marksFor(src, show, ch), isEmpty);
    await ReadStore.init();
    expect(s.marksFor(src, show, ch).single.page, 6);
  });
}
