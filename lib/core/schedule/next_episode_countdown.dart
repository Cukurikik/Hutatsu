import 'schedule_models.dart';

/// D7 release countdown + next-episode calendar widget (homescreen).
///
/// In-app countdown already exists on the schedule tab; what was missing
/// is the homescreen answer to "what airs next for a show I follow, and
/// how long until then" without opening the app.
///
/// Privacy rules (fail-closed, homescreen is a public surface):
/// * Incognito on, or identity not loaded for the current user, clears
///   the widget outright — no episode, no instant, no title.
/// * A title reaches the homescreen ONLY after an explicit per-identity
///   opt-in (default off). Without it the snapshot is generic: episode
///   number + air instant, never a title, so nothing sensitive can sit
///   on a lock/home screen by default.
/// * Candidates come from the AniList airing feed, whose parser already
///   drops adult entries; a candidate still never carries a source id,
///   cover, or deep-link identity to the widget.

/// One upcoming episode that could fill the widget.
class NextReleaseCandidate {
  const NextReleaseCandidate({
    required this.title,
    required this.episode,
    required this.airsAt,
  });

  factory NextReleaseCandidate.fromAiringEntry(AiringEntry entry) =>
      NextReleaseCandidate(
        title: entry.title,
        episode: entry.episode,
        airsAt: entry.airsAtLocal,
      );

  final String title;
  final int episode;
  final DateTime airsAt;
}

/// The nearest still-upcoming release, or null when none qualifies.
///
/// An instant exactly at [now] counts as released, not upcoming, and an
/// unknown episode number (< 1) never fills the widget. Ties break
/// deterministically (episode, then title) so refreshes are stable.
NextReleaseCandidate? pickNextRelease(
  Iterable<NextReleaseCandidate> candidates,
  DateTime now,
) {
  NextReleaseCandidate? best;
  for (final c in candidates) {
    if (c.episode < 1) continue;
    if (!c.airsAt.isAfter(now)) continue;
    if (best == null ||
        c.airsAt.isBefore(best.airsAt) ||
        (c.airsAt.isAtSameMomentAs(best.airsAt) &&
            (c.episode < best.episode ||
                (c.episode == best.episode &&
                    c.title.compareTo(best.title) < 0)))) {
      best = c;
    }
  }
  return best;
}

/// A title safe for a homescreen: control characters stripped, whitespace
/// collapsed, length capped. Null when nothing printable remains.
String? sanitizeWidgetTitle(String? raw) {
  if (raw == null) return null;
  final cleaned = raw
      .replaceAll(RegExp(r'[\u0000-\u001F\u007F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  if (cleaned.isEmpty) return null;
  return cleaned.length <= 80 ? cleaned : cleaned.substring(0, 80).trim();
}

/// Countdown text for [airsAt] seen from [now], minutes rounded UP so a
/// future episode never reads "in 0m". Mirrors the native widget label.
String countdownLabel({required DateTime airsAt, required DateTime now}) {
  final diff = airsAt.difference(now);
  if (diff <= Duration.zero) return 'Airing now';
  final minutes = (diff.inSeconds + 59) ~/ 60;
  if (minutes < 60) return 'in ${minutes}m';
  final hours = minutes ~/ 60;
  if (hours < 24) return 'in ${hours}h ${minutes % 60}m';
  return 'in ${hours ~/ 24}d ${hours % 24}h';
}

enum NextEpisodeWidgetKind { clear, empty, generic, titled }

/// What the homescreen widget may show. [clear] and [empty] carry no
/// episode data at all; [generic] carries episode + instant only.
class NextEpisodeWidgetSnapshot {
  const NextEpisodeWidgetSnapshot._(
    this.kind, {
    this.title,
    this.episode,
    this.airsAt,
  });

  static const clear = NextEpisodeWidgetSnapshot._(
    NextEpisodeWidgetKind.clear,
  );
  static const empty = NextEpisodeWidgetSnapshot._(
    NextEpisodeWidgetKind.empty,
  );

  final NextEpisodeWidgetKind kind;
  final String? title;
  final int? episode;
  final DateTime? airsAt;

  /// Channel payload. The instant rides as a string: epoch milliseconds
  /// overflow a 32-bit int, and a string parses identically everywhere.
  Map<String, Object?> get payload => {
    'kind': kind.name,
    if (title != null) 'title': title,
    if (episode != null) 'episode': episode,
    if (airsAt != null) 'airsAtMs': '${airsAt!.millisecondsSinceEpoch}',
  };

  String get signature => payload.toString();
}

/// Applies the privacy gate to [candidate]. Blocked (incognito /
/// identity not loaded) always wins over having something to show.
NextEpisodeWidgetSnapshot nextEpisodeSnapshot({
  required NextReleaseCandidate? candidate,
  required bool incognito,
  required bool identityLoaded,
  required bool showTitleOptIn,
}) {
  if (incognito || !identityLoaded) return NextEpisodeWidgetSnapshot.clear;
  if (candidate == null || candidate.episode < 1) {
    return NextEpisodeWidgetSnapshot.empty;
  }
  final title = showTitleOptIn ? sanitizeWidgetTitle(candidate.title) : null;
  if (title == null) {
    return NextEpisodeWidgetSnapshot._(
      NextEpisodeWidgetKind.generic,
      episode: candidate.episode,
      airsAt: candidate.airsAt,
    );
  }
  return NextEpisodeWidgetSnapshot._(
    NextEpisodeWidgetKind.titled,
    title: title,
    episode: candidate.episode,
    airsAt: candidate.airsAt,
  );
}
