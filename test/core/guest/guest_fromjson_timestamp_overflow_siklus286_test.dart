import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';

void main() {
  group('siklus286 guest fromJson timestamp overflow', () {
    Map<String, Object?> rec({
      String created = '2026-01-01T00:00:00.000Z',
      String active = '2026-01-02T00:00:00.000Z',
      String state = 'active',
      Object? owner,
      Object? upgradedAt,
      Object? discardedAt,
    }) => {
      'id': 'guest-1234',
      'createdAt': created,
      'lastActiveAt': active,
      'state': state,
      'upgradedToOwnerId': owner,
      'upgradedAt': upgradedAt,
      'discardedAt': discardedAt,
    };

    test('impossible calendar dates are null, never normalized', () {
      // DateTime.tryParse rolls 2026-02-30 forward to 2026-03-02;
      // a strict parse must refuse the record instead of guessing.
      expect(
        GuestSession.fromJson(
          rec(created: '2026-02-30T00:00:00.000Z', active: '2026-03-05T00:00:00.000Z'),
        ),
        isNull,
      );
      expect(
        GuestSession.fromJson(
          rec(created: '2026-02-29T00:00:00.000Z', active: '2026-03-05T00:00:00.000Z'),
        ),
        isNull,
        reason: '2026 is not a leap year',
      );
      expect(
        GuestSession.fromJson(rec(active: '2026-04-31T00:00:00.000Z')),
        isNull,
      );
      expect(
        GuestSession.fromJson(rec(created: '2026-13-01T00:00:00.000Z')),
        isNull,
      );
      expect(
        GuestSession.fromJson(rec(created: '2026-01-00T00:00:00.000Z')),
        isNull,
      );
    });

    test('impossible clock times are null, never normalized', () {
      expect(
        GuestSession.fromJson(
          rec(created: '2026-01-01T25:00:00.000Z', active: '2026-01-03T00:00:00.000Z'),
        ),
        isNull,
      );
      expect(
        GuestSession.fromJson(rec(active: '2026-01-02T00:60:00.000Z')),
        isNull,
      );
      expect(
        GuestSession.fromJson(rec(active: '2026-01-02T00:00:60.000Z')),
        isNull,
      );
    });

    test('overflow terminal stamp cannot launder past lastActive', () {
      // 2026-02-30 does not exist; normalized to 2026-03-02 it would
      // sit after lastActive 2026-03-01 and pass the rolled-back
      // terminal-stamp refusal.
      expect(
        GuestSession.fromJson(
          rec(
            created: '2026-02-01T00:00:00.000Z',
            active: '2026-03-01T00:00:00.000Z',
            state: 'upgraded',
            owner: 'owner-1',
            upgradedAt: '2026-02-30T00:00:00.000Z',
          ),
        ),
        isNull,
      );
      expect(
        GuestSession.fromJson(
          rec(
            created: '2026-02-01T00:00:00.000Z',
            active: '2026-03-01T00:00:00.000Z',
            state: 'discarded',
            discardedAt: '2026-02-30T00:00:00.000Z',
          ),
        ),
        isNull,
      );
    });

    test('valid timestamps are unchanged', () {
      final leap = GuestSession.fromJson(
        rec(created: '2024-02-29T23:59:59.999999Z', active: '2024-03-01T00:00:00.000Z'),
      );
      expect(leap, isNotNull);
      expect(leap!.createdAt.toIso8601String(), '2024-02-29T23:59:59.999999Z');
      final offset = GuestSession.fromJson(
        rec(created: '2026-01-01T07:00:00.000+07:00', active: '2026-01-02T07:00:00.000+07:00'),
      );
      expect(offset, isNotNull);
      expect(offset!.createdAt.toUtc().toIso8601String(), '2026-01-01T00:00:00.000Z');
      final roundTrip = GuestSession.fromJson(leap.toJson());
      expect(roundTrip!.createdAt, leap.createdAt);
    });
  });
}
