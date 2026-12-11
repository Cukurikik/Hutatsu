import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/reading/reader_overrides.dart';
import 'package:hutatsu/core/reading/reader_prefs.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  setUp(() async {
    dir = await Directory.systemTemp.createTemp('reader_overrides');
    Hive.init(dir.path);
    await ReaderPrefs.init();
    await ReaderOverrideStore.init();
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test(
    'empty store: effective mode/fit fall straight through to the global '
    "prefs — today's behavior, unchanged",
    () async {
      final prefs = ReaderPrefs();
      await prefs.setDirection('rtl');
      await prefs.setFitMode('width');
      final store = ReaderOverrideStore();

      expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
      expect(store.fitOverride(SourceId('src'), ShowId('show')), isNull);
      expect(store.effectiveMode(SourceId('src'), ShowId('show'), prefs), 'rtl');
      expect(store.effectiveFit(SourceId('src'), ShowId('show'), prefs), 'width');
    },
  );

  test(
    'setting a mode/fit override makes it effective, over the global default',
    () async {
      final prefs = ReaderPrefs();
      await prefs.setDirection('ltr');
      await prefs.setFitMode('contain');
      final store = ReaderOverrideStore();

      await store.setModeOverride(SourceId('src'), ShowId('show'), 'rtl');
      await store.setFitOverride(SourceId('src'), ShowId('show'), 'height');

      expect(store.effectiveMode(SourceId('src'), ShowId('show'), prefs), 'rtl');
      expect(store.effectiveFit(SourceId('src'), ShowId('show'), prefs), 'height');
    },
  );

  test('clearing an override (null) falls back to the global default again', () async {
    final prefs = ReaderPrefs();
    await prefs.setDirection('ltr');
    final store = ReaderOverrideStore();

    await store.setModeOverride(SourceId('src'), ShowId('show'), 'vertical');
    expect(store.effectiveMode(SourceId('src'), ShowId('show'), prefs), 'vertical');

    await store.setModeOverride(SourceId('src'), ShowId('show'), null);
    expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
    expect(store.effectiveMode(SourceId('src'), ShowId('show'), prefs), 'ltr');
  });

  test('two different sourceId:showId keys are independent', () async {
    final prefs = ReaderPrefs();
    await prefs.setDirection('ltr');
    final store = ReaderOverrideStore();

    await store.setModeOverride(SourceId('srcA'), ShowId('show1'), 'rtl');
    await store.setModeOverride(SourceId('srcB'), ShowId('show1'), 'vertical');

    expect(store.effectiveMode(SourceId('srcA'), ShowId('show1'), prefs), 'rtl');
    expect(store.effectiveMode(SourceId('srcB'), ShowId('show1'), prefs), 'vertical');
    // Same showId under a different sourceId never leaked in.
    expect(store.modeOverride(SourceId('srcA'), ShowId('show2')), isNull);
  });

  test(
    'mode and fit are independent fields — setting one leaves the other clear',
    () async {
      final store = ReaderOverrideStore();
      await store.setFitOverride(SourceId('src'), ShowId('show'), 'width');

      expect(store.modeOverride(SourceId('src'), ShowId('show')), isNull);
      expect(store.fitOverride(SourceId('src'), ShowId('show')), 'width');
    },
  );
}
