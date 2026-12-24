import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/chapter_list_prefs.dart';

// Siklus122 lime: ChapterListPrefsStore load/save used a plain
// Hive.box('ui_prefs') call — a foreign-typed ui_prefs box crashed
// HiveError on the detail episodes screen. Fail closed: load null,
// save inert zero-write, foreign box untouched and never reopened.
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('chapter_prefs122');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  final store = ChapterListPrefsStore(currentProfileId: () => 'p1');
  const source = SourceId('src');
  const show = ShowId('show');

  test('foreign-typed box: load null, save inert zero-write', () async {
    final foreign = await Hive.openBox<int>(ChapterListPrefsStore.boxName);
    await foreign.put('keep', 7);
    expect(store.load(source, show), isNull);
    await store.save(
      source,
      show,
      const ChapterListPrefs(reverse: true, bookmarkedOnly: true),
    );
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
    expect(store.load(source, show), isNull);
  });

  test('closed box: load null, save opens and round-trips', () async {
    expect(store.load(source, show), isNull);
    await store.save(
      source,
      show,
      const ChapterListPrefs(
        reverse: true,
        bookmarkedOnly: true,
        scanlator: 'Group A',
      ),
    );
    expect(
      store.load(source, show),
      const ChapterListPrefs(
        reverse: true,
        bookmarkedOnly: true,
        scanlator: 'Group A',
      ),
    );
  });

  test('junk payload reads null, junk fields default', () async {
    final box = await Hive.openBox(ChapterListPrefsStore.boxName);
    await store.save(source, show, const ChapterListPrefs(reverse: false));
    final key = box.keys.single;
    await box.put(key, 'junk');
    expect(store.load(source, show), isNull);
    await box.put(key, {
      'reverse': 'yes',
      'bookmarkedOnly': 1,
      'unfinishedOnly': true,
      'scanlator': '  ',
    });
    expect(
      store.load(source, show),
      const ChapterListPrefs(unfinishedOnly: true),
    );
  });

  test('valid overwrite round-trip exact', () async {
    await Hive.openBox(ChapterListPrefsStore.boxName);
    await store.save(
      source,
      show,
      const ChapterListPrefs(reverse: true, unfinishedOnly: true),
    );
    await store.save(source, show, const ChapterListPrefs());
    expect(store.load(source, show), const ChapterListPrefs());
  });
}
