import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/reading/reader_overrides.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
void main() {
  late Directory dir;
  setUp(() async { dir = await Directory.systemTemp.createTemp('ro188'); Hive.init(dir.path); });
  tearDown(() async { await Hive.close(); await dir.delete(recursive: true); });
  test('foreign typed reader_overrides fails closed zero-write', () async {
    final foreign = await Hive.openBox<String>(ReaderOverrideStore.boxName);
    await foreign.put(hiveKey('src:show'), 'x');
    final store = ReaderOverrideStore();
    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
    expect(store.fitOverride(SourceId('src'), ShowId('show')), isNull);
    await store.setModeOverride(SourceId('src'), ShowId('show'), 'rtl');
    await store.setFitOverride(SourceId('src'), ShowId('show'), null);
    expect(foreign.length, 1);
    expect(foreign.get(hiveKey('src:show')), 'x');
  });
  test('mistyped entry default then overwritten', () async {
    final box = await Hive.openBox<dynamic>(ReaderOverrideStore.boxName);
    await box.put(hiveKey('src:show'), {'mode': 7, 'fit': true, 9: 'z'});
    final store = ReaderOverrideStore();
    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
    expect(store.fitOverride(SourceId('src'), ShowId('show')), isNull);
    await store.setModeOverride(SourceId('src'), ShowId('show'), 'rtl');
    expect(store.modeOverride(SourceId('src'), ShowId('show')), 'rtl');
    await store.setModeOverride(SourceId('src'), ShowId('show'), null);
    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
    expect(box.containsKey(hiveKey('src:show')), isFalse);
  });
  test('Object reader_overrides write read delete', () async {
    await Hive.openBox<Object>(ReaderOverrideStore.boxName);
    final store = ReaderOverrideStore();
    await store.setModeOverride(SourceId('src'), ShowId('show'), 'rtl');
    await store.setFitOverride(SourceId('src'), ShowId('show'), 'height');
    expect(store.modeOverride(SourceId('src'), ShowId('show')), 'rtl');
    expect(store.fitOverride(SourceId('src'), ShowId('show')), 'height');
    await store.setModeOverride(SourceId('src'), ShowId('show'), null);
    expect(store.fitOverride(SourceId('src'), ShowId('show')), 'height');
  });
  test('Object? reader_overrides write read delete', () async {
    await Hive.openBox<Object?>(ReaderOverrideStore.boxName);
    final store = ReaderOverrideStore();
    await store.setFitOverride(SourceId('src'), ShowId('show'), 'width');
    expect(store.fitOverride(SourceId('src'), ShowId('show')), 'width');
    await store.setFitOverride(SourceId('src'), ShowId('show'), null);
    expect(store.fitOverride(SourceId('src'), ShowId('show')), isNull);
  });
  test('closed reader_overrides no-op then init reopens as before', () async {
    final store = ReaderOverrideStore();
    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
    await store.setModeOverride(SourceId('src'), ShowId('show'), 'rtl');
    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
    await ReaderOverrideStore.init();
    await store.setModeOverride(SourceId('src'), ShowId('show'), 'rtl');
    expect(store.modeOverride(SourceId('src'), ShowId('show')), 'rtl');
  });
}
