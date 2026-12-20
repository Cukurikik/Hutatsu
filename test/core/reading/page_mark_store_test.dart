import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/reading/page_mark_store.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('page_marks');
    Hive.init(dir.path);
    await ReadStore.init();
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

  test('gate matrix: identity/Kids blocked, incognito/peek session', () {
    expect(
      pageMarkAccess(identityLoaded: false, isKids: false, incognito: false),
      PageMarkAccess.blocked,
    );
    expect(
      pageMarkAccess(identityLoaded: true, isKids: true, incognito: false),
      PageMarkAccess.blocked,
    );
    expect(
      pageMarkAccess(identityLoaded: true, isKids: true, incognito: true),
      PageMarkAccess.blocked,
    );
    expect(
      pageMarkAccess(identityLoaded: true, isKids: false, incognito: true),
      PageMarkAccess.sessionOnly,
    );
    expect(
      pageMarkAccess(
        identityLoaded: true,
        isKids: false,
        incognito: false,
        peek: true,
      ),
      PageMarkAccess.sessionOnly,
    );
    expect(
      pageMarkAccess(identityLoaded: true, isKids: false, incognito: false),
      PageMarkAccess.persistent,
    );
  });

  test('bookmark + note round-trip, sorted, toggle keeps note', () async {
    final s = PageMarkStore();
    expect(await s.toggleBookmark(src, show, ch, 7, nowMs: 1), isTrue);
    expect(await s.setNote(src, show, ch, 2, '  hello  ', nowMs: 2), isTrue);
    expect(await s.setNote(src, show, ch, 7, 'panel ini', nowMs: 3), isTrue);

    var marks = s.marksFor(src, show, ch);
    expect(marks.map((m) => m.page), [2, 7]);
    expect(marks[0].bookmarked, isFalse);
    expect(marks[0].note, 'hello');
    expect(marks[1].bookmarked, isTrue);
    expect(marks[1].note, 'panel ini');

    // Unbookmarking keeps the note; clearing the note then
    // removes the now-empty mark.
    await s.toggleBookmark(src, show, ch, 7, nowMs: 4);
    marks = s.marksFor(src, show, ch);
    expect(marks.last.bookmarked, isFalse);
    expect(marks.last.note, 'panel ini');
    await s.setNote(src, show, ch, 7, '', nowMs: 5);
    expect(s.marksFor(src, show, ch).map((m) => m.page), [2]);

    await s.removeMark(src, show, ch, 2);
    expect(s.marksFor(src, show, ch), isEmpty);
  });

  test('marks are scoped per profile and per chapter', () async {
    var profile = 'first';
    final s = PageMarkStore(currentProfileId: () => profile);
    await s.toggleBookmark(src, show, ch, 3);
    expect(s.marksFor(src, show, ChapterId('ch2')), isEmpty);
    expect(s.marksFor(src, ShowId('show2'), ch), isEmpty);

    profile = 'second';
    expect(s.marksFor(src, show, ch), isEmpty);
    await s.setNote(src, show, ch, 3, 'profil lain');
    profile = 'first';
    final marks = s.marksFor(src, show, ch);
    expect(marks.single.bookmarked, isTrue);
    expect(marks.single.note, isEmpty);
  });

  test('incognito writes are refused at the store, nothing persists',
      () async {
    final s = PageMarkStore();
    IncognitoMode.notifier.value = true;
    expect(await s.toggleBookmark(src, show, ch, 1), isFalse);
    expect(await s.setNote(src, show, ch, 1, 'rahasia'), isFalse);
    IncognitoMode.notifier.value = false;
    expect(s.marksFor(src, show, ch), isEmpty);
  });

  test('stored record carries no title, url, or raw ids', () async {
    final s = PageMarkStore();
    await s.setNote(src, show, ch, 0, 'catatan');
    final box = Hive.box<Map>(ReadStore.boxName);
    final dump = box.toMap().toString();
    expect(dump, isNot(contains('show1')));
    expect(dump, isNot(contains('ch1')));
    expect(dump, isNot(contains('http')));
    expect(dump, contains('catatan'));
  });

  test('note sanitising strips controls/bidi and caps length', () {
    expect(sanitizePageMarkNote('a\u0007b\u202ec'), 'abc');
    expect(sanitizePageMarkNote('  dua\nbaris  '), 'dua\nbaris');
    final long = 'x' * (kPageMarkNoteMaxChars + 50);
    expect(sanitizePageMarkNote(long).length, kPageMarkNoteMaxChars);
  });

  test('session list helpers mirror store semantics', () {
    var marks = togglePageMarkInList(const [], 4, nowMs: 1);
    marks = setPageMarkNoteInList(marks, 4, 'n', nowMs: 2);
    marks = togglePageMarkInList(marks, 4, nowMs: 3);
    expect(marks.single.bookmarked, isFalse);
    expect(marks.single.note, 'n');
    marks = setPageMarkNoteInList(marks, 4, ' ', nowMs: 4);
    expect(marks, isEmpty);
    // Empty note on an unmarked page creates nothing.
    expect(setPageMarkNoteInList(const [], 1, '', nowMs: 5), isEmpty);
  });

  test('negative page is refused', () async {
    final s = PageMarkStore();
    expect(await s.toggleBookmark(src, show, ch, -1), isFalse);
    expect(await s.setNote(src, show, ch, -1, 'x'), isFalse);
    expect(s.marksFor(src, show, ch), isEmpty);
  });
}
