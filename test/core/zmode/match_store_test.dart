import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/zmode/match_store.dart';
import 'package:hutatsu/core/zmode/zmode_source_prefs.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  late Directory dir;
  const fma = ZCanonical(ZKind.anime, EntityId('mal:5114'));
  const allanime = SourceMatch(
      sourceId: SourceId('allanime'), showUrl: ShowUrl('https://a/fma'), showId: ShowId('fma'),
      showTitle: 'Fullmetal Alchemist: Brotherhood', pinned: false);
  const hianime = SourceMatch(
      sourceId: SourceId('hianime'), showUrl: ShowUrl('https://h/fma'), showId: ShowId('fma-h'),
      showTitle: 'FMA', pinned: false);

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('match_store');
    Hive.init(dir.path);
  });
  tearDown(() async {
    await Hive.close();
    await dir.delete(recursive: true);
  });

  test('misses are null, saves round-trip and survive reopen', () async {
    var store = await MatchStore.open();
    expect(store.get(fma, SourceId('allanime')), isNull);
    await store.save(fma, allanime);
    expect(store.get(fma, SourceId('allanime'))?.showUrl, 'https://a/fma');
    await Hive.close();
    Hive.init(dir.path);
    store = await MatchStore.open();
    await ZSourcePrefs.open();
    expect(store.get(fma, SourceId('allanime'))?.sourceId, 'allanime');
    expect(store.get(fma, SourceId('allanime'))?.pinned, isFalse);
  });

  test('per-source matches do not collide', () async {
    final store = await MatchStore.open();
    await ZSourcePrefs.open();
    await store.save(fma, allanime);
    await store.save(fma, hianime);
    expect(store.get(fma, SourceId('allanime'))?.showId, 'fma');
    expect(store.get(fma, SourceId('hianime'))?.showId, 'fma-h');
  });

  test('pinning source A does not affect source B', () async {
    final store = await MatchStore.open();
    await ZSourcePrefs.open();
    await store.pin(fma, allanime);
    await store.save(fma, hianime);
    expect(store.get(fma, SourceId('allanime'))?.pinned, isTrue);
    expect(store.get(fma, SourceId('hianime'))?.pinned, isFalse);
    // A later guess for A must not overwrite its pin...
    const wrongGuess = SourceMatch(
        sourceId: SourceId('allanime'), showUrl: ShowUrl('https://a/wrong'), showId: ShowId('wrong'),
        showTitle: 'wrong', pinned: false);
    await store.save(fma, wrongGuess);
    expect(store.get(fma, SourceId('allanime'))?.showId, 'fma');
    // ...while B, never pinned, still takes guesses normally.
    expect(store.get(fma, SourceId('hianime'))?.showId, 'fma-h');
  });

  test('a pin replaces an earlier pin for the same source, and forget clears just that source',
      () async {
    final store = await MatchStore.open();
    await ZSourcePrefs.open();
    await store.pin(fma, allanime);
    await store.save(fma, hianime);
    const fixed = SourceMatch(
        sourceId: SourceId('allanime'), showUrl: ShowUrl('https://a/fixed'), showId: ShowId('fixed'),
        showTitle: 'FMA:B', pinned: true);
    await store.pin(fma, fixed);
    expect(store.get(fma, SourceId('allanime'))?.showId, 'fixed');
    await store.forget(fma, SourceId('allanime'));
    expect(store.get(fma, SourceId('allanime')), isNull);
    // Forgetting one source leaves the other's match alone.
    expect(store.get(fma, SourceId('hianime'))?.showId, 'fma-h');
  });


  test('an old bare-key entry (pre-per-source) is ignored, not thrown on', () async {
    final store = await MatchStore.open();
    final prefs = await ZSourcePrefs.open();
    final box = Hive.box<Map>(MatchStore.boxName);
    // Simulates data written before this store keyed matches by source too.
    await box.put(fma.key, allanime.toMap());
    expect(store.get(fma, SourceId('allanime')), isNull);
    expect(prefs.get(fma.kind), isNull);
  });

  test('malformed optional fields (wrong types) deserialize to empty strings, not throw',
      () async {
    final store = await MatchStore.open();
    await ZSourcePrefs.open();
    final box = Hive.box<Map>(MatchStore.boxName);
    await box.put('${fma.key}@test', {
      'sourceId': 'test',
      'showUrl': 'https://test.com',
      'showId': 123, // int instead of String
      'showTitle': 456, // int instead of String
      'pinned': false,
    });
    final match = store.get(fma, SourceId('test'));
    expect(match, isNotNull);
    expect(match?.sourceId, 'test');
    expect(match?.showId, '');
    expect(match?.showTitle, '');
  });

  test('missing required field (sourceId) returns null, not throw', () async {
    final store = await MatchStore.open();
    await ZSourcePrefs.open();
    final box = Hive.box<Map>(MatchStore.boxName);
    await box.put('${fma.key}@test', {
      'showUrl': 'https://test.com',
      'showId': 'id',
      'showTitle': 'title',
      'pinned': false,
    });
    expect(store.get(fma, SourceId('test')), isNull);
  });

  test('a malformed selection value is ignored, not thrown on', () async {
    await MatchStore.open();
    final prefs = await ZSourcePrefs.open();
    final box = Hive.box<Map>(MatchStore.boxName);
    await box.put('sel:${fma.key}', {'sourceId': 42}); // wrong type
    expect(prefs.get(fma.kind), isNull);
  });

  // The globe on a Z Mode detail screen asks "where does this title live?".
  // SourceMatcher.saved() answers a narrower question (pin, else kind default)
  // and returns null for an AUTO-resolved title — which is the common case and
  // exactly why the globe only ever said "no web page for this source".
  group('bestFor', () {
    test('nothing matched yet is null — the honest answer', () async {
      final store = await MatchStore.open();
      expect(store.bestFor(fma), isNull);
    });

    test('an AUTO match with no pin and no play is still found', () async {
      final store = await MatchStore.open();
      await store.save(fma, allanime);
      expect(store.bestFor(fma)?.sourceId, 'allanime');
      expect(store.bestFor(fma)?.showUrl, 'https://a/fma');
    });

    test('a pin beats everything', () async {
      final store = await MatchStore.open();
      await store.save(fma, allanime);
      await store.pin(fma, hianime);
      expect(store.bestFor(fma)?.sourceId, 'hianime');
    });

    test('with no pin, what last played wins over a bare guess', () async {
      final store = await MatchStore.open();
      await store.save(fma, allanime);
      await store.save(fma, hianime);
      await store.rememberLastPlayed(fma, SourceId('hianime'));
      expect(store.bestFor(fma)?.sourceId, 'hianime');
    });

    test('another title\'s matches are never returned', () async {
      final store = await MatchStore.open();
      await store.save(const ZCanonical(ZKind.anime, EntityId('mal:999')), allanime);
      expect(store.bestFor(fma), isNull);
    });

    test('works for manga and novel, not just anime', () async {
      final store = await MatchStore.open();
      const manga = ZCanonical(ZKind.manga, EntityId('mal:1'));
      const m = SourceMatch(
          sourceId: SourceId('mihon:1'), showUrl: ShowUrl('/series/x'), showId: ShowId('x'),
          showTitle: 'X', pinned: false);
      await store.save(manga, m);
      expect(store.bestFor(manga)?.showUrl, '/series/x');
    });
  });

  test('closed box reads empty and writes no-op, never HiveError', () async {
    final store = await MatchStore.open();
    await store.save(fma, allanime);
    await store.rememberLastPlayed(fma, SourceId('allanime'));
    await Hive.close();
    expect(store.get(fma, SourceId('allanime')), isNull);
    expect(store.pinnedFor(fma), isNull);
    expect(store.bestFor(fma), isNull);
    expect(store.lastPlayed(fma), isNull);
    await store.save(fma, hianime);
    await store.pin(fma, hianime);
    await store.unpinAll(fma);
    await store.forget(fma, SourceId('allanime'));
    await store.rememberLastPlayed(fma, SourceId('hianime'));
    await store.clearLastPlayed(fma);
  });
}
