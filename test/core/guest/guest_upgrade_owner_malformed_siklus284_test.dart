import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';

void main() {
  final t0 = DateTime.utc(2026, 1, 1);

  GuestSessionRegistry registry() {
    final r = GuestSessionRegistry();
    expect(
      r.start(
        GuestSession(id: 'guest-0001', createdAt: t0, lastActiveAt: t0),
      ),
      GuestDenial.ok,
    );
    return r;
  }

  GuestSession upgraded(String owner) => GuestSession(
    id: 'guest-0001',
    createdAt: t0,
    lastActiveAt: t0,
    state: GuestSessionState.upgraded,
    upgradedToOwnerId: owner,
    upgradedAt: t0,
  );

  const malformed = [
    ' owner-1 ',
    'owner-1\n',
    'own\ter-1',
    'a::b',
    'p:evil',
    '__device_guest__',
    '',
    '  ',
  ];

  test('upgrade refuses a malformed owner, valid owner unchanged', () {
    for (final owner in malformed) {
      final r = registry();
      expect(
        r.upgrade('guest-0001', ownerId: owner, now: t0),
        GuestDenial.blankOwner,
        reason: 'owner ${owner.codeUnits}',
      );
      expect(r.active?.id, 'guest-0001');
      // The real owner is not locked out by a phantom claim.
      expect(
        r.upgrade('guest-0001', ownerId: 'owner-1', now: t0),
        GuestDenial.ok,
      );
      expect(
        r.upgrade('guest-0001', ownerId: 'owner-1', now: t0),
        GuestDenial.ok,
      );
      expect(
        r.upgrade('guest-0001', ownerId: 'owner-2', now: t0),
        GuestDenial.alreadyUpgradedToOther,
      );
    }
  });

  test('malformed owner is contradictory on every other surface', () {
    for (final owner in malformed.where((o) => o.trim().isNotEmpty)) {
      final s = upgraded(owner);
      // Strict parse refuses it.
      expect(GuestSession.fromJson(s.toJson()), isNull, reason: owner);
      // Cleanup never purges on doubt.
      expect(
        planGuestOrphanCleanup(sessions: [s], now: t0),
        isEmpty,
        reason: owner,
      );
      final r = GuestSessionRegistry()..start(s);
      expect(
        r.applyCleanupPlan(const [
          GuestPurgeItem(
            sessionId: 'guest-0001',
            reason: GuestPurgeReason.upgraded,
          ),
        ]),
        0,
        reason: owner,
      );
      // Not idempotent-ok for the same malformed owner either.
      expect(
        r.upgrade('guest-0001', ownerId: owner, now: t0),
        isNot(GuestDenial.ok),
        reason: owner,
      );
      expect(r.sessions.single.upgradedToOwnerId, owner);
    }
    // Control: a valid upgraded record round-trips and purges.
    final good = upgraded('owner-1');
    expect(GuestSession.fromJson(good.toJson())?.upgradedToOwnerId, 'owner-1');
    expect(
      planGuestOrphanCleanup(sessions: [good], now: t0).single.reason,
      GuestPurgeReason.upgraded,
    );
    final r = GuestSessionRegistry()..start(good);
    expect(
      r.upgrade('guest-0001', ownerId: 'owner-1', now: t0),
      GuestDenial.ok,
    );
    expect(
      r.applyCleanupPlan(const [
        GuestPurgeItem(
          sessionId: 'guest-0001',
          reason: GuestPurgeReason.upgraded,
        ),
      ]),
      1,
    );
  });
}
