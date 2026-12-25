import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';

void main() {
  final now = DateTime.utc(2026, 12, 25, 1);
  final later = now.add(const Duration(hours: 1));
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

  test('contradictory active sessions cannot be touched or discarded', () {
    for (final seeded in [
      session(owner: 'owner-1'),
      session(upgradedAt: now),
      session(discardedAt: now),
      session(
        createdAt: now,
        lastActiveAt: now.subtract(const Duration(days: 1)),
      ),
    ]) {
      final rt = GuestSessionRegistry()..start(seeded);
      expect(
        rt.touch('guest-0001', later),
        GuestDenial.notActive,
        reason: 'owner=${seeded.upgradedToOwnerId} '
            'upgradedAt=${seeded.upgradedAt} '
            'discardedAt=${seeded.discardedAt}',
      );
      // Untouched: a rolled-back record is never laundered into a
      // consistent active session that allows() would accept.
      expect(rt.sessions.single.lastActiveAt, seeded.lastActiveAt);
      expect(
        GuestSessionPolicy.allows(
          rt.sessions.single,
          GuestCapability.playMedia,
        ),
        isFalse,
      );

      final rd = GuestSessionRegistry()..start(seeded);
      expect(
        rd.discard('guest-0001', now: later),
        GuestDenial.notActive,
        reason: 'owner=${seeded.upgradedToOwnerId} '
            'upgradedAt=${seeded.upgradedAt} '
            'discardedAt=${seeded.discardedAt}',
      );
      // Untouched: no discarded+owner/upgradedAt record fromJson
      // refuses, and an attached discardedAt is never overwritten.
      expect(rd.sessions.single.state, GuestSessionState.active);
      expect(rd.sessions.single.upgradedToOwnerId, seeded.upgradedToOwnerId);
      expect(rd.sessions.single.upgradedAt, seeded.upgradedAt);
      expect(rd.sessions.single.discardedAt, seeded.discardedAt);
    }
  });

  test('consistent active session touches and discards idempotently', () {
    final r = GuestSessionRegistry()..start(session());
    expect(r.touch('guest-0001', later), GuestDenial.ok);
    expect(r.sessions.single.lastActiveAt, later);
    expect(r.discard('guest-0001', now: later), GuestDenial.ok);
    expect(r.discard('guest-0001', now: later), GuestDenial.ok);
    expect(r.touch('guest-0001', later), GuestDenial.notActive);
    expect(GuestSession.fromJson(r.sessions.single.toJson()), isNotNull);

    final u = GuestSessionRegistry()..start(session());
    expect(
      u.upgrade('guest-0001', ownerId: 'owner-1', now: now),
      GuestDenial.ok,
    );
    expect(u.discard('guest-0001', now: later), GuestDenial.notActive);
    expect(u.touch('guest-0001', later), GuestDenial.notActive);
  });
}
