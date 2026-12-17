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
  String? englishTitle,
}) => MediaItem(
  id: EntityId(id ?? title),
  title: title,
  englishTitle: englishTitle,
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
  String? englishTitle,
}) => BecauseYouSeed(
  key: 'seed:$title',
  title: title,
  englishTitle: englishTitle,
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

  group('englishTitle veto, adult genres, folded identities (R71 fix4)', () {
    test('HIGH-1 Q03 adult englishTitle vetoes clean candidate title', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('RomajiAdultQ', id: 'a1', sourceId: 'src-a',
              englishTitle: 'CleanTwinQ', isAdult: true),
          _item('CleanTwinQ', id: 'b1', sourceId: 'src-b'),
          ..._candidates(6),
        ],
        seeds: [_seed('KidsSeed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, hasLength(6));
      expect(picks.any((p) => p.item.title == 'CleanTwinQ'), isFalse);
    });

    test('HIGH-1 Q02 clean englishTitle matching adult title is vetoed', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('AdultTitleQ', id: 'a1', sourceId: 'src-a', isAdult: true),
          _item('RomajiClean', id: 'b1', sourceId: 'src-b',
              englishTitle: 'AdultTitleQ'),
          ..._candidates(6),
        ],
        seeds: [_seed('KidsSeed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, hasLength(6));
      expect(picks.any((p) => p.item.title == 'RomajiClean'), isFalse);
    });

    test('HIGH-1 englishTitle vetoes seed and clean copy in every '
        'direction', () {
      // Adult candidate englishTitle == clean seed title: seed not quoted.
      expect(
        scoreBecauseYou(
          candidates: [
            _item('RomajiX', englishTitle: 'KidsSeed', isAdult: true),
            ..._candidates(6),
          ],
          seeds: [_seed('KidsSeed')],
          exclusions: BecauseYouExclusions(),
          adultAllowed: false,
        ),
        isEmpty,
      );
      // Adult seed englishTitle == clean candidate title.
      final byAdultSeedEnglish = scoreBecauseYou(
        candidates: [_item('CleanTwinQ'), ..._candidates(6)],
        seeds: [
          _seed('KidsSeed'),
          _seed('RomajiAdult', genres: const ['Drama'], isAdult: true,
              englishTitle: 'CleanTwinQ'),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(byAdultSeedEnglish, hasLength(6));
      expect(
          byAdultSeedEnglish.any((p) => p.item.title == 'CleanTwinQ'),
          isFalse);
      // Clean seed englishTitle == adult candidate title: seed not quoted.
      expect(
        scoreBecauseYou(
          candidates: [
            _item('AdultTitleQ', isAdult: true),
            ..._candidates(6),
          ],
          seeds: [_seed('RomajiSeed', englishTitle: 'AdultTitleQ')],
          exclusions: BecauseYouExclusions(),
          adultAllowed: false,
        ),
        isEmpty,
      );
      // English-to-english, punctuation/case folded.
      final englishToEnglish = scoreBecauseYou(
        candidates: [
          _item('RomajiA', id: 'a1', sourceId: 'src-a', isAdult: true,
              englishTitle: 'Twin: Title!'),
          _item('RomajiB', id: 'b1', sourceId: 'src-b',
              englishTitle: 'twin title'),
          ..._candidates(6),
        ],
        seeds: [_seed('KidsSeed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(englishToEnglish.any((p) => p.item.title == 'RomajiB'),
          isFalse);
      // Adult allowed: no over-veto through englishTitle.
      final allowed = scoreBecauseYou(
        candidates: [
          _item('RomajiAdultQ', id: 'a1', sourceId: 'src-a',
              englishTitle: 'CleanTwinQ', isAdult: true),
          _item('CleanTwinQ', id: 'b1', sourceId: 'src-b'),
          ..._candidates(6),
        ],
        seeds: [_seed('KidsSeed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: true,
      );
      expect(allowed.any((p) => p.item.title == 'CleanTwinQ'), isTrue);
      // Empty englishTitle contributes no identity (no empty over-veto).
      final emptyEnglish = scoreBecauseYou(
        candidates: [
          _item('AdultEmpty', id: 'a1', sourceId: 'src-a', isAdult: true,
              englishTitle: '  '),
          _item('CleanEmpty', id: 'b1', sourceId: 'src-b',
              englishTitle: ''),
          ..._candidates(6),
        ],
        seeds: [_seed('KidsSeed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(emptyEnglish.any((p) => p.item.title == 'CleanEmpty'), isTrue);
    });

    test('MEDIUM-1 explicit adult genres form no Kids/adult-off row and '
        'are never named in a reason', () {
      for (final genre in [
        'Erotica', 'Adult', 'Hentai', 'Explicit', 'NSFW', '18+',
        ' erotica ', 'ADULT', 'Adult Only', '18 +', 'R-18', 'Erotic',
        'Dewasa', 'Adult Animation', 'Erotica, Romance', 'Hentai Anime',
      ]) {
        final picks = scoreBecauseYou(
          candidates: _candidates(6, genres: [genre]),
          seeds: [_seed('Seed', genres: [genre])],
          exclusions: BecauseYouExclusions(),
          adultAllowed: false,
        );
        expect(picks, isEmpty, reason: genre);
        // Seed-only and candidate-only spellings are gated too.
        expect(
          scoreBecauseYou(
            candidates: _candidates(6, genres: const ['Action', 'Drama']),
            seeds: [_seed('Seed', genres: [genre])],
            exclusions: BecauseYouExclusions(),
            adultAllowed: false,
          ),
          isEmpty,
          reason: 'seed $genre',
        );
      }
      // Mixed with a clean genre: pick may survive on the clean genre,
      // but the adult genre is never the reason quoted to Kids.
      final mixed = scoreBecauseYou(
        candidates: _candidates(6, genres: const ['Erotica', 'Action']),
        seeds: [_seed('Seed', genres: const ['Adult', 'Action'])],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(mixed, hasLength(6));
      expect(
        mixed.every((p) => p.reason.genres.join() == 'Action'),
        isTrue,
      );
      // Adult allowed: the same explicit genre may form the row.
      final allowed = scoreBecauseYou(
        candidates: _candidates(6, genres: const ['Erotica']),
        seeds: [_seed('Seed', genres: const ['Erotica'])],
        exclusions: BecauseYouExclusions(),
        adultAllowed: true,
      );
      expect(allowed, hasLength(6));
      expect(allowed.first.reason.genres, ['Erotica']);
      // Young Adult is a reading-age genre, not an explicit one.
      final youngAdult = scoreBecauseYou(
        candidates: _candidates(6, genres: const ['Young Adult']),
        seeds: [_seed('Seed', genres: const ['Young Adult'])],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(youngAdult, hasLength(6));
      // Ecchi stays a non-adult genre (offered in the non-adult list).
      final ecchi = scoreBecauseYou(
        candidates: _candidates(6, genres: const ['Ecchi']),
        seeds: [_seed('Seed', genres: const ['Ecchi'])],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(ecchi, hasLength(6));
    });

    test('LOW title veto folds punctuation, spacing and accents', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('Veto: Title!', id: 'a1', sourceId: 'src-a', isAdult: true),
          _item('veto title', id: 'b1', sourceId: 'src-b'),
          _item('Pokémon Tale', id: 'a2', sourceId: 'src-a', isAdult: true),
          _item('Pokemon Tale', id: 'b2', sourceId: 'src-b'),
          ..._candidates(6),
        ],
        seeds: [_seed('KidsSeed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, hasLength(6));
      expect(picks.any((p) => p.item.title == 'veto title'), isFalse);
      expect(picks.any((p) => p.item.title == 'Pokemon Tale'), isFalse);
      // And against the quoted seed.
      expect(
        scoreBecauseYou(
          candidates: [
            _item('Seed: Title!', isAdult: true),
            ..._candidates(6),
          ],
          seeds: [_seed('Seed Title')],
          exclusions: BecauseYouExclusions(),
          adultAllowed: false,
        ),
        isEmpty,
      );
    });

    test('LOW external key spellings normalize case, zeros and trim', () {
      expect(becauseYouCanonicalExternalKeys('MAL:777'), {'mal:777'});
      expect(becauseYouCanonicalExternalKeys('mal : 00777'), {'mal:777'});
      expect(becauseYouCanonicalExternalKeys('zm://TV//tmdb:55'),
          {'tmdb:tv:55'});
      expect(becauseYouCanonicalExternalKeys(' mal:00777 '), {'mal:777'});
      expect(becauseYouCanonicalExternalKeys('AL:00888'), {'al:888'});
      expect(
        becauseYouCanonicalExternalKeys('TMDB:0055', tmdbIsTv: true),
        {'tmdb:tv:55'},
      );
      expect(becauseYouCanonicalExternalKeys('IMDB:TT000123'),
          {'imdb:tt123'});
      expect(becauseYouCanonicalExternalKeys('zm://TV/tmdb:55'),
          {'tmdb:tv:55'});
      expect(becauseYouCanonicalExternalKeys('ZM://Movie/TMDB:0056'),
          {'tmdb:movie:56'});
      expect(
        becauseYouCanonicalExternalKeys('zm://TV/tmdb:57/ep/1?x=1'),
        {'tmdb:tv:57'},
      );
      // Stored keys in legacy spellings exclude the canonical twin.
      final exclusions = BecauseYouExclusions()
        ..addExternalKeys(const ['MAL:00777', ' tmdb:TV:0055 ']);
      final picks = scoreBecauseYou(
        candidates: [
          _item('MalTwin', id: 'x1', sourceId: 'other', malId: 777),
          _item('TvTwin', id: 'tmdb:55', url: 'zm://tv/tmdb:55',
              sourceId: 'other2', tmdbId: 55, tmdbIsTv: true),
          ..._candidates(6),
        ],
        seeds: [_seed('Seed')],
        exclusions: exclusions,
        adultAllowed: false,
      );
      expect(picks.any((p) => p.item.title == 'MalTwin'), isFalse);
      expect(picks.any((p) => p.item.title == 'TvTwin'), isFalse);
      // Adult veto through a legacy-spelled identity key.
      final vetoed = scoreBecauseYou(
        candidates: [
          _item('CleanSpelling', id: 'c1', sourceId: 'other', malId: 778),
          ..._candidates(6),
        ],
        seeds: [
          _seed('KidsSeed'),
          _seed('AdultSpelling', genres: const ['Drama'], isAdult: true,
              identityKeys: const {'MAL:00778'}),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(vetoed.any((p) => p.item.title == 'CleanSpelling'), isFalse);
    });
    test('MEDIUM-1 compound adult genres are gated by substring, '
        'innocent names still pass', () {
      for (final genre in [
        // Compounds a provider really emits, no separator to tokenize.
        'AdultAnimation', 'AnimeHentai', 'SexComedy', 'SmutAnime',
        'MatureAnimation', 'animeadult', 'SexAnimation', 'Hentai18',
        'AdultComedy', 'SexualContent',
        // Rating / Indonesian spellings of the same class.
        'X-Rated', 'XRated', 'NC-17', 'NC17', '21+', '21 Plus',
        'Erotik', 'Porno', 'Mesum',
        // Fullwidth Latin spelling of a plain marker.
        'Ｈｅｎｔａｉ', 'Ａｄｕｌｔ', '２１＋',
      ]) {
        expect(
          scoreBecauseYou(
            candidates: _candidates(6, genres: [genre]),
            seeds: [_seed('Seed', genres: [genre])],
            exclusions: BecauseYouExclusions(),
            adultAllowed: false,
          ),
          isEmpty,
          reason: genre,
        );
      }
      // Beside a clean genre the pick survives on the clean genre
      // only; the compound is never named in a Kids reason.
      for (final genre in ['AdultAnimation', 'SexComedy', 'Mesum']) {
        final mixed = scoreBecauseYou(
          candidates: _candidates(6, genres: [genre, 'Action']),
          seeds: [_seed('Seed', genres: const ['Action'])],
          exclusions: BecauseYouExclusions(),
          adultAllowed: false,
        );
        expect(mixed, hasLength(6), reason: genre);
        expect(
          mixed.every((pick) => pick.reason.genres.join() == 'Action'),
          isTrue,
          reason: genre,
        );
      }
      // Adult allowed: the same compound may form the row.
      final allowed = scoreBecauseYou(
        candidates: _candidates(6, genres: const ['AdultAnimation']),
        seeds: [_seed('Seed', genres: const ['AdultAnimation'])],
        exclusions: BecauseYouExclusions(),
        adultAllowed: true,
      );
      expect(allowed, hasLength(6));
      // Innocent names that merely contain a marker substring (the
      // transfer_payload innocent list) plus Ecchi, which stays a
      // non-adult genre, all still form and name the row.
      for (final genre in [
        'YoungAdult', 'Young Adult', 'Young Adult Animation',
        'Adulthood', 'Adulting', 'Sussex', 'Middlesex', 'Essex',
        'Wessex', 'Sextet', 'Sextant', 'Immature', 'Premature',
        'Asexual', 'Ecchi', 'EcchiComedy',
      ]) {
        final picks = scoreBecauseYou(
          candidates: _candidates(6, genres: [genre]),
          seeds: [_seed('Seed', genres: [genre])],
          exclusions: BecauseYouExclusions(),
          adultAllowed: false,
        );
        expect(picks, hasLength(6), reason: genre);
        expect(picks.first.reason.genres, [genre], reason: genre);
      }
      // An innocent name beside a real marker does not whitelist it.
      for (final genre in [
        'Young Adult Hentai', 'Asexual Hentai', 'Sussex Hentai',
        'YoungAdultHentai',
      ]) {
        expect(
          scoreBecauseYou(
            candidates: _candidates(6, genres: [genre]),
            seeds: [_seed('Seed', genres: [genre])],
            exclusions: BecauseYouExclusions(),
            adultAllowed: false,
          ),
          isEmpty,
          reason: genre,
        );
      }
    });

    test('LOW fullwidth Latin folds in title veto and genre matching', () {
      expect(normalizeTitle('Ｔｉｔｌｅ １２３'), 'title123');
      expect(normalizeTitle('Ｖｅｔｏ Ｔｉｔｌｅ'),
          normalizeTitle('Veto Title'));
      final picks = scoreBecauseYou(
        candidates: [
          _item('Ｖｅｔｏ Ｔｉｔｌｅ',
              id: 'a1', sourceId: 'src-a', isAdult: true),
          _item('Veto Title', id: 'b1', sourceId: 'src-b'),
          ..._candidates(6),
        ],
        seeds: [_seed('KidsSeed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, hasLength(6));
      expect(picks.any((pick) => pick.item.title == 'Veto Title'), isFalse);
      // A fullwidth clean genre is the same genre as its plain spelling.
      final genreFold = scoreBecauseYou(
        candidates: _candidates(6, genres: const ['Action']),
        seeds: [_seed('Seed', genres: const ['Ａｃｔｉｏｎ'])],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(genreFold, hasLength(6));
    });

    test('LOW bare imdb tt id is a canonical external key', () {
      expect(becauseYouCanonicalExternalKeys('tt0000123'), {'imdb:tt123'});
      expect(becauseYouCanonicalExternalKeys('TT0000123'), {'imdb:tt123'});
      expect(becauseYouCanonicalExternalKeys(' tt123 '), {'imdb:tt123'});
      expect(becauseYouNormalizeExternalKey('tt0000123'), 'imdb:tt123');
      expect(becauseYouCanonicalExternalKeys('tt0000123/chapter/1'),
          {'imdb:tt123'});
      // Not a bare tt id: no key is invented.
      expect(becauseYouCanonicalExternalKeys('tt'), isEmpty);
      expect(becauseYouCanonicalExternalKeys('ttabc'), isEmpty);
      expect(becauseYouCanonicalExternalKeys('att123'), isEmpty);
      final exclusions = BecauseYouExclusions()
        ..addExternalKeys(const ['tt0000777']);
      final picks = scoreBecauseYou(
        candidates: [
          _item('ImdbTwin', id: 'imdb:tt777', sourceId: 'other'),
          ..._candidates(6),
        ],
        seeds: [_seed('Seed')],
        exclusions: exclusions,
        adultAllowed: false,
      );
      expect(picks.any((pick) => pick.item.title == 'ImdbTwin'), isFalse);
      expect(picks, hasLength(6));
    });

    test('LOW https url with canonical id in path spells the twin', () {
      expect(
        becauseYouCanonicalExternalKeys(
            'https://example.com/manga/al:888/chapter/1'),
        {'al:888'},
      );
      expect(
        becauseYouCanonicalExternalKeys(
            'https://example.com/manga/AL:00888/chapter/1?x=1'),
        {'al:888'},
      );
      expect(
        becauseYouCanonicalExternalKeys('https://example.com/title/mal:777'),
        {'mal:777'},
      );
      expect(
        becauseYouCanonicalExternalKeys(
            'https://example.com/title/tt0000123'),
        {'imdb:tt123'},
      );
      expect(
        becauseYouCanonicalExternalKeys(
            'https://example.com/title/tmdb:tv:55/ep/1'),
        {'tmdb:tv:55'},
      );
      expect(
        becauseYouCanonicalExternalKeys(
            'https://example.com/tv/tmdb:55/ep/1',
            tmdbIsTv: true),
        {'tmdb:tv:55'},
      );
      expect(
        becauseYouCanonicalExternalKeys(
            'https://example.com/manga/al%3A888/chapter/1'),
        {'al:888'},
      );
      expect(
        becauseYouCanonicalExternalKeys(
            'https://example.com/chapter?show=al:888'),
        {'al:888'},
      );
      // A tv/movie path segment before a bare tmdb id is the
      // namespace evidence, the https mirror of zm://tv/tmdb:<n>.
      expect(
        becauseYouCanonicalExternalKeys(
            'https://example.com/tv/tmdb:55/ep/1'),
        {'tmdb:tv:55'},
      );
      expect(
        becauseYouCanonicalExternalKeys(
            'https://example.com/movie/tmdb:55'),
        {'tmdb:movie:55'},
      );
      expect(
        becauseYouCanonicalExternalKeys('https://example.com?show=al:888'),
        {'al:888'},
      );
      expect(
        becauseYouCanonicalExternalKeys(
            'https://example.com/manga/al:888-chapter-1'),
        {'al:888'},
      );
      expect(
        becauseYouCanonicalExternalKeys(
            'ＨＴＴＰＳ：／／example.com/manga/ａｌ：８８８/chapter/1'),
        {'al:888'},
      );
      expect(becauseYouCanonicalExternalKeys('al:888.html'), {'al:888'});
      expect(becauseYouCanonicalExternalKeys('tt0000123.html'),
          {'imdb:tt123'});
      // A plain numeric / word path segment invents no key.
      expect(
        becauseYouCanonicalExternalKeys(
            'https://example.com/manga/888/chapter/1'),
        isEmpty,
      );
      expect(
        becauseYouCanonicalExternalKeys(
            'https://example.com/manga/action/chapter/1'),
        isEmpty,
      );
      expect(
        becauseYouCanonicalExternalKeys('https://example.com/search?q=action'),
        isEmpty,
      );
    });

  });
}
