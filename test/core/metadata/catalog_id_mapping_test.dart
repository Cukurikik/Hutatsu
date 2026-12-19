import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/catalog_id_mapping.dart';
import 'package:hutatsu/core/metadata/metadata_enrichment.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// Anti-wrong-show mapping: id joins resolve, everything ambiguous or
// title-only falls back as uncertain/unmapped instead of guessing.
void main() {
  CrossCatalogRow tv({
    int tmdb = 100,
    int? mal,
    int? anilist,
    String? kitsu,
    int? season,
    int? offset,
    MappingProvenance provenance = MappingProvenance.dataset,
  }) => CrossCatalogRow(
    ids: CatalogIds(
      tmdb: TmdbId(tmdb),
      tmdbIsTv: true,
      mal: MalId.fromNullable(mal),
      anilist: AnilistId.fromNullable(anilist),
      kitsu: KitsuId.fromNullable(kitsu),
    ),
    kind: CatalogMediaKind.tv,
    season: season,
    episodeOffset: offset,
    provenance: provenance,
  );

  group('cour / episode mapping', () {
    final resolver = CatalogIdResolver.fromRows([
      tv(mal: 1001, anilist: 2001, season: 3, offset: 0),
      tv(mal: 1002, anilist: 2002, kitsu: '3002', season: 3, offset: 12),
      tv(mal: 1003, season: 4, offset: 0),
    ]);

    test('S3E13 lands in the second cour at episode 1', () {
      final r = resolver.resolve(
        from: Catalog.tmdb,
        fromId: 100,
        to: Catalog.mal,
        kind: CatalogMediaKind.tv,
        season: 3,
        episode: 13,
      );
      expect(r, isA<ConfidentMapping>());
      final c = r as ConfidentMapping;
      expect(c.target, 1002);
      expect(c.mappedEpisode, 1);
      expect(c.score, greaterThanOrEqualTo(0.8));
    });

    test('S3E12 stays in the first cour', () {
      final r = resolver.resolve(
        from: Catalog.tmdb,
        fromId: 100,
        to: Catalog.anilist,
        kind: CatalogMediaKind.tv,
        season: 3,
        episode: 12,
      ) as ConfidentMapping;
      expect(r.target, 2001);
      expect(r.mappedEpisode, 12);
    });

    test('reverse MAL→Kitsu keeps the cour entry', () {
      final r = resolver.resolve(
        from: Catalog.mal,
        fromId: 1002,
        to: Catalog.kitsu,
      ) as ConfidentMapping;
      expect(r.target, '3002');
    });

    test('id-only resolve of a cour-split series is uncertain, not first', () {
      final r = resolver.resolve(
        from: Catalog.tmdb,
        fromId: 100,
        to: Catalog.mal,
        kind: CatalogMediaKind.tv,
      );
      expect(r, isA<UncertainMapping>());
      expect((r as UncertainMapping).candidates.length, 3);
    });

    test('unstated season is uncertain', () {
      final r = resolver.resolve(
        from: Catalog.tmdb,
        fromId: 100,
        to: Catalog.mal,
        kind: CatalogMediaKind.tv,
        season: 9,
        episode: 1,
      );
      expect(r, isA<UncertainMapping>());
    });
  });

  group('never guess', () {
    test('unknown offset is not defaulted to zero', () {
      final resolver = CatalogIdResolver.fromRows([
        tv(mal: 1, season: 2, offset: null),
        tv(mal: 2, season: 2, offset: null),
      ]);
      final r = resolver.resolve(
        from: Catalog.tmdb,
        fromId: 100,
        to: Catalog.mal,
        kind: CatalogMediaKind.tv,
        season: 2,
        episode: 5,
      );
      expect(r, isA<UncertainMapping>());
      expect((r as UncertainMapping).reason, contains('not zero'));
    });

    test('slot claimed by two ids is dropped from confident use', () {
      final resolver = CatalogIdResolver.fromRows([
        tv(mal: 1, season: 1, offset: 0),
        tv(mal: 2, season: 1, offset: 0),
      ]);
      expect(resolver.stats.ambiguousSlots, 1);
      final r = resolver.resolve(
        from: Catalog.tmdb,
        fromId: 100,
        to: Catalog.mal,
        kind: CatalogMediaKind.tv,
        season: 1,
        episode: 3,
      );
      expect(r, isA<UncertainMapping>());
    });

    test('no bridging row is unmapped, a normal outcome', () {
      final resolver = CatalogIdResolver.fromRows([tv(mal: 1, season: 1, offset: 0)]);
      expect(
        resolver.resolve(from: Catalog.tmdb, fromId: 999, to: Catalog.mal),
        isA<UnmappedMapping>(),
      );
      expect(
        resolver.resolve(from: Catalog.tmdb, fromId: 100, to: Catalog.kitsu),
        isA<UnmappedMapping>(),
      );
    });

    test('title-only evidence never reaches confident', () {
      final resolver = CatalogIdResolver.fromRows([
        tv(mal: 7, season: 1, offset: 0, provenance: MappingProvenance.titleOnly),
      ]);
      final r = resolver.resolve(
        from: Catalog.tmdb,
        fromId: 100,
        to: Catalog.mal,
        kind: CatalogMediaKind.tv,
        season: 1,
        episode: 1,
      );
      expect(r, isA<UncertainMapping>());
    });

    test('TMDB namespace: movie number does not match TV row', () {
      final resolver = CatalogIdResolver.fromRows([
        tv(mal: 1, season: 1, offset: 0),
      ]);
      expect(
        resolver.resolve(
          from: Catalog.tmdb,
          fromId: 100,
          to: Catalog.mal,
          kind: CatalogMediaKind.movie,
        ),
        isA<UnmappedMapping>(),
      );
    });

    test('movie with episode > 1 is uncertain', () {
      final resolver = CatalogIdResolver.fromRows([
        const CrossCatalogRow(
          ids: CatalogIds(tmdb: TmdbId(50), tmdbIsTv: false, mal: MalId(9)),
          kind: CatalogMediaKind.movie,
        ),
      ]);
      expect(
        resolver.resolve(
          from: Catalog.tmdb,
          fromId: 50,
          to: Catalog.mal,
          kind: CatalogMediaKind.movie,
          episode: 2,
        ),
        isA<UncertainMapping>(),
      );
      final ok = resolver.resolve(
        from: Catalog.tmdb,
        fromId: 50,
        to: Catalog.mal,
        kind: CatalogMediaKind.movie,
      ) as ConfidentMapping;
      expect(ok.target, 9);
    });

    test('invalid rows are dropped and counted', () {
      final resolver = CatalogIdResolver.fromRows([
        const CrossCatalogRow(ids: CatalogIds()),
        tv(mal: -3, season: 1, offset: 0),
        tv(mal: 1, season: 1, offset: 0),
      ]);
      expect(resolver.stats.droppedInvalid, 2);
      expect(resolver.stats.rows, 1);
    });
  });

  group('derivation (exactly one reading)', () {
    test('single non-film row without season derives S1 offset 0', () {
      final resolver = CatalogIdResolver.fromRows([tv(mal: 42)]);
      expect(resolver.stats.derivedRows, 1);
      final r = resolver.resolve(
        from: Catalog.tmdb,
        fromId: 100,
        to: Catalog.mal,
        kind: CatalogMediaKind.tv,
        season: 1,
        episode: 4,
      ) as ConfidentMapping;
      expect(r.target, 42);
      expect(r.mappedEpisode, 4);
      expect(r.score, CatalogIdResolver.confidentThreshold);
    });

    test('two season-less rows stay ambiguous', () {
      final resolver = CatalogIdResolver.fromRows([tv(mal: 1), tv(mal: 2)]);
      expect(resolver.stats.derivedRows, 0);
      expect(
        resolver.resolve(
          from: Catalog.tmdb,
          fromId: 100,
          to: Catalog.mal,
          kind: CatalogMediaKind.tv,
          season: 1,
          episode: 1,
        ),
        isA<UncertainMapping>(),
      );
    });
  });

  group('dataset parsing strictness', () {
    test('season/offset read tmdb keys only, never tvdb', () {
      final parsed = parseCrossCatalogDataset([
        {
          'mal_id': 1,
          'anilist_id': 2,
          'kitsu_id': 3,
          'themoviedb_id': {'tv': 100},
          'season': {'tvdb': 5},
          'episode_offset': {'tvdb': 12},
          'type': 'TV',
        },
        {
          'mal_id': 4,
          'themoviedb_id': {'movie': 200},
          'type': 'MOVIE',
        },
        {'type': 'TV'}, // no ids: dropped
        {
          'mal_id': 5,
          'themoviedb_id': {'tv': 1, 'movie': 2}, // contradictory
        },
      ]);
      expect(parsed.dropped, 2);
      expect(parsed.rows.length, 2);
      expect(parsed.rows.first.season, isNull);
      expect(parsed.rows.first.episodeOffset, isNull);
      expect(parsed.rows.first.ids.kitsu, '3');
      expect(parsed.rows.last.kind, CatalogMediaKind.movie);
      expect(parsed.rows.last.ids.tmdbIsTv, isFalse);
    });
  });

  group('title candidate scoring', () {
    final row = CrossCatalogRow(
      ids: const CatalogIds(mal: MalId(1)),
      kind: CatalogMediaKind.tv,
      year: 2023,
      titles: const ['Frieren'],
    );

    test('exact title + year is capped below confident without id join', () {
      final s = CatalogIdResolver.scoreTitleCandidate(
        candidate: row,
        queryTitle: 'Frieren',
        queryYear: 2023,
        queryKind: CatalogMediaKind.tv,
      );
      expect(s.score, lessThan(CatalogIdResolver.confidentThreshold));
    });

    test('id join lifts the same candidate over the bar', () {
      final s = CatalogIdResolver.scoreTitleCandidate(
        candidate: row,
        queryTitle: 'Frieren',
        queryYear: 2023,
        queryKind: CatalogMediaKind.tv,
        idJoined: true,
      );
      expect(s.score, greaterThanOrEqualTo(CatalogIdResolver.confidentThreshold));
    });

    test('year mismatch sinks a same-title remake', () {
      final s = CatalogIdResolver.scoreTitleCandidate(
        candidate: row,
        queryTitle: 'Frieren',
        queryYear: 1990,
        queryKind: CatalogMediaKind.tv,
      );
      expect(s.score, lessThan(0.5));
    });
  });

  group('enrichment guard ambiguity (existing caller)', () {
    test('two different MAL ids matching title+year → null, not first', () {
      final r = MetadataEnrichment.confidentAnimeMalId('Frieren', 2023, [
        {
          'idMal': 1,
          'seasonYear': 2023,
          'title': {'romaji': 'Frieren'},
        },
        {
          'idMal': 2,
          'seasonYear': 2023,
          'title': {'romaji': 'Frieren', 'english': 'Frieren'},
        },
      ]);
      expect(r, isNull);
    });

    test('same MAL id repeated still resolves', () {
      final r = MetadataEnrichment.confidentAnimeMalId('Frieren', 2023, [
        {
          'idMal': 1,
          'seasonYear': 2023,
          'title': {'romaji': 'Frieren'},
        },
        {
          'idMal': 1,
          'seasonYear': 2024,
          'title': {'english': 'Frieren'},
        },
      ]);
      expect(r, 1);
    });
  });
}
