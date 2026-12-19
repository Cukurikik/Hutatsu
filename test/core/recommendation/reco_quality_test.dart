import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/home_row.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/recommendation/reco_quality.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

BecauseYouPick _pick(String title, int score, List<String> genres) =>
    BecauseYouPick(
      item: MediaItem(
        id: EntityId(title),
        title: title,
        url: WebUrl('zm://anime/$title'),
        type: ProviderType.anime,
        sourceId: const SourceId('zm'),
        genres: genres,
      ),
      reason: const BecauseYouReason(
        seedTitle: 'Seed',
        seedCompleted: true,
        genres: ['Action'],
      ),
      score: score,
    );

void main() {
  group('NDCG from supplied graded relevance only', () {
    test('ideal ordering scores 1, reversed scores lower', () {
      expect(ndcgAtK([3, 2, 1, 0], 4), closeTo(1, 1e-9));
      final reversed = ndcgAtK([0, 1, 2, 3], 4);
      expect(reversed, greaterThan(0));
      expect(reversed, lessThan(0.6));
    });

    test('known fixture value', () {
      // DCG [3,0,2] = 7/1 + 0 + 3/2 = 8.5
      // IDCG [3,2,0] = 7 + 3/log2(3) = 8.8928; NDCG = 0.9558
      expect(ndcgAtK([3, 0, 2], 3), closeTo(0.9558, 0.001));
    });

    test('no relevance is 0, never NaN or a fabricated perfect', () {
      expect(ndcgAtK([0, 0, 0], 3), 0);
      expect(ndcgAtK(const [], 10), 0);
      expect(ndcgAtK([3, 2], 0), 0);
    });

    test('k truncates both DCG and ideal', () {
      expect(ndcgAtK([3, 0, 0, 3], 1), closeTo(1, 1e-9));
    });

    test('precision@k uses k as denominator', () {
      expect(precisionAtK([1, 0, 1], 3), closeTo(2 / 3, 1e-9));
      expect(precisionAtK([1], 4), 0.25);
    });
  });

  group('diversity', () {
    test('intra-list diversity from genre sets', () {
      expect(
        intraListDiversity([
          {'action'},
          {'action'},
        ]),
        0,
      );
      expect(
        intraListDiversity([
          {'action'},
          {'romance'},
        ]),
        1,
      );
      expect(intraListDiversity([{'action'}]), 0);
      expect(intraListDiversity([<String>{}, <String>{}]), 0);
    });

    test('MMR keeps top pick first and breaks genre monotony', () {
      final picks = [
        _pick('A1', 10, ['Action']),
        _pick('A2', 9, ['Action']),
        _pick('R1', 8, ['Romance']),
      ];
      final out = diversifyBecauseYou(picks, lambda: 0.5);
      expect(out.first.item.title, 'A1');
      expect(out.map((p) => p.item.title), ['A1', 'R1', 'A2']);
      expect(
        intraListDiversity([
          for (final p in out.take(2)) p.item.genres.toSet(),
        ]),
        greaterThan(
          intraListDiversity([
            for (final p in picks.take(2)) p.item.genres.toSet(),
          ]),
        ),
      );
    });

    test('lambda 1 preserves scorer order; same-genre order stable', () {
      final picks = [
        _pick('A1', 10, ['Action']),
        _pick('A2', 9, ['Action']),
        _pick('A3', 8, ['Action']),
      ];
      expect(
        diversifyBecauseYou(picks, lambda: 1).map((p) => p.item.title),
        ['A1', 'A2', 'A3'],
      );
      expect(
        diversifyBecauseYou(picks, lambda: 0.8).map((p) => p.item.title),
        ['A1', 'A2', 'A3'],
      );
    });
  });

  group('cold start honesty', () {
    test('state names the signal, never fabricates picks', () {
      expect(
        assessColdStart(seedCount: 0, pickCount: 0, minPicks: 4),
        RecoColdStart.cold,
      );
      expect(
        assessColdStart(seedCount: 2, pickCount: 2, minPicks: 4),
        RecoColdStart.warming,
      );
      expect(
        assessColdStart(seedCount: 5, pickCount: 9, minPicks: 4),
        RecoColdStart.ready,
      );
    });

    test('explicit genre affinity drops adult under gate, equal weight', () {
      final kids = explicitGenreAffinity(
        ['Action', 'Hentai', ' action ', ''],
        adultAllowed: false,
      );
      expect(kids, {'action': 1});
      final adult = explicitGenreAffinity(
        ['Action', 'Romance'],
        adultAllowed: true,
      );
      expect(adult, {'action': 1, 'romance': 1});
    });
  });
}
