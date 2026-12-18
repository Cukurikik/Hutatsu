import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/zmode/anilist_catalogue.dart';
import 'package:hutatsu/core/zmode/zmode_ids.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

Map<String, dynamic> _media({
  EntityNumericId id = const EntityNumericId(1),
  MalId? idMal = const MalId(100),
  String romaji = 'Fullmetal Alchemist',
  String? english = 'FMA',
  int? episodes = 64,
  int? chapters,
  String status = 'FINISHED',
  int? nextEp,
  ImageUrl? banner = const ImageUrl('https://img/banner.jpg'),
  int? seasonYear = 2009,
  bool isAdult = false,
  Map<String, dynamic>? startDate,
}) => {
  'id': id,
  'idMal': idMal,
  'title': {'romaji': romaji, 'english': english},
  'coverImage': {'large': 'https://img/$id.jpg', 'extraLarge': null},
  'bannerImage': banner,
  'episodes': episodes,
  'chapters': chapters,
  'status': status,
  'genres': ['Action'],
  'description': 'desc',
  'seasonYear': seasonYear,
  'isAdult': isAdult,
  'startDate': startDate,
  'studios': {'nodes': [{'name': 'Bones'}]},
  'nextAiringEpisode': nextEp == null ? null : {'episode': nextEp},
};

/// Answers a home() aliased request: `r0: Page(...){ media{...} }` etc — pull
/// out however many `rN:` aliases the query actually asked for and answer
/// each with the same page of [media], mirroring what AniList's real
/// response shape looks like for an aliased multi-query.
Map<String, dynamic> _aliasedResponse(String query, {List<dynamic>? media}) {
  final aliases = RegExp(r'(r\d+):').allMatches(query).map((m) => m.group(1)!);
  return {for (final a in aliases) a: {'media': media ?? [_media()]}};
}

void main() {
  test('home issues exactly one request for every row and maps items', () async {
    var calls = 0;
    final cat = AniListCatalogue((q, v) async {
      calls++;
      return _aliasedResponse(q);
    });
    final rows = await cat.home(ZKind.anime);
    expect(calls, 1); // one round-trip for the whole page, not one per row
    expect(rows.length, 8); // Recently released, Trending, this season, next
                             // season, all-time popular, top rated, Action,
                             // Romance
    expect(rows.first.title, 'Recently released');
    final item = rows.first.items.single;
    expect(item.url, 'zm://anime/mal:100');
    expect(item.sourceId, ZmodeIds.sourceId);
    expect(item.type, ProviderType.anime);
    expect(item.malId, 100);
    // AniList's own id rides along even with a MAL id present.
    expect(item.anilistId, 1);
    expect(item.title, 'Fullmetal Alchemist');
    expect(item.englishTitle, 'FMA');
    expect(item.banner, 'https://img/banner.jpg');
  });

  test('home for manga/novel also issues one request and maps items', () async {
    var calls = 0;
    final cat = AniListCatalogue((q, v) async {
      calls++;
      return _aliasedResponse(q);
    });
    final rows = await cat.home(ZKind.manga);
    expect(calls, 1);
    expect(rows.length, 6); // Recently released, Trending, Popular,
                            // Top rated, Action, Romance
  });

  // START_DATE_DESC on its own sorts NOT_YET_RELEASED titles to the top —
  // announced entries have a null start date, so the row filled with
  // "(Provisional Title)" placeholders instead of anything released. The
  // status filter and the date bound are what make it a RECENT row, so both
  // are pinned rather than left to whoever edits the row list next.
  test('the recently-released row excludes anything not out yet', () async {
    for (final kind in ZKind.values) {
      late String query;
      final cat = AniListCatalogue((q, v) async {
        query = q;
        return _aliasedResponse(q);
      });
      final rows = await cat.home(kind);
      final i = rows.indexWhere((r) => r.title == 'Recently released');
      expect(i, isNot(-1), reason: '$kind has no recently-released row');

      final args = rows[i].more!.categoryId!;
      expect(args, contains('sort:START_DATE_DESC'));
      expect(args, contains('status_in:[RELEASING,FINISHED]'));
      final now = DateTime.now();
      final today = now.year * 10000 + now.month * 100 + now.day;
      expect(args, contains('startDate_lesser:$today'));
      // and it really is the args the request went out with
      expect(query, contains(args));
    }
  });

  // AniList's light-novel entries carry far smaller popularity numbers than
  // manga, so sharing manga's floor pushed the novel row back to titles years
  // old — verified against the live API. Novels need a lower bar to show the
  // current month.
  test('novels use a lower popularity floor than manga', () async {
    int floorFor(List<dynamic> rows) {
      final args = rows
          .firstWhere((r) => r.title == 'Recently released')
          .more!
          .categoryId! as String;
      return int.parse(
        RegExp(r'popularity_greater:(\d+)').firstMatch(args)!.group(1)!,
      );
    }

    final cat = AniListCatalogue((q, v) async => _aliasedResponse(q));
    expect(
      floorFor(await cat.home(ZKind.novel)),
      lessThan(floorFor(await cat.home(ZKind.manga))),
    );
  });

  test('a malformed/partial multi-row response still yields the rows it can',
      () async {
    final cat = AniListCatalogue((q, v) async {
      // r0 is fine, r1 is the wrong shape, r2 is simply missing — the rest
      // (if any) never get a key either, which is the "missing" case too.
      return {
        'r0': {'media': [_media()]},
        'r1': {'media': 'not-a-list'},
      };
    });
    final rows = await cat.home(ZKind.anime);
    expect(rows.length, 1);
    // r0 is the opening row — the recently-released one.
    expect(rows.single.title, 'Recently released');
  });

  test('a null response yields an empty home, not a throw', () async {
    final cat = AniListCatalogue((q, v) async => null);
    expect(await cat.home(ZKind.anime), isEmpty);
  });

  test('list rows carry release year and adult mark, and ask for them',
      () async {
    late String query;
    final cat = AniListCatalogue((q, v) async {
      query = q;
      return {
        'Page': {
          'media': [_media(isAdult: true)],
        },
      };
    });
    final item = (await cat.search('x', ZKind.anime)).single;
    expect(item.releaseYear, 2009);
    expect(item.isAdult, isTrue);
    // The list query must actually request what _item reads.
    expect(query, contains('seasonYear startDate{year} isAdult'));
  });

  test('startDate year fills in when seasonYear is null', () async {
    final cat = AniListCatalogue((q, v) async => {
          'Page': {
            'media': [
              _media(seasonYear: null, startDate: {'year': 1998}),
            ],
          },
        });
    final item = (await cat.search('x', ZKind.manga)).single;
    expect(item.releaseYear, 1998);
    expect(item.isAdult, isFalse);
  });

  test('falls back to the AniList id when there is no MAL id', () async {
    final cat = AniListCatalogue((q, v) async =>
        {'Page': {'media': [_media(idMal: null, id: EntityNumericId(77))]}});
    final rows = await cat.search('x', ZKind.anime);
    expect(rows.single.url, 'zm://anime/al:77');
    expect(rows.single.malId, isNull);
    expect(rows.single.anilistId, 77);
  });

  test('string ids parse strictly, fractional ids state no identity',
      () async {
    Future<dynamic> row(Map<String, dynamic> media) async {
      final cat = AniListCatalogue((q, v) async => {
            'Page': {
              'media': [media],
            },
          });
      return (await cat.search('x', ZKind.anime)).single;
    }

    // Digit-string id/idMal are the same identity, spelled by a
    // JS-shaped payload.
    final stringIds = await row({..._media(), 'id': '77', 'idMal': '100'});
    expect(stringIds.anilistId, 77);
    expect(stringIds.malId, 100);
    expect(stringIds.url, 'zm://anime/mal:100');
    // Integral double is exact; fractional must not truncate
    // into another title's id.
    final integral = await row({..._media(), 'id': 77.0, 'idMal': null});
    expect(integral.anilistId, 77);
    expect(integral.url, 'zm://anime/al:77');
    final fractional = await row({..._media(), 'id': 77.5});
    expect(fractional.anilistId, isNull);
    expect(fractional.malId, 100);
    final fractionalMal = await row({..._media(), 'idMal': 100.5});
    expect(fractionalMal.malId, isNull);
    expect(fractionalMal.anilistId, 1);
    // Signed/padded/decimal spellings are corrupt, not ids.
    for (final bad in [' 77', '+77', '77.0', '-77', '0']) {
      final r = await row({..._media(), 'id': bad});
      expect(r.anilistId, isNull, reason: 'id=$bad');
    }
  });

  test('manga and novel carry their own kind and type', () async {
    final cat = AniListCatalogue((q, v) async =>
        {'Page': {'media': [_media(chapters: 10, episodes: null)]}});
    expect((await cat.search('x', ZKind.manga)).single.type, ProviderType.manga);
    expect((await cat.search('x', ZKind.novel)).single.url,
        'zm://novel/mal:100');
  });

  test('novel search asks AniList for the NOVEL format', () async {
    String? query;
    final cat = AniListCatalogue((q, v) async {
      query = q;
      return {'Page': {'media': []}};
    });
    await cat.search('x', ZKind.novel);
    expect(query, contains('format_in:[NOVEL]'));
  });

  test('detail lists episodes 1..n with zm urls', () async {
    final cat = AniListCatalogue((q, v) async => {'Media': _media()});
    final d = await cat.detail(const ZCanonical(ZKind.anime, EntityId('mal:100')));
    expect(d.title, 'Fullmetal Alchemist');
    expect(d.studios, ['Bones']);
    expect(d.year, '2009');
    expect(d.episodes.length, 64);
    expect(d.episodes.first.number, 1);
    expect(d.episodes.first.url, 'zm://anime/mal:100/ep/1');
    expect(d.episodes.last.url, 'zm://anime/mal:100/ep/64');
  });

  test('an airing show lists only the episodes that are out', () async {
    final cat = AniListCatalogue((q, v) async =>
        {'Media': _media(episodes: null, status: 'RELEASING', nextEp: 8)});
    final d = await cat.detail(const ZCanonical(ZKind.anime, EntityId('mal:100')));
    expect(d.episodes.length, 7);
  });

  test('manga with no chapter count has no chapter list', () async {
    final cat = AniListCatalogue((q, v) async =>
        {'Media': _media(episodes: null, chapters: null)});
    final d = await cat.detail(const ZCanonical(ZKind.manga, EntityId('mal:100')));
    expect(d.episodes, isEmpty);
  });

  test('detail queries by idMal for mal ids and by id for al ids', () async {
    final vars = <Map<String, dynamic>>[];
    final cat = AniListCatalogue((q, v) async {
      vars.add(v);
      return {'Media': _media()};
    });
    await cat.detail(const ZCanonical(ZKind.anime, EntityId('mal:100')));
    await cat.detail(const ZCanonical(ZKind.anime, EntityId('al:77')));
    expect(vars[0], {'idMal': 100});
    expect(vars[1], {'id': 77});
  });

  test('detail carries the banner image through', () async {
    final cat = AniListCatalogue((q, v) async => {'Media': _media()});
    final d = await cat.detail(const ZCanonical(ZKind.anime, EntityId('mal:100')));
    expect(d.banner, 'https://img/banner.jpg');
  });

  test('detail adult flag is evidence only when AniList reports it',
      () async {
    const show = ZCanonical(ZKind.anime, EntityId('mal:100'));
    // No `isAdult` in the payload: unknown, not proven safe.
    final unreported = await AniListCatalogue(
      (q, v) async => {
        'Media': {..._media()}..remove('isAdult'),
      },
    ).detail(show);
    expect(unreported.isAdult, isFalse);
    expect(unreported.adultFlagReported, isFalse);

    final safe = await AniListCatalogue(
      (q, v) async => {'Media': {..._media(), 'isAdult': false}},
    ).detail(show);
    expect(safe.isAdult, isFalse);
    expect(safe.adultFlagReported, isTrue);

    final adult = await AniListCatalogue(
      (q, v) async => {'Media': {..._media(), 'isAdult': true}},
    ).detail(show);
    expect(adult.isAdult, isTrue);
    expect(adult.adultFlagReported, isTrue);
  });

  test('list items carry the release year; manga falls back to startDate',
      () async {
    String? query;
    final cat = AniListCatalogue((q, v) async {
      query = q;
      return {
        'Page': {
          'media': [
            _media(),
            {..._media(id: EntityNumericId(2)), 'seasonYear': null,
             'startDate': {'year': 1998}},
            {..._media(id: EntityNumericId(3)), 'seasonYear': null},
          ],
        },
      };
    });
    final items = await cat.search('x', ZKind.anime);
    expect(query, contains('seasonYear'));
    expect(items[0].releaseYear, 2009);
    expect(items[1].releaseYear, 1998);
    expect(items[2].releaseYear, isNull);
  });

}
