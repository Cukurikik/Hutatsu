/// Privacy-safe Wrapped share card (audit skills B12).
///
/// The card is aggregates only, by construction: it has no field that
/// could carry a profile name, account, email, or any title — safe or
/// adult. Building it is pure and persists nothing, so a blocked or
/// incognito attempt leaves no trace.
///
/// Fail-closed gates, in order: identity not loaded yet (we cannot know
/// whose numbers these are, nor whether the profile is Kids), Kids
/// profile, incognito on. Only then are rows aggregated, and rows the
/// ledger marked adult (`isAdult == true`) are excluded entirely, so
/// adult activity does not even move the shared totals. Unknown-adult
/// rows still count toward anonymous totals (no title is ever quoted),
/// matching the ledger doctrine that only quoting a title needs proof.
/// Sensitive genre names are stripped before aggregation, so the top
/// genre and its coverage can never name one.
library;

import '../models/media_item.dart' show normalizeTitle;
import '../privacy/adult_genre.dart';
import 'stats_aggregate.dart';

enum WrappedShareBlock { identityNotLoaded, kids, incognito, empty }

/// Aggregate-only share payload. Deliberately no title/profile field.
class WrappedShareCard {
  const WrappedShareCard({
    required this.period,
    required this.recordedMs,
    required this.estimatedMs,
    required this.episodesFinished,
    required this.chaptersFinished,
    required this.pagesRead,
    required this.activeDays,
    required this.currentStreak,
    required this.longestStreak,
    required this.topGenreName,
    required this.genreCoveragePercent,
    required this.topFormat,
    required this.since,
  });

  final StatsPeriod period;
  final int recordedMs;
  final int estimatedMs;
  final int episodesFinished;
  final int chaptersFinished;
  final int pagesRead;
  final int activeDays;

  /// All-time streaks, labelled as such by the share text.
  final int currentStreak;
  final int longestStreak;

  /// First non-sensitive genre, or null when none is known.
  final String? topGenreName;
  final int genreCoveragePercent;

  /// anime/movie/manga/novel, or null when unknown.
  final String? topFormat;
  final DateTime? since;

  @override
  bool operator ==(Object other) =>
      other is WrappedShareCard &&
      other.period == period &&
      other.recordedMs == recordedMs &&
      other.estimatedMs == estimatedMs &&
      other.episodesFinished == episodesFinished &&
      other.chaptersFinished == chaptersFinished &&
      other.pagesRead == pagesRead &&
      other.activeDays == activeDays &&
      other.currentStreak == currentStreak &&
      other.longestStreak == longestStreak &&
      other.topGenreName == topGenreName &&
      other.genreCoveragePercent == genreCoveragePercent &&
      other.topFormat == topFormat &&
      other.since == since;

  @override
  int get hashCode => Object.hash(
    period,
    recordedMs,
    estimatedMs,
    episodesFinished,
    chaptersFinished,
    pagesRead,
    activeDays,
    currentStreak,
    longestStreak,
    topGenreName,
    genreCoveragePercent,
    topFormat,
    since,
  );
}

class WrappedShareOutcome {
  const WrappedShareOutcome.card(this.card) : block = null;
  const WrappedShareOutcome.blocked(this.block) : card = null;

  final WrappedShareCard? card;
  final WrappedShareBlock? block;

  bool get canShare => card != null;
}

/// Genre names that must never appear on a shared card. Stricter than
/// the catalogue rule in [isAdultGenreName]: Ecchi stays a browsable
/// non-adult genre in-app, but it is still not something a shared card
/// should announce, so it is stripped here (folded, so spaced and
/// fullwidth spellings are caught too).
bool isSensitiveShareGenre(String genre) =>
    isAdultGenreName(genre) || normalizeTitle(genre).contains('ecchi');

/// Builds the share card, or the honest reason sharing is closed.
/// Pure: [entries] is not mutated and nothing is persisted, whatever
/// the outcome — incognito in particular leaves no trace.
WrappedShareOutcome buildWrappedShareCard({
  required List<LedgerEntry> entries,
  required String profileId,
  required StatsPeriod period,
  required DateTime nowLocal,
  required bool identityLoaded,
  required bool isKids,
  required bool incognito,
  DateTime? since,
  int invalidEntries = 0,
}) {
  if (!identityLoaded) {
    return const WrappedShareOutcome.blocked(
      WrappedShareBlock.identityNotLoaded,
    );
  }
  if (isKids) {
    return const WrappedShareOutcome.blocked(WrappedShareBlock.kids);
  }
  if (incognito) {
    return const WrappedShareOutcome.blocked(WrappedShareBlock.incognito);
  }
  final safe = [
    for (final e in entries)
      if (e.isAdult != true)
        e.copyWith(
          // Defense in depth: even the aggregate's top-title ranking
          // only ever sees blank titles on this path.
          title: '',
          genres: [
            for (final g in e.genres)
              if (!isSensitiveShareGenre(g)) g,
          ],
        ),
  ];
  final result = aggregateStats(
    safe,
    profileId: profileId,
    period: period,
    nowLocal: nowLocal,
    invalidEntries: invalidEntries,
  );
  if (result.isEmpty) {
    return const WrappedShareOutcome.blocked(WrappedShareBlock.empty);
  }
  return WrappedShareOutcome.card(
    WrappedShareCard(
      period: result.period,
      recordedMs: result.recordedMs,
      estimatedMs: result.estimatedMs,
      episodesFinished: result.episodesFinished,
      chaptersFinished: result.chaptersFinished,
      pagesRead: result.pagesRead,
      activeDays: result.activeDays,
      currentStreak: result.currentStreak,
      longestStreak: result.longestStreak,
      topGenreName: result.topGenres.isEmpty
          ? null
          : result.topGenres.first.name,
      genreCoveragePercent: (result.genreCoverage * 100).round(),
      // Whitelist, never free text: a corrupt row's format string
      // must not become a shared line.
      topFormat: result.topFormats.isEmpty ||
              !const {'anime', 'movie', 'manga', 'novel'}.contains(
                result.topFormats.first.name,
              )
          ? null
          : result.topFormats.first.name,
      since: since,
    ),
  );
}
