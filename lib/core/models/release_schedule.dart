/// Honest next-release schedule for a Detail title.
///
/// A schedule is only ever [ReleaseSchedule.known] when a metadata source
/// actually published an instant AND named itself as the provenance.
/// Anything else — a derived weekly guess, a date with no time or zone, a
/// legacy cache entry with no source — is unknown, and the UI must say so
/// instead of inventing a countdown. Instants are stored and compared in
/// UTC; only display converts to the device zone, so DST changes and zone
/// travel can never move the release itself.
enum ReleaseScheduleState { unknown, upcoming, released }

class ReleaseSchedule {
  const ReleaseSchedule._({
    this.episode,
    this.airsAtUtc,
    this.source,
    this.fetchedAtUtc,
  });

  const ReleaseSchedule.unknown() : this._();

  /// Episode/chapter number the instant belongs to (known schedules only).
  final int? episode;

  /// The release instant, always UTC when present.
  final DateTime? airsAtUtc;

  /// Provenance label the source published under (e.g. `AniList`).
  final String? source;

  /// When the schedule was fetched, UTC. Null means freshness is unknown.
  final DateTime? fetchedAtUtc;

  bool get isKnown => episode != null && airsAtUtc != null && source != null;

  /// Builds a schedule from raw detail fields, failing closed to unknown
  /// on anything implausible: no episode, no instant, no provenance, or an
  /// instant outside a sane catalogue range.
  factory ReleaseSchedule.fromFields({
    required int? episode,
    required DateTime? airsAt,
    required String? source,
    DateTime? fetchedAt,
  }) {
    final label = source?.trim() ?? '';
    if (episode == null || episode < 1 || episode > 99999) {
      return const ReleaseSchedule.unknown();
    }
    if (airsAt == null || label.isEmpty || label.length > 40) {
      return const ReleaseSchedule.unknown();
    }
    final utc = airsAt.toUtc();
    if (utc.year < 2000 || utc.year > 2100) {
      return const ReleaseSchedule.unknown();
    }
    return ReleaseSchedule._(
      episode: episode,
      airsAtUtc: utc,
      source: label,
      fetchedAtUtc: fetchedAt?.toUtc(),
    );
  }

  /// Strict epoch-seconds parse (the AniList `airingAt` contract). Only a
  /// JSON integer is an instant; a string or a double is a different
  /// contract and is treated as unknown rather than coerced.
  static DateTime? parseEpochSeconds(Object? raw) {
    if (raw is! int) return null;
    // 2000-01-01 .. 2100-01-01 UTC.
    if (raw < 946684800 || raw > 4102444800) return null;
    return DateTime.fromMillisecondsSinceEpoch(raw * 1000, isUtc: true);
  }

  static final _isoStrict = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})'
    r'(?::(\d{2})(?:\.(\d{1,6}))?)?'
    r'(Z|[+-]\d{2}:\d{2})$',
  );

  /// Strict ISO-8601 parse. An explicit zone (`Z` or `±hh:mm`) is
  /// mandatory: a naive or date-only value (TMDB's `air_date`, for one)
  /// names a calendar day, not an instant, and silently reading it as
  /// device-local would fabricate a release time. Invalid components
  /// (Feb 30, hour 24, offset outside -12:00..+14:00) are unknown,
  /// never normalised.
  static DateTime? parseIsoStrict(Object? raw) {
    if (raw is! String) return null;
    final m = _isoStrict.firstMatch(raw.trim());
    if (m == null) return null;
    int part(int i) => int.parse(m.group(i)!);
    final year = part(1), month = part(2), day = part(3);
    final hour = part(4), minute = part(5);
    final second = m.group(6) == null ? 0 : part(6);
    final micros = m.group(7) == null
        ? 0
        : int.parse(m.group(7)!.padRight(6, '0'));
    if (year < 2000 || year > 2100) return null;
    if (month < 1 || month > 12 || hour > 23 || minute > 59 || second > 59) {
      return null;
    }
    final leap = year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);
    const daysInMonth = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
    final maxDay = month == 2 && leap ? 29 : daysInMonth[month - 1];
    if (day < 1 || day > maxDay) return null;
    var offset = Duration.zero;
    final zone = m.group(8)!;
    if (zone != 'Z') {
      final oh = int.parse(zone.substring(1, 3));
      final om = int.parse(zone.substring(4, 6));
      if (om > 59) return null;
      // Real UTC offsets run -12:00..+14:00, so the bound is
      // sign-aware: a symmetric hour check laundered impossible
      // negative offsets (-12:01..-14:00) into a shifted instant.
      final totalMinutes = oh * 60 + om;
      if (zone.startsWith('+') && totalMinutes > 14 * 60) return null;
      if (zone.startsWith('-') && totalMinutes > 12 * 60) return null;
      offset = Duration(hours: oh, minutes: om);
      if (zone.startsWith('-')) offset = -offset;
    }
    return DateTime.utc(
      year, month, day, hour, minute, second, 0, micros,
    ).subtract(offset);
  }

  ReleaseScheduleState stateAt(DateTime now) {
    final at = airsAtUtc;
    if (!isKnown || at == null) return ReleaseScheduleState.unknown;
    return now.toUtc().isBefore(at)
        ? ReleaseScheduleState.upcoming
        : ReleaseScheduleState.released;
  }

  /// Time until release, from absolute instants. Never negative: a
  /// schedule in the past is `released`, not a negative countdown.
  Duration remainingAt(DateTime now) {
    final at = airsAtUtc;
    if (at == null) return Duration.zero;
    final diff = at.difference(now.toUtc());
    return diff.isNegative ? Duration.zero : diff;
  }

  /// Countdown split for display. Minutes round UP so "59 seconds left"
  /// never reads as zero while the episode is still unreleased.
  ({int days, int hours, int minutes}) countdownPartsAt(DateTime now) {
    final totalMinutes = (remainingAt(now).inSeconds + 59) ~/ 60;
    return (
      days: totalMinutes ~/ 1440,
      hours: (totalMinutes % 1440) ~/ 60,
      minutes: totalMinutes % 60,
    );
  }

  /// Freshness is unknown when the fetch instant was not recorded.
  bool get freshnessUnknown => isKnown && fetchedAtUtc == null;

  /// Stale when fetched over a day ago, or stamped implausibly in the
  /// future (device clock moved) — either way the UI must not present the
  /// instant as freshly confirmed.
  bool isStaleAt(DateTime now) {
    final fetched = fetchedAtUtc;
    if (!isKnown || fetched == null) return false;
    final n = now.toUtc();
    return n.difference(fetched) > const Duration(hours: 24) ||
        fetched.difference(n) > const Duration(minutes: 5);
  }
}

/// Fail-closed privacy gate for showing a schedule and for subscribing to
/// its local notification. No age or adult-toggle leg: the age gate is
/// deleted, so an adult title is treated exactly like any other title
/// except that its schedule stays behind the identity/incognito privacy
/// gate (signed-in, loaded profile, incognito off). Subscribing always
/// needs that same gate, because the subscription is stored per
/// account+profile. The fields stay separate so the UI can tell a guest
/// (sign in first) from incognito/unloaded (say nothing).
class ReleaseGate {
  const ReleaseGate({
    required this.signedIn,
    required this.profileLoaded,
    required this.incognito,
    required this.isAdult,
  });

  final bool signedIn;
  final bool profileLoaded;
  final bool incognito;
  final bool isAdult;

  bool get _identityOpen => signedIn && profileLoaded && !incognito;

  bool get canShow => !isAdult || _identityOpen;

  bool get canSubscribe => _identityOpen;
}

/// The title a local release notification may carry. An adult title is
/// never named outside the app — the notification can surface on a lock
/// screen or under a different profile than the one that subscribed — so
/// it gets the caller's generic wording instead.
String releaseNotificationTitle({
  required String title,
  required bool isAdult,
  required String generic,
}) => isAdult || title.trim().isEmpty ? generic : title.trim();

/// Stable 31-bit notification id for one account+profile+title opt-in, so
/// rescheduling replaces and unsubscribing cancels exactly that alert.
/// FNV-1a over the identity string; collisions only ever replace another
/// release alert, never another feature's notification (ids are offset
/// into a range this feature owns).
int releaseNotificationId(String identity) {
  var hash = 0x811c9dc5;
  for (final unit in identity.codeUnits) {
    hash ^= unit;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  return 0x40000000 + (hash % 0x3fffffff);
}
