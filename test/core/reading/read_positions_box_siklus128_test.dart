// Siklus128: box read_positions terbuka tipe lain jalur lain
// tidak boleh abort ReadStore/PageMarkStore; tipe asing
// fail-closed utuh, Box<dynamic> junk dilewati.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/reading/page_mark_store.dart';
import 'package:hutatsu/core/reading/read_store.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const src = SourceId('js:m');
  const show = ShowId('show1');
  const ch = ChapterId('ch1');

  test('siklus128 read_positions box String fail-closed utuh', () async {
    final dir = await Directory.systemTemp.createTemp('rp128s');
    Hive.init(dir.path);
    IncognitoMode.notifier.value = false;
    final foreign = await Hive.openBox<String>(ReadStore.boxName);
    await foreign.put('asing', 'tetap');
    final store = ReadStore();
    expect(store.get(src, show, ch), isNull);
    expect(store.finished(src, show, ch), isFalse);
    expect(store.isBookmarked(src, show, ch), isFalse);
    expect(store.snapshot(src, show, ch).existed, isFalse);
    await store.save(src, show, ch, pos: 3, total: 20);
    await store.setRead(src, show, ch, read: true);
    await store.setBookmarked(src, show, ch, bookmarked: true);
    final marks = PageMarkStore();
    expect(marks.marksFor(src, show, ch), isEmpty);
    expect(await marks.toggleBookmark(src, show, ch, 1), isFalse);
    expect(await marks.setNote(src, show, ch, 1, 'catatan'), isFalse);
    expect(foreign.get('asing'), 'tetap');
    expect(foreign.length, 1);
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('siklus128 read_positions box dynamic junk dilewati', () async {
    final dir = await Directory.systemTemp.createTemp('rp128d');
    Hive.init(dir.path);
    IncognitoMode.notifier.value = false;
    final dyn = await Hive.openBox<dynamic>(ReadStore.boxName);
    await dyn.put('junk', 'bukan-map');
    final store = ReadStore();
    await store.save(src, show, ch, pos: 3, total: 20);
    expect(store.get(src, show, ch), (pos: 3, total: 20));
    final marks = PageMarkStore();
    expect(await marks.toggleBookmark(src, show, ch, 2), isTrue);
    expect(marks.marksFor(src, show, ch).single.page, 2);
    expect(dyn.get('junk'), 'bukan-map');
    await Hive.close();
    await dir.delete(recursive: true);
  });
}
