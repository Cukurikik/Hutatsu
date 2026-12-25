import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/models/release_schedule.dart';

void main() {
  group('siklus291 release schedule negative offset bound', () {
    test('impossible negative offsets are unknown', () {
      for (final zone in ['-12:01', '-13:00', '-13:30', '-14:00']) {
        expect(
          ReleaseSchedule.parseIsoStrict('2026-01-01T00:00:00$zone'),
          isNull,
          reason: zone,
        );
      }
    });

    test('boundary and ordinary offsets are unchanged', () {
      expect(
        ReleaseSchedule.parseIsoStrict('2026-01-01T00:00:00-12:00'),
        DateTime.utc(2026, 1, 1, 12),
      );
      expect(
        ReleaseSchedule.parseIsoStrict('2026-01-01T00:00:00+14:00'),
        DateTime.utc(2025, 12, 31, 10),
      );
      expect(
        ReleaseSchedule.parseIsoStrict('2026-01-01T00:00:00+09:00'),
        DateTime.utc(2025, 12, 31, 15),
      );
      expect(
        ReleaseSchedule.parseIsoStrict('2026-01-01T00:00:00Z'),
        DateTime.utc(2026, 1, 1),
      );
    });

    test('impossible positive offsets stay unknown', () {
      for (final zone in ['+14:01', '+15:00', '+09:60', '-09:60']) {
        expect(
          ReleaseSchedule.parseIsoStrict('2026-01-01T00:00:00$zone'),
          isNull,
          reason: zone,
        );
      }
    });
  });
}
