import '../../core/schedule/airing_service.dart' show FollowedShows;
import '../../core/schedule/schedule_models.dart';

/// How the Schedule tab lays out its episodes: the existing day list, or
/// the UX12 weekly calendar of followed episodes.
enum ScheduleViewMode { list, calendar }

/// Privacy gate for the weekly calendar.
///
/// The calendar is a personal view — it names the shows this profile
/// follows and when their episodes land — so it fails closed: titles are
/// only shown for a loaded, non-Kids identity with incognito off. The
/// default constructor is the closed state, so a caller that cannot prove
/// the identity (store not registered yet, first frame before load) gets
/// the hidden placeholder instead of a flash of followed titles.
class ScheduleCalendarGate {
  const ScheduleCalendarGate({
    this.identityLoaded = false,
    this.isKids = true,
    this.incognito = false,
  });

  /// The fully-open gate, for tests and proven-safe callers only.
  const ScheduleCalendarGate.open()
    : identityLoaded = true,
      isKids = false,
      incognito = false;

  final bool identityLoaded;
  final bool isKids;
  final bool incognito;

  bool get mayShowTitles => identityLoaded && !isKids && !incognito;

  @override
  bool operator ==(Object other) =>
      other is ScheduleCalendarGate &&
      other.identityLoaded == identityLoaded &&
      other.isKids == isKids &&
      other.incognito == incognito;

  @override
  int get hashCode => Object.hash(identityLoaded, isKids, incognito);
}

/// Local midnight of [day].
DateTime scheduleDayOf(DateTime day) => DateTime(day.year, day.month, day.day);

/// Monday (local midnight) of the week containing [day].
///
/// Computed through UTC calendar arithmetic so a daylight-saving jump
/// inside the week cannot shift the result off midnight.
DateTime scheduleWeekStart(DateTime day) {
  final d = scheduleDayOf(day);
  final utc = DateTime.utc(d.year, d.month, d.day);
  final monday = utc.subtract(Duration(days: utc.weekday - DateTime.monday));
  return DateTime(monday.year, monday.month, monday.day);
}

/// The seven local days of the week starting at [weekStart] (a Monday).
List<DateTime> scheduleWeekDays(DateTime weekStart) {
  final start = scheduleWeekStart(weekStart);
  return [
    for (var i = 0; i < 7; i++)
      DateTime(start.year, start.month, start.day + i),
  ];
}

/// [weekStart] moved by [weeks] whole weeks (negative goes back).
DateTime scheduleShiftWeek(DateTime weekStart, int weeks) {
  final start = scheduleWeekStart(weekStart);
  return DateTime(start.year, start.month, start.day + 7 * weeks);
}

/// How far week navigation may stray from the current week. AniList
/// airing data is only meaningful near the present; the bounds keep the
/// calendar from paging into empty years and hammering the API.
const int kScheduleCalendarMinWeekOffset = -4;
const int kScheduleCalendarMaxWeekOffset = 8;

/// Clamps [weekStart] into the navigable window around [today]'s week.
DateTime scheduleClampWeek(DateTime weekStart, DateTime today) {
  final current = scheduleWeekStart(today);
  final min = scheduleShiftWeek(current, kScheduleCalendarMinWeekOffset);
  final max = scheduleShiftWeek(current, kScheduleCalendarMaxWeekOffset);
  final wanted = scheduleWeekStart(weekStart);
  if (wanted.isBefore(min)) return min;
  if (wanted.isAfter(max)) return max;
  return wanted;
}

/// Whether [weekStart] can move one more week in [direction] (-1/+1)
/// without leaving the navigable window around [today].
bool scheduleCanShiftWeek(DateTime weekStart, int direction, DateTime today) {
  final target = scheduleShiftWeek(weekStart, direction);
  return scheduleClampWeek(target, today) == target;
}

/// One day column of the weekly calendar.
class ScheduleCalendarDay {
  const ScheduleCalendarDay({required this.day, required this.entries});

  final DateTime day;

  /// Followed episodes airing this day, time-sorted.
  final List<AiringEntry> entries;
}

/// Builds the seven day columns for [weekStart] from [entries], keeping
/// only episodes [followed] matches. Entries outside the week are
/// dropped; each day is sorted by air time, then title, then episode —
/// the same order the day list uses.
List<ScheduleCalendarDay> buildScheduleCalendarWeek({
  required DateTime weekStart,
  required List<AiringEntry> entries,
  required FollowedShows followed,
}) {
  final days = scheduleWeekDays(weekStart);
  final byDay = <DateTime, List<AiringEntry>>{
    for (final day in days) day: <AiringEntry>[],
  };
  for (final entry in entries) {
    if (!followed.matches(entry)) continue;
    final bucket = byDay[scheduleDayOf(entry.airsAtLocal)];
    if (bucket == null) continue;
    bucket.add(entry);
  }
  for (final bucket in byDay.values) {
    bucket.sort((a, b) {
      final byTime = a.airsAtLocal.compareTo(b.airsAtLocal);
      if (byTime != 0) return byTime;
      final byTitle = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      if (byTitle != 0) return byTitle;
      return a.episode.compareTo(b.episode);
    });
  }
  return [
    for (final day in days)
      ScheduleCalendarDay(day: day, entries: List.unmodifiable(byDay[day]!)),
  ];
}
