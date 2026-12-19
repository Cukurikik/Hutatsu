import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/age/teen_age_gate.dart';
import 'package:hutatsu/core/profiles/viewer_profile.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('teen_age_gate', () {
    test('18+ default mati: konten 18+ tersembunyi', () {
      expect(
        teenContentVisible(
          rating: ContentAgeRating.adult18,
          adultToggleEnabled: false,
        ),
        isFalse,
      );
    });

    test('toggle 18+ menyala: konten 18+ tampil', () {
      expect(
        teenContentVisible(
          rating: ContentAgeRating.adult18,
          adultToggleEnabled: true,
        ),
        isTrue,
      );
    });

    test('belum dinilai tidak terkunci walau toggle mati', () {
      expect(
        teenContentVisible(
          rating: ContentAgeRating.unrated,
          adultToggleEnabled: false,
        ),
        isTrue,
      );
      expect(ratingFromNsfwFlag(null), ContentAgeRating.unrated);
      expect(ratingFromNsfwFlag(false), ContentAgeRating.unrated);
      expect(ratingFromNsfwFlag(true), ContentAgeRating.adult18);
    });

    test('rating remaja tampil tanpa toggle', () {
      expect(
        teenContentVisible(
          rating: ContentAgeRating.teen,
          adultToggleEnabled: false,
        ),
        isTrue,
      );
    });
  });

  group('profil lama kids', () {
    test('konstruktor isKids:true diperlakukan remaja, tidak terkunci', () {
      final p = ViewerProfile(
        id: EntityId('p1'),
        name: 'Remaja',
        isKids: true,
      );
      expect(p.isKids, isFalse);
      expect(p.copyWith(isKids: true).isKids, isFalse);
      expect(p.toJson()['isKids'], isFalse);
    });

    test('fromJson flag kids lama diabaikan', () {
      final p = ViewerProfile.fromJson({
        'id': EntityId('p1'),
        'name': 'Remaja',
        'isKids': true,
      });
      expect(p.isKids, isFalse);
    });
  });
}
