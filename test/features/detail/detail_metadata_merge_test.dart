import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/metadata/detail_metadata_merge.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/detail/detail_metadata_provenance.dart';

DetailMetaContribution catalogue({
  String label = 'AniList',
  String? synopsis,
  num? score,
  String? year,
  List<String> genres = const [],
  MediaStatus? status,
  int? episodeCount,
  List<String> cast = const [],
  bool hasCover = false,
  bool? isAdult = false,
}) => DetailMetaContribution(
  label: label,
  kind: DetailMetaSourceKind.catalogue,
  synopsis: synopsis,
  score: score,
  year: year,
  genres: genres,
  status: status,
  episodeCount: episodeCount,
  cast: cast,
  hasCover: hasCover,
  isAdult: isAdult,
);

DetailMetaContribution extension({
  String label = 'HiAnime',
  String? synopsis,
  num? score,
  num? rating,
  String? year,
  List<String> genres = const [],
  MediaStatus? status,
  int? episodeCount,
  List<String> cast = const [],
  bool hasCover = false,
  bool? isAdult,
}) => DetailMetaContribution(
  label: label,
  kind: DetailMetaSourceKind.extension,
  synopsis: synopsis,
  score: score,
  rating: rating,
  year: year,
  genres: genres,
  status: status,
  episodeCount: episodeCount,
  cast: cast,
  hasCover: hasCover,
  isAdult: isAdult,
);

const adultViewer = DetailMetaGate(
  identityLoaded: true,
  isGuest: false,
  isIncognito: false,
  adultToggle18: false,
);
const adultViewerToggleOn = DetailMetaGate(
  identityLoaded: true,
  isGuest: false,
  isIncognito: false,
  adultToggle18: true,
);
// Restricted viewer with the adult toggle ON: restriction must
// still win. (Was the Kids viewer before the owner deleted the
// age gate totally; guest is the surviving restricted leg with
// the same shape.)
const guestViewer = DetailMetaGate(
  identityLoaded: true,
  isGuest: true,
  isIncognito: false,
  adultToggle18: true,
);

void main() {
  group('merge + provenance', () {
    test('catalogue wins scalars, extension fills what is missing', () {
      final m = DetailMetadataMerge.merge([
        catalogue(score: 85, year: '2024', genres: ['Action']),
        extension(
          synopsis: 'A hero rises.',
          score: 60,
          year: '2023',
          genres: ['action', 'Drama'],
          status: MediaStatus.ongoing,
          episodeCount: 12,
        ),
      ]);
      expect(m.score, 85);
      expect(m.year, 2024);
      expect(m.synopsis, 'A hero rises.');
      expect(m.status, MediaStatus.ongoing);
      expect(m.episodeCount, 12);
      // Genres union, deduped case-insensitively, priority order.
      expect(m.genres, ['Action', 'Drama']);
      expect(m.chosen[DetailMetaField.score], 'AniList');
      expect(m.chosen[DetailMetaField.synopsis], 'HiAnime');
      expect(m.provenance[DetailMetaField.score], ['AniList', 'HiAnime']);
      expect(m.provenance[DetailMetaField.genres], ['AniList', 'HiAnime']);
    });

    test('material disagreements are structured conflicts', () {
      final m = DetailMetadataMerge.merge([
        catalogue(
          score: 85,
          year: '2024',
          status: MediaStatus.completed,
          episodeCount: 12,
          genres: ['Action'],
          synopsis: 'The catalogue telling of the story, in full.',
        ),
        extension(
          score: 60,
          year: '2023',
          status: MediaStatus.ongoing,
          episodeCount: 13,
          genres: ['Comedy'],
          synopsis: 'A completely different account of events here.',
        ),
      ]);
      final fields = m.conflicts.map((c) => c.field).toSet();
      expect(fields, {
        DetailMetaField.synopsis,
        DetailMetaField.score,
        DetailMetaField.year,
        DetailMetaField.genres,
        DetailMetaField.status,
        DetailMetaField.episodeCount,
      });
      final score = m.conflicts.firstWhere(
        (c) => c.field == DetailMetaField.score,
      );
      expect(score.chosenLabel, 'AniList');
      expect(score.entries.map((e) => e.value), ['8.5', '6.0']);
      expect(score.entries.map((e) => e.label), ['AniList', 'HiAnime']);
    });

    test('small score delta and truncated synopsis are not conflicts', () {
      const full =
          'A long synopsis that both sources carry, word for word, '
          'with the extension copy simply cut short at the end of it.';
      final m = DetailMetadataMerge.merge([
        catalogue(score: 85, synopsis: full),
        extension(score: 82, synopsis: full.substring(0, 60)),
      ]);
      expect(m.conflicts, isEmpty);
    });

    test('cast unions; only disjoint cast sets conflict', () {
      final overlap = DetailMetadataMerge.merge([
        catalogue(cast: ['Ada', 'Ben']),
        extension(cast: ['ben', 'Cid']),
      ]);
      expect(overlap.cast, ['Ada', 'Ben', 'Cid']);
      expect(overlap.conflicts, isEmpty);

      final disjoint = DetailMetadataMerge.merge([
        catalogue(cast: ['Ada']),
        extension(cast: ['Zed']),
      ]);
      expect(
        disjoint.conflicts.map((c) => c.field),
        contains(DetailMetaField.cast),
      );
    });

    test('unknown stays unknown: invalid values are dropped, not invented',
        () {
      final m = DetailMetadataMerge.merge([
        catalogue(
          score: 0,
          year: '0000',
          status: MediaStatus.unknown,
          episodeCount: 0,
        ),
        extension(score: 101, rating: double.nan, year: 'N/A'),
        extension(label: 'Other', score: -5, rating: double.infinity),
      ]);
      expect(m.score, isNull);
      expect(m.year, isNull);
      expect(m.status, isNull);
      expect(m.episodeCount, isNull);
      expect(m.synopsis, isNull);
      expect(
        m.unknownFields,
        containsAll([
          DetailMetaField.score,
          DetailMetaField.year,
          DetailMetaField.status,
          DetailMetaField.episodeCount,
          DetailMetaField.synopsis,
        ]),
      );
    });

    test('year parsing rejects five-digit and out-of-range years', () {
      expect(
        DetailMetadataMerge.merge([extension(year: '20245')]).year,
        isNull,
      );
      expect(
        DetailMetadataMerge.merge([extension(year: '1800')]).year,
        isNull,
      );
      expect(
        DetailMetadataMerge.merge([extension(year: '2024-2025')]).year,
        2024,
      );
    });

    test('rating converts to the 0..100 scale and range-checks', () {
      expect(DetailMetadataMerge.merge([extension(rating: 8.5)]).score, 85);
      expect(DetailMetadataMerge.merge([extension(rating: 11)]).score, isNull);
      expect(DetailMetadataMerge.merge([extension(rating: 0)]).score, isNull);
    });

    test('duplicate source keeps first; contributions are capped', () {
      final m = DetailMetadataMerge.merge([
        extension(score: 50),
        extension(score: 99),
        for (var i = 0; i < 20; i++) extension(label: 'Src$i', year: '2020'),
      ]);
      expect(m.score, 50);
      expect(
        m.contributions.length,
        lessThanOrEqualTo(DetailMetadataMerge.maxContributions),
      );
    });

    test('hostile labels never reach provenance raw', () {
      final m = DetailMetadataMerge.merge([
        extension(
          label: 'https://evil.example/?token=secret123',
          synopsis: 'Text.',
        ),
        extension(label: 'passw0rd-leak', year: '2024'),
      ]);
      final labels = m.provenance.values.expand((e) => e).join(' ');
      expect(labels, isNot(contains('evil')));
      expect(labels, isNot(contains('secret')));
      expect(labels, isNot(contains('passw0rd')));
      expect(m.chosen[DetailMetaField.synopsis], 'Source');
    });

    test('control/bidi characters stripped, giant lists capped', () {
      final m = DetailMetadataMerge.merge([
        extension(
          synopsis: 'Hello\u202Eevil\u0007 world\u200B!',
          genres: [for (var i = 0; i < 500; i++) 'Genre$i'],
          cast: [for (var i = 0; i < 500; i++) 'Person $i'],
        ),
      ]);
      expect(m.synopsis, 'Helloevil world!');
      expect(m.genres.length, DetailMetadataMerge.maxGenres);
      expect(m.cast.length, DetailMetadataMerge.maxCast);
    });
  });

  group('badges contribution', () {
    test('IMDb rating joins as lowest priority and can conflict', () {
      final m = DetailMetadataMerge.merge([catalogue(score: 85)])
          .withContribution(
            DetailMetaContribution.fromBadges(
              ageRating: 'TV-MA',
              imdbRating: '6.0',
            ),
          );
      expect(m.score, 85);
      expect(m.provenance[DetailMetaField.score], ['AniList', 'IMDb']);
      expect(
        m.conflicts.map((c) => c.field),
        contains(DetailMetaField.score),
      );
      // TV-MA is adult evidence even though the catalogue said safe.
      expect(m.classification, DetailMetaClassification.adult);
    });

    test('NR proves nothing, PG is explicit safe evidence', () {
      final nr = DetailMetadataMerge.merge([
        extension(synopsis: 'Weak text.'),
      ]).withContribution(
        DetailMetaContribution.fromBadges(ageRating: 'NR', imdbRating: '8.0'),
      );
      expect(nr.classification, DetailMetaClassification.unknown);

      final pg = DetailMetadataMerge.merge([
        extension(synopsis: 'Weak text.'),
      ]).withContribution(
        DetailMetaContribution.fromBadges(ageRating: 'PG', imdbRating: '8.0'),
      );
      expect(pg.classification, DetailMetaClassification.knownSafe);
    });
  });

  group('privacy gate projection', () {
    test('guest + unknown title: weak sensitive fields and name dropped', () {
      final m = DetailMetadataMerge.merge([
        extension(
          synopsis: 'Weak synopsis.',
          cast: ['Ada'],
          hasCover: true,
          year: '2024',
          genres: ['Action', 'Hentai'],
        ),
      ]);
      // Hentai genre makes it adult, so use a clean unknown instead.
      final unknown = DetailMetadataMerge.merge([
        extension(
          synopsis: 'Weak synopsis.',
          cast: ['Ada'],
          hasCover: true,
          year: '2024',
          genres: ['Action'],
        ),
      ]);
      expect(m.classification, DetailMetaClassification.adult);
      final p = unknown.project(guestViewer);
      expect(p.synopsis, isNull);
      expect(p.cast, isEmpty);
      expect(p.hasCover, isFalse);
      expect(p.year, 2024);
      expect(p.provenance[DetailMetaField.year], ['Source']);
      expect(p.conflicts, isEmpty);
    });

    test('guest + proven-safe title: weak synopsis may show', () {
      final m = DetailMetadataMerge.merge([
        catalogue(genres: ['Action']),
        extension(synopsis: 'Weak synopsis.', cast: ['Ada']),
      ]);
      expect(m.classification, DetailMetaClassification.knownSafe);
      final p = m.project(guestViewer);
      expect(p.synopsis, 'Weak synopsis.');
      expect(p.cast, ['Ada']);
    });

    test('adult + toggle off: extension gone, classified sensitive gone',
        () {
      final m = DetailMetadataMerge.merge([
        catalogue(
          synopsis: 'Catalogue synopsis.',
          score: 85,
          genres: ['Hentai'],
          isAdult: true,
        ),
        extension(synopsis: 'Extension synopsis.', score: 60, year: '2023'),
      ]);
      final p = m.project(adultViewer);
      expect(p.synopsis, isNull);
      expect(p.genres, isNot(contains('Hentai')));
      expect(p.score, 85);
      expect(p.year, isNull, reason: 'extension contribution dropped');
      final labels = p.provenance.values.expand((e) => e).join(' ');
      expect(labels, isNot(contains('HiAnime')));
      // No conflict may quote the removed sensitive values.
      for (final c in p.conflicts) {
        for (final e in c.entries) {
          expect(e.value, isNot(contains('synopsis')));
        }
      }
      expect(p.classification, DetailMetaClassification.adult);
    });

    test('adult + toggle on: everything shows with provenance', () {
      final m = DetailMetadataMerge.merge([
        catalogue(synopsis: 'Catalogue synopsis.', isAdult: true),
        extension(synopsis: 'Extension synopsis, quite different indeed.'),
      ]);
      final p = m.project(adultViewerToggleOn);
      expect(p.synopsis, 'Catalogue synopsis.');
      expect(p.provenance[DetailMetaField.synopsis], ['AniList', 'HiAnime']);
    });

    test('guest, incognito and unloaded identity are restricted', () {
      final m = DetailMetadataMerge.merge([
        extension(synopsis: 'Weak synopsis.'),
      ]);
      for (final gate in [
        const DetailMetaGate(
          identityLoaded: true,
          isGuest: true,
          isIncognito: false,
          adultToggle18: true,
        ),
        const DetailMetaGate(
          identityLoaded: true,
          isGuest: false,
          isIncognito: true,
          adultToggle18: true,
        ),
        DetailMetaGate.restricted,
      ]) {
        expect(m.project(gate).synopsis, isNull);
      }
    });

    test('item adult evidence tightens, never loosens', () {
      final m = DetailMetadataMerge.merge([
        catalogue(synopsis: 'Catalogue synopsis.'),
        extension(year: '2023'),
      ]);
      expect(m.classification, DetailMetaClassification.knownSafe);
      final p = m.project(adultViewer, titleAdult: true);
      expect(p.synopsis, isNull);
      expect(p.year, isNull);
    });

    test('adult genres stripped for restricted/toggle-off, kept otherwise',
        () {
      final m = DetailMetadataMerge.merge([
        catalogue(genres: ['Action', 'Erotica'], isAdult: true),
      ]);
      expect(m.project(adultViewer).genres, ['Action']);
      expect(m.project(adultViewerToggleOn).genres, ['Action', 'Erotica']);
    });
  });

  group('review regressions M1-M3', () {
    MediaDetail catalogueDetail({
      bool isAdult = false,
      bool adultFlagReported = false,
    }) => MediaDetail(
      id: const EntityId('tmdb:1'),
      title: 'Title',
      url: const WebUrl('zm://movie/tmdb:1'),
      genres: const ['Drama'],
      type: ProviderType.movie,
      sourceId: const SourceId('zm'),
      isAdult: isAdult,
      adultFlagReported: adultFlagReported,
    );

    test('M1: Simkl reports no adult flag, so it proves nothing safe', () {
      // A Simkl detail: `isAdult` holds the model default because
      // Simkl has no adult field — that must read as unknown, never
      // as explicit non-adult evidence unlocking weak sensitive
      // fields for a restricted viewer.
      final m = DetailMetadataMerge.merge([
        DetailMetaContribution.fromDetail(
          catalogueDetail(),
          label: 'Simkl',
          kind: DetailMetaSourceKind.catalogue,
        ),
        extension(
          synopsis: 'Weak synopsis.',
          cast: ['Ada'],
          hasCover: true,
          year: '2024',
        ),
      ]);
      expect(m.contributions.first.isAdult, isNull);
      expect(m.classification, DetailMetaClassification.unknown);
      for (final gate in [
        const DetailMetaGate(
          identityLoaded: false,
          isGuest: false,
          isIncognito: false,
          adultToggle18: true,
        ),
        const DetailMetaGate(
          identityLoaded: true,
          isGuest: true,
          isIncognito: false,
          adultToggle18: true,
        ),
        const DetailMetaGate(
          identityLoaded: true,
          isGuest: false,
          isIncognito: true,
          adultToggle18: true,
        ),
      ]) {
        final p = m.project(gate);
        expect(p.synopsis, isNull);
        expect(p.cast, isEmpty);
        expect(p.hasCover, isFalse);
        expect(p.provenance[DetailMetaField.year], ['Source']);
        final labels = p.provenance.values.expand((e) => e).join(' ');
        expect(labels, isNot(contains('HiAnime')));
      }
    });

    test('M1: a catalogue that reported non-adult is knownSafe', () {
      final reported = DetailMetadataMerge.merge([
        DetailMetaContribution.fromDetail(
          catalogueDetail(adultFlagReported: true),
          label: 'AniList',
          kind: DetailMetaSourceKind.catalogue,
        ),
        extension(synopsis: 'Weak synopsis.'),
      ]);
      expect(reported.classification, DetailMetaClassification.knownSafe);
      expect(reported.project(guestViewer).synopsis, 'Weak synopsis.');

      // The same label with the flag missing from the payload is
      // unknown again: the label proves nothing, the flag does.
      final unreported = DetailMetadataMerge.merge([
        DetailMetaContribution.fromDetail(
          catalogueDetail(),
          label: 'AniList',
          kind: DetailMetaSourceKind.catalogue,
        ),
        extension(synopsis: 'Weak synopsis.'),
      ]);
      expect(unreported.classification, DetailMetaClassification.unknown);
      expect(unreported.project(guestViewer).synopsis, isNull);
    });

    test('M2: adult evidence dropped by label dedupe still tightens', () {
      // Both extension labels sanitize to the generic 'Source', so
      // dedupe keeps only the first — the second one's adult
      // marking must not be dropped with it.
      final m = DetailMetadataMerge.merge([
        catalogue(genres: ['Action']),
        extension(
          label: 'https://evil.example/?token=secret123',
          synopsis: 'Weak synopsis.',
          cast: ['Ada'],
          hasCover: true,
        ),
        extension(label: 'passw0rd-leak', isAdult: true),
      ]);
      expect(m.contributions.length, 2);
      expect(m.classification, DetailMetaClassification.adult);
      final p = m.project(guestViewer);
      expect(p.synopsis, isNull);
      expect(p.cast, isEmpty);
      expect(p.hasCover, isFalse);
    });

    test('M2: adult evidence past the contribution cap still tightens', () {
      final m = DetailMetadataMerge.merge([
        catalogue(genres: ['Action']),
        for (var i = 0; i < 7; i++)
          extension(label: 'Src$i', synopsis: 'Weak synopsis $i.'),
        // Position 9: past maxContributions, dropped from the merge
        // itself, but its adult marking still counts. The genre
        // spelling at position 10 counts too.
        extension(label: 'Late', isAdult: true),
        extension(label: 'Later', genres: ['Hentai']),
      ]);
      expect(
        m.contributions.length,
        DetailMetadataMerge.maxContributions,
      );
      expect(m.classification, DetailMetaClassification.adult);
      expect(m.project(guestViewer).synopsis, isNull);
    });

    test('M3: non-Latin cast and genres survive dedupe intact', () {
      final m = DetailMetadataMerge.merge([
        catalogue(
          cast: ['田中健', '佐藤花', '鈴木一郎'],
          genres: ['アクション', 'ドラマ'],
        ),
        extension(cast: ['田中健', '高橋凛'], genres: ['アクション']),
      ]);
      // Three distinct Japanese names, none folded away; the exact
      // duplicate from the extension still dedupes.
      expect(m.cast, ['田中健', '佐藤花', '鈴木一郎', '高橋凛']);
      expect(m.genres, ['アクション', 'ドラマ']);
      // Cast overlaps on 田中健, so no cast conflict; the genre
      // sets genuinely differ, so that conflict is recorded.
      expect(
        m.conflicts.map((c) => c.field),
        isNot(contains(DetailMetaField.cast)),
      );

      // Case duplicates in a cased non-Latin script dedupe too.
      final cyrillic = DetailMetadataMerge.merge([
        catalogue(cast: ['Анна', 'анна', 'Борис']),
      ]);
      expect(cyrillic.cast, ['Анна', 'Борис']);
    });

    test('M3: non-Latin cast/genre disagreements are conflicts', () {
      final m = DetailMetadataMerge.merge([
        catalogue(cast: ['田中健'], genres: ['アクション']),
        extension(cast: ['佐藤花'], genres: ['ドラマ']),
      ]);
      expect(m.cast, ['田中健', '佐藤花']);
      expect(m.genres, ['アクション', 'ドラマ']);
      final fields = m.conflicts.map((c) => c.field).toSet();
      expect(fields, contains(DetailMetaField.cast));
      expect(fields, contains(DetailMetaField.genres));
    });
  });

  group('review regressions fixer-2', () {
    test('adult from a dropped duplicate survives badges PG', () {
      final m = DetailMetadataMerge.merge([
        catalogue(genres: ['Action']),
        extension(
          label: 'https://evil.example/x',
          synopsis: 'Weak synopsis.',
          cast: ['Ada'],
          hasCover: true,
        ),
        extension(label: 'passw0rd-leak', isAdult: true),
      ]);
      expect(m.classification, DetailMetaClassification.adult);
      // The retained contributions no longer carry the dropped
      // adult marking; a safe badges rating must not loosen it.
      final withBadges = m.withContribution(
        DetailMetaContribution.fromBadges(
          ageRating: 'PG',
          imdbRating: '8.0',
        ),
      );
      expect(withBadges.classification, DetailMetaClassification.adult);
      final p = withBadges.project(guestViewer);
      expect(p.classification, DetailMetaClassification.adult);
      expect(p.synopsis, isNull);
      expect(p.cast, isEmpty);
      expect(p.hasCover, isFalse);
      // Even a projected (evidence-stripped) merge stays adult when
      // badges arrive afterwards.
      final projected = m
          .project(guestViewer)
          .withContribution(
            DetailMetaContribution.fromBadges(ageRating: 'PG'),
          );
      expect(projected.classification, DetailMetaClassification.adult);
      expect(projected.synopsis, isNull);
    });

    test('adult past the contribution cap survives badges PG', () {
      final m = DetailMetadataMerge.merge([
        catalogue(genres: ['Action']),
        for (var i = 0; i < 7; i++)
          extension(label: 'Src$i', synopsis: 'Weak synopsis $i.'),
        // Position 9: past maxContributions, so the retained
        // contributions carry no trace of its adult marking.
        extension(label: 'Late', isAdult: true),
      ]);
      expect(m.classification, DetailMetaClassification.adult);
      final withBadges = m.withContribution(
        DetailMetaContribution.fromBadges(
          ageRating: 'PG',
          imdbRating: '8.0',
        ),
      );
      expect(withBadges.classification, DetailMetaClassification.adult);
      expect(withBadges.project(guestViewer).synopsis, isNull);
    });

    test('adult genre past the genre cap survives badges PG', () {
      final m = DetailMetadataMerge.merge([
        catalogue(genres: ['Action']),
        extension(
          synopsis: 'Weak synopsis.',
          cast: ['Ada'],
          hasCover: true,
          // Hentai at position 61: past the genre cap, so the
          // retained contribution's genre list has lost it.
          genres: [for (var i = 0; i < 60; i++) 'Genre$i', 'Hentai'],
        ),
      ]);
      expect(m.classification, DetailMetaClassification.adult);
      expect(m.genres, isNot(contains('Hentai')));
      final withBadges = m.withContribution(
        DetailMetaContribution.fromBadges(
          ageRating: 'PG',
          imdbRating: '8.0',
        ),
      );
      expect(withBadges.classification, DetailMetaClassification.adult);
      final p = withBadges.project(guestViewer);
      expect(p.synopsis, isNull);
      expect(p.cast, isEmpty);
      expect(p.hasCover, isFalse);
    });

    test('withContribution settles knownSafe/unknown honestly', () {
      DetailMetadataMerge knownSafe() => DetailMetadataMerge.merge([
        catalogue(genres: ['Action']),
        extension(synopsis: 'Weak synopsis.'),
      ]);
      DetailMetadataMerge unknown() => DetailMetadataMerge.merge([
        extension(synopsis: 'Weak synopsis.'),
      ]);
      DetailMetaContribution badges(String rating) =>
          DetailMetaContribution.fromBadges(ageRating: rating);

      // knownSafe: PG/NR keep it safe (no false tightening, no
      // loosening to unknown), TV-MA legitimately tightens.
      expect(
        knownSafe().withContribution(badges('PG')).classification,
        DetailMetaClassification.knownSafe,
      );
      final nrSafe = knownSafe().withContribution(badges('NR'));
      expect(nrSafe.classification, DetailMetaClassification.knownSafe);
      expect(nrSafe.project(guestViewer).synopsis, 'Weak synopsis.');
      expect(
        knownSafe().withContribution(badges('TV-MA')).classification,
        DetailMetaClassification.adult,
      );

      // unknown: PG settles safe, NR stays unknown, TV-MA adult.
      expect(
        unknown().withContribution(badges('PG')).classification,
        DetailMetaClassification.knownSafe,
      );
      expect(
        unknown().withContribution(badges('NR')).classification,
        DetailMetaClassification.unknown,
      );
      final adult = unknown().withContribution(badges('TV-MA'));
      expect(adult.classification, DetailMetaClassification.adult);
      expect(adult.project(guestViewer).synopsis, isNull);
    });

    test('mixed non-Latin+Latin/digit cast names stay distinct', () {
      final m = DetailMetadataMerge.merge([
        catalogue(
          cast: [
            '田中A',
            '佐藤A',
            'محمد 1',
            'أحمد 1',
            'アニメ2024',
            'ドラマ2024',
          ],
        ),
        // Case/spacing duplicates of mixed names still dedupe.
        extension(cast: ['田中a', 'محمد  1']),
      ]);
      expect(m.cast, [
        '田中A',
        '佐藤A',
        'محمد 1',
        'أحمد 1',
        'アニメ2024',
        'ドラマ2024',
      ]);
      // The duplicates overlap, so no disjoint-cast conflict.
      expect(
        m.conflicts.map((c) => c.field),
        isNot(contains(DetailMetaField.cast)),
      );
    });

    test('mixed genre pair conflicts, categories never collide', () {
      final m = DetailMetadataMerge.merge([
        catalogue(genres: ['Action アクション']),
        extension(genres: ['Action ドラマ']),
      ]);
      expect(m.genres, ['Action アクション', 'Action ドラマ']);
      expect(
        m.conflicts.map((c) => c.field),
        contains(DetailMetaField.genres),
      );

      // Pure Latin, mixed and pure non-Latin spellings of the same
      // words are three different keys; none dedupes another away.
      final categories = DetailMetadataMerge.merge([
        catalogue(
          genres: ['Action', 'Action アクション', 'アクション'],
          cast: ['田中', '田中A'],
        ),
      ]);
      expect(categories.genres, [
        'Action',
        'Action アクション',
        'アクション',
      ]);
      expect(categories.cast, ['田中', '田中A']);
    });

    test('Latin fold and pure non-Latin dedupe are unchanged', () {
      final m = DetailMetadataMerge.merge([
        catalogue(cast: ['Jose\u0301', 'Action', 'محمد', 'أحمد']),
        extension(cast: ['JOSE', 'ACTION', 'Ａｃｔｉｏｎ', 'محمد']),
      ]);
      expect(m.cast, ['Jose\u0301', 'Action', 'محمد', 'أحمد']);
    });
  });

  group('provenance widget + gated synopsis', () {
    MediaItem item({bool isAdult = false}) => MediaItem(
      id: const EntityId('1'),
      title: 'Title',
      url: const WebUrl('zm://anime/1'),
      type: ProviderType.anime,
      sourceId: const SourceId('zm'),
      isAdult: isAdult,
    );

    MediaDetail detail(DetailMetadataMerge merge, {String? description}) =>
        MediaDetail(
          id: const EntityId('1'),
          title: 'Title',
          url: const WebUrl('zm://anime/1'),
          description: description,
          type: ProviderType.anime,
          sourceId: const SourceId('zm'),
          metadataMerge: merge,
        );

    testWidgets('shows sources, conflict and honest unknowns', (
      tester,
    ) async {
      final merge = DetailMetadataMerge.merge([
        catalogue(score: 85, year: '2024'),
        extension(score: 60, synopsis: 'Weak synopsis.'),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DetailMetadataProvenance(
                item: item(),
                detail: detail(merge),
                gateOverride: adultViewerToggleOn,
              ),
            ),
          ),
        ),
      );
      expect(find.text('Metadata sources'), findsWidgets);
      expect(find.textContaining('AniList'), findsWidgets);
      expect(find.textContaining('Sources differ: Score'), findsOneWidget);
      expect(find.textContaining('8.5 (AniList)'), findsOneWidget);
      expect(find.textContaining('Not known yet:'), findsOneWidget);
    });

    testWidgets('adult + toggle off hides sensitive provenance/conflicts', (
      tester,
    ) async {
      final merge = DetailMetadataMerge.merge([
        catalogue(
          synopsis: 'Catalogue secret synopsis.',
          score: 85,
          isAdult: true,
        ),
        extension(synopsis: 'Extension secret synopsis, different.'),
      ]);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: DetailMetadataProvenance(
                item: item(isAdult: true),
                detail: detail(merge),
                gateOverride: adultViewer,
              ),
            ),
          ),
        ),
      );
      expect(find.textContaining('secret synopsis'), findsNothing);
      expect(find.textContaining('HiAnime'), findsNothing);
      expect(find.textContaining('AniList'), findsWidgets);
    });

    test('gated synopsis never falls back past the gate', () {
      final merge = DetailMetadataMerge.merge([
        extension(synopsis: 'Weak synopsis.'),
      ]);
      final d = detail(merge, description: 'Weak synopsis.');
      expect(
        gatedDetailSynopsis(item(), d, gateOverride: guestViewer),
        isEmpty,
      );
      expect(
        gatedDetailSynopsis(item(), d, gateOverride: adultViewer),
        'Weak synopsis.',
      );
    });
  });
}
