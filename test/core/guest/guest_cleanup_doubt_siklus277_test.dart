import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';

void main() {
  final now = DateTime.utc(2026, 12, 25);

  GuestSession session(
    String id, {
    GuestSessionState state = GuestSessionState.active,
    String? owner,
    DateTime? upgradedAt,
    DateTime? discardedAt,
    DateTime? createdAt,
    DateTime? lastActiveAt,
  }) => GuestSession(
    id: id,
    createdAt: createdAt ?? DateTime.utc(2026, 1, 1),
    lastActiveAt: lastActiveAt ?? DateTime.utc(2026, 2, 1),
    state: state,
    upgradedToOwnerId: owner,
    upgradedAt: upgradedAt,
    discardedAt: discardedAt,
  );

  test('malformed or contradictory sessions are kept, never purged', () {
    final plan = planGuestOrphanCleanup(
      now: now,
      sessions: [
        session('guest-0001', owner: 'owner-1', upgradedAt: DateTime.utc(2026, 3, 1)),
        session('guest-0002', state: GuestSessionState.upgraded, upgradedAt: DateTime.utc(2026, 3, 1)),
        session('guest-0003', state: GuestSessionState.upgraded, owner: '   ', upgradedAt: DateTime.utc(2026, 3, 1)),
        session('guest-0004', state: GuestSessionState.upgraded, owner: 'owner-1', upgradedAt: DateTime.utc(2026, 3, 1), discardedAt: DateTime.utc(2026, 3, 2)),
        session('guest-0005', state: GuestSessionState.discarded, owner: 'owner-1', upgradedAt: DateTime.utc(2026, 3, 1), discardedAt: DateTime.utc(2026, 3, 2)),
        session('guest-0006', createdAt: DateTime.utc(2026, 6, 1)),
        session('guest-0007', state: GuestSessionState.discarded, discardedAt: DateTime.utc(2026, 1, 15)),
        session('guest-0008', state: GuestSessionState.upgraded, owner: 'owner-1', upgradedAt: DateTime.utc(2026, 1, 15)),
        session('x', state: GuestSessionState.discarded, discardedAt: DateTime.utc(2026, 3, 1)),
      ],
    );
    expect(plan, isEmpty);
  });

  test('consistent sessions purge as before, duplicate id planned once', () {
    final discarded = session(
      'guest-1001',
      state: GuestSessionState.discarded,
      discardedAt: DateTime.utc(2026, 3, 1),
    );
    final plan = planGuestOrphanCleanup(
      now: now,
      sessions: [
        discarded,
        discarded,
        session('guest-1002'),
        session('guest-1003', state: GuestSessionState.upgraded, owner: 'owner-1'),
        session('guest-1004', state: GuestSessionState.discarded),
      ],
    );
    expect(plan.map((p) => p.sessionId), [
      'guest-1001',
      'guest-1002',
      'guest-1003',
      'guest-1004',
    ]);
  });
}
