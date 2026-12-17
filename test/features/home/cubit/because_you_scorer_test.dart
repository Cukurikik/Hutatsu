import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/features/home/cubit/because_you_scorer.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

MediaItem _item(
  String title, {
  String? id,
  String sourceId = 'zm',
  List<String> genres = const ['Action'],
  int? score,
  bool isAdult = false,
  int? malId,
  int? anilistId,
  int? tmdbId,
  bool tmdbIsTv = false,
  String? url,
}) => MediaItem(
  id: EntityId(id ?? title),
  title: title,
  url: WebUrl(url ?? 'zm://anime/${id ?? title}'),
  type: ProviderType.anime,
  sourceId: SourceId(sourceId),
  genres: genres,
  score: score,
  isAdult: isAdult,
  malId: malId == null ? null : MalId(malId),
  anilistId: anilistId == null ? null : AnilistId(anilistId),
  tmdbId: tmdbId == null ? null : TmdbId(tmdbId),
  tmdbIsTv: tmdbIsTv,
);

BecauseYouSeed _seed(
  String title, {
  List<String> genres = const ['Action'],
  bool completed = true,
  int weight = becauseYouCompletedWeight,
  bool isAdult = false,
  bool reading = false,
  Set<String> identityKeys = const {},
}) => BecauseYouSeed(
  key: 'seed:$title',
  title: title,
  genres: genres,
  completed: completed,
  weight: weight,
  isAdult: isAdult,
  reading: reading,
  identityKeys: identityKeys,
);

List<MediaItem> _candidates(int n, {List<String> genres = const ['Action']}) =>
    [for (var i = 0; i < n; i++) _item('Cand $i', genres: genres)];

void main() {
  group('cold start is honest absence', () {
    test('no seeds -> empty, never a popular fill-in', () {
      expect(
        scoreBecauseYou(
          candidates: _candidates(10),
          seeds: const [],
          exclusions: BecauseYouExclusions(),
          adultAllowed: false,
        ),
        isEmpty,
      );
    });

    test('seeds without genres -> empty', () {
      expect(
        scoreBecauseYou(
          candidates: _candidates(10),
          seeds: [_seed('Seed', genres: const [])],
          exclusions: BecauseYouExclusions(),
          adultAllowed: false,
        ),
        isEmpty,
      );
    });

    test('candidates without genres -> empty', () {
      expect(
        scoreBecauseYou(
          candidates: _candidates(10, genres: const []),
          seeds: [_seed('Seed')],
          exclusions: BecauseYouExclusions(),
          adultAllowed: false,
        ),
        isEmpty,
      );
    });

    test('below the minimum -> absent; exactly the minimum -> row', () {
      final below = scoreBecauseYou(
        candidates: _candidates(becauseYouMinCandidates - 1),
        seeds: [_seed('Seed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(below, isEmpty);
      final exact = scoreBecauseYou(
        candidates: _candidates(becauseYouMinCandidates),
        seeds: [_seed('Seed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(exact, hasLength(becauseYouMinCandidates));
      // One seed: every reason quotes that seed, singular and true.
      expect(exact.every((p) => p.reason.seedTitle == 'Seed'), isTrue);
      expect(exact.every((p) => p.reason.seedCompleted), isTrue);
    });

    test('cap applies after ranking', () {
      final picks = scoreBecauseYou(
        candidates: _candidates(becauseYouCap + 8),
        seeds: [_seed('Seed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, hasLength(becauseYouCap));
    });
  });

  group('scoring and determinism', () {
    test('completed genre beats watching-only genre', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('WatchingGenre', genres: ['Drama']),
          _item('CompletedGenre', genres: ['Action']),
          ..._candidates(4),
        ],
        seeds: [
          _seed('Done', genres: ['Action']),
          _seed(
            'Following',
            genres: ['Drama'],
            completed: false,
            weight: becauseYouWatchingWeight,
          ),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      final titles = [for (final p in picks) p.item.title];
      expect(
        titles.indexOf('CompletedGenre'),
        lessThan(titles.indexOf('WatchingGenre')),
      );
      final drama = picks.firstWhere((p) => p.item.title == 'WatchingGenre');
      expect(drama.reason.seedTitle, 'Following');
      expect(drama.reason.seedCompleted, isFalse);
    });

    test('total order: score, catalogue score null-last, title, identity', () {
      final candidates = [
        _item('Bravo', score: null),
        _item('Alpha', score: 0),
        _item('Charlie', score: 90),
        _item('Delta', score: 90),
        _item('Echo', genres: ['Action', 'Drama']),
      ];
      final seeds = [
        _seed('Seed', genres: ['Action', 'Drama']),
      ];
      List<String> run(List<MediaItem> input) => [
        for (final p in scoreBecauseYou(
          candidates: input,
          seeds: seeds,
          exclusions: BecauseYouExclusions(),
          adultAllowed: false,
        ))
          p.item.title,
      ];
      final expected = ['Echo', 'Charlie', 'Delta', 'Alpha', 'Bravo'];
      expect(run(candidates), expected);
      // Input order never decides.
      expect(run(candidates.reversed.toList()), expected);
      expect(run([...candidates.sublist(2), ...candidates.sublist(0, 2)]),
          expected);
    });

    test('genre matching folds case and trim, invents no aliases', () {
      final picks = scoreBecauseYou(
        candidates: [
          ..._candidates(4, genres: [' action ']),
          _item('Alias', genres: ['Aksi']),
          _item('Joined', genres: ['Action, Adventure']),
        ],
        seeds: [_seed('Seed', genres: ['ACTION'])],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      final titles = [for (final p in picks) p.item.title];
      expect(titles, hasLength(4));
      expect(titles, isNot(contains('Alias')));
      expect(titles, isNot(contains('Joined')));
    });

    test('same finished title from two stores counts once', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('BothGenres', genres: ['Action', 'Drama']),
          ..._candidates(4),
        ],
        seeds: [
          _seed('Seed'),
          const BecauseYouSeed(
            key: 'ledger:seed',
            title: 'Seed',
            genres: ['Action'],
            completed: true,
            weight: becauseYouLedgerWeight,
          ),
          _seed('Other', genres: ['Drama']),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      final both = picks.firstWhere((p) => p.item.title == 'BothGenres');
      // Action counted once at completed weight, not 3+2.
      expect(both.score, becauseYouCompletedWeight + becauseYouCompletedWeight);
    });
  });

  group('reasons are true per item', () {
    test('reason quotes the biggest contributor and shared genres only', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('DramaOnly', genres: ['Drama']),
          ..._candidates(4),
        ],
        seeds: [
          _seed('ActionSeed', genres: ['Action', 'Fantasy']),
          _seed('DramaSeed', genres: ['Drama']),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      final drama = picks.firstWhere((p) => p.item.title == 'DramaOnly');
      expect(drama.reason.seedTitle, 'DramaSeed');
      expect(drama.reason.genres, ['Drama']);
    });

    test('reason genres are capped and strongest first', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('Many', genres: ['A', 'B', 'C', 'D', 'E']),
          ..._candidates(4, genres: ['A']),
        ],
        seeds: [
          _seed('Seed', genres: ['A', 'B', 'C', 'D', 'E']),
          _seed('Boost', genres: ['E']),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      final many = picks.firstWhere((p) => p.item.title == 'Many');
      expect(many.reason.genres, hasLength(becauseYouReasonGenreCap));
      expect(many.reason.genres.first, 'E');
    });

    test('bidi/control characters in a seed title are stripped', () {
      final picks = scoreBecauseYou(
        candidates: _candidates(4),
        seeds: [_seed('Evil\u202etitle\u0007')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks.first.reason.seedTitle, 'Eviltitle');
    });
  });

  group('exclusions and twins', () {
    test('library/history/twin exclusions all bite; remake survives', () {
      final exclusions = BecauseYouExclusions()
        ..addItem(_item('InLibrary', malId: 10))
        ..addExact('src', 'watched-1')
        ..externalKeys.add('al:20');
      final picks = scoreBecauseYou(
        candidates: [
          _item('TwinOfLibrary', id: 'other', sourceId: 'other', malId: 10),
          _item('Watched', id: 'watched-1', sourceId: 'src'),
          _item('TwinByAnilist', id: 'x', anilistId: 20),
          _item('InLibrary', id: 'remake', malId: 99),
          ..._candidates(4),
        ],
        seeds: [_seed('Seed')],
        exclusions: exclusions,
        adultAllowed: false,
      );
      final titles = [for (final p in picks) p.item.title];
      expect(titles, isNot(contains('TwinOfLibrary')));
      expect(titles, isNot(contains('Watched')));
      expect(titles, isNot(contains('TwinByAnilist')));
      // Same title, different work: title alone never excludes.
      expect(titles, contains('InLibrary'));
    });

    test('duplicate candidates collapse to the most complete copy', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('Twin', id: 'a', genres: ['Action'], malId: 7),
          _item(
            'Twin',
            id: 'b',
            sourceId: 'other',
            genres: ['Action', 'Drama'],
            malId: 7,
          ),
          _item('Same', id: 'same'),
          _item('Same', id: 'same'),
          ..._candidates(4),
        ],
        seeds: [
          _seed('Seed', genres: ['Action', 'Drama']),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      final twins = picks.where((p) => p.item.title == 'Twin').toList();
      expect(twins, hasLength(1));
      expect(twins.single.item.id, 'b');
      expect(picks.where((p) => p.item.title == 'Same'), hasLength(1));
    });

    test('identity-less candidates are dropped, not deduped into one', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('NoId1', id: '', url: ''),
          _item('NoId2', id: '', url: ''),
          ..._candidates(4),
        ],
        seeds: [_seed('Seed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, hasLength(4));
      expect(
        picks.any((p) => p.item.title.startsWith('NoId')),
        isFalse,
      );
    });

    test('tmdb movie and tv twins are different namespaces', () {
      final exclusions = BecauseYouExclusions()
        ..addItem(_item('Movie', tmdbId: 5));
      final picks = scoreBecauseYou(
        candidates: [
          _item('MovieTwin', id: 'm2', tmdbId: 5),
          _item('TvSameNumber', id: 't5', tmdbId: 5, tmdbIsTv: true),
          ..._candidates(4),
        ],
        seeds: [_seed('Seed')],
        exclusions: exclusions,
        adultAllowed: false,
      );
      final titles = [for (final p in picks) p.item.title];
      expect(titles, isNot(contains('MovieTwin')));
      expect(titles, contains('TvSameNumber'));
    });
  });

  group('kids / adult gate', () {
    test('adult candidate and adult seed both dropped when not allowed', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('AdultPick', genres: ['Action'], isAdult: true, score: 100),
          ..._candidates(4),
        ],
        seeds: [
          _seed('CleanSeed'),
          _seed('AdultSeed', genres: ['Action'], isAdult: true),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks.any((p) => p.item.title == 'AdultPick'), isFalse);
      expect(
        picks.any((p) => p.reason.seedTitle == 'AdultSeed'),
        isFalse,
      );
    });

    test('adult allowed admits both', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('AdultPick', isAdult: true),
          ..._candidates(4),
        ],
        seeds: [_seed('AdultSeed', isAdult: true)],
        exclusions: BecauseYouExclusions(),
        adultAllowed: true,
      );
      expect(picks.any((p) => p.item.title == 'AdultPick'), isTrue);
    });

    test('hentai genre follows the same gate', () {
      final blocked = scoreBecauseYou(
        candidates: _candidates(6, genres: ['Hentai']),
        seeds: [_seed('Seed', genres: ['Hentai'])],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(blocked, isEmpty);
      final allowed = scoreBecauseYou(
        candidates: _candidates(6, genres: ['Hentai']),
        seeds: [_seed('Seed', genres: ['Hentai'])],
        exclusions: BecauseYouExclusions(),
        adultAllowed: true,
      );
      expect(allowed, hasLength(6));
    });
  });

  test('result is unmodifiable and inputs are not mutated', () {
    final candidates = _candidates(6);
    final picks = scoreBecauseYou(
      candidates: candidates,
      seeds: [_seed('Seed')],
      exclusions: BecauseYouExclusions(),
      adultAllowed: false,
    );
    expect(() => picks.add(picks.first), throwsUnsupportedError);
    expect(candidates, hasLength(6));
  });

  group('tied-seed determinism and canonical external keys', () {
    test('same key/title/weight seed: genre winner ignores input order', () {
      BecauseYouSeed tied(List<String> genres) => BecauseYouSeed(
        key: 'seed:Same',
        title: 'Same',
        genres: genres,
        completed: true,
        weight: becauseYouCompletedWeight,
      );
      final candidates = [
        ..._candidates(6),
        for (var i = 0; i < 6; i++) _item('Dra $i', genres: const ['Drama']),
      ];
      List<String> run(List<BecauseYouSeed> seeds) => [
        for (final p in scoreBecauseYou(
          candidates: candidates,
          seeds: seeds,
          exclusions: BecauseYouExclusions(),
          adultAllowed: false,
        ))
          '${p.item.title}|${p.reason.genres.join(',')}',
      ];
      final forward = run([tied(const ['Action']), tied(const ['Drama'])]);
      final reversed = run([tied(const ['Drama']), tied(const ['Action'])]);
      expect(reversed, forward);
      expect(forward, hasLength(6));
    });

    test('canonical catalogue id spells its external key', () {
      expect(
        becauseYouExternalKeys(_item('X', id: 'mal:777')),
        contains('mal:777'),
      );
      expect(
        becauseYouExternalKeys(_item('Y', id: 'al:888')),
        contains('al:888'),
      );
    });
  });

  group('adult veto and TMDB link namespace (R71 review final)', () {
    test('MEDIUM-A an adult seed vetoes its clean copy when not allowed',
        () {
      final byTitle = scoreBecauseYou(
        candidates: _candidates(6),
        seeds: [
          _seed('VetoTitle'),
          _seed('VetoTitle', isAdult: true),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(byTitle, isEmpty);
      // Same work under different spellings, shared external identity.
      final byIdentity = scoreBecauseYou(
        candidates: _candidates(6),
        seeds: [
          _seed('CleanSpelling', identityKeys: const {'mal:9'}),
          _seed('AdultSpelling',
              isAdult: true, identityKeys: const {'mal:9'}),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(byIdentity, isEmpty);
      // Adult allowed: no veto, the seed may form the row.
      final allowed = scoreBecauseYou(
        candidates: _candidates(6),
        seeds: [
          _seed('VetoTitle'),
          _seed('VetoTitle', isAdult: true),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: true,
      );
      expect(allowed, hasLength(6));
    });

    test('MEDIUM-B zm link kind wins over a lost or wrong tmdbIsTv flag',
        () {
      final series = _item(
        'Series55',
        id: 'tmdb:55',
        url: 'zm://tv/tmdb:55',
        tmdbId: 55,
      );
      expect(becauseYouExternalKeys(series), contains('tmdb:tv:55'));
      expect(
        becauseYouExternalKeys(series),
        isNot(contains('tmdb:movie:55')),
      );
      final film = _item(
        'Film56',
        id: 'tmdb:56',
        url: 'zm://movie/tmdb:56',
        tmdbId: 56,
        tmdbIsTv: true,
      );
      expect(becauseYouExternalKeys(film), contains('tmdb:movie:56'));
      expect(becauseYouExternalKeys(film), isNot(contains('tmdb:tv:56')));
      expect(
        becauseYouCanonicalExternalKeys('zm://tv/tmdb:57', tmdbIsTv: false),
        {'tmdb:tv:57'},
      );
      expect(
        becauseYouCanonicalExternalKeys('zm://movie/tmdb:58',
            tmdbIsTv: true),
        {'tmdb:movie:58'},
      );
    });

    test('MEDIUM-B tv exclusion drops the flag-lost twin, film survives',
        () {
      final exclusions = BecauseYouExclusions()
        ..addExternalKeys(const ['tmdb:tv:55']);
      final picks = scoreBecauseYou(
        candidates: [
          _item(
            'TwinTv55',
            id: 'tmdb:55',
            url: 'zm://tv/tmdb:55',
            tmdbId: 55,
            sourceId: 'other',
          ),
          _item(
            'Film55',
            id: 'tmdb:55',
            url: 'zm://movie/tmdb:55',
            tmdbId: 55,
            sourceId: 'other2',
          ),
          ..._candidates(4),
        ],
        seeds: [_seed('Seed')],
        exclusions: exclusions,
        adultAllowed: false,
      );
      final titles = [for (final p in picks) p.item.title];
      expect(titles, isNot(contains('TwinTv55')));
      expect(titles, contains('Film55'));
    });
  });

  group('candidate adult veto (R71 review2 HIGH-1)', () {
    test('HIGH-1 C1 adult candidate vetoes its clean candidate copy', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('AdultTwinTitle', malId: 777, isAdult: true),
          _item('AdultTwinTitle',
              id: 'clean-twin', sourceId: 'other', malId: 777),
          ..._candidates(6),
        ],
        seeds: [_seed('KidsSeed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, hasLength(6));
      expect(picks.any((p) => p.item.title == 'AdultTwinTitle'), isFalse);
      // Title-only twin (no shared external key) and a genre-less
      // adult copy are the same class of evidence.
      final byTitle = scoreBecauseYou(
        candidates: [
          _item('TitleTwin',
              id: 'a1', sourceId: 'src-a', genres: const [], isAdult: true),
          _item(' titletwin ', id: 'b1', sourceId: 'src-b'),
          ..._candidates(6),
        ],
        seeds: [_seed('KidsSeed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(byTitle, hasLength(6));
      expect(
        byTitle.any((p) => p.item.title.trim().toLowerCase() == 'titletwin'),
        isFalse,
      );
      // External-key twin under a different title spelling.
      final byKey = scoreBecauseYou(
        candidates: [
          _item('AdultSpelling', malId: 778, isAdult: true),
          _item('CleanSpelling', id: 'c1', sourceId: 'other', malId: 778),
          ..._candidates(6),
        ],
        seeds: [_seed('KidsSeed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(byKey, hasLength(6));
      expect(byKey.any((p) => p.item.title == 'CleanSpelling'), isFalse);
    });

    test('HIGH-1 C2 adult candidate vetoes the clean seed it would quote',
        () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('SeedAdultCand', genres: const ['Drama'], isAdult: true),
          ..._candidates(6),
        ],
        seeds: [_seed('SeedAdultCand')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, isEmpty);
      // Adult allowed: no over-veto, the seed may form the row.
      final allowed = scoreBecauseYou(
        candidates: [
          _item('SeedAdultCand', genres: const ['Drama'], isAdult: true),
          ..._candidates(6),
        ],
        seeds: [_seed('SeedAdultCand')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: true,
      );
      expect(allowed, hasLength(6));
      expect(
        allowed.every((p) => p.reason.seedTitle == 'SeedAdultCand'),
        isTrue,
      );
    });

    test('HIGH-1 adult seed vetoes its clean candidate copy too', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('AdultSeedTwin', malId: 779),
          ..._candidates(6),
        ],
        seeds: [
          _seed('CleanSeed'),
          _seed('AdultSeedTwin',
              genres: const ['Drama'],
              isAdult: true,
              identityKeys: const {'mal:779'}),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, hasLength(6));
      expect(picks.any((p) => p.item.title == 'AdultSeedTwin'), isFalse);
      expect(picks.every((p) => p.reason.seedTitle == 'CleanSeed'), isTrue);
    });
  });
}
