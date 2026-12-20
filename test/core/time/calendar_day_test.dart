import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';
import 'package:hutatsu/core/schedule/coming_soon_service.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/core/time/calendar_day.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

// These assertions are written zone-agnostically (expected values are
// calendar components, not elapsed hours) and are meant to be run
// under several TZ values — America/New_York (DST), Asia/Tokyo (JST)
// and Asia/Jakarta (WIB). Under a DST zone the old Duration-based
// arithmetic failed the March/November cases; JST/WIB never showed it.
void main() {
  group('addCalendarDays', () {
    test('midnight stays midnight across spring-forward and fall-back', () {
      // US DST 2026: springs forward Mar 8, falls back Nov 1.
      expect(addCalendarDays(DateTime(2026, 3, 7), 1), DateTime(2026, 3, 8));
      expect(addCalendarDays(DateTime(2026, 3, 7), 7), DateTime(2026, 3, 14));
      expect(addCalendarDays(DateTime(2026, 10, 31), 1), DateTime(2026, 11, 1));
      expect(addCalendarDays(DateTime(2026, 10, 31), 7), DateTime(2026, 11, 7));
      // The elapsed-time version lands at 01:00 / 23:00 on these:
      // Mar 8 + 24h is Mar 9 01:00 EDT, Oct 31 + 48h is Nov 1 23:00 EST.
      expect(addCalendarDays(DateTime(2026, 3, 8), 1), DateTime(2026, 3, 9));
      expect(addCalendarDays(DateTime(2026, 10, 31), 2), DateTime(2026, 11, 2));
    });

    test('keeps wall-clock time and rolls over month/year', () {
      expect(addCalendarDays(DateTime(2026, 3, 7, 9, 30), 2),
          DateTime(2026, 3, 9, 9, 30));
      expect(addCalendarDays(DateTime(2026, 12, 31), 1), DateTime(2027, 1, 1));
      expect(addCalendarDays(DateTime(2026, 1, 1), -1), DateTime(2025, 12, 31));
    });
  });

  group('calendarDaysBetween / localDayOf / localDateString', () {
    test('a 23/25-hour day still counts as one calendar day', () {
      expect(calendarDaysBetween(DateTime(2026, 3, 7), DateTime(2026, 3, 9)), 2);
      expect(
          calendarDaysBetween(DateTime(2026, 10, 31), DateTime(2026, 11, 2)), 2);
      expect(calendarDaysBetween(DateTime(2026, 3, 9), DateTime(2026, 3, 7)), -2);
      expect(
          calendarDaysBetween(
              DateTime(2026, 3, 8, 1), DateTime(2026, 3, 8, 23)),
          0);
    });

    test('a UTC instant keys to its local day, not its UTC date', () {
      // 15:30 UTC is already Dec 20 in JST (00:30) and WIB (22:30 Dec 19
      // is 15:30 UTC same day) — whatever the zone, the key must be the
      // local calendar day at local midnight.
      final instant = DateTime.utc(2026, 12, 19, 15, 30);
      final local = instant.toLocal();
      expect(localDayOf(instant), DateTime(local.year, local.month, local.day));
      expect(localDayOf(instant).hour, 0);
      expect(
        localDateString(instant),
        '${local.year.toString().padLeft(4, '0')}-'
        '${local.month.toString().padLeft(2, '0')}-'
        '${local.day.toString().padLeft(2, '0')}',
      );
    });
  });

  group('parseReleaseCalendarDate', () {
    test('midnight with a US offset keeps its written calendar date', () {
      // EDT (-04:00) in September, EST (-05:00) after DST ends: the
      // release day is the written date in JST, WIB and US zones alike,
      // not the previous evening west of the feed zone.
      expect(parseReleaseCalendarDate('2026-09-04T00:00:00-04:00'),
          DateTime(2026, 9, 4));
      expect(parseReleaseCalendarDate('2026-12-04T00:00:00-05:00'),
          DateTime(2026, 12, 4));
      expect(parseReleaseCalendarDate('2026-03-08T00:00:00-05:00'),
          DateTime(2026, 3, 8));
      expect(parseReleaseCalendarDate('2026-09-04'), DateTime(2026, 9, 4));
      expect(parseReleaseCalendarDate('2026-09-04T00:00:00Z'),
          DateTime(2026, 9, 4));
    });

    test('a non-midnight value is an instant and converts to local', () {
      final parsed = parseReleaseCalendarDate('2026-09-20T01:00:00Z');
      expect(parsed, isNotNull);
      expect(parsed!.millisecondsSinceEpoch,
          DateTime.utc(2026, 9, 20, 1).millisecondsSinceEpoch);
      expect(parsed.isUtc, isFalse);
    });

    test('rejects garbage and overflow dates', () {
      expect(parseReleaseCalendarDate(''), isNull);
      expect(parseReleaseCalendarDate('not a date'), isNull);
      expect(parseReleaseCalendarDate('2026-02-31'), isNull);
      expect(parseReleaseCalendarDate('2026-13-01T00:00:00-04:00'), isNull);
    });
  });

  group('schedule integration', () {
    test('weekWindowUtc ends at local midnight +7 calendar days', () {
      for (final now in [DateTime(2026, 3, 7, 15), DateTime(2026, 10, 31, 15)]) {
        final w = weekWindowUtc(now);
        final start =
            DateTime.fromMillisecondsSinceEpoch(w.startSec * 1000).toLocal();
        final end =
            DateTime.fromMillisecondsSinceEpoch(w.endSec * 1000).toLocal();
        expect(start, DateTime(now.year, now.month, now.day));
        expect(end, addCalendarDays(start, 7));
        expect(end.hour, 0);
        // 167h spring-forward week, 169h fall-back, 168h in JST/WIB/UTC.
        expect(w.endSec - w.startSec,
            inInclusiveRange(167 * 3600, 169 * 3600));
      }
    });

    test('Simkl rows group on their written release day', () {
      final out = parseSimklCalendar([
        {
          'title': 'Winter Show',
          'poster': null,
          'date': '2026-12-04T00:00:00-05:00',
          'ids': {'tmdb': '42'},
          'episode': {'season': 1, 'episode': 3},
        },
      ], isTv: true);
      expect(out.single.releaseDate, DateTime(2026, 12, 4));
      expect(groupSoonByLocalDay(out).keys.single, DateTime(2026, 12, 4));
      // Still upcoming on the evening of its release day, gone the next.
      expect(onlyUpcoming(out, DateTime(2026, 12, 4, 23, 59)), hasLength(1));
      expect(onlyUpcoming(out, DateTime(2026, 12, 5)), isEmpty);
    });

    test('airing entries group by the local day of the instant', () {
      final airsUtc = DateTime.utc(2026, 12, 19, 16);
      final entry = AiringEntry(
        malId: MalId(1),
        title: 't',
        coverUrl: null,
        episode: 1,
        airsAtLocal: airsUtc,
        format: 'TV',
      );
      expect(groupByLocalDay([entry]).keys.single, localDayOf(airsUtc));
    });
  });
}
