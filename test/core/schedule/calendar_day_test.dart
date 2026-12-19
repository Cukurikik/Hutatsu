import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';
import 'package:hutatsu/core/schedule/calendar_day.dart';

void main() {
  group('calendar day arithmetic (P9)', () {
    test('addCalendarDays always lands on local midnight', () {
      // US DST 2026: spring-forward Mar 8, fall-back Nov 1. In a DST zone
      // Duration(days:) arithmetic lands at 01:00 / 23:00-previous-day;
      // in JST/WIB/UTC these still pin the midnight invariant.
      for (final start in [
        DateTime(2026, 3, 7),
        DateTime(2026, 3, 8),
        DateTime(2026, 10, 31),
        DateTime(2026, 11, 1),
      ]) {
        for (var i = 0; i < 7; i++) {
          final d = addCalendarDays(start, i);
          expect(d.hour, 0, reason: '$start + $i -> $d');
          expect(d.minute, 0);
          expect(d.day, start.day + i > 31 ? d.day : start.day + i,
              reason: 'calendar date must advance by $i');
        }
      }
    });

    test('consecutive calendar days are distinct and ordered', () {
      final days = [
        for (var i = 0; i < 7; i++) addCalendarDays(DateTime(2026, 10, 30), i)
      ];
      expect(days.toSet(), hasLength(7));
      for (var i = 1; i < 7; i++) {
        expect(days[i].isAfter(days[i - 1]), isTrue);
        expect(calendarDaysBetween(days[i - 1], days[i]), 1);
      }
    });

    test('month/year overflow normalizes', () {
      expect(addCalendarDays(DateTime(2026, 12, 30), 3), DateTime(2027, 1, 2));
      expect(addCalendarDays(DateTime(2026, 1, 1), -1), DateTime(2025, 12, 31));
      expect(addCalendarDays(DateTime(2026, 2, 28), 42), DateTime(2026, 4, 11));
    });

    test('calendarDaysBetween ignores time of day and DST day length', () {
      expect(
          calendarDaysBetween(
              DateTime(2026, 3, 7, 23, 30), DateTime(2026, 3, 9, 0, 30)),
          2);
      expect(
          calendarDaysBetween(DateTime(2026, 11, 2), DateTime(2026, 10, 31)),
          -2);
      expect(calendarDaysBetween(DateTime(2026, 6, 1, 12), DateTime(2026, 6, 1, 23)), 0);
    });

    test('localDay strips time to midnight', () {
      expect(localDay(DateTime(2026, 6, 1, 23, 59)), DateTime(2026, 6, 1));
    });

    test('weekWindowUtc spans exactly 7 calendar days, midnight to midnight',
        () {
      for (final now in [
        DateTime(2026, 3, 7, 15), // spring-forward inside the window (US)
        DateTime(2026, 10, 30, 15), // fall-back inside the window (US)
        DateTime(2026, 6, 1, 15),
      ]) {
        final w = weekWindowUtc(now);
        final start = DateTime.fromMillisecondsSinceEpoch(w.startSec * 1000);
        final end = DateTime.fromMillisecondsSinceEpoch(w.endSec * 1000);
        expect(start, localDay(now));
        expect(end, addCalendarDays(now, 7),
            reason: 'window must end at local midnight 7 calendar days on, '
                'not 168h later (autumn would drop 23:00-24:00 episodes)');
        expect(end.hour, 0);
      }
    });
  });
}
