import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/guest/guest_session.dart';

void main() {
  group('siklus290 guest fromJson negative offset bound', () {
    Map<String, Object?> rec({
      String created = '2026-01-01T00:00:00.000Z',
      String active = '2026-01-02T00:00:00.000Z',
      String state = 'active',
      Object? owner,
      Object? upgradedAt,
      Object? discardedAt,
    }) =>
        {
          'id': 'guest-1234',
          'createdAt': created,
          'lastActiveAt': active,
          'state': state,
          'upgradedToOwnerId': owner,
          'upgradedAt': upgradedAt,
          'discardedAt': discardedAt,
        };

    test('impossible negative offsets are null, never laundered', () {
      // Real UTC offsets run -12:00..+14:00. The old symmetric
      // hour>14 check accepted -12:01..-14:00, shifting the instant
      // (and ordering/idle purge) by an offset no device can have.
      for (final off in ['-12:01', '-13:00', '-13:30', '-14:00']) {
        expect(
          GuestSession.fromJson(
            rec(
              created: '2026-01-01T00:00:00$off',
              active: '2026-01-02T00:00:00$off',
            ),
          ),
          isNull,
          reason: 'offset $off does not exist',
        );
      }
      expect(
        GuestSession.fromJson(rec(active: '2026-01-02T00:00:00-14:00')),
        isNull,
      );
    });

    test('impossible negative terminal stamps are null', () {
      expect(
        GuestSession.fromJson(
          rec(
            state: 'upgraded',
            owner: 'owner-1',
            upgradedAt: '2026-01-03T00:00:00-13:00',
          ),
        ),
        isNull,
      );
      expect(
        GuestSession.fromJson(
          rec(state: 'discarded', discardedAt: '2026-01-03T00:00:00-14:00'),
        ),
        isNull,
      );
    });

    test('boundary and ordinary offsets are unchanged', () {
      final min = GuestSession.fromJson(
        rec(
          created: '2026-01-01T00:00:00-12:00',
          active: '2026-01-02T00:00:00-12:00',
        ),
      );
      expect(min, isNotNull);
      expect(min!.createdAt.toUtc().toIso8601String(),
          '2026-01-01T12:00:00.000Z');
      final max = GuestSession.fromJson(
        rec(
          created: '2026-01-01T00:00:00+14:00',
          active: '2026-01-02T00:00:00+14:00',
        ),
      );
      expect(max, isNotNull);
      expect(max!.createdAt.toUtc().toIso8601String(),
          '2025-12-31T10:00:00.000Z');
      final z = GuestSession.fromJson(rec());
      expect(z, isNotNull);
      final roundTrip = GuestSession.fromJson(z!.toJson());
      expect(roundTrip!.createdAt, z.createdAt);
    });
  });
}
