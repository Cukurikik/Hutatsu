import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';

void main() {
  Map<String, Object?> base() => {
    'id': 'guest-0001',
    'createdAt': '2026-12-18T00:00:00.000Z',
    'lastActiveAt': '2026-12-20T00:00:00.000Z',
    'state': 'active',
    'upgradedToOwnerId': null,
    'upgradedAt': null,
    'discardedAt': null,
  };

  test('fromJson refuses state contradicting terminal fields', () {
    final activeOwner = base()..['upgradedToOwnerId'] = 'owner-1';
    expect(GuestSession.fromJson(activeOwner), isNull);
    final activeUpgradedAt = base()
      ..['upgradedAt'] = '2026-12-20T01:00:00.000Z';
    expect(GuestSession.fromJson(activeUpgradedAt), isNull);
    final activeDiscardedAt = base()
      ..['discardedAt'] = '2026-12-20T01:00:00.000Z';
    expect(GuestSession.fromJson(activeDiscardedAt), isNull);
    final upgradedDiscarded = base()
      ..['state'] = 'upgraded'
      ..['upgradedToOwnerId'] = 'owner-1'
      ..['discardedAt'] = '2026-12-20T02:00:00.000Z';
    expect(GuestSession.fromJson(upgradedDiscarded), isNull);
    final discardedOwner = base()
      ..['state'] = 'discarded'
      ..['upgradedToOwnerId'] = 'owner-1';
    expect(GuestSession.fromJson(discardedOwner), isNull);
    final discardedUpgradedAt = base()
      ..['state'] = 'discarded'
      ..['upgradedAt'] = '2026-12-20T01:00:00.000Z';
    expect(GuestSession.fromJson(discardedUpgradedAt), isNull);
    final ownerNotString = base()..['upgradedToOwnerId'] = 123;
    expect(GuestSession.fromJson(ownerNotString), isNull);
  });

  test('consistent records parse, terminal stamp before activity refused', () {
    expect(GuestSession.fromJson(base())?.state, GuestSessionState.active);
    // Upgraded/discarded without a stamp stay accepted: the existing
    // round-trip contract pins upgraded with no upgradedAt.
    final upgradedNoStamp = base()
      ..['state'] = 'upgraded'
      ..['upgradedToOwnerId'] = 'owner-1';
    expect(
      GuestSession.fromJson(upgradedNoStamp)?.state,
      GuestSessionState.upgraded,
    );
    final discardedNoStamp = base()..['state'] = 'discarded';
    expect(
      GuestSession.fromJson(discardedNoStamp)?.state,
      GuestSessionState.discarded,
    );
    final upgradedExact = base()
      ..['state'] = 'upgraded'
      ..['upgradedToOwnerId'] = 'owner-1'
      ..['upgradedAt'] = '2026-12-20T00:00:00.000Z';
    expect(GuestSession.fromJson(upgradedExact), isNotNull);
    final upgradedEarly = base()
      ..['state'] = 'upgraded'
      ..['upgradedToOwnerId'] = 'owner-1'
      ..['upgradedAt'] = '2026-12-19T23:59:59.000Z';
    expect(GuestSession.fromJson(upgradedEarly), isNull);
    final discardedEarly = base()
      ..['state'] = 'discarded'
      ..['discardedAt'] = '2026-12-19T00:00:00.000Z';
    expect(GuestSession.fromJson(discardedEarly), isNull);
  });
}
