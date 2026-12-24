import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/time/calendar_day.dart';

void main() {
  group('jarum167 parseReleaseCalendarDate fail-closed', () {
    test('impossible non-midnight dates are null, not normalized', () {
      expect(parseReleaseCalendarDate('2026-02-31T10:00:00Z'), isNull);
      expect(parseReleaseCalendarDate('2026-13-01T10:00:00Z'), isNull);
      expect(parseReleaseCalendarDate('2026-09-00T10:00:00'), isNull);
      expect(parseReleaseCalendarDate('2026-09-04T24:00:00'), isNull);
      expect(parseReleaseCalendarDate('2026-09-04T10:60:00'), isNull);
      expect(parseReleaseCalendarDate('2026-09-04T10:00:60'), isNull);
      expect(parseReleaseCalendarDate('2026-09-04T10:00:00+99:99'), isNull);
    });

    test('fractional second after midnight is an instant, not midnight', () {
      final parsed = parseReleaseCalendarDate('2026-09-04T00:00:00.500Z');
      expect(parsed, isNotNull);
      expect(parsed!.toUtc().millisecond, 500);
    });

    test('valid values unchanged', () {
      expect(parseReleaseCalendarDate('2026-09-04'), DateTime(2026, 9, 4));
      expect(parseReleaseCalendarDate('2026-09-04T00:00:00-04:00'),
          DateTime(2026, 9, 4));
      expect(parseReleaseCalendarDate('2026-09-20T01:00:00Z'),
          DateTime.utc(2026, 9, 20, 1).toLocal());
      expect(parseReleaseCalendarDate('2026-02-28T23:59:59+14:00'),
          DateTime.parse('2026-02-28T23:59:59+14:00').toLocal());
    });
  });
}
