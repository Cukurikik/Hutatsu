/// Alert digest planning (audit B9): many new-episode/chapter
/// alerts from one sweep become ONE digest notification instead
/// of a tray full of singles.
///
/// Pure planner — it decides what may be shown, the caller shows
/// it. The gates are fail-closed and evaluated here so no caller
/// can soften them:
///
///  * only the active profile's alerts are ever digested; another
///    profile's alerts are suppressed and counted, never titled;
///  * incognito suppresses the digest entirely (session-only:
///    nothing about what was found is announced or persisted by
///    this planner);
///  * adult alerts are dropped when adult is not allowed (Kids /
///    adult metadata off), not merely retitled;
///  * a redacted alert (lock-screen policy) or any alert under
///    Kids carries a generic title, never the show's name;
///  * duplicates (same show + number, e.g. two devices/sweeps)
///    collapse, the list is capped, and the overflow count is
///    reported honestly instead of silently truncated.
library;

import '../types/id_url_types.dart';
import 'inbox_log.dart';

/// One alert candidate for a digest.
final class DigestAlert {
  const DigestAlert({
    required this.profileId,
    required this.title,
    required this.number,
    required this.atMs,
    this.reading = false,
    this.isAdult = false,
    this.redactTitle = false,
    this.sourceKey = '',
  });

  final ProfileId profileId;
  final String title;

  /// Episode/chapter number that is new.
  final int number;
  final int atMs;
  final bool reading;
  final bool isAdult;

  /// Lock-screen redaction decided by the caller (NSFW source not
  /// proven safe): the digest line must be generic.
  final bool redactTitle;

  /// The subscription identity (sourceId|url) this alert belongs
  /// to, when the caller knows it. Two different subscriptions
  /// can share a display title and reach the same count (a
  /// remake, the same show on two sources); title-only dedupe
  /// collapsed them into one digest line and undercounted the
  /// total. Empty (callers without an identity) keeps the old
  /// title dedupe exactly.
  final String sourceKey;

  // Dedupe on the title as displayed (sanitized, siklus137):
  // alerts differing only by bidi/control/whitespace spoofing
  // are the same show line, not two identical digest rows.
  // The sourceKey side gets the same discipline (siklus190):
  // canonicalised (trim, control/bidi/zero-width stripped,
  // internal spaces kept exact, whitespace-only folds to the
  // empty no-identity key) and every string component is
  // length-prefixed, so a '|' inside a key or a title can
  // never make two different subscriptions share one key.
  String get dedupeKey {
    final key = sourceKey
        .replaceAll(
          RegExp(
            r'[\x00-\x1f\x7f\u00ad\u034f\u061c\u180e'
            r'\u200b-\u200f\u202a-\u202e\u2060\u2066-\u206f'
            r'\ufff9-\ufffb]',
          ),
          '',
        )
        .trim();
    final shown = InboxLog.sanitize(title).toLowerCase();
    return '${profileId.toString().length}:$profileId|'
        '${key.length}:$key|${shown.length}:$shown|'
        '$number|$reading';
  }
}

/// The gate a digest is planned under, read at emit time so a
/// profile switch mid-sweep is honoured.
final class DigestPolicy {
  const DigestPolicy({
    required this.activeProfileId,
    required this.adultAllowed,
    this.isKids = false,
    this.incognito = false,
    this.maxItems = 5,
  });

  final ProfileId activeProfileId;

  /// False under Kids or with adult metadata off.
  final bool adultAllowed;
  final bool isKids;
  final bool incognito;

  /// Most lines one digest names; the rest become [DigestPlan.overflow].
  final int maxItems;
}

/// One line of a planned digest, already gate-safe to display.
final class DigestLine {
  const DigestLine({
    required this.title,
    required this.number,
    required this.reading,
  });

  /// Display title: the show's name, or a generic label when
  /// redacted / under Kids.
  final String title;
  final int number;
  final bool reading;
}

/// The planned digest. [lines] empty means "show nothing" — the
/// counts still say why, for logs/tests, without naming titles.
final class DigestPlan {
  const DigestPlan({
    required this.lines,
    required this.overflow,
    required this.suppressedOtherProfile,
    required this.suppressedAdult,
    required this.suppressedIncognito,
  });

  final List<DigestLine> lines;

  /// Gate-safe alerts beyond the cap, counted not named.
  final int overflow;

  /// Alerts belonging to a different profile (never titled here).
  final int suppressedOtherProfile;

  /// Adult alerts dropped because adult is not allowed.
  final int suppressedAdult;

  /// Alerts suppressed because incognito is on.
  final int suppressedIncognito;

  bool get isEmpty => lines.isEmpty && overflow == 0;

  /// Total gate-safe new items the digest represents.
  int get total => lines.length + overflow;
}

/// Plan one digest from [alerts] under [policy]. Newest first.
DigestPlan planAlertDigest(List<DigestAlert> alerts, DigestPolicy policy) {
  if (policy.incognito) {
    return DigestPlan(
      lines: const [],
      overflow: 0,
      suppressedOtherProfile: 0,
      suppressedAdult: 0,
      suppressedIncognito: alerts.length,
    );
  }
  var otherProfile = 0;
  var adult = 0;
  // Duplicates (same show + number from two sweeps/devices) merge
  // fail-closed instead of first-wins: a later duplicate may carry
  // the stricter verdict (redacted title, adult) or the newer time,
  // and dropping it would leak the title or misorder the digest.
  final merged = <String, DigestAlert>{};
  for (final alert in alerts) {
    if (alert.profileId != policy.activeProfileId) {
      otherProfile++;
      continue;
    }
    final prior = merged[alert.dedupeKey];
    if (prior == null) {
      merged[alert.dedupeKey] = alert;
      continue;
    }
    final newest = alert.atMs >= prior.atMs ? alert : prior;
    merged[alert.dedupeKey] = DigestAlert(
      profileId: prior.profileId,
      title: prior.title,
      number: prior.number,
      atMs: newest.atMs,
      reading: prior.reading,
      isAdult: prior.isAdult || alert.isAdult,
      redactTitle: prior.redactTitle || alert.redactTitle,
      sourceKey: prior.sourceKey,
    );
  }
  final kept = <DigestAlert>[];
  for (final alert in merged.values) {
    if (alert.isAdult && !policy.adultAllowed) {
      adult++;
      continue;
    }
    kept.add(alert);
  }
  kept.sort((a, b) {
    final byTime = b.atMs.compareTo(a.atMs);
    if (byTime != 0) return byTime;
    final byTitle = InboxLog.sanitize(
      a.title,
    ).toLowerCase().compareTo(InboxLog.sanitize(b.title).toLowerCase());
    return byTitle != 0 ? byTitle : b.number.compareTo(a.number);
  });
  final cap = policy.maxItems < 0 ? 0 : policy.maxItems;
  final shown = kept.take(cap).toList();
  return DigestPlan(
    lines: List.unmodifiable([
      for (final alert in shown)
        DigestLine(
          // Source titles are untrusted display text: strip
          // control/bidi/zero-width spoofing (same contract as
          // InboxLog rows) instead of trim-only, and a title that
          // sanitizes to nothing falls back to the generic label.
          title: _lineTitle(alert, policy),
          number: alert.number,
          reading: alert.reading,
        ),
    ]),
    overflow: kept.length - shown.length,
    suppressedOtherProfile: otherProfile,
    suppressedAdult: adult,
    suppressedIncognito: 0,
  );
}

String _lineTitle(DigestAlert alert, DigestPolicy policy) {
  if (alert.redactTitle || policy.isKids) {
    return alert.reading ? 'New chapter' : 'New episode';
  }
  final clean = InboxLog.sanitize(alert.title);
  if (clean.isEmpty) return alert.reading ? 'New chapter' : 'New episode';
  return clean;
}
