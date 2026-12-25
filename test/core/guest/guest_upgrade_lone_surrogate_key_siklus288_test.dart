import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('siklus288 guest upgrade lone surrogate keys', () {
    GuestUpgradePlan plan(
      List<String> keys, {
      List<String> existing = const [],
    }) => planGuestUpgrade(
      guestLegacyKeys: keys,
      existingTargetLegacyKeys: existing,
      targetProfileId: const ProfileId('profile-a'),
    );

    test('lone surrogate keys are skipped unsafe, never moved', () {
      final p = plan(['a\uD800', 'x\uDC00', 'y\uD83D', 'history']);
      expect(p.moves.map((m) => m.legacyKey), ['history']);
      expect(p.skippedUnsafe, hasLength(3));
      expect(p.collisionsKeptAccount, isEmpty);
    });

    test('lone surrogate cannot overwrite an existing replacement key', () {
      // utf8.encode folds a lone surrogate to U+FFFD, so moving it
      // would land on the account key 'a\uFFFD' at the byte level.
      final p = plan(['a\uD800'], existing: ['a\uFFFD']);
      expect(p.moves, isEmpty);
      expect(p.skippedUnsafe, ['a\uD800']);
    });

    test('replacement key collides with an existing lone surrogate key', () {
      final p = plan(['a\uFFFD', 'history'], existing: ['a\uD800']);
      expect(p.moves.map((m) => m.legacyKey), ['history']);
      expect(p.collisionsKeptAccount, ['a\uFFFD']);
      expect(p.skippedUnsafe, isEmpty);
    });

    test('paired surrogates and valid unicode still move unchanged', () {
      final p = plan(['a\uD83D\uDE00', 'judul \u65e5\u672c', ' padded ']);
      expect(p.moves, hasLength(3));
      expect(p.skippedUnsafe, isEmpty);
      expect(p.collisionsKeptAccount, isEmpty);
    });
  });
}
