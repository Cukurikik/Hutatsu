import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';

void main() {
  final created = DateTime.utc(2026, 12, 20);
  final lastActive = DateTime.utc(2026, 12, 22);

  GuestSession session(String id) =>
      GuestSession(id: id, createdAt: created, lastActiveAt: lastActive);

  test('upgrade and discard refuse a clock before last activity', () {
    final up = GuestSessionRegistry()..start(session('guest-up0001'));
    expect(
      up.upgrade(
        'guest-up0001',
        ownerId: 'owner-1',
        now: DateTime.utc(2026, 12, 19),
      ),
      GuestDenial.notActive,
    );
    expect(up.active?.id, 'guest-up0001');
    expect(up.sessions.single.upgradedAt, isNull);
    expect(up.sessions.single.upgradedToOwnerId, isNull);

    final disc = GuestSessionRegistry()..start(session('guest-disc01'));
    expect(
      disc.discard('guest-disc01', now: DateTime.utc(2026, 12, 21)),
      GuestDenial.notActive,
    );
    expect(disc.active?.id, 'guest-disc01');
    expect(disc.sessions.single.discardedAt, isNull);
  });

  test('exact and forward terminal stamps still succeed idempotently', () {
    final up = GuestSessionRegistry()..start(session('guest-up0002'));
    expect(
      up.upgrade('guest-up0002', ownerId: 'owner-1', now: lastActive),
      GuestDenial.ok,
    );
    expect(up.sessions.single.upgradedAt, lastActive);
    expect(
      up.upgrade(
        'guest-up0002',
        ownerId: 'owner-1',
        now: DateTime.utc(2026, 12, 19),
      ),
      GuestDenial.ok,
    );

    final later = DateTime.utc(2026, 12, 23);
    final disc = GuestSessionRegistry()..start(session('guest-disc02'));
    expect(disc.discard('guest-disc02', now: later), GuestDenial.ok);
    expect(disc.sessions.single.discardedAt, later);
    expect(
      disc.discard('guest-disc02', now: DateTime.utc(2026, 12, 19)),
      GuestDenial.ok,
    );
  });
}
