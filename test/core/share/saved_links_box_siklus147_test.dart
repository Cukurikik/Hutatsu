import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/share/saved_links_store.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('saved147'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign typed saved_links fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(SavedLinksStore.boxName);
    await foreign.put('k', 'v');
    final store = SavedLinksStore(nowMs: () => 1000);
    expect(store.all(), isEmpty);
    expect(await store.save('https://example.com/a'), isFalse);
    await store.remove('https://example.com/a');
    expect(store.revision.value, 0);
    expect(foreign.length, 1); expect(foreign.get('k'), 'v');
  });
  test('closed saved_links fails closed', () async {
    final store = SavedLinksStore(nowMs: () => 1000);
    expect(store.all(), isEmpty);
    expect(await store.save('https://example.com/a'), isFalse);
    await store.remove('https://example.com/a');
    expect(store.revision.value, 0);
  });
  test('Object saved_links save read remove', () async {
    await Hive.openBox<Object>(SavedLinksStore.boxName);
    final store = SavedLinksStore(nowMs: () => 1000);
    expect(await store.save('https://example.com/a'), isTrue);
    expect(store.all().map((l) => l.url), ['https://example.com/a']);
    await store.remove('https://example.com/a');
    expect(store.all(), isEmpty);
  });
}
