import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:hutatsu/core/models/home_row.dart';
import 'package:hutatsu/core/models/media_item.dart';
import 'package:hutatsu/core/models/provider_info.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';
import 'package:hutatsu/core/ui/home_rows_prefs.dart';
import 'package:hutatsu/features/home/because_you_feedback.dart';
import 'package:hutatsu/features/home/cubit/because_you_scorer.dart';

MediaItem _item(
  String title, {
  String? id,
  String sourceId = 'zm',
  List<String> genres = const ['Action'],
  int? malId,
  bool isAdult = false,
}) => MediaItem(
  id: EntityId(id ?? title),
  title: title,
  url: WebUrl('zm://anime/${id ?? title}'),
  type: ProviderType.anime,
  sourceId: SourceId(sourceId),
  genres: genres,
  malId: malId == null ? null : MalId(malId),
  isAdult: isAdult,
);

BecauseYouSeed _seed(String title, {List<String> genres = const ['Action']}) =>
    BecauseYouSeed(
      key: 'seed:$title',
      title: title,
      genres: genres,
      completed: true,
      weight: becauseYouCompletedWeight,
    );

List<MediaItem> _candidates(
  int n, {
  List<String> genres = const ['Action'],
  String prefix = 'Cand',
}) => [for (var i = 0; i < n; i++) _item('$prefix $i', genres: genres)];

void main() {
  group('gate is fail-closed', () {
    test('Kids blocks even when identity loaded', () {
      expect(
        becauseYouFeedbackMode(
          identityLoaded: true,
          isKids: true,
          incognito: false,
        ),
        BecauseYouFeedbackMode.blocked,
      );
    });

    test('identity not loaded blocks even for a normal profile', () {
      expect(
        becauseYouFeedbackMode(
          identityLoaded: false,
          isKids: false,
          incognito: false,
        ),
        BecauseYouFeedbackMode.blocked,
      );
    });

    test('Kids + incognito still blocks: no session write either', () {
      expect(
        becauseYouFeedbackMode(
          identityLoaded: true,
          isKids: true,
          incognito: true,
        ),
        BecauseYouFeedbackMode.blocked,
      );
    });

    test('incognito is session-only, normal profile persists', () {
      expect(
        becauseYouFeedbackMode(
          identityLoaded: true,
          isKids: false,
          incognito: true,
        ),
        BecauseYouFeedbackMode.sessionOnly,
      );
      expect(
        becauseYouFeedbackMode(
          identityLoaded: true,
          isKids: false,
          incognito: false,
        ),
        BecauseYouFeedbackMode.persistent,
      );
    });
  });

  group('scorer honours feedback', () {
    test('rejected title never returns, twin under another source too', () {
      final rejected = _item('Rejected', malId: 42);
      final twin = _item('Rejected', id: 'other-copy', sourceId: 'src2', malId: 42);
      final feedback = BecauseYouFeedbackStore.reject(
        const BecauseYouFeedback(),
        rejected,
      );
      final picks = scoreBecauseYou(
        candidates: [rejected, twin, ..._candidates(6)],
        seeds: [_seed('Seed')],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
        hiddenIdentities: feedback.hiddenIdentities,
        lessLikeGenrePenalty: feedback.genrePenalty,
      );
      expect(picks.map((p) => p.item.title), isNot(contains('Rejected')));
      expect(picks, isNotEmpty);
    });

    test('one rejection demotes the genre, two outweigh a finished seed', () {
      final seeds = [
        _seed('Action Seed'),
        _seed('Drama Seed', genres: const ['Drama']),
      ];
      final candidates = [
        ..._candidates(4, prefix: 'Act'),
        ..._candidates(4, genres: const ['Drama'], prefix: 'Dra'),
      ];
      List<BecauseYouPick> run(BecauseYouFeedback feedback) => scoreBecauseYou(
        candidates: candidates,
        seeds: seeds,
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
        hiddenIdentities: feedback.hiddenIdentities,
        lessLikeGenrePenalty: feedback.genrePenalty,
      );

      final once = BecauseYouFeedbackStore.reject(
        const BecauseYouFeedback(),
        _item('Nope', genres: const ['Action']),
      );
      final demoted = run(once);
      // Action picks survive one rejection (3 - 2 > 0) but rank
      // below every Drama pick (3).
      expect(
        demoted.first.item.title,
        startsWith('Dra'),
      );
      expect(
        demoted.where((p) => p.item.title.startsWith('Act')),
        isNotEmpty,
      );

      final twice = BecauseYouFeedbackStore.reject(
        once,
        _item('Nope Again', genres: const ['Action']),
      );
      final dropped = run(twice);
      // 3 - 4 <= 0: the genre's picks are gone, Drama remains.
      expect(
        dropped.where((p) => p.item.title.startsWith('Act')),
        isEmpty,
      );
      expect(dropped, isNotEmpty);
    });

    test('penalty keys normalize like scorer genres', () {
      final feedback = BecauseYouFeedbackStore.reject(
        const BecauseYouFeedback(),
        _item('Nope', genres: const ['  ACTION ']),
      );
      expect(feedback.genrePenalty, {'action': 2});
    });

    test('adult genre penalty never names or seeds a Kids row', () {
      // Recorded while adult was allowed; applied with adult off,
      // the penalty can only subtract — the reason still quotes
      // only the clean shared genre.
      final feedback = BecauseYouFeedbackStore.reject(
        const BecauseYouFeedback(),
        _item('Adult Nope', genres: const ['Hentai', 'Action'], isAdult: true),
      );
      final picks = scoreBecauseYou(
        candidates: _candidates(6, genres: const ['Action', 'Hentai']),
        seeds: [_seed('Seed', genres: const ['Action', 'Hentai'])],
        exclusions: BecauseYouExclusions(),
        adultAllowed: false,
        hiddenIdentities: feedback.hiddenIdentities,
        lessLikeGenrePenalty: feedback.genrePenalty,
      );
      for (final pick in picks) {
        expect(pick.reason.genres, isNot(contains('Hentai')));
        expect(pick.reason.seedTitle, 'Seed');
      }
    });
  });

  group('store persistence and session', () {
    late Directory dir;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('because_you_feedback');
      Hive.init(dir.path);
      await HomeRowsPrefs.init();
      BecauseYouFeedbackStore.clearSession();
    });

    tearDown(() async {
      BecauseYouFeedbackStore.clearSession();
      await Hive.close();
      await dir.delete(recursive: true);
    });

    test('persists per profile and never crosses profiles', () async {
      const a = ProfileId('profile-a');
      const b = ProfileId('profile-b');
      final ok = await BecauseYouFeedbackStore.record(
        a,
        BecauseYouFeedbackMode.persistent,
        _item('Rejected', malId: 7),
      );
      expect(ok, isTrue);
      final readA = BecauseYouFeedbackStore.read(
        a,
        BecauseYouFeedbackMode.persistent,
      );
      expect(readA.hiddenIdentities, contains('mal:7'));
      expect(readA.genrePenalty, {'action': 2});
      expect(
        BecauseYouFeedbackStore.read(b, BecauseYouFeedbackMode.persistent)
            .isEmpty,
        isTrue,
      );
      // Blocked read applies nothing, even where feedback exists.
      expect(
        BecauseYouFeedbackStore.read(a, BecauseYouFeedbackMode.blocked).isEmpty,
        isTrue,
      );
    });

    test('blocked record writes nothing anywhere', () async {
      const a = ProfileId('profile-a');
      final ok = await BecauseYouFeedbackStore.record(
        a,
        BecauseYouFeedbackMode.blocked,
        _item('Rejected'),
      );
      expect(ok, isFalse);
      final box = Hive.box(HomeRowsPrefs.boxName);
      expect(box.get(BecauseYouFeedbackStore.keyFor(a)), isNull);
      expect(
        BecauseYouFeedbackStore.read(a, BecauseYouFeedbackMode.sessionOnly)
            .isEmpty,
        isTrue,
      );
    });

    test('incognito record is session-only: box untouched, clear drops it',
        () async {
      const a = ProfileId('profile-a');
      final ok = await BecauseYouFeedbackStore.record(
        a,
        BecauseYouFeedbackMode.sessionOnly,
        _item('Rejected', malId: 9),
      );
      expect(ok, isTrue);
      final box = Hive.box(HomeRowsPrefs.boxName);
      expect(box.get(BecauseYouFeedbackStore.keyFor(a)), isNull);
      expect(
        BecauseYouFeedbackStore.read(a, BecauseYouFeedbackMode.sessionOnly)
            .hiddenIdentities,
        contains('mal:9'),
      );
      // And it does not leak into the persistent read.
      expect(
        BecauseYouFeedbackStore.read(a, BecauseYouFeedbackMode.persistent)
            .isEmpty,
        isTrue,
      );
      BecauseYouFeedbackStore.clearSession();
      expect(
        BecauseYouFeedbackStore.read(a, BecauseYouFeedbackMode.sessionOnly)
            .isEmpty,
        isTrue,
      );
    });

    test('corrupt stored value reads as empty, never a partial veto', () {
      expect(BecauseYouFeedbackStore.decode('junk').isEmpty, isTrue);
      expect(BecauseYouFeedbackStore.decode(null).isEmpty, isTrue);
      expect(
        BecauseYouFeedbackStore.decode({
          'hidden': 'not-a-list',
          'genres': {'action': 'lots'},
        }).isEmpty,
        isTrue,
      );
      final decoded = BecauseYouFeedbackStore.decode({
        'hidden': ['MAL:007', 42, ''],
        'genres': {'Action': 99, 'drama': -1},
      });
      expect(decoded.hiddenIdentities, {'mal:7'});
      expect(
        decoded.genrePenalty,
        {'action': BecauseYouFeedbackStore.maxPenaltyPerGenre},
      );
    });

    test('caps bound hidden identities and genre penalties', () {
      var feedback = const BecauseYouFeedback();
      for (var i = 0; i < 160; i++) {
        feedback = BecauseYouFeedbackStore.reject(
          feedback,
          _item('Title $i', malId: 1000 + i, genres: ['Genre $i']),
        );
      }
      expect(
        feedback.hiddenIdentities.length,
        lessThanOrEqualTo(BecauseYouFeedbackStore.maxHiddenIdentities),
      );
      expect(
        feedback.genrePenalty.length,
        lessThanOrEqualTo(BecauseYouFeedbackStore.maxGenres),
      );
      for (final penalty in feedback.genrePenalty.values) {
        expect(
          penalty,
          lessThanOrEqualTo(BecauseYouFeedbackStore.maxPenaltyPerGenre),
        );
      }
    });
  });
}
