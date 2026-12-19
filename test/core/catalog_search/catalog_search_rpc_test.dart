import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/catalog_search/catalog_search_rpc.dart';

void main() {
  const open = CatalogSearchGate(migrationApplied: true);
  const closed = CatalogSearchGate();

  group('BE12 catalog search RPC seam', () {
    test('gerbang tertutup bawaan memblokir permintaan sah sekalipun', () {
      const req = CatalogSearchRequest(tsquery: 'frieren & journey');
      expect(req.validate(closed), CatalogSearchBlock.gateClosed);
      expect(() => req.toRpcParams(closed), throwsStateError);
      expect(req.validate(open), isNull);
    });

    test('parameter RPC persis nama argumen migrasi', () {
      const req = CatalogSearchRequest(
        tsquery: 'frieren:*',
        kind: 'anime',
        genres: ['fantasy', 'adventure'],
        yearMin: 2020,
        yearMax: 2026,
        limit: 20,
        cursor: CatalogSearchCursor(score: 0.5, popularity: 9, id: 'a1'),
      );
      expect(req.toRpcParams(open), {
        'p_tsquery': 'frieren:*',
        'p_kind': 'anime',
        'p_genres': ['fantasy', 'adventure'],
        'p_year_min': 2020,
        'p_year_max': 2026,
        'p_limit': 20,
        'p_cursor_score': 0.5,
        'p_cursor_popularity': 9.0,
        'p_cursor_id': 'a1',
      });
    });

    test('tsquery injeksi/operator mentah ditolak charset', () {
      for (final bad in [
        '',
        '   ',
        'frieren; drop table catalog_entries',
        'frieren" or 1=1',
        '(frieren)',
        'Frieren',
        'a' * 501,
      ]) {
        expect(
          CatalogSearchRequest(tsquery: bad).validate(open),
          CatalogSearchBlock.invalidTsquery,
          reason: bad,
        );
      }
      // Bentuk sah fondasi BE12: &, <->, prefix :*, kutip token.
      for (final good in [
        'frieren',
        'frieren & journey',
        'frieren <-> journey',
        'frie:*',
        "'frieren'",
      ]) {
        expect(
          CatalogSearchRequest(tsquery: good).validate(open),
          isNull,
          reason: good,
        );
      }
    });

    test('filter allowlist: kind, genre, tahun, limit, cursor', () {
      CatalogSearchBlock? v(CatalogSearchRequest r) => r.validate(open);
      expect(v(const CatalogSearchRequest(tsquery: 'x', kind: 'game')),
          CatalogSearchBlock.invalidKind);
      expect(
          v(const CatalogSearchRequest(tsquery: 'x', genres: ['Fantasy'])),
          CatalogSearchBlock.invalidGenres);
      expect(
          v(const CatalogSearchRequest(
              tsquery: 'x', genres: ['a', 'a'])),
          CatalogSearchBlock.invalidGenres);
      expect(
          v(const CatalogSearchRequest(
              tsquery: 'x',
              genres: ['a', 'b', 'c', 'd', 'e', 'f'])),
          CatalogSearchBlock.invalidGenres);
      expect(
          v(const CatalogSearchRequest(
              tsquery: 'x', yearMin: 2026, yearMax: 2020)),
          CatalogSearchBlock.invalidYearRange);
      expect(v(const CatalogSearchRequest(tsquery: 'x', yearMin: 1800)),
          CatalogSearchBlock.invalidYearRange);
      expect(v(const CatalogSearchRequest(tsquery: 'x', limit: 0)),
          CatalogSearchBlock.invalidLimit);
      expect(v(const CatalogSearchRequest(tsquery: 'x', limit: 51)),
          CatalogSearchBlock.invalidLimit);
      expect(
          v(const CatalogSearchRequest(
              tsquery: 'x',
              cursor: CatalogSearchCursor(
                  score: double.nan, popularity: 1, id: 'a'))),
          CatalogSearchBlock.invalidCursor);
    });

    test('parsing respons ketat, id ganda dan baris rusak gagal tertutup',
        () {
      final ok = parseCatalogSearchResponse([
        {
          'id': 'a1',
          'kind': 'anime',
          'title': 'Frieren',
          'year': 2023,
          'genres': ['fantasy'],
          'popularity': 9,
          'score': 0.75,
        },
      ]);
      expect(ok, hasLength(1));
      expect(ok!.single.cursor.id, 'a1');
      expect(parseCatalogSearchResponse('bukan list'), isNull);
      expect(
          parseCatalogSearchResponse([
            {'id': 'a1'}
          ]),
          isNull);
      final row = {
        'id': 'a1',
        'kind': 'anime',
        'title': 'Frieren',
        'year': null,
        'genres': <String>[],
        'popularity': 1,
        'score': 0.5,
      };
      expect(parseCatalogSearchResponse([row, row]), isNull);
    });

    test('migrasi di disk cocok konstanta seam dan gerbang BE1', () {
      final file = File(
          'supabase/migrations/${CatalogSearchBackend.migrationId}.sql');
      expect(file.existsSync(), isTrue,
          reason: 'migrasi BE12 harus ada di supabase/migrations');
      final sql = file.readAsStringSync();
      expect(sql, contains('GERBANG BE1'));
      expect(sql, contains('create table if not exists '
          'public.catalog_entries'));
      expect(sql, contains("to_tsvector('simple'"));
      expect(sql, contains('using gin (search_tsv)'));
      expect(sql, contains('enable row level security'));
      expect(sql, contains('function public.search_catalog'));
      expect(sql, contains('security definer'));
      expect(sql, contains('to authenticated'));
      expect(sql, isNot(contains('to anon')));
      // Bobot rank sama fondasi klien: D 0.1 C 0.2 B 0.4 A 1.0.
      expect(sql, contains('array[0.1, 0.2, 0.4, 1.0]'));
      for (final param in [
        'p_tsquery',
        'p_kind',
        'p_genres',
        'p_year_min',
        'p_year_max',
        'p_limit',
        'p_cursor_score',
        'p_cursor_popularity',
        'p_cursor_id',
      ]) {
        expect(sql, contains(param), reason: param);
      }
    });
  });
}
