import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/share/saved_links_store.dart';

// Siklus121 lime: SavedLinksStore._box was a plain Hive.box call — a
// foreign-typed or closed saved_links box crashed HiveError on
// all/save/remove (saved-links screen + share pickup). Fail closed:
// all empty, save false, remove inert zero-write, foreign box
// untouched and never reopened, revision not bumped.
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('saved_links121');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign-typed box: empty, save false, remove inert', () async {
    final foreign = await Hive.openBox<int>(SavedLinksStore.boxName);
    await foreign.put('keep', 7);
    final store = SavedLinksStore(nowMs: () => 1000);
    expect(store.all(), isEmpty);
    expect(await store.save('https://example.com/a'), isFalse);
    await store.remove('https://example.com/a');
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
    expect(store.revision.value, 0);
    expect(store.all(), isEmpty);
  });

  test('closed box: empty, save false, never reopened', () async {
    final box = await Hive.openBox(SavedLinksStore.boxName);
    await box.close();
    final store = SavedLinksStore(nowMs: () => 1000);
    expect(store.all(), isEmpty);
    expect(await store.save('https://example.com/a'), isFalse);
    await store.remove('https://example.com/a');
    expect(Hive.isBoxOpen(SavedLinksStore.boxName), isFalse);
    expect(store.revision.value, 0);
  });

  test('junk payload filtered, valid entry survives', () async {
    final box = await Hive.openBox(SavedLinksStore.boxName);
    await box.put(SavedLinksStore.payloadKey, 'junk');
    final store = SavedLinksStore(nowMs: () => 1000);
    expect(store.all(), isEmpty);
    await box.put(SavedLinksStore.payloadKey, [
      'junk',
      {'url': 42, 'savedAtMs': 5},
      {'url': 'https://example.com/a', 'savedAtMs': 9},
    ]);
    final links = store.all();
    expect(links.length, 1);
    expect(links.single.url, 'https://example.com/a');
    expect(links.single.savedAtMs, 9);
  });

  test('valid save dedupe remove round-trip', () async {
    await Hive.openBox(SavedLinksStore.boxName);
    final store = SavedLinksStore(nowMs: () => 1000);
    expect(await store.save('https://example.com/a?utm_source=x'), isTrue);
    expect(await store.save('https://EXAMPLE.com/a'), isFalse);
    expect(store.all().length, 1);
    expect(store.all().single.url, 'https://example.com/a');
    await store.remove('https://example.com/a');
    expect(store.all(), isEmpty);
  });
}
