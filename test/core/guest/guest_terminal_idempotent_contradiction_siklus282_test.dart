import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';

void main() {
  final t0 = DateTime.utc(2026, 1, 1);
  DateTime d(int days) => t0.add(Duration(days: days));

  GuestSession session(
    GuestSessionState state, {
    String? owner,
    DateTime? upgradedAt,
    DateTime? discardedAt,
    DateTime? createdAt,
    DateTime? lastActiveAt,
  }) => GuestSession(
    id: 'guest-282-pin',
    createdAt: createdAt ?? t0,
    lastActiveAt: lastActiveAt ?? d(1),
    state: state,
    upgradedToOwnerId: owner,
    upgradedAt: upgradedAt,
    discardedAt: discardedAt,
  );

  test('contradictory terminal records are not idempotent-ok', () {
    final upgradedDoubtful = <GuestSession>[
      session(GuestSessionState.upgraded,
          owner: 'owner-a', upgradedAt: d(2), discardedAt: d(3)),
      session(GuestSessionState.upgraded,
          owner: 'owner-a', createdAt: d(5), lastActiveAt: t0),
      session(GuestSessionState.upgraded, owner: 'owner-a', upgradedAt: t0),
    ];
    for (final s in upgradedDoubtful) {
      final r = GuestSessionRegistry()..start(s);
      expect(
        r.upgrade(s.id, ownerId: 'owner-a', now: d(7)),
        GuestDenial.notActive,
      );
      expect(r.sessions.single.state, GuestSessionState.upgraded);
      expect(r.sessions.single.discardedAt, s.discardedAt);
    }

    final discardedDoubtful = <GuestSession>[
      session(GuestSessionState.discarded,
          owner: 'owner-a', upgradedAt: d(2), discardedAt: d(3)),
      session(GuestSessionState.discarded,
          createdAt: d(5), lastActiveAt: t0, discardedAt: d(6)),
      session(GuestSessionState.discarded, discardedAt: t0),
    ];
    for (final s in discardedDoubtful) {
      final r = GuestSessionRegistry()..start(s);
      expect(r.discard(s.id, now: d(7)), GuestDenial.notActive);
      expect(r.sessions.single.state, GuestSessionState.discarded);
      expect(r.sessions.single.discardedAt, s.discardedAt);
    }
  });

  test('consistent terminal records stay idempotent exactly as before', () {
    final upgraded = session(GuestSessionState.upgraded,
        owner: 'owner-a', upgradedAt: d(2));
    final r1 = GuestSessionRegistry()..start(upgraded);
    expect(r1.upgrade(upgraded.id, ownerId: 'owner-a', now: d(4)),
        GuestDenial.ok);
    expect(r1.upgrade(upgraded.id, ownerId: 'owner-b', now: d(4)),
        GuestDenial.alreadyUpgradedToOther);

    final discarded =
        session(GuestSessionState.discarded, discardedAt: d(2));
    final r2 = GuestSessionRegistry()..start(discarded);
    expect(r2.discard(discarded.id, now: d(4)), GuestDenial.ok);
    expect(r2.sessions.single.discardedAt, d(2));
  });
}
