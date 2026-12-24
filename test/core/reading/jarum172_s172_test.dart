import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/hive/hive_key.dart';
import 'package:hutatsu/core/reading/reader_overrides.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('jarum172');
    Hive.init(dir.path);
    await ReaderPrefs.init();
    await ReaderOverrideStore.init();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  Future<void> putRaw(String show, Object? entry) =>
      Hive.box(ReaderOverrideStore.boxName).put(hiveKey('src:$show'), entry);

  test('jarum172 mistyped stored override falls back, never throws',
      () async {
    final prefs = ReaderPrefs();
    await prefs.setDirection('rtl');
    await prefs.setFitMode('width');
    final store = ReaderOverrideStore();
    await putRaw('a', {'mode': 42, 'fit': true});
    await putRaw('b', {7: 'rtl', 'mode': 'vertical'});
    await putRaw('c', {'mode': 'diagonal', 'fit': 'stretch'});

    expect(store.modeOverride(SourceId('src'), ShowId('a')), isNull);
    expect(store.fitOverride(SourceId('src'), ShowId('a')), isNull);
    expect(store.effectiveMode(SourceId('src'), ShowId('a'), prefs), 'rtl');
    expect(store.effectiveFit(SourceId('src'), ShowId('a'), prefs), 'width');
    expect(store.modeOverride(SourceId('src'), ShowId('b')), 'vertical');
    expect(store.modeOverride(SourceId('src'), ShowId('c')), isNull);
    expect(store.fitOverride(SourceId('src'), ShowId('c')), isNull);
    expect(store.effectiveMode(SourceId('src'), ShowId('c'), prefs), 'rtl');
  });

  test('jarum172 valid overrides preserved exactly, invalid write clears',
      () async {
    final store = ReaderOverrideStore();
    await store.setModeOverride(SourceId('src'), ShowId('s'), 'vertical');
    await store.setFitOverride(SourceId('src'), ShowId('s'), 'smart');
    expect(store.modeOverride(SourceId('src'), ShowId('s')), 'vertical');
    expect(store.fitOverride(SourceId('src'), ShowId('s')), 'smart');

    await store.setModeOverride(SourceId('src'), ShowId('s'), 'diagonal');
    await store.setFitOverride(SourceId('src'), ShowId('s'), 'stretch');
    expect(store.modeOverride(SourceId('src'), ShowId('s')), isNull);
    expect(store.fitOverride(SourceId('src'), ShowId('s')), isNull);
  });
}
