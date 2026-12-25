import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/reading/reader_overrides.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  const src = SourceId('src');
  const show = ShowId('show');

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('reader196');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('foreign typed reader_overrides fails closed zero-write', () async {
    final box = await Hive.openBox<int>(ReaderOverrideStore.boxName);
    await box.put('other', 7);
    await ReaderOverrideStore.init();
    final store = ReaderOverrideStore();
    expect(store.modeOverride(src, show), isNull);
    expect(store.fitOverride(src, show), isNull);
    await store.setModeOverride(src, show, 'rtl');
    await store.setFitOverride(src, show, null);
    expect(box.length, 1);
    expect(box.get('other'), 7);
  });

  test('mistyped entry defaults then overwritten', () async {
    final box = await Hive.openBox<dynamic>(ReaderOverrideStore.boxName);
    final store = ReaderOverrideStore();
    await store.setModeOverride(src, show, 'rtl');
    await box.put(box.keys.first, {'mode': 42, 'fit': true});
    expect(store.modeOverride(src, show), isNull);
    expect(store.fitOverride(src, show), isNull);
    await store.setModeOverride(src, show, 'vertical');
    expect(store.modeOverride(src, show), 'vertical');
  });

  test('Object reader_overrides read write delete', () async {
    await Hive.openBox<Object>(ReaderOverrideStore.boxName);
    final store = ReaderOverrideStore();
    await store.setModeOverride(src, show, 'rtl');
    await store.setFitOverride(src, show, 'width');
    expect(store.modeOverride(src, show), 'rtl');
    expect(store.fitOverride(src, show), 'width');
    await store.setModeOverride(src, show, null);
    await store.setFitOverride(src, show, null);
    expect(store.modeOverride(src, show), isNull);
    expect(Hive.box<Object>(ReaderOverrideStore.boxName).length, 0);
  });

  test('Object? reader_overrides read write', () async {
    await Hive.openBox<Object?>(ReaderOverrideStore.boxName);
    final store = ReaderOverrideStore();
    await store.setModeOverride(src, show, 'vertical');
    expect(store.modeOverride(src, show), 'vertical');
  });

  test('closed reader_overrides opens as before and persists', () async {
    await ReaderOverrideStore.init();
    final store = ReaderOverrideStore();
    await store.setModeOverride(src, show, 'rtl');
    await Hive.box<dynamic>(ReaderOverrideStore.boxName).close();
    await ReaderOverrideStore.init();
    expect(store.modeOverride(src, show), 'rtl');
  });
}
