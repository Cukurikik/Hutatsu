import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';

void main() {
  final t = DateTime.utc(2026, 1, 10);
  GuestSession s({
    String id = 'guest-27801',
    GuestSessionState state = GuestSessionState.active,
    String? owner,
    DateTime? up,
    DateTime? disc,
    DateTime? created,
    DateTime? last,
  }) => GuestSession(
    id: id,
    createdAt: created ?? t,
    lastActiveAt: last ?? t,
    state: state,
    upgradedToOwnerId: owner,
    upgradedAt: up,
    discardedAt: disc,
  );

  test('contradictory active sessions get no capability', () {
    final bad = <GuestSession>[
      s(owner: 'owner-1'),
      s(owner: ''),
      s(up: t),
      s(disc: t),
      s(created: t.add(const Duration(days: 1))),
      s(id: 'x'),
    ];
    for (final sess in bad) {
      for (final cap in GuestCapability.values) {
        expect(
          GuestSessionPolicy.allows(sess, cap),
          isFalse,
          reason: '${sess.id} owner=${sess.upgradedToOwnerId} '
              'up=${sess.upgradedAt} disc=${sess.discardedAt} cap=$cap',
        );
      }
    }
  });

  test('consistent active session keeps capabilities, terminal none', () {
    for (final cap in GuestCapability.values) {
      expect(GuestSessionPolicy.allows(s(), cap), isTrue);
      expect(
        GuestSessionPolicy.allows(
          s(state: GuestSessionState.upgraded, owner: 'owner-1', up: t),
          cap,
        ),
        isFalse,
      );
      expect(
        GuestSessionPolicy.allows(
          s(state: GuestSessionState.discarded, disc: t),
          cap,
        ),
        isFalse,
      );
      expect(GuestSessionPolicy.allows(null, cap), isFalse);
    }
  });
}
