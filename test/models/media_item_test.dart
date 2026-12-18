import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/collections/dedupe.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  test('MediaItem parses a search row and injects sourceId', () {
    final item = MediaItem.fromJson({
      'id': 'one-piece',
      'title': 'One Piece',
      'cover': 'https://cdn.test/op.jpg',
      'coverHeaders': {'Referer': 'https://example.test/'},
      'url': 'https://example.test/anime/one-piece',
      'type': 'anime',
      'sourceId': 'example',
    });
    expect(item.id, 'one-piece');
    expect(item.type, ProviderType.anime);
    expect(item.coverHeaders!['Referer'], 'https://example.test/');
    expect(item.sourceId, 'example');
  });

  test('MediaItem tolerates a missing cover', () {
    final item = MediaItem.fromJson({
      'id': 'x', 'title': 'X', 'url': 'https://x.test',
      'type': 'anime', 'sourceId': 'example',
    });
    expect(item.cover, isNull);
    expect(item.englishTitle, isNull);
    // Non-Z-Mode sources never set a hero banner — only AniList/TMDB do.
    expect(item.banner, isNull);
  });

  group('identityKey (canonical dedupe identity)', () {
    MediaItem item({
      String id = '21',
      String url = 'https://x.test/21',
      String sourceId = 'ani:1',
      String title = 'Show',
      ProviderType type = ProviderType.anime,
      int? score,
    }) => MediaItem(
      id: EntityId(id),
      title: title,
      url: WebUrl(url),
      type: type,
      sourceId: SourceId(sourceId),
      score: score,
    );

    test('true duplicate: same source+id, changed url/title/score', () {
      final a = item();
      final b = item(
        url: 'https://x.test/21?token=new',
        title: 'Show (renamed)',
        score: 90,
      );
      expect(a.identityKey, b.identityKey);
      expect(dedupeBy([a, b], (m) => m.identityKey), [a]);
    });

    test('same id from another source is a different title', () {
      final a = item(sourceId: 'ani:1');
      final b = item(sourceId: 'mihon:x');
      expect(a.identityKey, isNot(b.identityKey));
      expect(dedupeBy([a, b], (m) => m.identityKey).length, 2);
    });

    test('same url with a different id is a different edition', () {
      final a = item(id: '21');
      final b = item(id: '22');
      expect(a.identityKey, isNot(b.identityKey));
      expect(dedupeBy([a, b], (m) => m.identityKey).length, 2);
    });

    test('empty id falls back to url, still scoped by source', () {
      final a = item(id: '', url: 'https://x.test/a');
      final b = item(id: '', url: 'https://x.test/a');
      final c = item(id: '', url: 'https://x.test/b');
      final d = item(id: '', url: 'https://x.test/a', sourceId: 'other');
      expect(a.identityKey, b.identityKey);
      expect(a.identityKey, isNot(c.identityKey));
      expect(a.identityKey, isNot(d.identityKey));
    });

    test('id branch and url branch are tagged apart', () {
      final byId = item(id: 'https://x.test/a', url: 'https://x.test/other');
      final byUrl = item(id: '', url: 'https://x.test/a');
      expect(byId.identityKey, isNot(byUrl.identityKey));
      expect(dedupeBy([byId, byUrl], (m) => m.identityKey).length, 2);
    });

    test('separator inside source/id cannot forge a collision', () {
      final a = item(sourceId: 'a|b', id: 'c');
      final b = item(sourceId: 'a', id: 'b|c');
      expect(a.identityKey, isNot(b.identityKey));
    });

    test('zm catalogue kind separates TMDB movie/TV and MAL anime/manga', () {
      final movie = item(
        id: 'tmdb:123',
        url: 'zm://movie/tmdb:123',
        sourceId: 'zm',
        type: ProviderType.movie,
      );
      final tv = item(
        id: 'tmdb:123',
        url: 'zm://tv/tmdb:123',
        sourceId: 'zm',
        type: ProviderType.movie,
      );
      final malAnime = item(
        id: 'mal:21',
        url: 'zm://anime/mal:21',
        sourceId: 'zm',
      );
      final malManga = item(
        id: 'mal:21',
        url: 'zm://manga/mal:21',
        sourceId: 'zm',
        type: ProviderType.manga,
      );
      expect(movie.identityKey, isNot(tv.identityKey));
      expect(malAnime.identityKey, isNot(malManga.identityKey));
      expect(
        dedupeBy([movie, tv, malAnime, malManga], (m) => m.identityKey)
            .length,
        4,
      );
      // Same kind + id under zm is still one title.
      final movieAgain = item(
        id: 'tmdb:123',
        url: 'zm://movie/tmdb:123',
        sourceId: 'zm',
        type: ProviderType.movie,
        title: 'Again',
      );
      expect(movie.identityKey, movieAgain.identityKey);
    });

    test('type reclassification on a real source keeps identity', () {
      final a = item(type: ProviderType.anime);
      final b = item(type: ProviderType.movie);
      expect(a.identityKey, b.identityKey);
    });

    test('no normalisation of id or url', () {
      expect(item(id: ' x ').identityKey, isNot(item(id: 'x').identityKey));
      expect(
        item(id: '', url: 'https://x.test/a/').identityKey,
        isNot(item(id: '', url: 'https://x.test/a').identityKey),
      );
      expect(
        item(id: '', url: 'https://x.test/a?utm=1').identityKey,
        isNot(item(id: '', url: 'https://x.test/a').identityKey),
      );
      expect(item(id: 'X').identityKey, isNot(item(id: 'x').identityKey));
    });

    test('no id and no url means no identity, never collapsed', () {
      final a = item(id: '', url: '', sourceId: '');
      final b = item(id: '', url: '', sourceId: '', title: 'Other');
      expect(a.identityKey, isNull);
      expect(b.identityKey, isNull);
      expect(dedupeBy([a, b], (m) => m.identityKey).length, 2);
    });

    test('equal keys hash equal and collapse in a Set', () {
      final keys = {item().identityKey, item(title: 'Other').identityKey};
      expect(keys.length, 1);
    });
  });

  group('releaseYear (Koleksi Cerdas v2)', () {
    MediaItem row(Map<String, dynamic> extra) => MediaItem.fromJson({
      'id': 'x',
      'title': 'X',
      'url': 'https://x.test',
      'type': 'anime',
      'sourceId': 'example',
      ...extra,
    });

    test('valid integral and string years persist and round-trip', () {
      expect(row({'releaseYear': 2020}).releaseYear, 2020);
      expect(row({'releaseYear': 2020.0}).releaseYear, 2020);
      expect(row({'releaseYear': '2020'}).releaseYear, 2020);
      expect(row({'releaseYear': ' 1999 '}).releaseYear, 1999);
      expect(row({'releaseYear': 1900}).releaseYear, 1900);
      expect(row({'releaseYear': 2100}).releaseYear, 2100);
      final saved = row({'releaseYear': 2020});
      expect(saved.toJson()['releaseYear'], 2020);
      expect(MediaItem.fromJson(saved.toJson()).releaseYear, 2020);
    });

    test('old rows without the key read as unknown year', () {
      expect(row({}).releaseYear, isNull);
      expect(row({'releaseYear': null}).releaseYear, isNull);
    });

    test('corrupt years read as null, never crash the row', () {
      for (final bad in [
        true,
        [2020],
        {'year': 2020},
        2020.5,
        double.nan,
        double.infinity,
        '20x0',
        '2020-01-01', // a date string is not a persisted year
        'Title (2020)',
        1899,
        2101,
        0,
        -2020,
      ]) {
        final item = row({'releaseYear': bad});
        expect(item.releaseYear, isNull, reason: '$bad');
        expect(item.title, 'X', reason: '$bad');
      }
    });

    test('copyWith sets and preserves the year; props see it', () {
      final bare = row({});
      final dated = bare.copyWith(releaseYear: 2015);
      expect(dated.releaseYear, 2015);
      expect(dated.copyWith(title: 'Y').releaseYear, 2015);
      expect(dated, isNot(bare));
      expect(row({'releaseYear': 2015}), dated);
    });

    test('parseReleaseYear reads explicit metadata only', () {
      expect(parseReleaseYear(year: 2020), 2020);
      expect(parseReleaseYear(year: '2020'), 2020);
      expect(parseReleaseYear(date: '2021-10-22'), 2021);
      expect(parseReleaseYear(date: '2011-04'), 2011);
      expect(parseReleaseYear(startDate: {'year': 1998}), 1998);
      expect(parseReleaseYear(startDate: {'year': '1998'}), 1998);
      expect(parseReleaseYear(startDate: DateTime(2009, 4, 5)), 2009);
      expect(parseReleaseYear(startDate: '2009-04-05T00:00:00Z'), 2009);
      // Precedence, and an invalid earlier value does not block a
      // valid later one.
      expect(parseReleaseYear(year: 2020, date: '2021-01-01'), 2020);
      expect(parseReleaseYear(year: 'nope', date: '2021-01-01'), 2021);
      expect(parseReleaseYear(year: 1800, startDate: {'year': 1998}), 1998);
      // Never inferred from a title-shaped string or a bad date.
      expect(parseReleaseYear(year: 'Show (2020)'), isNull);
      expect(parseReleaseYear(date: '2020-13-01'), isNull);
      expect(parseReleaseYear(date: '2020-02-40'), isNull);
      expect(parseReleaseYear(), isNull);
      // Real calendar only, strict shape only.
      expect(parseReleaseYear(date: '2020-02-29'), 2020); // leap
      expect(parseReleaseYear(date: '2021-02-29'), isNull);
      expect(parseReleaseYear(date: '2021-04-31'), isNull);
      expect(parseReleaseYear(date: '2021-02-31'), isNull);
      expect(parseReleaseYear(date: '2021-1-01'), isNull);
      expect(parseReleaseYear(date: '2021-01-1'), isNull);
      expect(parseReleaseYear(date: '2021-01-01junk'), isNull);
      expect(parseReleaseYear(date: '2021-01-01T25:00:00'), isNull);
      expect(parseReleaseYear(date: '2021-01-01 10:30:00'), 2021);
      // Valid offsets/seconds state a year; impossible ones do not.
      expect(parseReleaseYear(date: '2021-01-01T10:30:59+09:00'), 2021);
      expect(parseReleaseYear(date: '2021-01-01T10:30:59.5-0530'), 2021);
      expect(parseReleaseYear(date: '2021-01-01T10:30+14:00'), 2021);
      expect(parseReleaseYear(date: '2021-01-01T10:30:60Z'), isNull);
      expect(parseReleaseYear(date: '2021-01-01T10:30:99Z'), isNull);
      expect(parseReleaseYear(date: '2021-01-01T10:30+24:00'), isNull);
      expect(parseReleaseYear(date: '2021-01-01T10:30+09:60'), isNull);
      expect(parseReleaseYear(date: '2021-01-01T10:30+14:30'), isNull);
      expect(parseReleaseYear(date: '2021-01T10:30:00Z'), isNull);
      expect(
        parseReleaseYear(startDate: {'year': 2021, 'month': 2, 'day': 29}),
        isNull,
      );
      expect(
        parseReleaseYear(startDate: {'year': 2020, 'month': 2, 'day': 29}),
        2020,
      );
    });

    test('withDetailReleaseYear enriches only a year-less row', () {
      MediaDetail detail({String? year, DateTime? startDate}) => MediaDetail(
        id: EntityId('x'),
        title: 'X',
        url: WebUrl('https://x.test'),
        type: ProviderType.anime,
        sourceId: SourceId('example'),
        year: year,
        startDate: startDate,
      );
      final bare = row({});
      expect(bare.withDetailReleaseYear(detail(year: '2018')).releaseYear,
          2018);
      expect(
        bare
            .withDetailReleaseYear(detail(startDate: DateTime(2017, 1, 1)))
            .releaseYear,
        2017,
      );
      // Year string wins over start date; neither states one: unchanged.
      expect(
        bare
            .withDetailReleaseYear(
              detail(year: '2018', startDate: DateTime(2017)),
            )
            .releaseYear,
        2018,
      );
      expect(bare.withDetailReleaseYear(detail()), same(bare));
      expect(
        bare.withDetailReleaseYear(detail(year: 'unknown')),
        same(bare),
      );
      // A row that already states its year keeps it.
      final dated = row({'releaseYear': 2015});
      expect(
        dated.withDetailReleaseYear(detail(year: '2018')),
        same(dated),
      );
    });

    test('copyWith isAdult; detail adult ORs, never lowers', () {
      MediaDetail detail({String? year, bool isAdult = false}) => MediaDetail(
        id: EntityId('x'),
        title: 'X',
        url: WebUrl('https://x.test'),
        type: ProviderType.anime,
        sourceId: SourceId('example'),
        year: year,
        isAdult: isAdult,
      );
      final bare = row({});
      expect(bare.copyWith(isAdult: true).isAdult, isTrue);
      expect(bare.copyWith(isAdult: true).copyWith(title: 'Y').isAdult,
          isTrue);
      // Detail adult raises a year-less row and fills the year.
      final raised = bare.withDetailReleaseYear(
        detail(year: '2019', isAdult: true),
      );
      expect(raised.isAdult, isTrue);
      expect(raised.releaseYear, 2019);
      // Detail false never lowers stored adult evidence, even
      // when it does fill the year.
      final marked = row({'isAdult': true});
      final kept = marked.withDetailReleaseYear(detail(year: '2019'));
      expect(kept.isAdult, isTrue);
      expect(kept.releaseYear, 2019);
      // Dated + marked + silent detail: unchanged instance.
      final datedMarked = row({'releaseYear': 2015, 'isAdult': true});
      expect(datedMarked.withDetailReleaseYear(detail()), same(datedMarked));
      // Dated unmarked + adult detail: adult still rises.
      final dated = row({'releaseYear': 2015});
      expect(
        dated.withDetailReleaseYear(detail(isAdult: true)).isAdult,
        isTrue,
      );
    });
  });
}
