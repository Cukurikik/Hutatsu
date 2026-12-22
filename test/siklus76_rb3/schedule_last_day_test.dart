import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/features/schedule/schedule_screen.dart';

// Pin for the week strip's lastDay (RB3 siklus76).
//
// The loaded schedule covers today..today+6 calendar days, so lastDay
// must be local midnight of the sixth calendar day after today. The
// old `today.add(Duration(days: 6))` adds 144 elapsed hours instead:
// across the America/New_York fall-back (2026-11-01, a 25-hour day)
// that lands at 23:00 on day +5, so day +6 fell outside the
// TableCalendar range/clamp and vanished from the strip. Across the
// spring-forward (2026-03-08, a 23-hour day) it lands at 01:00 on
// day +6, no longer the midnight key the grouped counts use.
//
// These expectations hold in any zone, but they only distinguish
// calendar arithmetic from Duration arithmetic under a DST zone:
//   TZ=America/New_York flutter test test/siklus76_rb3/
void main() {
  group('scheduleLastDay', () {
    test('fall-back week: last day is midnight of day +6', () {
      // 2026-10-29 + 6 calendar days = 2026-11-04; the 2026-11-01
      // fall-back sits inside this week in America/New_York.
      expect(scheduleLastDay(DateTime(2026, 10, 29)), DateTime(2026, 11, 4));
    });

    test('spring-forward week: last day is midnight of day +6', () {
      // 2026-03-05 + 6 calendar days = 2026-03-11; the 2026-03-08
      // spring-forward sits inside this week in America/New_York.
      expect(scheduleLastDay(DateTime(2026, 3, 5)), DateTime(2026, 3, 11));
    });

    test('ordinary week and month/year rollover stay calendar-exact', () {
      expect(scheduleLastDay(DateTime(2026, 12, 22)), DateTime(2026, 12, 28));
      expect(scheduleLastDay(DateTime(2026, 12, 30)), DateTime(2027, 1, 5));
    });

    test('time of day in the input does not leak into lastDay', () {
      expect(
        scheduleLastDay(DateTime(2026, 10, 29, 15, 30)),
        DateTime(2026, 11, 4),
      );
    });
  });
}
