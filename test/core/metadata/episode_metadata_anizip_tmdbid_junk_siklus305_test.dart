import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/episode_metadata_service.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  TmdbId? p(Object? id) => EpisodeMetadataService.parseAniZipTmdbId({
        'mappings': {'themoviedb_id': id},
      });

  group('parseAniZipTmdbId junk siklus305', () {
    test('drops fractional, non-positive, huge and non-finite numeric ids',
        () {
      expect(p(1429.9), isNull);
      expect(p(-5), isNull);
      expect(p(0), isNull);
      expect(p(0.5), isNull);
      expect(p(100000001), isNull);
      expect(p(1e20), isNull);
      expect(p(double.nan), isNull);
      expect(p(double.infinity), isNull);
      expect(p(double.negativeInfinity), isNull);
    });

    test('drops non-plain-digit or out-of-range string ids', () {
      expect(p('-5'), isNull);
      expect(p('0'), isNull);
      expect(p('0x10'), isNull);
      expect(p('+1429'), isNull);
      expect(p(' 1429 '), isNull);
      expect(p('1429.9'), isNull);
      expect(p('100000001'), isNull);
      expect(p('99999999999999999999'), isNull);
      expect(p(''), isNull);
      expect(p(true), isNull);
      expect(p(null), isNull);
    });

    test('keeps legitimate ids exactly', () {
      expect(p(1429), 1429);
      expect(p(1429.0), 1429);
      expect(p('31910'), 31910);
      expect(p(1), 1);
      expect(p(100000000), 100000000);
      expect(p('100000000'), 100000000);
    });
  });
}
