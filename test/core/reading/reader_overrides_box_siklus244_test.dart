import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/reading/reader_overrides.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory tmp;

  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('reader244');
    Hive.init(tmp.path);
    await ReaderPrefs.init();
  });

  tearDown(() async {
    await Hive.deleteFromDisk();
    if (await tmp.exists()) await tmp.delete(recursive: true);
  });

  test('Box<Object?> sah: round-trip mode/fit + clear tanpa throw', () async {
    await Hive.openBox<Object?>(ReaderOverrideStore.boxName);
    final store = ReaderOverrideStore();
    await store.setModeOverride(SourceId('src'), ShowId('show'), 'rtl');
    await store.setFitOverride(SourceId('src'), ShowId('show'), 'height');
    expect(store.modeOverride(SourceId('src'), ShowId('show')), 'rtl');
    expect(store.fitOverride(SourceId('src'), ShowId('show')), 'height');
    await store.setModeOverride(SourceId('src'), ShowId('show'), null);
    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
    expect(store.fitOverride(SourceId('src'), ShowId('show')), 'height');
  });

  test('box asing String: fail-closed null, zero-write utuh', () async {
    final box = await Hive.openBox<String>(ReaderOverrideStore.boxName);
    await box.put('lain', 'utuh');
    final prefs = ReaderPrefs();
    await prefs.setDirection('vertical');
    final store = ReaderOverrideStore();
    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
    expect(store.fitOverride(SourceId('src'), ShowId('show')), isNull);
    expect(
      store.effectiveMode(SourceId('src'), ShowId('show'), prefs),
      'vertical',
    );
    await store.setModeOverride(SourceId('src'), ShowId('show'), 'rtl');
    await store.setFitOverride(SourceId('src'), ShowId('show'), null);
    expect(box.get('lain'), 'utuh');
    expect(box.length, 1);
  });

  test('nilai bukan-String hand-edited: null tanpa throw cast', () async {
    final box = await Hive.openBox<dynamic>(ReaderOverrideStore.boxName);
    final store = ReaderOverrideStore();
    await store.setModeOverride(SourceId('src'), ShowId('show'), 'rtl');
    final key = box.keys.single;
    await box.put(key, {'mode': 42, 'fit': true});
    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
    expect(store.fitOverride(SourceId('src'), ShowId('show')), isNull);
    await box.put(key, 'bukan-map');
    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
  });

  test('box tertutup: null + zero-write tanpa throw/reopen', () async {
    final store = ReaderOverrideStore();
    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
    await store.setModeOverride(SourceId('src'), ShowId('show'), 'rtl');
    expect(Hive.isBoxOpen(ReaderOverrideStore.boxName), isFalse);
  });
}
