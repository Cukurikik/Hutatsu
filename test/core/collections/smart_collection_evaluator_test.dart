import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/collections/smart_collection.dart';
import 'package:hutatsu/core/collections/smart_collection_evaluator.dart';
import 'package:hutatsu/core/models/media_detail.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/models/watch_status.dart';

const now = 1700000000000;
const day = Duration.millisecondsPerDay;

SmartFacts facts({
  String key = 'src::1',
  List<String> genres = const [],
  WatchStatus? watchStatus,
  MediaStatus? publicationStatus,
  int? catalogueScore,
  double? userScore,
  int? year,
  String sourceId = 'src',
  String? savedFrom,
  ProviderType? type = ProviderType.anime,
  bool isAdult = false,
  bool adultAllowed = true,
  List<String> identityKeys = const [],
  List<String> orderAliases = const [],
  int? progress,
  bool hasHistory = false,
  int? lastActivityMs,
  int? savedAtMs,
}) => SmartFacts(
  key: key,
  genres: genres,
  watchStatus: watchStatus,
  publicationStatus: publicationStatus,
  catalogueScore: catalogueScore,
  userScore: userScore,
  year: year,
  sourceId: sourceId,
  savedFrom: savedFrom,
  type: type,
  isAdult: isAdult,
  adultAllowed: adultAllowed,
  identityKeys: identityKeys,
  orderAliases: orderAliases,
  progress: progress,
  hasHistory: hasHistory,
  lastActivityMs: lastActivityMs,
  savedAtMs: savedAtMs,
);

SmartVerdict verdict(SmartRule rule, SmartFacts f) =>
    evaluateRule(rule, f, nowMs: now);

void main() {
  group('genre', () {
    final rule = SmartRule(kind: SmartRuleKind.genre, values: ['Action']);
    test('matches after trim + lowercase only', () {
      expect(verdict(rule, facts(genres: [' action '])), SmartVerdict.yes);
      expect(verdict(rule, facts(genres: ['ACTION'])), SmartVerdict.yes);
      expect(verdict(rule, facts(genres: ['Aksi'])), SmartVerdict.no);
      // Combined strings are literal, never silently split.
      expect(
        verdict(rule, facts(genres: ['Action, Adventure'])),
        SmartVerdict.no,
      );
      // Regex-looking values are literal too.
      final literal = SmartRule(kind: SmartRuleKind.genre, values: ['.*']);
      expect(verdict(literal, facts(genres: ['Action'])), SmartVerdict.no);
      expect(verdict(literal, facts(genres: ['.*'])), SmartVerdict.yes);
    });
    test('empty genres is unknown, never a pass', () {
      expect(verdict(rule, facts()), SmartVerdict.unknown);
    });
    test('multi-value matches any', () {
      final multi = SmartRule(
        kind: SmartRuleKind.genre,
        values: ['Action', 'Comedy'],
      );
      expect(verdict(multi, facts(genres: ['Comedy'])), SmartVerdict.yes);
      expect(verdict(multi, facts(genres: ['Drama'])), SmartVerdict.no);
    });
  });

  group('statuses', () {
    test('watch status matches only itself; null is unknown', () {
      final rule = SmartRule(
        kind: SmartRuleKind.watchStatus,
        values: ['watching'],
      );
      expect(
        verdict(rule, facts(watchStatus: WatchStatus.watching)),
        SmartVerdict.yes,
      );
      expect(
        verdict(rule, facts(watchStatus: WatchStatus.planning)),
        SmartVerdict.no,
      );
      expect(verdict(rule, facts()), SmartVerdict.unknown);
    });
    test('publication status: null unknown unless rule asks unknown', () {
      final ongoing = SmartRule(
        kind: SmartRuleKind.publicationStatus,
        values: ['ongoing'],
      );
      expect(verdict(ongoing, facts()), SmartVerdict.unknown);
      expect(
        verdict(ongoing, facts(publicationStatus: MediaStatus.ongoing)),
        SmartVerdict.yes,
      );
      final unknown = SmartRule(
        kind: SmartRuleKind.publicationStatus,
        values: ['unknown'],
      );
      expect(verdict(unknown, facts()), SmartVerdict.yes);
    });
  });

  group('scores are two different numbers', () {
    test('catalogue bounds inclusive, null unknown, 0 is a value', () {
      final rule = SmartRule(
        kind: SmartRuleKind.catalogueScore,
        min: 70,
        max: 90,
      );
      expect(verdict(rule, facts(catalogueScore: 70)), SmartVerdict.yes);
      expect(verdict(rule, facts(catalogueScore: 69)), SmartVerdict.no);
      expect(verdict(rule, facts(catalogueScore: 90)), SmartVerdict.yes);
      expect(verdict(rule, facts(catalogueScore: 91)), SmartVerdict.no);
      expect(verdict(rule, facts()), SmartVerdict.unknown);
      final zero = SmartRule(kind: SmartRuleKind.catalogueScore, max: 0);
      expect(verdict(zero, facts(catalogueScore: 0)), SmartVerdict.yes);
    });
    test('user score never reads the catalogue score', () {
      final mine = SmartRule(kind: SmartRuleKind.userScore, min: 8);
      expect(
        verdict(mine, facts(catalogueScore: 99)),
        SmartVerdict.unknown,
      );
      expect(verdict(mine, facts(userScore: 8)), SmartVerdict.yes);
      expect(verdict(mine, facts(userScore: 7.9)), SmartVerdict.no);
      final catalogue = SmartRule(
        kind: SmartRuleKind.catalogueScore,
        min: 80,
      );
      expect(verdict(catalogue, facts(userScore: 10)), SmartVerdict.unknown);
    });
  });

  group('year', () {
    final rule = SmartRule(kind: SmartRuleKind.year, min: 2020, max: 2024);
    test('inclusive bounds, missing year unknown, future is a value', () {
      expect(verdict(rule, facts(year: 2020)), SmartVerdict.yes);
      expect(verdict(rule, facts(year: 2024)), SmartVerdict.yes);
      expect(verdict(rule, facts(year: 2019)), SmartVerdict.no);
      expect(verdict(rule, facts()), SmartVerdict.unknown);
      final future = SmartRule(kind: SmartRuleKind.year, min: 2030);
      expect(verdict(future, facts(year: 2031)), SmartVerdict.yes);
    });
    test('year outside 1900..2100 is unknown, even inside the bounds', () {
      final wide = SmartRule(kind: SmartRuleKind.year, min: 1800, max: 2200);
      expect(verdict(wide, facts(year: 1899)), SmartVerdict.unknown);
      expect(verdict(wide, facts(year: 2101)), SmartVerdict.unknown);
      expect(verdict(wide, facts(year: 0)), SmartVerdict.unknown);
      expect(verdict(wide, facts(year: 1900)), SmartVerdict.yes);
      expect(verdict(wide, facts(year: 2100)), SmartVerdict.yes);
    });
  });

  group('source', () {
    test('exact sourceId; savedFrom is a different rule', () {
      final rule = SmartRule(kind: SmartRuleKind.source, values: ['src']);
      expect(verdict(rule, facts()), SmartVerdict.yes);
      expect(verdict(rule, facts(sourceId: 'other')), SmartVerdict.no);
      expect(verdict(rule, facts(sourceId: '')), SmartVerdict.unknown);
      final from = SmartRule(kind: SmartRuleKind.savedFrom, values: ['src']);
      expect(verdict(from, facts()), SmartVerdict.unknown);
      expect(verdict(from, facts(savedFrom: 'src')), SmartVerdict.yes);
    });
  });

  group('unwatched', () {
    final rule = SmartRule(kind: SmartRuleKind.unwatched);
    test('tracker progress proves started even without local history', () {
      expect(verdict(rule, facts(progress: 3)), SmartVerdict.no);
      expect(verdict(rule, facts(progress: 0)), SmartVerdict.yes);
      expect(verdict(rule, facts()), SmartVerdict.yes);
      expect(verdict(rule, facts(hasHistory: true)), SmartVerdict.no);
      expect(
        verdict(rule, facts(watchStatus: WatchStatus.completed)),
        SmartVerdict.no,
      );
    });
  });

  group('stale', () {
    final rule = SmartRule(kind: SmartRuleKind.staleDays, days: 30);
    test('exactly N days counts; N-1 does not; no timestamps unknown', () {
      expect(
        verdict(rule, facts(lastActivityMs: now - 30 * day)),
        SmartVerdict.yes,
      );
      expect(
        verdict(rule, facts(lastActivityMs: now - 29 * day)),
        SmartVerdict.no,
      );
      expect(verdict(rule, facts()), SmartVerdict.unknown);
      // savedAtMs is the declared fallback activity.
      expect(
        verdict(rule, facts(savedAtMs: now - 31 * day)),
        SmartVerdict.yes,
      );
      // Recent activity beats an old save date.
      expect(
        verdict(
          rule,
          facts(savedAtMs: now - 90 * day, lastActivityMs: now - day),
        ),
        SmartVerdict.no,
      );
    });
  });

  group('combination truth tables', () {
    const y = SmartVerdict.yes, n = SmartVerdict.no, u = SmartVerdict.unknown;
    test('AND over all 9 pairs', () {
      final expected = {
        (y, y): y, (y, n): n, (y, u): u,
        (n, y): n, (n, n): n, (n, u): n,
        (u, y): u, (u, n): n, (u, u): u,
      };
      expected.forEach((pair, want) {
        expect(
          combineVerdicts(SmartOperator.all, [pair.$1, pair.$2]),
          want,
          reason: '$pair',
        );
      });
    });
    test('OR over all 9 pairs', () {
      final expected = {
        (y, y): y, (y, n): y, (y, u): y,
        (n, y): y, (n, n): n, (n, u): u,
        (u, y): y, (u, n): u, (u, u): u,
      };
      expected.forEach((pair, want) {
        expect(
          combineVerdicts(SmartOperator.any, [pair.$1, pair.$2]),
          want,
          reason: '$pair',
        );
      });
    });
    test('empty rule set matches nothing in both operators', () {
      expect(combineVerdicts(SmartOperator.all, []), SmartVerdict.no);
      expect(combineVerdicts(SmartOperator.any, []), SmartVerdict.no);
    });
  });

  group('evaluateSmartCollection', () {
    SmartCollection collection({
      SmartOperator op = SmartOperator.all,
      List<SmartRule> rules = const [],
      List<String> memberOrder = const [],
    }) => SmartCollection(
      id: 'c1',
      name: 'Test',
      position: 0,
      operator: op,
      rules: rules,
      memberOrder: memberOrder,
    );

    test('unknown never passes and is counted, in AND and OR', () {
      final genre = SmartRule(kind: SmartRuleKind.genre, values: ['Action']);
      final items = [
        facts(key: 'a', genres: ['Action']),
        facts(key: 'b'),
        facts(key: 'c', genres: ['Drama']),
      ];
      for (final op in SmartOperator.values) {
        final r = evaluateSmartCollection(
          collection(op: op, rules: [genre]),
          items,
          (f) => f,
          nowMs: now,
        );
        expect(r.matched.map((f) => f.key), ['a'], reason: '$op');
        expect(r.unknownCount, 1, reason: '$op');
      }
    });

    test('OR: one yes passes despite an unknown sibling rule', () {
      final c = collection(
        op: SmartOperator.any,
        rules: [
          SmartRule(kind: SmartRuleKind.genre, values: ['Action']),
          SmartRule(kind: SmartRuleKind.year, min: 2020),
        ],
      );
      final r = evaluateSmartCollection(
        c,
        [facts(key: 'a', genres: ['Action'])],
        (f) => f,
        nowMs: now,
      );
      expect(r.matched.length, 1);
      expect(r.unknownCount, 0);
    });

    test('kids gate removes adult titles before rules, uncounted', () {
      final c = collection(
        rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
      );
      final r = evaluateSmartCollection(
        c,
        [
          facts(key: 'a', genres: ['Action'], isAdult: true, adultAllowed: false),
          facts(key: 'b', genres: ['Action'], isAdult: true),
        ],
        (f) => f,
        nowMs: now,
      );
      expect(r.matched.map((f) => f.key), ['b']);
      expect(r.gatedCount, 1);
      expect(r.unknownCount, 0);
    });

    test('kids gate: adult evidence on one twin vetoes every twin', () {
      final c = collection(
        rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
      );
      // The unmarked twin comes FIRST: the veto must not depend on
      // list order (two passes), and it has no genres, so without
      // the veto it would count as unknown — vetoed is neither
      // matched nor unknown.
      final r = evaluateSmartCollection(
        c,
        [
          facts(
            key: 'src::1',
            adultAllowed: false,
            identityKeys: ['src::1', 'mal:21'],
          ),
          facts(
            key: 'zm::mal:21',
            genres: ['Action'],
            isAdult: true,
            adultAllowed: false,
            identityKeys: ['zm::mal:21', 'mal:21'],
          ),
          facts(key: 'src::2', genres: ['Action'], adultAllowed: false),
        ],
        (f) => f,
        nowMs: now,
      );
      expect(r.matched.map((f) => f.key), ['src::2']);
      expect(r.gatedCount, 2);
      expect(r.unknownCount, 0);
    });

    test('kids gate: TMDB movie/TV namespaces do not veto each other', () {
      final c = collection(
        rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
      );
      final r = evaluateSmartCollection(
        c,
        [
          facts(
            key: 'zm::tmdb:5',
            genres: ['Action'],
            isAdult: true,
            adultAllowed: false,
            identityKeys: ['zm::tmdb:5', 'tmdb:movie:5'],
          ),
          // Same number, TV namespace: a different title entirely.
          facts(
            key: 'other::5',
            genres: ['Action'],
            adultAllowed: false,
            identityKeys: ['other::5', 'tmdb:tv:5'],
          ),
          // Same namespace twin: vetoed.
          facts(
            key: 'src::5',
            genres: ['Action'],
            adultAllowed: false,
            identityKeys: ['src::5', 'tmdb:movie:5'],
          ),
        ],
        (f) => f,
        nowMs: now,
      );
      expect(r.matched.map((f) => f.key), ['other::5']);
      expect(r.gatedCount, 2);
      expect(r.unknownCount, 0);
    });

    test('adult allowed: no veto, twins match like anything else', () {
      final c = collection(
        rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
      );
      final r = evaluateSmartCollection(
        c,
        [
          facts(
            key: 'src::1',
            genres: ['Action'],
            identityKeys: ['src::1', 'mal:21'],
          ),
          facts(
            key: 'zm::mal:21',
            genres: ['Action'],
            isAdult: true,
            identityKeys: ['zm::mal:21', 'mal:21'],
          ),
        ],
        (f) => f,
        nowMs: now,
      );
      expect(r.matched.map((f) => f.key), ['src::1', 'zm::mal:21']);
      expect(r.gatedCount, 0);
    });

    test('kids gate: veto is transitive through a bridge row', () {
      final c = collection(
        rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
      );
      // A (adult) shares mal with B; B shares imdb with C. A and
      // C share no key directly — the closure must still veto C.
      final r = evaluateSmartCollection(
        c,
        [
          facts(
            key: 'a',
            genres: ['Action'],
            isAdult: true,
            adultAllowed: false,
            identityKeys: ['a', 'mal:anime:21'],
          ),
          facts(
            key: 'b',
            genres: ['Action'],
            adultAllowed: false,
            identityKeys: ['b', 'mal:anime:21', 'imdb:tt1'],
          ),
          facts(
            key: 'c',
            genres: ['Action'],
            adultAllowed: false,
            identityKeys: ['c', 'imdb:tt1'],
          ),
          facts(key: 'd', genres: ['Action'], adultAllowed: false),
        ],
        (f) => f,
        nowMs: now,
      );
      expect(r.matched.map((f) => f.key), ['d']);
      expect(r.gatedCount, 3);
    });

    test('kids gate: blank identity never vetoes together', () {
      final c = collection(
        rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
      );
      final r = evaluateSmartCollection(
        c,
        [
          facts(
            key: '',
            genres: ['Action'],
            isAdult: true,
            adultAllowed: false,
            identityKeys: ['', '  ', '::', 'mal:', 'mal:0', 'mal:anime:0', 'mal:manga:'],
          ),
          // Same blank spellings, no adult evidence: a different
          // row that must not be vetoed by the blank twin.
          facts(
            key: '',
            genres: ['Action'],
            adultAllowed: false,
            identityKeys: ['', '::', 'mal:0', 'mal:anime:0', 'mal:manga:', 'mal:novel:00', 'anilist:', 'tmdb:tv:'],
          ),
        ],
        (f) => f,
        nowMs: now,
      );
      // Adult blank row gated on its own evidence; clean blank
      // row matched (and not collapsed into the first).
      expect(r.matched, hasLength(1));
      expect(r.matched.single.isAdult, isFalse);
      expect(r.gatedCount, 1);
    });

    test('kids gate: blank/unknown tracker namespace states no identity', () {
      final c = collection(
        rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
      );
      final r = evaluateSmartCollection(
        c,
        [
          facts(
            key: 'a',
            genres: ['Action'],
            isAdult: true,
            adultAllowed: false,
            identityKeys: ['a', 'mal::5', 'mal:foo:5', 'tmdb::5'],
          ),
          // Same malformed spellings, no adult evidence: a blank
          // or unknown namespace is not a namespace these two
          // rows can twin on.
          facts(
            key: 'b',
            genres: ['Action'],
            adultAllowed: false,
            identityKeys: ['b', 'mal::5', 'mal:foo:5', 'tmdb::5'],
          ),
          // A known namespace still twins and vetoes.
          facts(
            key: 'c',
            genres: ['Action'],
            adultAllowed: false,
            identityKeys: ['c', 'mal:anime:5'],
          ),
          facts(
            key: 'd',
            genres: ['Action'],
            isAdult: true,
            adultAllowed: false,
            identityKeys: ['d', 'mal:anime:5'],
          ),
        ],
        (f) => f,
        nowMs: now,
      );
      expect(r.matched.map((f) => f.key), ['b']);
      expect(r.gatedCount, 3);
    });

    test('member order: legacy alias keys still reconcile', () {
      final c = collection(
        rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
        // Saved before the anti-forge key: legacy sourceId::id.
        memberOrder: ['src::2', 'src::1'],
      );
      final r = evaluateSmartCollection(
        c,
        [
          facts(
            key: 'mk1:3:src:1:1',
            genres: ['Action'],
            orderAliases: ['src::1'],
          ),
          facts(
            key: 'mk1:3:src:2:1',
            genres: ['Action'],
            orderAliases: ['src::2'],
          ),
          facts(key: 'mk1:3:src:3:1', genres: ['Action']),
        ],
        (f) => f,
        nowMs: now,
      );
      expect(r.matched.map((f) => f.key), [
        'mk1:3:src:2:1',
        'mk1:3:src:1:1',
        'mk1:3:src:3:1',
      ]);
    });

    test('member order is sticky via reconcileOrder; new appends', () {
      final c = collection(
        rules: [SmartRule(kind: SmartRuleKind.genre, values: ['Action'])],
        memberOrder: ['c', 'a'],
      );
      final items = [
        facts(key: 'a', genres: ['Action']),
        facts(key: 'b', genres: ['Action']),
        facts(key: 'c', genres: ['Action']),
        facts(key: 'a', genres: ['Action']), // duplicate collapses
      ];
      final r = evaluateSmartCollection(c, items, (f) => f, nowMs: now);
      expect(r.matched.map((f) => f.key), ['c', 'a', 'b']);
    });

    test('rule order does not change the result', () {
      final rules = [
        SmartRule(kind: SmartRuleKind.genre, values: ['Action']),
        SmartRule(kind: SmartRuleKind.catalogueScore, min: 50),
      ];
      final items = [
        facts(key: 'a', genres: ['Action'], catalogueScore: 80),
        facts(key: 'b', genres: ['Action']),
        facts(key: 'c', genres: ['Drama'], catalogueScore: 90),
      ];
      for (final op in SmartOperator.values) {
        final forward = evaluateSmartCollection(
          collection(op: op, rules: rules),
          items,
          (f) => f,
          nowMs: now,
        );
        final reversed = evaluateSmartCollection(
          collection(op: op, rules: rules.reversed.toList()),
          items,
          (f) => f,
          nowMs: now,
        );
        expect(
          reversed.matched.map((f) => f.key),
          forward.matched.map((f) => f.key),
        );
        expect(reversed.unknownCount, forward.unknownCount);
      }
    });
  });

  group('rule validation', () {
    test('min above max and out-of-range bounds are invalid', () {
      expect(
        SmartRule(kind: SmartRuleKind.catalogueScore, min: 90, max: 10)
            .validate(),
        isNotNull,
      );
      expect(
        SmartRule(kind: SmartRuleKind.catalogueScore, min: 101).validate(),
        isNotNull,
      );
      expect(
        SmartRule(kind: SmartRuleKind.year, min: 1800).validate(),
        isNotNull,
      );
      expect(
        SmartRule(kind: SmartRuleKind.staleDays, days: 0).validate(),
        isNotNull,
      );
      expect(
        SmartRule(kind: SmartRuleKind.genre).validate(),
        isNotNull,
      );
    });
    test('fromMap refuses corrupt and extreme payloads', () {
      expect(SmartRule.fromMap({'kind': 'nope'}), isNull);
      expect(
        SmartRule.fromMap({'kind': 'catalogueScore', 'min': 'high'}),
        isNull,
      );
      expect(
        SmartRule.fromMap({'kind': 'catalogueScore', 'min': double.nan}),
        isNull,
      );
      expect(
        SmartRule.fromMap({'kind': 'year', 'min': -99999}),
        isNull,
      );
      expect(
        SmartRule.fromMap({'kind': 'staleDays', 'days': -5}),
        isNull,
      );
      expect(
        SmartRule.fromMap({
          'kind': 'genre',
          'values': List.filled(
            SmartCollectionCaps.maxValuesPerRule + 1,
            'Action',
          ),
        }),
        isNull,
      );
      final ok = SmartRule.fromMap({
        'kind': 'genre',
        'values': ['Action', 'action', 'Comedy'],
        'extra': 'ignored',
      });
      expect(ok?.values, ['Action', 'Comedy']);
    });
  });

  group('review R70 fix LOWs', () {
    test('L1 blank-only genres are unknown, not no', () {
      final rule = SmartRule(kind: SmartRuleKind.genre, values: ['Action']);
      expect(verdict(rule, facts(genres: ['', '  '])), SmartVerdict.unknown);
      expect(verdict(rule, facts(genres: ['', 'Drama'])), SmartVerdict.no);
    });
    test('L2 explicit unknown publication status cannot be judged', () {
      final ongoing = SmartRule(
        kind: SmartRuleKind.publicationStatus,
        values: ['ongoing'],
      );
      expect(
        verdict(ongoing, facts(publicationStatus: MediaStatus.unknown)),
        SmartVerdict.unknown,
      );
      final askUnknown = SmartRule(
        kind: SmartRuleKind.publicationStatus,
        values: ['unknown'],
      );
      expect(
        verdict(askUnknown, facts(publicationStatus: MediaStatus.unknown)),
        SmartVerdict.yes,
      );
    });
    test('L3 savedAtMs 0 is corrupt, not stale forever', () {
      final rule = SmartRule(kind: SmartRuleKind.staleDays, days: 30);
      expect(verdict(rule, facts(savedAtMs: 0)), SmartVerdict.unknown);
      expect(
        verdict(rule, facts(savedAtMs: 0, lastActivityMs: now - day)),
        SmartVerdict.no,
      );
    });
    test('L4 watching/paused/dropped already started', () {
      final rule = SmartRule(kind: SmartRuleKind.unwatched);
      for (final st in [
        WatchStatus.watching,
        WatchStatus.paused,
        WatchStatus.dropped,
      ]) {
        expect(verdict(rule, facts(watchStatus: st)), SmartVerdict.no,
            reason: st.name);
      }
      expect(
        verdict(rule, facts(watchStatus: WatchStatus.planning)),
        SmartVerdict.yes,
      );
    });
    test('L7 unvalidated rules answer unknown, never yes-for-all', () {
      expect(
        verdict(
          SmartRule(kind: SmartRuleKind.catalogueScore),
          facts(catalogueScore: 50),
        ),
        SmartVerdict.unknown,
      );
      expect(
        verdict(
          SmartRule(kind: SmartRuleKind.catalogueScore, min: double.nan),
          facts(catalogueScore: 50),
        ),
        SmartVerdict.unknown,
      );
      expect(
        verdict(
          SmartRule(kind: SmartRuleKind.staleDays, days: 9223372036854775807),
          facts(savedAtMs: now - 999 * day),
        ),
        SmartVerdict.unknown,
      );
      expect(
        verdict(SmartRule(kind: SmartRuleKind.genre), facts(genres: ['A'])),
        SmartVerdict.unknown,
      );
    });
  });
}
