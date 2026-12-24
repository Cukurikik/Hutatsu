import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/reading/reader_overrides.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Siklus118 RB2: ReaderOverrideStore._box was a plain Hive.box call — a
// foreign-typed or closed reader_overrides box crashed HiveError on every
// mode/fit read (reader build) and setter, junk non-String mode/fit values
// crashed the `as String?` cast, and a junk entry map with non-String keys
// crashed Map.from. Fail closed: reads fall through to the global prefs,
// setters are inert zero-write, the foreign box stays untouched.
void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('reader_overrides118');
    Hive.init(dir.path);
    await ReaderPrefs.init();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign-typed box: reads null/effective global, setters inert, '
      'foreign content untouched', () async {
    final foreign = await Hive.openBox<int>(ReaderOverrideStore.boxName);
    await foreign.put('keep', 7);
    final prefs = ReaderPrefs();
    await prefs.setDirection('rtl');
    await prefs.setFitMode('width');
    final store = ReaderOverrideStore();

    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
    expect(store.fitOverride(SourceId('src'), ShowId('show')), isNull);
    expect(store.effectiveMode(SourceId('src'), ShowId('show'), prefs), 'rtl');
    expect(store.effectiveFit(SourceId('src'), ShowId('show'), prefs), 'width');

    await store.setModeOverride(SourceId('src'), ShowId('show'), 'ltr');
    await store.setFitOverride(SourceId('src'), ShowId('show'), null);
    expect(foreign.length, 1);
    expect(foreign.get('keep'), 7);
  });

  test('closed box: reads null, setters inert without reopening', () async {
    await ReaderOverrideStore.init();
    await Hive.box(ReaderOverrideStore.boxName).close();
    final store = ReaderOverrideStore();

    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
    expect(store.fitOverride(SourceId('src'), ShowId('show')), isNull);
    await store.setModeOverride(SourceId('src'), ShowId('show'), 'rtl');
    expect(Hive.isBoxOpen(ReaderOverrideStore.boxName), isFalse);
  });

  test('junk entry values and non-String keys fail closed, valid fields '
      'survive', () async {
    await ReaderOverrideStore.init();
    final box = Hive.box(ReaderOverrideStore.boxName);
    final store = ReaderOverrideStore();
    final key = hiveKey('src:show');

    await box.put(key, {'mode': 42, 'fit': ['width']});
    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
    expect(store.fitOverride(SourceId('src'), ShowId('show')), isNull);

    await box.put(key, {42: 'x', 'mode': 'rtl', 'fit': 'height'});
    expect(store.modeOverride(SourceId('src'), ShowId('show')), 'rtl');
    expect(store.fitOverride(SourceId('src'), ShowId('show')), 'height');

    await box.put(key, 'junk');
    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
    expect(store.fitOverride(SourceId('src'), ShowId('show')), isNull);
  });

  test('valid overrides round-trip per series and clear leaves no entry',
      () async {
    await ReaderOverrideStore.init();
    final store = ReaderOverrideStore();

    await store.setModeOverride(SourceId('srcA'), ShowId('show1'), 'rtl');
    await store.setFitOverride(SourceId('srcA'), ShowId('show1'), 'width');
    await store.setModeOverride(SourceId('srcB'), ShowId('show1'), 'vertical');
    expect(store.modeOverride(SourceId('srcA'), ShowId('show1')), 'rtl');
    expect(store.fitOverride(SourceId('srcA'), ShowId('show1')), 'width');
    expect(store.modeOverride(SourceId('srcB'), ShowId('show1')), 'vertical');

    await store.setModeOverride(SourceId('srcA'), ShowId('show1'), null);
    expect(store.modeOverride(SourceId('srcA'), ShowId('show1')), isNull);
    expect(store.fitOverride(SourceId('srcA'), ShowId('show1')), 'width');
    await store.setFitOverride(SourceId('srcA'), ShowId('show1'), null);
    expect(
      Hive.box(ReaderOverrideStore.boxName).containsKey(hiveKey('srcA:show1')),
      isFalse,
    );
    expect(store.modeOverride(SourceId('srcB'), ShowId('show1')), 'vertical');
  });
}
