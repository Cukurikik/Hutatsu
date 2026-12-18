import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_extras.dart';
import 'package:hutatsu/core/models/person.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_cast_relations.dart';

CastMember _person(
  int id,
  String name, {
  String? role,
  String? photo,
  PersonSource source = PersonSource.tmdb,
}) => CastMember(
  name: name,
  role: role,
  photo: photo,
  person: PersonRef(id: EntityNumericId(id), source: source, name: name),
);

void main() {
  group('detailCastCleaned', () {
    test('drops blank names and trims fields', () {
      final out = detailCastCleaned(const [
        CastMember(name: '  '),
        CastMember(name: ' Ada ', role: ' Lead ', photo: ' '),
      ]);
      expect(out, hasLength(1));
      expect(out.single.name, 'Ada');
      expect(out.single.role, 'Lead');
      expect(out.single.photo, isNull);
    });

    test('merges name-only duplicate into the linked entry, keeps order', () {
      final out = detailCastCleaned([
        const CastMember(name: 'Ada Byron'),
        _person(2, 'Grace Hopper', role: 'Captain'),
        _person(1, 'Ada Byron', role: 'Lead', photo: 'https://x/a.jpg'),
      ]);
      expect(out.map((m) => m.name), ['Ada Byron', 'Grace Hopper']);
      expect(out.first.role, 'Lead');
      expect(out.first.photo, 'https://x/a.jpg');
      expect(out.first.person?.id, const EntityNumericId(1));
    });

    test('same person in two different roles stays two slots', () {
      final out = detailCastCleaned([
        _person(1, 'Ada', role: 'Lead'),
        _person(1, 'Ada', role: 'Director'),
        _person(1, 'Ada', role: 'Lead', photo: 'https://x/a.jpg'),
      ]);
      expect(out, hasLength(2));
      expect(out.first.photo, 'https://x/a.jpg');
      expect(out.last.role, 'Director');
    });

    test('different people with the same name do not merge', () {
      final out = detailCastCleaned([
        _person(1, 'Ada', role: 'Lead'),
        _person(2, 'Ada', role: 'Lead'),
      ]);
      expect(out, hasLength(2));
    });
  });

  group('detailCastSplit', () {
    test('staff subset becomes the crew row, order preserved', () {
      final split = detailCastSplit([
        _person(1, 'Char A', source: PersonSource.anilistCharacter),
        _person(2, 'Author', source: PersonSource.anilistStaff),
        _person(3, 'Char B', source: PersonSource.anilistCharacter),
      ]);
      expect(split.people.map((m) => m.name), ['Char A', 'Char B']);
      expect(split.crew.map((m) => m.name), ['Author']);
    });

    test('all-staff cast stays one people row', () {
      final split = detailCastSplit([
        _person(2, 'Author', source: PersonSource.anilistStaff),
      ]);
      expect(split.people, hasLength(1));
      expect(split.crew, isEmpty);
    });
  });

  group('detailRelationLabel', () {
    test('normalises raw types, keeps acronyms, blank is null', () {
      expect(detailRelationLabel('SIDE_STORY'), 'Side story');
      expect(detailRelationLabel('  sequel '), 'Sequel');
      expect(detailRelationLabel('TV'), 'TV');
      expect(detailRelationLabel('ova'), 'OVA');
      expect(detailRelationLabel(' '), isNull);
      expect(detailRelationLabel(null), isNull);
    });
  });

  group('detailRelationsCleaned', () {
    test('orders franchise facts before recommendations, stable in rank', () {
      final out = detailRelationsCleaned(const [
        MediaRelation(title: 'Rec One', relation: 'Recommended'),
        MediaRelation(title: 'Side', relation: 'SIDE_STORY'),
        MediaRelation(title: 'Next', relation: 'SEQUEL'),
        MediaRelation(title: 'Rec Two', relation: 'Recommended'),
        MediaRelation(title: 'Before', relation: 'PREQUEL'),
      ]);
      expect(out.map((r) => r.title), [
        'Next',
        'Before',
        'Side',
        'Rec One',
        'Rec Two',
      ]);
      expect(out[2].relation, 'Side story');
    });

    test('merges duplicate by id, stronger label and missing fields win', () {
      final out = detailRelationsCleaned([
        const MediaRelation(
          title: 'Next Season',
          relation: 'Recommended',
          anilistId: AnilistId(10),
        ),
        MediaRelation(
          title: 'Next Season',
          romaji: 'Tsugi',
          cover: ImageUrl('https://x/c.jpg'),
          relation: 'Sequel',
          malId: const MalId(20),
          anilistId: const AnilistId(10),
        ),
      ]);
      expect(out, hasLength(1));
      expect(out.single.relation, 'Sequel');
      expect(out.single.romaji, 'Tsugi');
      expect(out.single.cover, 'https://x/c.jpg');
      expect(out.single.malId, const MalId(20));
    });

    test('same title with conflicting ids does not merge', () {
      final out = detailRelationsCleaned(const [
        MediaRelation(title: 'Same', anilistId: AnilistId(1)),
        MediaRelation(title: 'Same', anilistId: AnilistId(2)),
      ]);
      expect(out, hasLength(2));
    });

    test('MAL ids do not merge across reading and watching catalogues', () {
      final out = detailRelationsCleaned(const [
        MediaRelation(title: 'Work', malId: MalId(5)),
        MediaRelation(title: 'Work', malId: MalId(5), isReading: true),
      ]);
      expect(out, hasLength(2));
    });

    test('franchise types AniList/MAL rank before recommendations', () {
      final out = detailRelationsCleaned(const [
        MediaRelation(title: 'Rec', relation: 'Recommended'),
        MediaRelation(title: 'Orig', relation: 'SOURCE'),
        MediaRelation(title: 'Comp', relation: 'Compilation'),
        MediaRelation(title: 'Inside', relation: 'Contains'),
        MediaRelation(title: 'Alt', relation: 'Alternative version'),
        MediaRelation(title: 'Parent', relation: 'Parent story'),
        MediaRelation(title: 'Full', relation: 'Full story'),
        MediaRelation(title: 'AltSet', relation: 'Alternative setting'),
      ]);
      expect(out.map((r) => r.title), [
        'Parent',
        'Orig',
        'Alt',
        'AltSet',
        'Full',
        'Comp',
        'Inside',
        'Rec',
      ]);
    });

    test('merge keeps a real label over a missing one', () {
      final out = detailRelationsCleaned(const [
        MediaRelation(title: 'Orig', anilistId: AnilistId(7)),
        MediaRelation(
          title: 'Orig',
          relation: 'Source',
          anilistId: AnilistId(7),
        ),
      ]);
      expect(out.single.relation, 'Source');
    });

    test('same title film and series do not merge', () {
      final out = detailRelationsCleaned(const [
        MediaRelation(title: 'Dune'),
        MediaRelation(title: 'Dune', tmdbIsTv: true),
      ]);
      expect(out, hasLength(2));
    });

    test('drops blank titles, blank label becomes null', () {
      final out = detailRelationsCleaned(const [
        MediaRelation(title: ' '),
        MediaRelation(title: 'Kept', relation: ' '),
      ]);
      expect(out, hasLength(1));
      expect(out.single.relation, isNull);
    });
  });
}
