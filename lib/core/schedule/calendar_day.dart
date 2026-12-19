// Calendar-day arithmetic for the schedule (P9: DST / JST / WIB).
//
// A calendar day is not 24 hours. `day.add(Duration(days: 1))` on a local
// midnight lands at 01:00 after a spring-forward and at 23:00 the
// *previous* day after a fall-back, which silently broke the schedule in
// DST zones: week-tab day keys no longer equalled the midnight keys of
// the grouped entries (counts vanished, selection never matched, the
// fall-back tab repeated yesterday's label), "Tomorrow" never matched,
// and the AniList week window ended an hour early in autumn — dropping
// episodes airing 23:00–24:00 on the last day. JST/WIB have no DST, so
// none of this showed for the owner; it was broken for everyone else.
//
// Going through the [DateTime] constructor instead lets the platform
// resolve the wall-clock date: overflow days/months normalize, and the
// result is always local midnight of the intended calendar day.

/// Local midnight of the calendar day containing [d].
DateTime localDay(DateTime d) => DateTime(d.year, d.month, d.day);

/// Local midnight [days] calendar days after the day containing [d]
/// (negative moves backwards). Always midnight, DST or not.
DateTime addCalendarDays(DateTime d, int days) =>
    DateTime(d.year, d.month, d.day + days);

/// Whole calendar days from the day containing [from] to the day
/// containing [to]; negative when [to] is the earlier day. Computed on
/// UTC date fields so a 23/25-hour local day still counts as one.
int calendarDaysBetween(DateTime from, DateTime to) {
  final a = DateTime.utc(from.year, from.month, from.day);
  final b = DateTime.utc(to.year, to.month, to.day);
  return b.difference(a).inDays;
}
