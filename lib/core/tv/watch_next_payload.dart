/// Watch Next / Leanback channel payload builder (Audit Skills C8).
///
/// The launcher home screen is a shared surface: anyone holding the
/// remote sees it. So publishing is opt-in per profile and gated
/// fail-closed — identity not yet loaded, a Kids profile, incognito
/// or a missing opt-in all publish *nothing*, and adult or
/// adult-unknown titles never publish at all, whatever the in-app
/// 18+ toggle says. Titles are sanitised (control/bidi characters
/// stripped, length capped) and links are allowlisted, because a
/// provider-supplied title must not be able to spoof the launcher
/// row or smuggle a foreign deep link onto it.
library;

import '../profiles/profile_scope.dart';
import 'tv_capabilities.dart';

/// Gate facts at publish time. All must be positively safe; there
/// is no "probably fine" state.
class WatchNextGate {
  const WatchNextGate({
    required this.identityLoaded,
    required this.isKids,
    required this.incognito,
    required this.capabilities,
    required this.choices,
  });

  final bool identityLoaded;
  final bool isKids;
  final bool incognito;
  final TvCapabilities capabilities;
  final TvPlaybackChoices choices;

  /// Null when publishing is allowed, else the blocking reason.
  /// Order is deliberate: identity first (nothing is known about
  /// who is watching until it loads), then Kids, then incognito,
  /// then the user's own opt-in, then launcher support.
  String? get blockReason {
    if (!identityLoaded) return 'identity-not-loaded';
    if (isKids) return 'kids-profile';
    if (incognito) return 'incognito';
    if (!choices.watchNextOptIn) return 'not-opted-in';
    if (!capabilities.isKnownTv) return 'not-known-tv';
    if (capabilities.watchNextSupported != true) {
      return 'watch-next-unreported';
    }
    return null;
  }

  bool get allowed => blockReason == null;
}

/// One continue-watching candidate, as the app knows it. [isAdult]
/// is tri-state on purpose: null means "not recorded", which is
/// treated exactly like adult here — it does not publish.
class WatchNextCandidate {
  const WatchNextCandidate({
    required this.id,
    required this.title,
    this.subtitle,
    this.posterUrl,
    this.deepLink,
    this.progressFraction,
    this.isAdult,
  });

  final String id;
  final String title;
  final String? subtitle;
  final String? posterUrl;

  /// Must be a `hutatsu://watch/...` link; anything else drops the
  /// entry (a launcher row that opens a foreign app/URL is a
  /// provider-controlled redirect on the home screen).
  final String? deepLink;

  /// 0..1 resume progress; null = not started / unknown.
  final double? progressFraction;

  final bool? isAdult;
}

/// One sanitised entry, safe to hand to the native channel.
class WatchNextEntry {
  const WatchNextEntry({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.posterUrl,
    required this.deepLink,
    required this.progressFraction,
  });

  final String id;
  final String title;
  final String? subtitle;
  final String? posterUrl;
  final String deepLink;
  final double? progressFraction;

  Map<String, Object?> toNativeMap() => {
    'id': id,
    'title': title,
    'subtitle': subtitle,
    'posterUrl': posterUrl,
    'deepLink': deepLink,
    'progressFraction': progressFraction,
  };
}

const int kWatchNextMaxEntries = 20;
const int kWatchNextMaxTitleChars = 120;
const int kWatchNextMaxSubtitleChars = 120;
const int kWatchNextMaxIdChars = 256;
const int kWatchNextMaxLinkChars = 1024;

/// At/above this fraction the title counts as finished and leaves
/// the row (same 92% rule as resume marks).
const double kWatchNextFinishedFraction = 0.92;

String _sanitiseText(String raw, int maxChars) {
  // Whitespace first: stripping control chars before collapsing
  // would join words across a newline ("Title\nHere" -> one word).
  final stripped = stripUnsafeProfileChars(
    raw.replaceAll(RegExp(r'\s+'), ' '),
  ).replaceAll(RegExp(r'\s+'), ' ').trim();
  final runes = stripped.runes.toList();
  if (runes.length <= maxChars) return stripped;
  return String.fromCharCodes(runes.take(maxChars)).trimRight();
}

bool _isSafePosterUrl(String url) {
  if (url.length > kWatchNextMaxLinkChars) return false;
  final uri = Uri.tryParse(url);
  if (uri == null || uri.scheme != 'https') return false;
  if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return false;
  return true;
}

bool _isSafeDeepLink(String link) {
  if (link.length > kWatchNextMaxLinkChars) return false;
  final uri = Uri.tryParse(link);
  if (uri == null || uri.scheme != 'hutatsu') return false;
  if (uri.userInfo.isNotEmpty) return false;
  // No query/fragment: a token or session id must never ride onto
  // the shared home screen inside a launcher link.
  if (uri.hasQuery || uri.hasFragment) return false;
  // Only the watch surface may be linked from the launcher row;
  // auth/pairing links never belong there.
  if (uri.host != 'watch') return false;
  return uri.pathSegments.isNotEmpty &&
      uri.pathSegments.every((s) => s.isNotEmpty);
}

/// Builds the publishable row. Returns an empty list when the gate
/// is closed — callers must treat empty as "publish nothing and
/// clear any previous row", never as "keep the old row".
List<WatchNextEntry> buildWatchNextEntries({
  required WatchNextGate gate,
  required List<WatchNextCandidate> candidates,
}) {
  if (!gate.allowed) return const [];
  return buildSanitisedWatchEntries(candidates);
}

/// The shared-surface sanitiser behind [buildWatchNextEntries],
/// also used by the launcher preview channel (A4), whose gate is
/// separate but whose surface is just as shared. Callers MUST
/// check their own gate first: this function sanitises entries,
/// it does not decide whether publishing is allowed.
List<WatchNextEntry> buildSanitisedWatchEntries(
  List<WatchNextCandidate> candidates,
) {
  final seen = <String>{};
  final out = <WatchNextEntry>[];
  for (final candidate in candidates) {
    if (out.length >= kWatchNextMaxEntries) break;
    // Adult and adult-unknown never reach the shared home screen.
    if (candidate.isAdult != false) continue;
    final id = candidate.id.trim();
    if (id.isEmpty || id.length > kWatchNextMaxIdChars) continue;
    if (profileTextHasUnsafeChars(id)) continue;
    if (!seen.add(id)) continue;
    final title = _sanitiseText(candidate.title, kWatchNextMaxTitleChars);
    if (title.isEmpty) continue;
    final deepLink = candidate.deepLink?.trim() ?? '';
    if (!_isSafeDeepLink(deepLink)) continue;
    final progress = candidate.progressFraction;
    if (progress != null &&
        (progress.isNaN || progress >= kWatchNextFinishedFraction)) {
      continue;
    }
    final subtitle = candidate.subtitle == null
        ? null
        : _sanitiseText(candidate.subtitle!, kWatchNextMaxSubtitleChars);
    final poster = candidate.posterUrl?.trim();
    out.add(
      WatchNextEntry(
        id: id,
        title: title,
        subtitle: (subtitle == null || subtitle.isEmpty) ? null : subtitle,
        posterUrl: (poster != null && _isSafePosterUrl(poster))
            ? poster
            : null,
        deepLink: deepLink,
        progressFraction: progress?.clamp(0.0, 1.0).toDouble(),
      ),
    );
  }
  return List.unmodifiable(out);
}
