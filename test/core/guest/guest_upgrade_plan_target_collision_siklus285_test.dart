import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';
import 'package:hutatsu/core/profiles/profile_scope.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

void main() {
  group('siklus285 guest upgrade plan target collision', () {
    // 130 chars passes the legacy-key cap, but 260 UTF-8 bytes makes
    // profileScopedKey hash it, so its target is the scoped form of
    // the literal 'h:<md5>' key an account may already hold.
    final big = 'é' * 130;
    final hashed = 'h:${md5.convert(utf8.encode(big))}';
    const target = ProfileId('owner-1');

    test('hash-form collision keeps the account value, never overwrites', () {
      final plan = planGuestUpgrade(
        guestLegacyKeys: [big],
        existingTargetLegacyKeys: [hashed],
        targetProfileId: target,
      );
      expect(plan.moves, isEmpty);
      expect(plan.collisionsKeptAccount, [big]);
      expect(plan.skippedUnsafe, isEmpty);
    });

    test('two guest keys minting one target plan only the first move', () {
      final plan = planGuestUpgrade(
        guestLegacyKeys: [big, hashed],
        existingTargetLegacyKeys: const [],
        targetProfileId: target,
      );
      expect(plan.moves, hasLength(1));
      expect(plan.moves.single.legacyKey, big);
      expect(plan.moves.single.targetKey,
          profileScopedKey(target, hashed));
      expect(plan.skippedUnsafe, [hashed]);
      expect(plan.collisionsKeptAccount, isEmpty);
    });

    test('default target refuses a key over the 255-byte Hive limit', () {
      final plan = planGuestUpgrade(
        guestLegacyKeys: [big, 'history'],
        existingTargetLegacyKeys: const [],
        targetProfileId: kDefaultProfileId,
      );
      expect(plan.moves.map((m) => m.legacyKey), ['history']);
      expect(plan.moves.single.targetKey, 'history');
      expect(plan.skippedUnsafe, [big]);
    });

    test('ordinary keys and name collisions are unchanged', () {
      final plan = planGuestUpgrade(
        guestLegacyKeys: const ['history', 'favorites'],
        existingTargetLegacyKeys: const ['favorites'],
        targetProfileId: target,
      );
      expect(plan.moves.single.targetKey, 'p:owner-1::history');
      expect(plan.collisionsKeptAccount, ['favorites']);
      expect(plan.skippedUnsafe, isEmpty);
    });
  });
}
