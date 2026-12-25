import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';

void main() {
  final now = DateTime.utc(2026, 12, 25, 1);
  GuestSession session({
    String? owner,
    DateTime? upgradedAt,
    DateTime? discardedAt,
    DateTime? createdAt,
    DateTime? lastActiveAt,
  }) => GuestSession(
    id: 'guest-0001',
    createdAt: createdAt ?? now.subtract(const Duration(days: 2)),
    lastActiveAt: lastActiveAt ?? now,
    upgradedToOwnerId: owner,
    upgradedAt: upgradedAt,
    discardedAt: discardedAt,
  );

  test('contradictory active sessions cannot be upgraded or re-claimed', () {
    for (final seeded in [
      session(owner: 'owner-1'),
      session(owner: 'owner-2'),
      session(upgradedAt: now),
      session(discardedAt: now),
      session(
        createdAt: now,
        lastActiveAt: now.subtract(const Duration(days: 1)),
      ),
    ]) {
      final r = GuestSessionRegistry()..start(seeded);
      expect(
        r.upgrade('guest-0001', ownerId: 'owner-2', now: now),
        GuestDenial.notActive,
        reason: 'owner=${seeded.upgradedToOwnerId} '
            'upgradedAt=${seeded.upgradedAt} '
            'discardedAt=${seeded.discardedAt}',
      );
      // The record is untouched: still active, owner never overwritten.
      expect(r.active?.state, GuestSessionState.active);
      expect(r.active?.upgradedToOwnerId, seeded.upgradedToOwnerId);
      expect(r.active?.upgradedAt, seeded.upgradedAt);
      expect(r.active?.discardedAt, seeded.discardedAt);
    }
  });

  test('consistent active session upgrades and stays idempotent', () {
    final r = GuestSessionRegistry()..start(session());
    expect(
      r.upgrade('guest-0001', ownerId: 'owner-1', now: now),
      GuestDenial.ok,
    );
    expect(
      r.upgrade('guest-0001', ownerId: 'owner-1', now: now),
      GuestDenial.ok,
    );
    expect(
      r.upgrade('guest-0001', ownerId: 'owner-2', now: now),
      GuestDenial.alreadyUpgradedToOther,
    );
    expect(r.sessions.single.upgradedToOwnerId, 'owner-1');
    expect(GuestSession.fromJson(r.sessions.single.toJson()), isNotNull);
  });
}
