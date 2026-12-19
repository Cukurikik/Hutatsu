import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/privacy/incognito_mode.dart';
import 'package:hutatsu/core/search/saved_search.dart';
import 'package:hutatsu/core/search/typo_tolerant_match.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem _item(
  String title, {
  List<String> genres = const ['Action'],
  bool isAdult = false,
  String? englishTitle,
}) => MediaItem(
  id: EntityId(title),
  title: title,
  englishTitle: englishTitle,
  url: WebUrl('zm://anime/$title'),
  type: ProviderType.anime,
  sourceId: const SourceId('zm'),
  genres: genres,
  isAdult: isAdult,
);

void main() {
  group('typo-tolerant matching', () {
    test('exact and folded titles score 1', () {
      expect(typoMatchScore('Frieren', 'Frieren'), 1);
      expect(typoMatchScore('pokemon', 'Pokémon'), 1);
      expect(typoMatchScore('Ｆｒｉｅｒｅｎ', 'Frieren'), 1);
    });

    test('transposition and one-edit typos still match', () {
      expect(typoMatchScore('attack on titna', 'Attack on Titan'), greaterThan(0.8));
      expect(typoMatchScore('friern', 'Frieren'), greaterThan(0.5));
      expect(typoMatchScore('narito', 'Naruto'), greaterThan(0.5));
    });

    test('every query token must match', () {
      expect(typoMatchScore('attack titan', 'Attack on Titan'), 1);
      expect(typoMatchScore('attack zzzqqq', 'Attack on Titan'), 0);
      expect(typoMatchScore('', 'Attack on Titan'), 0);
    });

    test('short and numeric tokens get no typo budget', () {
      expect(typoBudgetFor('cat'), 0);
      expect(typoBudgetFor('2024'), 0);
      expect(typoMatchScore('season 2', 'Season 3'), 0);
      expect(tokenMatchScore('cat', 'bat'), 0);
    });

    test('prefix matches, unrelated titles do not', () {
      expect(tokenMatchScore('frie', 'frieren'), 0.9);
      expect(typoMatchScore('frieren', 'Naruto'), 0);
    });

    test('ranking is score-first with stable tie-break', () {
      final ranked = rankTypoTolerant<String>(
        'frieren',
        ['Naruto', 'Frieren Beyond', 'Frierem'],
        titlesOf: (t) => [t],
      );
      expect(ranked.map((r) => r.item), ['Frieren Beyond', 'Frierem']);
    });

    test('bounded distance is exact within budget', () {
      expect(boundedEditDistance('titan', 'titna', 1), 1);
      expect(boundedEditDistance('frieren', 'frieren', 0), 0);
      expect(boundedEditDistance('aaaa', 'bbbb', 1), greaterThan(1));
    });
  });

  group('saved search gate', () {
    final saved = SavedSearch(
      id: const EntityId('ss:1'),
      query: 'frieren',
      createdAtMs: 1,
    );

    test('new matches exclude seen and adult when not allowed', () {
      final candidates = [
        _item('Frieren'),
        _item('Frieren Adult Cut', isAdult: true),
        _item('Frieren Hentai', genres: const ['Hentai']),
      ];
      final kids = newSavedSearchMatches(saved, candidates, adultAllowed: false);
      expect(kids.map((i) => i.title), ['Frieren']);
      final adult = newSavedSearchMatches(saved, candidates, adultAllowed: true);
      expect(adult.length, 3);
      final seenSaved = saved.copyWith(seenIds: ['zm|Frieren']);
      expect(
        newSavedSearchMatches(seenSaved, candidates, adultAllowed: false),
        isEmpty,
      );
    });

    test('adult-naming query hidden and inert under Kids gate', () {
      final adultSaved = SavedSearch(
        id: const EntityId('ss:2'),
        query: 'hentai frieren',
        createdAtMs: 2,
      );
      expect(savedQueryNamesAdult('hentai frieren'), isTrue);
      expect(savedQueryNamesAdult('young adult frieren'), isFalse);
      expect(
        visibleSavedSearches([saved, adultSaved], adultAllowed: false),
        [saved],
      );
      expect(
        newSavedSearchMatches(
          adultSaved,
          [_item('Hentai Frieren')],
          adultAllowed: false,
        ),
        isEmpty,
      );
    });

    test('alert-disabled search never matches', () {
      final off = saved.copyWith(alertEnabled: false);
      expect(
        newSavedSearchMatches(off, [_item('Frieren')], adultAllowed: true),
        isEmpty,
      );
    });

    test('corrupt records decode fail-closed', () {
      expect(SavedSearch.fromMap('nope'), isNull);
      expect(
        SavedSearch.fromMap({'id': 1, 'query': 'x', 'createdAtMs': 1}),
        isNull,
      );
      expect(
        SavedSearch.fromMap({
          'id': 'a',
          'query': 'x',
          'createdAtMs': 1,
          'seenIds': [1],
        }),
        isNull,
      );
    });
  });

  group('saved search store', () {
    late Directory dir;
    var profile = const ProfileId('p1');

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('saved-search');
      Hive.init(dir.path);
      await SavedSearchStore.init();
      IncognitoMode.notifier.value = false;
      profile = const ProfileId('p1');
    });

    tearDown(() async {
      IncognitoMode.notifier.value = false;
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('profile-scoped: another profile sees nothing', () async {
      final store = SavedSearchStore(currentProfileId: () => profile);
      await store.save('Frieren', nowMs: 10);
      expect(store.all().map((s) => s.query), ['Frieren']);
      profile = const ProfileId('p2');
      expect(store.all(), isEmpty);
      await store.save('Naruto', nowMs: 11);
      profile = const ProfileId('p1');
      expect(store.all().map((s) => s.query), ['Frieren']);
    });

    test('re-saving same folded query dedupes, keeps seen memory', () async {
      final store = SavedSearchStore(currentProfileId: () => profile);
      final first = await store.save('Frieren', nowMs: 10);
      await store.markSeen(first!.id, [_item('Frieren')]);
      await store.save('  frieren ', nowMs: 12);
      expect(store.all().length, 1);
      expect(store.all().single.seenIds, ['zm|Frieren']);
    });

    test('incognito saves are session-only, never on disk', () async {
      final store = SavedSearchStore(currentProfileId: () => profile);
      await store.save('Frieren', nowMs: 10);
      IncognitoMode.notifier.value = true;
      await store.save('Secret Query', nowMs: 11);
      // Incognito session sees only its own in-memory saves.
      expect(store.all().map((s) => s.query), ['Secret Query']);
      IncognitoMode.notifier.value = false;
      // Nothing incognito reached disk; prior saved search intact.
      expect(store.all().map((s) => s.query), ['Frieren']);
      store.clearSession();
    });

    test('empty and overlong queries are refused', () async {
      final store = SavedSearchStore(currentProfileId: () => profile);
      expect(await store.save('   ', nowMs: 1), isNull);
      expect(await store.save('x' * 121, nowMs: 1), isNull);
      expect(store.all(), isEmpty);
    });
  });
}
