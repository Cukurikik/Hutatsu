// Calendar-day arithmetic for release schedules, in the device zone.
//
// A release schedule thinks in calendar days ("airs Tuesday", "out on
// 2026-09-04"), but [Duration] thinks in elapsed time. The two diverge
// across a daylight-saving change: adding `Duration(days: n)` to a
// local midnight lands at 01:00 once spring-forward is crossed and
// at 23:00 of the previous day once fall-back is crossed. Everywhere the schedule added a [Duration] to a
// midnight and then used the result as a day key / comparison, the
// week strip, the "Tomorrow" label, the AniList query window and the
// TMDB date filter were off by an hour — or a whole day — for users in
// DST zones, while JST/WIB (no DST) never saw it. These helpers do the
// arithmetic on the calendar components instead, so a day key is
// always local midnight of the intended date in every zone.
//
// Instants are the opposite case: an epoch/UTC airing time converted
// with [DateTime.toLocal] already lands on the right wall-clock time
// in JST, WIB and DST zones alike, and countdowns between instants
// stay elapsed-time [Duration]s. Only day boundaries go through here.

/// Local midnight of the calendar day [instant] falls on, device zone.
///
/// [instant] may be UTC or local: it is converted first, so a UTC
/// instant near midnight keys to the local day the user sees, not the
/// UTC date. (FCM `sentTime` is UTC; reading its y/m/d directly put
/// early-morning JST/WIB notifications on yesterday's date.)
DateTime localDayOf(DateTime instant) {
  final local = instant.toLocal();
  return DateTime(local.year, local.month, local.day);
}

/// [day] shifted by [days] calendar days, keeping its wall-clock time.
///
/// Unlike `day.add(Duration(days: n))` the result is the same
/// time-of-day on the target date even when a DST transition sits in
/// between, so midnight stays midnight. A wall-clock time that does
/// not exist on the target date (02:30 on spring-forward day) is
/// normalized by the [DateTime] constructor, as usual.
DateTime addCalendarDays(DateTime day, int days) {
  final local = day.toLocal();
  return DateTime(
    local.year,
    local.month,
    local.day + days,
    local.hour,
    local.minute,
    local.second,
    local.millisecond,
    local.microsecond,
  );
}

/// Whole calendar days from [from]'s local day to [to]'s local day.
///
/// Counted on UTC date components so a 23- or 25-hour local day still
/// counts as one day (tomorrow is 1, never 0 or 2).
int calendarDaysBetween(DateTime from, DateTime to) {
  final a = from.toLocal();
  final b = to.toLocal();
  return DateTime.utc(b.year, b.month, b.day)
      .difference(DateTime.utc(a.year, a.month, a.day))
      .inDays;
}

/// `yyyy-MM-dd` of the local calendar day [instant] falls on.
String localDateString(DateTime instant) {
  final local = instant.toLocal();
  return '${local.year.toString().padLeft(4, '0')}-'
      '${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')}';
}

final RegExp _isoDatePrefix = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})'
  r'(?:[T ](\d{2}):(\d{2})(?::(\d{2})(?:\.(\d+))?)?'
  r'(?:Z|[+-](\d{2}):?(\d{2}))?)?$',
);

/// Parses a feed release date into local midnight of its calendar day.
///
/// Release feeds publish a calendar date, not an instant: Simkl stamps
/// it as midnight in a US offset (`2026-09-04T00:00:00-04:00`, `-05:00`
/// once US DST ends) and TMDB as a bare `2026-09-04`. Converting that
/// midnight as an instant moves the release to the previous evening
/// for zones behind the offset (21:00 on Sep 3 in Los Angeles) and to
/// midday in JST/WIB, so the day grouping showed the wrong date west
/// of the feed's zone. A midnight (or bare-date) value therefore keeps
/// its written calendar date in every zone.
///
/// A non-midnight value is a real instant and is converted with
/// [DateTime.toLocal] as before. Null when [raw] is not a real date.
DateTime? parseReleaseCalendarDate(String raw) {
  final m = _isoDatePrefix.firstMatch(raw.trim());
  if (m == null) return null;
  final year = int.parse(m.group(1) ?? '0');
  final month = int.parse(m.group(2) ?? '0');
  final day = int.parse(m.group(3) ?? '0');
  final date = DateTime(year, month, day);
  // Reject overflow dates the constructor would roll over (2026-02-31).
  // This check covers the non-midnight path too: DateTime.tryParse
  // normalizes impossible components instead of failing (2026-02-31
  // 10:00 becomes Mar 3, month 13 becomes next January, 24:00 and
  // 10:60 roll forward, a +99:99 offset is accepted), so an untrusted
  // feed row would land on a fabricated calendar day.
  if (date.year != year || date.month != month || date.day != day) {
    return null;
  }
  final hour = m.group(4);
  if (hour == null) return date;
  final minute = m.group(5) ?? '00';
  final second = m.group(6) ?? '00';
  final fraction = m.group(7) ?? '';
  final offsetHour = m.group(8);
  final offsetMinute = m.group(9);
  if (int.parse(hour) > 23 ||
      int.parse(minute) > 59 ||
      int.parse(second) > 59 ||
      (offsetHour != null &&
          (int.parse(offsetHour) > 14 || int.parse(offsetMinute ?? '0') > 59))) {
    return null;
  }
  final isMidnight = hour == '00' &&
      minute == '00' &&
      second == '00' &&
      !fraction.contains(RegExp('[1-9]'));
  if (!isMidnight) {
    return DateTime.tryParse(raw.trim())?.toLocal();
  }
  return date;
}
