// Sentinel nullable copyWith (ronde 32): omitted keeps, explicit null
// clears, a value replaces — for MetaFilters and ViewerProfile.

import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/zmode/metadata_filters.dart';

void main() {
  group('MetaFilters.copyWith', () {
    const full = MetaFilters(
      genres: ['Action'],
      year: 2021,
      season: MetaSeason.fall,
      format: MetaFormat.movie,
      status: MetaStatus.finished,
      sort: MetaSort.score,
      minScore: 75,
      adult: true,
    );

    test('omitting nullable fields keeps every value', () {
      final kept = full.copyWith();
      expect(kept.year, 2021);
      expect(kept.season, MetaSeason.fall);
      expect(kept.format, MetaFormat.movie);
      expect(kept.status, MetaStatus.finished);
      expect(kept.minScore, 75);
      // Non-nullable fields keep their null-means-keep behaviour.
      expect(kept.genres, ['Action']);
      expect(kept.sort, MetaSort.score);
      expect(kept.adult, isTrue);
    });

    test('explicit null clears each nullable field independently', () {
      expect(full.copyWith(year: null).year, isNull);
      expect(full.copyWith(season: null).season, isNull);
      expect(full.copyWith(format: null).format, isNull);
      expect(full.copyWith(status: null).status, isNull);
      expect(full.copyWith(minScore: null).minScore, isNull);
      // Clearing one leaves the others untouched.
      final one = full.copyWith(year: null);
      expect(one.season, MetaSeason.fall);
      expect(one.minScore, 75);
    });

    test('a value replaces, including from an empty filter', () {
      final replaced = full.copyWith(
        year: 1999,
        season: MetaSeason.winter,
        format: MetaFormat.tv,
        status: MetaStatus.releasing,
        minScore: 50,
      );
      expect(replaced.year, 1999);
      expect(replaced.season, MetaSeason.winter);
      expect(replaced.format, MetaFormat.tv);
      expect(replaced.status, MetaStatus.releasing);
      expect(replaced.minScore, 50);
      expect(const MetaFilters().copyWith(year: 2020).year, 2020);
    });

    test('a nullable variable clears on null and sets on value', () {
      // This is the caller semantics the migration relies on: sites that
      // forward a nullable variable (chip rows, toggles) mean null=clear.
      int? picked;
      expect(full.copyWith(year: picked).year, isNull);
      picked = 2010;
      expect(full.copyWith(year: picked).year, 2010);
      MetaSeason? season;
      expect(full.copyWith(season: season).season, isNull);
    });
  });

  group('ViewerProfile.copyWith', () {
    const profile = ViewerProfile(
      id: EntityId('p1'),
      name: 'Pic',
      photoUrl: ImageUrl('https://example.com/photo.jpg'),
      coverUrl: ImageUrl('https://example.com/cover.jpg'),
      accentColor: 0xFF112233,
      materialYou: true,
      amoled: false,
    );

    test('omitting nullable fields keeps every value', () {
      final kept = profile.copyWith(name: 'Renamed');
      expect(kept.name, 'Renamed');
      expect(kept.photoUrl, 'https://example.com/photo.jpg');
      expect(kept.coverUrl, 'https://example.com/cover.jpg');
      expect(kept.accentColor, 0xFF112233);
      expect(kept.materialYou, isTrue);
      expect(kept.amoled, isFalse);
    });

    test('explicit null clears photo, cover, and theme fields', () {
      expect(profile.copyWith(photoUrl: null).photoUrl, isNull);
      expect(profile.copyWith(coverUrl: null).coverUrl, isNull);
      // These three could not be cleared through copyWith before.
      expect(profile.copyWith(accentColor: null).accentColor, isNull);
      expect(profile.copyWith(materialYou: null).materialYou, isNull);
      expect(profile.copyWith(amoled: null).amoled, isNull);
      final one = profile.copyWith(photoUrl: null);
      expect(one.coverUrl, 'https://example.com/cover.jpg');
      expect(one.accentColor, 0xFF112233);
    });

    test('a value replaces each nullable field', () {
      final replaced = profile.copyWith(
        photoUrl: ImageUrl('https://example.com/new.jpg'),
        coverUrl: ImageUrl('https://example.com/new-cover.jpg'),
        accentColor: 0xFF445566,
        materialYou: false,
        amoled: true,
      );
      expect(replaced.photoUrl, 'https://example.com/new.jpg');
      expect(replaced.coverUrl, 'https://example.com/new-cover.jpg');
      expect(replaced.accentColor, 0xFF445566);
      expect(replaced.materialYou, isFalse);
      expect(replaced.amoled, isTrue);
    });

    test('a nullable variable clears on null and sets on value', () {
      // The profile editor forwards its result this way: null=clear.
      ImageUrl? picked;
      expect(profile.copyWith(photoUrl: picked).photoUrl, isNull);
      picked = ImageUrl('https://example.com/picked.jpg');
      expect(
        profile.copyWith(photoUrl: picked).photoUrl,
        'https://example.com/picked.jpg',
      );
    });
  });
}
