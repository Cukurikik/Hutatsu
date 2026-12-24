import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/playback/source_transparency.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus91 RB2 lime: a foreign-typed open 'detail_source_transparency'
// box must fail closed instead of crashing detail read/record with a
// HiveError on the first last-successful access.
void main() {
  late Directory tempDir;
  late LastSuccessfulSourceStore store;
  const profile = ProfileId('default');
  const value = LastSuccessfulSource(
    sourceId: EntityId('cs:Example'),
    name: 'Example',
  );

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('transparency91_test');
    Hive.init(tempDir.path);
    store = LastSuccessfulSourceStore();
  });

  tearDown(() async {
    await Hive.close();
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {}
  });

  test('foreign-typed open box: read fails closed, no crash', () async {
    await Hive.openBox<String>(LastSuccessfulSourceStore.boxName);
    expect(store.read('ownerA:default', profile, 'tk'), isNull);
  });

  test('foreign-typed open box: record inert, box untouched', () async {
    final foreign =
        await Hive.openBox<String>(LastSuccessfulSourceStore.boxName);
    await foreign.put('keep', 'me');
    await store.record('ownerA:default', profile, 'tk', value);
    expect(foreign.get('keep'), 'me');
    expect(foreign.length, 1);
  });

  test('foreign-typed open box: init does not crash or reopen', () async {
    final foreign =
        await Hive.openBox<String>(LastSuccessfulSourceStore.boxName);
    await foreign.put('keep', 'me');
    await LastSuccessfulSourceStore.init();
    expect(
      Hive.box<String>(LastSuccessfulSourceStore.boxName).get('keep'),
      'me',
    );
    expect(store.read('ownerA:default', profile, 'tk'), isNull);
  });

  test('closed box: read null, record inert without reopen', () async {
    expect(store.read('ownerA:default', profile, 'tk'), isNull);
    await store.record('ownerA:default', profile, 'tk', value);
    expect(Hive.isBoxOpen(LastSuccessfulSourceStore.boxName), isFalse);
  });

  test('normal box: record and read back still work', () async {
    await LastSuccessfulSourceStore.init();
    await store.record('ownerA:default', profile, 'tk', value);
    final read = store.read('ownerA:default', profile, 'tk');
    expect(read?.sourceId, const EntityId('cs:Example'));
    expect(read?.name, 'Example');
  });
}
