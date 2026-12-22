// AY31 RB2: bounded+cancelable fan-out, genre AND/OR/NOT, per-profile
// filter presets, library+offline scope with provenance, scorer reads
// Less-like-this + tag/creator signals.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/search/library_scope_search.dart';
import 'package:hutatsu/core/search/search_fanout.dart';
import 'package:hutatsu/core/search/search_facets.dart';
import 'package:hutatsu/core/search/search_filter_preset.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/cubit/because_you_scorer.dart';

MediaItem _item(String title, {List<String> genres = const []}) => MediaItem(
  id: EntityId('id-$title'),
  title: title,
  url: WebUrl('https://example.com/$title'),
  type: ProviderType.anime,
  sourceId: const SourceId('src-a'),
  genres: genres,
);

void main() {
  group('bounded fan-out + real cancel', () {
    test('never exceeds maxConcurrent', () async {
      var running = 0;
      var peak = 0;
      await runBoundedFanout(
        List.generate(
          10,
          (i) => () async {
            running++;
            if (running > peak) peak = running;
            await Future<void>.delayed(const Duration(milliseconds: 5));
            running--;
          },
        ),
        maxConcurrent: 3,
      );
      expect(peak, lessThanOrEqualTo(3));
    });

    test('cancelled queued tasks never start', () async {
      final token = SearchCancelToken();
      final started = <int>[];
      final gate = Completer<void>();
      final done = runBoundedFanout(
        List.generate(
          5,
          (i) => () async {
            started.add(i);
            await gate.future;
          },
        ),
        maxConcurrent: 1,
        token: token,
      );
      await Future<void>.delayed(Duration.zero);
      token.cancel();
      gate.complete();
      await done;
      expect(started, [0]);
      expect(token.isCancelled, isTrue);
    });
  });

  group('genre AND/OR/NOT', () {
    final both = _item('Both', genres: const ['Action', 'Drama']);
    final one = _item('One', genres: const ['Action']);
    test('OR default keeps any-match', () {
      const f = SearchFacets(genres: {'action', 'drama'});
      expect(f.matches(both), isTrue);
      expect(f.matches(one), isTrue);
    });
    test('AND requires every genre', () {
      const f = SearchFacets(
        genres: {'action', 'drama'},
        genreMode: GenreOperator.and,
      );
      expect(f.matches(both), isTrue);
      expect(f.matches(one), isFalse);
    });
    test('NOT excludes named genres', () {
      const f = SearchFacets(excludedGenres: {'drama'});
      expect(f.matches(both), isFalse);
      expect(f.matches(one), isTrue);
      expect(f.isNotEmpty, isTrue);
    });
    test('preset map round-trips operators', () {
      const f = SearchFacets(
        genres: {'action'},
        genreMode: GenreOperator.and,
        excludedGenres: {'horror'},
        minScore: 70,
      );
      expect(SearchFacets.fromMap(f.toMap()), f);
    });
  });

  group('filter preset per profile', () {
    late Directory dir;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('ay31preset');
      Hive.init(dir.path);
      await SearchFilterPresetStore.init();
    });
    tearDown(() async {
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('profiles do not share presets; incognito writes nothing', () async {
      var incognito = false;
      final store = SearchFilterPresetStore(incognito: () => incognito);
      const facets = SearchFacets(genres: {'action'});
      expect(
        await store.save(const ProfileId('p1'), 'Mine', facets),
        isTrue,
      );
      expect(store.load(const ProfileId('p1'), 'Mine'), facets);
      expect(store.load(const ProfileId('p2'), 'Mine'), isNull);
      incognito = true;
      expect(
        await store.save(const ProfileId('p1'), 'Secret', facets),
        isFalse,
      );
      expect(store.load(const ProfileId('p1'), 'Mine'), isNull);
      expect(
        await store.save(const ProfileId('  '), 'Blank', facets),
        isFalse,
      );
    });
  });

  group('library+offline scope + provenance', () {
    test('searches user library and offline titles, tagged', () {
      final hits = searchLibraryScope(
        'alpha',
        libraryItems: [_item('Alpha Show'), _item('Beta')],
        offlineTitles: const ['Alpha Movie', 'Gamma'],
      );
      expect(hits.map((h) => h.title), ['Alpha Show', 'Alpha Movie']);
      expect(hits[0].provenance, CatalogProvenance.userLibrary);
      expect(hits[1].provenance, CatalogProvenance.offline);
    });
    test('blank query and provenance derivation fail closed', () {
      expect(
        searchLibraryScope('  ', libraryItems: [_item('Alpha')]),
        isEmpty,
      );
      expect(
        provenanceForSourceId('catalogue:anilist'),
        CatalogProvenance.catalogue,
      );
      expect(
        provenanceForSourceId('hutatsu-library'),
        CatalogProvenance.userLibrary,
      );
      expect(
        provenanceForSourceId('hutatsu-offline'),
        CatalogProvenance.offline,
      );
      expect(provenanceForSourceId('src-a'), CatalogProvenance.source);
      expect(provenanceForSourceId(''), CatalogProvenance.unknown);
    });
  });

  group('scorer tag/creator signals', () {
    BecauseYouSeed seed() => const BecauseYouSeed(
      key: 'seed1',
      title: 'Seed',
      genres: ['Action'],
      completed: true,
      weight: 3,
      tags: ['mecha'],
      creators: ['Studio X'],
    );
    test('shared tag/creator lifts candidate above genre-only twin', () {
      final plain = _item('Plain', genres: const ['Action']);
      final tagged = _item('Tagged', genres: const ['Action']);
      final picks = scoreBecauseYou(
        candidates: [plain, tagged],
        seeds: [seed()],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
        minCandidates: 1,
        candidateTags: const {
          'id-Tagged': ['mecha'],
        },
        candidateCreators: const {
          'id-Tagged': ['studio x'],
        },
      );
      expect(picks.first.item.title, 'Tagged');
      expect(picks.first.score, greaterThan(picks.last.score));
    });
  });
}
