import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';

void main() {
  group('siklus289 guest fromJson naive timestamp', () {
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

    test('naive created/lastActive are null, never local-time guessed', () {
      // A naive stamp's instant depends on the parsing device's
      // timezone, so the same stored record orders differently per
      // device. toJson always writes Z; strict parse refuses doubt.
      expect(
        GuestSession.fromJson(
          rec(created: '2026-01-01T00:00:00', active: '2026-01-02T00:00:00'),
        ),
        isNull,
      );
      expect(
        GuestSession.fromJson(rec(active: '2026-01-02T00:00:00.000')),
        isNull,
      );
      expect(
        GuestSession.fromJson(
          rec(created: '2026-01-02T05:00:00', active: '2026-01-02T00:00:00.000Z'),
        ),
        isNull,
        reason: 'mixed naive/Z ordering must not be timezone-laundered',
      );
    });

    test('naive terminal stamps are null', () {
      expect(
        GuestSession.fromJson(
          rec(
            state: 'upgraded',
            owner: 'owner-1',
            upgradedAt: '2026-01-03T00:00:00',
          ),
        ),
        isNull,
      );
      expect(
        GuestSession.fromJson(
          rec(state: 'discarded', discardedAt: '2026-01-03T00:00:00'),
        ),
        isNull,
      );
    });

    test('Z and offset timestamps are unchanged', () {
      final z = GuestSession.fromJson(rec());
      expect(z, isNotNull);
      expect(z!.createdAt.isUtc, isTrue);
      final offset = GuestSession.fromJson(
        rec(
          created: '2026-01-01T07:00:00+07:00',
          active: '2026-01-02T07:00:00+07:00',
        ),
      );
      expect(offset, isNotNull);
      expect(offset!.createdAt.toUtc().toIso8601String(),
          '2026-01-01T00:00:00.000Z');
      final roundTrip = GuestSession.fromJson(z.toJson());
      expect(roundTrip!.createdAt, z.createdAt);
    });
  });
}
