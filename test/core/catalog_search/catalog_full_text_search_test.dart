import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/catalog_search/catalog_full_text_search.dart';

void main() {
  group('tokenize', () {
    test('lowercases, folds diacritics and combining marks', () {
      expect(CatalogFtsPolicy.tokenize('Pokémon'), <String>['pokemon']);
      expect(
        CatalogFtsPolicy.tokenize('poke\u0301mon'),
        <String>['pokemon'],
      );
      expect(
        CatalogFtsPolicy.tokenize('  Frieren: Beyond Journey\'s End '),
        <String>['frieren', 'beyond', 'journey', 'end'],
      );
    });

    test('deduplicates in first-seen order and drops short tokens', () {
      expect(
        CatalogFtsPolicy.tokenize('naruto a naruto shippuden x'),
        <String>['naruto', 'shippuden'],
      );
    });

    test('CJK runs become overlapping bigrams, single char kept', () {
      expect(
        CatalogFtsPolicy.tokenize('進撃の巨人'),
        <String>['進撃', '撃の', 'の巨', '巨人'],
      );
      expect(CatalogFtsPolicy.tokenize('夢'), <String>['夢']);
      expect(
        CatalogFtsPolicy.tokenize('anime 進撃'),
        <String>['anime', '進撃'],
      );
    });
  });

  group('build', () {
    test('all-terms query joins validated tokens with &', () {
      final q = CatalogFtsPolicy.build(raw: 'Frieren Beyond');
      expect(q.mayRun, isTrue);
      expect(q.tsQuery, "'frieren' & 'beyond'");
    });

    test('user-typed tsquery operators are punctuation, never syntax',
        () {
      final q = CatalogFtsPolicy.build(
        raw: "frieren | !beyond:* (journey) 'end'",
      );
      expect(q.mayRun, isTrue);
      expect(q.tsQuery, "'frieren' & 'beyond' & 'journey' & 'end'");
      expect(q.tsQuery.contains('|'), isFalse);
      expect(q.tsQuery.contains('!'), isFalse);
    });

    test('stopwords removed in all-terms, kept in phrase mode', () {
      final all = CatalogFtsPolicy.build(raw: 'the man of steel');
      expect(all.tokens, <String>['man', 'steel']);
      final phrase = CatalogFtsPolicy.build(
        raw: 'man of steel',
        mode: CatalogSearchMode.phrase,
      );
      expect(phrase.tsQuery, "'man' <-> 'of' <-> 'steel'");
    });

    test('empty, punctuation-only and stopword-only are blocked', () {
      for (final raw in <String>['', '   ', '!!! | :*', 'the and of']) {
        final q = CatalogFtsPolicy.build(raw: raw);
        expect(q.block, CatalogSearchBlock.emptyQuery, reason: raw);
        expect(q.tsQuery, isEmpty);
      }
    });

    test('over-long raw is rejected whole, never truncated', () {
      final q = CatalogFtsPolicy.build(raw: 'a' * 201);
      expect(q.block, CatalogSearchBlock.queryTooLong);
    });

    test('token cap keeps the first tokens deterministically', () {
      final q = CatalogFtsPolicy.build(
        raw: 'aa bb cc dd ee ff gg hh ii jj',
      );
      expect(q.tokens, hasLength(CatalogFtsPolicy.maxTokens));
      expect(q.tokens.last, 'hh');
    });

    test('typeahead prefixes only the final Latin token', () {
      final q = CatalogFtsPolicy.build(
        raw: 'frieren bey',
        typeahead: true,
      );
      expect(q.tsQuery, "'frieren' & 'bey':*");
      final short = CatalogFtsPolicy.build(raw: 'frieren be', typeahead: true);
      expect(short.tsQuery, "'frieren' & 'be'");
      final cjk = CatalogFtsPolicy.build(raw: '進撃の巨', typeahead: true);
      expect(cjk.tsQuery.contains(':*'), isFalse);
      final phrase = CatalogFtsPolicy.build(
        raw: 'frieren bey',
        typeahead: true,
        mode: CatalogSearchMode.phrase,
      );
      expect(phrase.tsQuery.contains(':*'), isFalse);
    });

    test('invalid filters are blocked, valid ones pass through', () {
      expect(
        CatalogFtsPolicy.build(raw: 'frieren', genres: <String>['Bad Genre'])
            .block,
        CatalogSearchBlock.invalidFilter,
      );
      expect(
        CatalogFtsPolicy.build(
          raw: 'frieren',
          genres: List<String>.filled(6, 'action'),
        ).block,
        CatalogSearchBlock.invalidFilter,
      );
      expect(
        CatalogFtsPolicy.build(raw: 'frieren', yearFrom: 2025, yearTo: 2020)
            .block,
        CatalogSearchBlock.invalidFilter,
      );
      expect(
        CatalogFtsPolicy.build(raw: 'frieren', yearFrom: 1800).block,
        CatalogSearchBlock.invalidFilter,
      );
      final ok = CatalogFtsPolicy.build(
        raw: 'frieren',
        kinds: <CatalogKind>{CatalogKind.anime},
        genres: <String>['slice-of-life'],
        yearFrom: 2020,
        yearTo: 2026,
      );
      expect(ok.mayRun, isTrue);
      expect(ok.kinds, <CatalogKind>{CatalogKind.anime});
    });

    test('page size is clamped to the cap', () {
      expect(CatalogFtsPolicy.build(raw: 'frieren', pageSize: 999).pageSize,
          CatalogFtsPolicy.maxPageSize);
      expect(CatalogFtsPolicy.build(raw: 'frieren', pageSize: 0).pageSize, 1);
    });
  });

  group('cursor', () {
    test('round-trips and tampered cursors are blocked', () {
      const cursor =
          CatalogSearchCursor(score: 0.75, popularity: 42, id: 'anime:1');
      final q = CatalogFtsPolicy.build(raw: 'frieren', cursor: cursor.encode());
      expect(q.mayRun, isTrue);
      expect(q.cursor?.id, 'anime:1');
      expect(q.cursor?.score, 0.75);
      for (final bad in <String>['', 'not-base64!!', 'e30=', 'WzFd']) {
        expect(
          CatalogFtsPolicy.build(raw: 'frieren', cursor: bad).block,
          CatalogSearchBlock.invalidCursor,
          reason: bad,
        );
      }
    });

    test('keyset predicate follows the deterministic ordering', () {
      const cursor =
          CatalogSearchCursor(score: 0.5, popularity: 10, id: 'b');
      expect(
        CatalogFtsPolicy.isAfterCursor(
          const CatalogSearchHit(id: 'a', score: 0.4, popularity: 99),
          cursor,
        ),
        isTrue,
      );
      expect(
        CatalogFtsPolicy.isAfterCursor(
          const CatalogSearchHit(id: 'a', score: 0.5, popularity: 10),
          cursor,
        ),
        isFalse,
      );
      expect(
        CatalogFtsPolicy.isAfterCursor(
          const CatalogSearchHit(id: 'c', score: 0.5, popularity: 10),
          cursor,
        ),
        isTrue,
      );
      expect(
        CatalogFtsPolicy.isAfterCursor(
          const CatalogSearchHit(id: 'a', score: 0.5, popularity: 11),
          cursor,
        ),
        isFalse,
      );
    });

    test('compareHits is score, popularity, then id', () {
      final hits = <CatalogSearchHit>[
        const CatalogSearchHit(id: 'c', score: 0.5, popularity: 10),
        const CatalogSearchHit(id: 'a', score: 0.9, popularity: 1),
        const CatalogSearchHit(id: 'b', score: 0.5, popularity: 10),
        const CatalogSearchHit(id: 'd', score: 0.5, popularity: 20),
      ]..sort(CatalogFtsPolicy.compareHits);
      expect(hits.map((h) => h.id), <String>['a', 'd', 'b', 'c']);
    });
  });

  group('migration constants and privacy', () {
    test('field weights put title first and synopsis last', () {
      expect(CatalogFtsPolicy.fieldWeights['title'], 'A');
      expect(CatalogFtsPolicy.fieldWeights['synopsis'], 'D');
      expect(CatalogFtsPolicy.rankWeights, <double>[0.1, 0.2, 0.4, 1.0]);
      expect(CatalogFtsPolicy.textSearchConfig, 'simple');
      final expr = CatalogFtsPolicy.tsvectorExpression;
      expect(expr, contains("setweight(to_tsvector('simple', "
          "coalesce(title, '')), 'A')"));
      expect(expr, contains("coalesce(synopsis, '')), 'D')"));
    });

    test('analytics bucket never exposes the query, none in incognito',
        () {
      expect(
        CatalogFtsPolicy.analyticsBucket(tokenCount: 2, incognito: false),
        '2-3',
      );
      expect(
        CatalogFtsPolicy.analyticsBucket(tokenCount: 2, incognito: true),
        isNull,
      );
      expect(
        CatalogFtsPolicy.analyticsBucket(tokenCount: 9, incognito: false),
        '4+',
      );
    });
  });
}
