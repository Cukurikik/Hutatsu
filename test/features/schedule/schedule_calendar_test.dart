import 'package:flutter_test/flutter_test.dart';
import 'package:hutatsu/core/schedule/airing_service.dart';
import 'package:hutatsu/core/schedule/schedule_models.dart';
import 'package:hutatsu/features/schedule/schedule_calendar.dart';
import 'package:hutatsu/core/types/id_url_types.dart';

AiringEntry _entry(int mal, String title, DateTime airs, {int episode = 1}) =>
    AiringEntry(
      malId: MalId(mal),
      title: title,
      coverUrl: null,
      episode: episode,
      airsAtLocal: airs,
      format: 'TV',
    );

void main() {
  group('week math', () {
    test('week start is Monday for every weekday', () {
      // 2026-12-14 is a Monday; 2026-12-20 the Sunday after.
      final monday = DateTime(2026, 12, 14);
      for (var i = 0; i < 7; i++) {
        expect(
          scheduleWeekStart(monday.add(Duration(days: i, hours: 23))),
          monday,
        );
      }
      expect(scheduleWeekStart(DateTime(2026, 12, 21)), DateTime(2026, 12, 21));
    });

    test('shift and clamp stay inside the navigable window', () {
      final today = DateTime(2026, 12, 19); // Saturday
      final current = scheduleWeekStart(today);
      expect(scheduleShiftWeek(current, 1), DateTime(2026, 12, 21));
      expect(scheduleShiftWeek(current, -1), DateTime(2026, 12, 7));
      expect(
        scheduleClampWeek(scheduleShiftWeek(current, 99), today),
        scheduleShiftWeek(current, kScheduleCalendarMaxWeekOffset),
      );
      expect(
        scheduleClampWeek(scheduleShiftWeek(current, -99), today),
        scheduleShiftWeek(current, kScheduleCalendarMinWeekOffset),
      );
      expect(scheduleCanShiftWeek(current, 1, today), isTrue);
      expect(
        scheduleCanShiftWeek(
          scheduleShiftWeek(current, kScheduleCalendarMaxWeekOffset),
          1,
          today,
        ),
        isFalse,
      );
    });
  });

  group('gate', () {
    test('fails closed by default and for Kids/incognito/unloaded', () {
      expect(const ScheduleCalendarGate().mayShowTitles, isFalse);
      expect(
        const ScheduleCalendarGate(
          identityLoaded: true,
          isKids: true,
        ).mayShowTitles,
        isFalse,
      );
      expect(
        const ScheduleCalendarGate(
          identityLoaded: true,
          isKids: false,
          incognito: true,
        ).mayShowTitles,
        isFalse,
      );
      expect(
        const ScheduleCalendarGate(
          identityLoaded: false,
          isKids: false,
        ).mayShowTitles,
        isFalse,
      );
      expect(const ScheduleCalendarGate.open().mayShowTitles, isTrue);
    });
  });

  group('buildScheduleCalendarWeek', () {
    test('keeps only followed, in-week, time-sorted entries', () {
      final monday = DateTime(2026, 12, 14);
      final week = buildScheduleCalendarWeek(
        weekStart: monday,
        followed: FollowedShows(malIds: {MalId(1), MalId(2)}),
        entries: [
          _entry(1, 'Late', monday.add(const Duration(hours: 22))),
          _entry(1, 'Early', monday.add(const Duration(hours: 9))),
          _entry(9, 'Not followed', monday.add(const Duration(hours: 10))),
          _entry(2, 'Next week', monday.add(const Duration(days: 7, hours: 9))),
          _entry(2, 'Sunday', monday.add(const Duration(days: 6, hours: 20))),
        ],
      );
      expect(week.length, 7);
      expect(week.first.day, monday);
      expect(week.first.entries.map((e) => e.title), ['Early', 'Late']);
      expect(week.last.entries.map((e) => e.title), ['Sunday']);
      expect(week[1].entries, isEmpty);
    });
  });

}
