import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/home_row.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/features/home/cubit/because_you_scorer.dart';

MediaItem _item(
  String title, {
  List<String> genres = const ['Action'],
  bool isAdult = false,
  String sourceId = 'zm',
  int? malId,
}) => MediaItem(
  id: EntityId(title),
  malId: malId == null ? null : MalId(malId),
  title: title,
  url: WebUrl('zm://anime/$title'),
  type: ProviderType.anime,
  sourceId: SourceId(sourceId),
  genres: genres,
  isAdult: isAdult,
);

BecauseYouSeed _seed(
  String title, {
  String? key,
  List<String> genres = const ['Action'],
  bool completed = true,
  int weight = becauseYouCompletedWeight,
  bool isAdult = false,
  int? ageDays,
  BecauseYouSignal? signal,
  Set<String> identityKeys = const {},
}) => BecauseYouSeed(
  key: key ?? 'seed:$title',
  title: title,
  genres: genres,
  completed: completed,
  weight: weight,
  isAdult: isAdult,
  ageDays: ageDays,
  signal: signal,
  identityKeys: identityKeys,
);

List<MediaItem> _candidates(int n, {List<String> genres = const ['Action']}) =>
    [for (var i = 0; i < n; i++) _item('Cand $i', genres: genres)];

void main() {
  group('v2 negative signal (dropped)', () {
    test('dropped genre cancels a watching-only genre: no row', () {
      final picks = scoreBecauseYou(
        candidates: _candidates(6),
        seeds: [
          _seed(
            'Following',
            completed: false,
            weight: becauseYouWatchingWeight,
          ),
        ],
        negativeSeeds: [_seed('Dropped', weight: becauseYouDroppedWeight)],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, isEmpty);
    });

    test('dropped genre weakens but does not erase a finished genre', () {
      final picks = scoreBecauseYou(
        candidates: _candidates(6),
        seeds: [_seed('Done')],
        negativeSeeds: [_seed('Dropped', weight: becauseYouDroppedWeight)],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, hasLength(6));
      expect(
        picks.first.score,
        becauseYouCompletedWeight - becauseYouDroppedWeight,
      );
      expect(picks.first.reason.genres, ['Action']);
    });

    test('dropped-only taste is a cold start, never a row', () {
      final picks = scoreBecauseYou(
        candidates: _candidates(6),
        seeds: const [],
        negativeSeeds: [_seed('Dropped', weight: becauseYouDroppedWeight)],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, isEmpty);
    });

    test('dropped title is never quoted nor suggested back', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('Conflicted', sourceId: 'other', malId: 99),
          _item('Conflicted', sourceId: 'remake'),
          ..._candidates(6),
        ],
        seeds: [
          _seed('Conflicted'),
          _seed('Clean', genres: ['Action', 'Drama']),
        ],
        negativeSeeds: [
          _seed(
            'Conflicted',
            genres: ['Horror'],
            weight: becauseYouDroppedWeight,
            identityKeys: const {'mal:99'},
          ),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      // The dropped twin (mal:99) is suppressed; the same-title
      // remake is a different work and survives.
      expect(
        picks.any((p) => p.item.sourceId.value == 'other'),
        isFalse,
      );
      expect(
        picks.any((p) => p.item.sourceId.value == 'remake'),
        isTrue,
      );
      expect(picks.every((p) => p.reason.seedTitle == 'Clean'), isTrue);
    });

    test('a dropped genre on the candidate counts against it and '
        'is never named in the reason', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('Mixed', genres: ['Action', 'Horror']),
          ..._candidates(5),
        ],
        seeds: [_seed('Done')],
        negativeSeeds: [
          _seed('Dropped', genres: ['Horror'], weight: becauseYouDroppedWeight),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      final mixed = picks.firstWhere((p) => p.item.title == 'Mixed');
      expect(mixed.score, becauseYouCompletedWeight - becauseYouDroppedWeight);
      expect(mixed.reason.genres, ['Action']);
      expect(picks.first.item.title, isNot('Mixed'));
    });

    test('adult dropped title cannot suppress a Kids/adult-off row', () {
      final picks = scoreBecauseYou(
        candidates: _candidates(6),
        seeds: [_seed('Done')],
        negativeSeeds: [
          _seed(
            'AdultDropped',
            weight: becauseYouDroppedWeight,
            isAdult: true,
          ),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, hasLength(6));
      expect(picks.first.score, becauseYouCompletedWeight);
    });

    test('adult dropped twin (mal:99) clean copy is never suggested '
        'adult-off, affinity unsuppressed', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('Twin', sourceId: 'other', malId: 99),
          ..._candidates(6),
        ],
        seeds: [_seed('Done')],
        negativeSeeds: [
          _seed(
            'Twin',
            weight: becauseYouDroppedWeight,
            isAdult: true,
            identityKeys: const {'mal:99'},
          ),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      // Veto only: the clean twin of the adult dropped title is
      // not suggested back, but its genres do not subtract from
      // affinity either.
      expect(picks, hasLength(6));
      expect(picks.any((p) => p.item.title == 'Twin'), isFalse);
      expect(picks.first.score, becauseYouCompletedWeight);
    });

    test('adult-vetoed dropped Foo does not strip the quote from '
        'the Foo remake (mal:2) adult-off', () {
      final picks = scoreBecauseYou(
        candidates: _candidates(6),
        seeds: [
          _seed('Foo', key: 'zm:mal:2', identityKeys: const {'mal:2'}),
        ],
        negativeSeeds: [
          _seed(
            'Foo',
            key: 'zm:mal:1',
            weight: becauseYouDroppedWeight,
            identityKeys: const {'mal:1'},
          ),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
        // Adult evidence for the original Foo (mal:1) only; the
        // remake (mal:2) shares the title but no vetoed identity.
        adultVetoIdentities: const {'mal:1'},
      );
      expect(picks, hasLength(6));
      expect(picks.every((p) => p.reason.seedTitle == 'Foo'), isTrue);
      expect(picks.first.score, becauseYouCompletedWeight);
    });

    test('adult dropped title does penalise when adult is allowed', () {
      final picks = scoreBecauseYou(
        candidates: _candidates(6),
        seeds: [_seed('Done')],
        negativeSeeds: [
          _seed(
            'AdultDropped',
            weight: becauseYouDroppedWeight,
            isAdult: true,
          ),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: true,
      );
      expect(
        picks.first.score,
        becauseYouCompletedWeight - becauseYouDroppedWeight,
      );
    });
  });

  group('v2 decay', () {
    test('dated seed decays one step after the boundary, not before', () {
      List<BecauseYouPick> run(int age) => scoreBecauseYou(
        candidates: _candidates(6),
        seeds: [
          _seed(
            'Ledger',
            completed: false,
            weight: becauseYouLedgerWeight,
            ageDays: age,
            signal: BecauseYouSignal.watched,
          ),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(run(becauseYouDecayAfterDays).first.score, becauseYouLedgerWeight);
      expect(
        run(becauseYouDecayAfterDays + 1).first.score,
        becauseYouLedgerWeight - 1,
      );
    });

    test('undated seed never decays', () {
      final picks = scoreBecauseYou(
        candidates: _candidates(6),
        seeds: [_seed('Done')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks.first.score, becauseYouCompletedWeight);
    });

    test('fresher dated copy of one title wins the dedupe', () {
      final picks = scoreBecauseYou(
        candidates: [
          _item('DramaPick', genres: ['Drama']),
          ..._candidates(5, genres: ['Drama']),
        ],
        seeds: [
          _seed(
            'Ledger',
            genres: ['Action'],
            completed: false,
            weight: becauseYouLedgerWeight,
            ageDays: 400,
            signal: BecauseYouSignal.watched,
          ),
          _seed(
            'Ledger',
            genres: ['Drama'],
            completed: false,
            weight: becauseYouLedgerWeight,
            ageDays: 2,
            signal: BecauseYouSignal.watched,
          ),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      // The fresh copy carries Drama; the stale Action copy lost.
      expect(picks.any((p) => p.item.title == 'DramaPick'), isTrue);
      expect(
        picks.firstWhere((p) => p.item.title == 'DramaPick').score,
        becauseYouLedgerWeight,
      );
    });
  });

  group('v2 honest signal', () {
    test('ledger seed reason says watched, never finished', () {
      final picks = scoreBecauseYou(
        candidates: _candidates(6),
        seeds: [
          _seed(
            'Ledger',
            completed: false,
            weight: becauseYouLedgerWeight,
            ageDays: 3,
            signal: BecauseYouSignal.watched,
          ),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks.first.reason.signal, BecauseYouSignal.watched);
      expect(picks.first.reason.seedCompleted, isFalse);
    });
  });

  group('v2 diversification', () {
    test('second seed is not crowded out of the cap', () {
      final picks = scoreBecauseYou(
        candidates: [
          for (var i = 0; i < 12; i++)
            _item('A${i.toString().padLeft(2, '0')}'),
          for (var i = 0; i < 4; i++) _item('ZDrama $i', genres: ['Drama']),
        ],
        seeds: [
          _seed('ActionSeed'),
          _seed('DramaSeed', genres: ['Drama']),
        ],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, hasLength(becauseYouCap));
      final drama = picks.where((p) => p.reason.seedTitle == 'DramaSeed');
      expect(drama.length, greaterThanOrEqualTo(2));
      // Display order stays score order: no weaker pick jumps ahead.
      for (var i = 1; i < picks.length; i++) {
        expect(picks[i - 1].score, greaterThanOrEqualTo(picks[i].score));
      }
    });

    test('single seed still fills the cap', () {
      final picks = scoreBecauseYou(
        candidates: _candidates(becauseYouCap + 4),
        seeds: [_seed('Only')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
      );
      expect(picks, hasLength(becauseYouCap));
    });
  });
}
