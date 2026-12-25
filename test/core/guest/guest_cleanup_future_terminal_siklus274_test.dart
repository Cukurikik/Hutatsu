import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';

void main() {
  final now = DateTime.utc(2026, 12, 25);

  GuestSession session(
    String id,
    GuestSessionState state, {
    DateTime? upgradedAt,
    DateTime? discardedAt,
  }) => GuestSession(
    id: id,
    createdAt: now.subtract(const Duration(days: 10)),
    lastActiveAt: now.subtract(const Duration(days: 1)),
    state: state,
    upgradedToOwnerId: state == GuestSessionState.upgraded ? 'owner-1' : null,
    upgradedAt: upgradedAt,
    discardedAt: discardedAt,
  );

  test('future terminal stamps are kept, never planned for purge', () {
    final plan = planGuestOrphanCleanup(
      now: now,
      sessions: [
        session(
          'guest-upfuture',
          GuestSessionState.upgraded,
          upgradedAt: now.add(const Duration(seconds: 1)),
        ),
        session(
          'guest-discfuture',
          GuestSessionState.discarded,
          discardedAt: now.add(const Duration(days: 1)),
        ),
      ],
    );
    expect(plan, isEmpty);
  });

  test('past, exact-now and missing terminal stamps purge as before', () {
    final plan = planGuestOrphanCleanup(
      now: now,
      sessions: [
        session(
          'guest-uppast01',
          GuestSessionState.upgraded,
          upgradedAt: now.subtract(const Duration(hours: 1)),
        ),
        session(
          'guest-discnow1',
          GuestSessionState.discarded,
          discardedAt: now,
        ),
        session('guest-upnone01', GuestSessionState.upgraded),
        session('guest-discnone', GuestSessionState.discarded),
      ],
    );
    expect(
      plan.map((p) => p.sessionId),
      containsAll([
        'guest-uppast01',
        'guest-discnow1',
        'guest-upnone01',
        'guest-discnone',
      ]),
    );
    expect(plan, hasLength(4));
  });
}
