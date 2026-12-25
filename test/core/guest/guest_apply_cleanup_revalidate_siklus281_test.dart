import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';

void main() {
  final t = DateTime.utc(2026, 12, 20);
  GuestSession session(
    String id, {
    GuestSessionState state = GuestSessionState.active,
    String? owner,
    DateTime? upgradedAt,
    DateTime? discardedAt,
    DateTime? lastActiveAt,
  }) => GuestSession(
    id: id,
    createdAt: t,
    lastActiveAt: lastActiveAt ?? t,
    state: state,
    upgradedToOwnerId: owner,
    upgradedAt: upgradedAt,
    discardedAt: discardedAt,
  );
  GuestPurgeItem item(String id, GuestPurgeReason reason) =>
      GuestPurgeItem(sessionId: id, reason: reason);

  test('mismatched or contradictory cleanup items keep the record', () {
    final cases = <(GuestSession, GuestPurgeReason)>[
      (session('guest-281a01'), GuestPurgeReason.upgraded),
      (session('guest-281a02'), GuestPurgeReason.discarded),
      (
        session('guest-281a03', owner: 'owner-1', upgradedAt: t),
        GuestPurgeReason.idleExpired,
      ),
      (
        session(
          'guest-281a04',
          state: GuestSessionState.discarded,
          discardedAt: t,
        ),
        GuestPurgeReason.upgraded,
      ),
      (
        session(
          'guest-281a05',
          state: GuestSessionState.upgraded,
          owner: 'owner-1',
          upgradedAt: t,
        ),
        GuestPurgeReason.discarded,
      ),
      (
        session(
          'guest-281a06',
          state: GuestSessionState.upgraded,
          discardedAt: t,
        ),
        GuestPurgeReason.upgraded,
      ),
      (
        session(
          'guest-281a07',
          lastActiveAt: t.subtract(const Duration(days: 1)),
        ),
        GuestPurgeReason.idleExpired,
      ),
    ];
    for (final (seeded, reason) in cases) {
      final r = GuestSessionRegistry()..start(seeded);
      expect(r.applyCleanupPlan([item(seeded.id, reason)]), 0, reason: seeded.id);
      expect(r.sessions.single.id, seeded.id);
    }
  });

  test('legitimate cleanup items still remove exactly as before', () {
    final discarded = session(
      'guest-281b01',
      state: GuestSessionState.discarded,
      discardedAt: t,
    );
    final rd = GuestSessionRegistry()..start(discarded);
    expect(
      rd.applyCleanupPlan([item(discarded.id, GuestPurgeReason.discarded)]),
      1,
    );
    expect(rd.sessions, isEmpty);

    final upgraded = session(
      'guest-281b02',
      state: GuestSessionState.upgraded,
      owner: 'owner-1',
      upgradedAt: t,
    );
    final ru = GuestSessionRegistry()..start(upgraded);
    expect(
      ru.applyCleanupPlan([item(upgraded.id, GuestPurgeReason.upgraded)]),
      1,
    );
    expect(ru.sessions, isEmpty);

    final idle = session('guest-281b03');
    final ri = GuestSessionRegistry()..start(idle);
    expect(
      ri.applyCleanupPlan([item(idle.id, GuestPurgeReason.idleExpired)]),
      1,
    );
    expect(ri.sessions, isEmpty);

    final planned = session(
      'guest-281b04',
      state: GuestSessionState.discarded,
      discardedAt: t,
    );
    final rp = GuestSessionRegistry()..start(planned);
    final plan = planGuestOrphanCleanup(
      sessions: [planned],
      now: t.add(const Duration(days: 1)),
    );
    expect(rp.applyCleanupPlan(plan), 1);
    expect(rp.sessions, isEmpty);

    final unknown = GuestSessionRegistry()..start(session('guest-281b05'));
    expect(
      unknown.applyCleanupPlan([
        item('guest-unknown', GuestPurgeReason.discarded),
      ]),
      0,
    );
    expect(unknown.sessions, hasLength(1));
  });
}
