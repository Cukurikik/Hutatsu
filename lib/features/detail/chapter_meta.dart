import '../../core/models/episode.dart';
import '../../l10n/app_localizations.dart';

/// Line 2 of a chapter row in reading (manga/novel) mode.
///
/// Reads scanlator + relative date, dropping whichever half is
/// missing. Returns null when there is nothing to show.
String? chapterMetaLine(AppLocalizations l10n, Episode ep, {DateTime? now}) {
  final parts = <String>[
    // Normalise here too: not every ingest path does (Mangayomi
    // hands the raw value through), and an invisible-only group
    // rendered a stray leading separator on every chapter row.
    ?scanlatorLabel(ep.scanlator),
    ?relativeDate(l10n, ep.date, now: now),
  ];
  return parts.isEmpty ? null : parts.join('  ·  ');
}

/// Relative date for anything parseable; the raw string verbatim
/// when it cannot be parsed; null for empty/absent.
String? relativeDate(AppLocalizations l10n, String? raw, {DateTime? now}) {
  final s = raw?.trim();
  if (s == null || s.isEmpty) return null;
  var d = RegExp(r'^[0-9]+$').hasMatch(s) ? null : DateTime.tryParse(s);
  if (d == null) {
    // Some manga sources hand over a bare Unix epoch (seconds or
    // millis) instead of ISO; showing raw digits is the bug.
    final epoch = int.tryParse(s);
    if (epoch == null || epoch < 100000000) return s;
    final millis = epoch < 100000000000 ? epoch * 1000 : epoch;
    try {
      d = DateTime.fromMillisecondsSinceEpoch(millis);
    } on RangeError {
      return s;
    }
  }
  final days = (now ?? DateTime.now()).difference(d).inDays;
  if (days <= 0) return l10n.relativeToday;
  if (days == 1) return l10n.relativeYesterday;
  if (days < 7) return l10n.relativeDaysAgo(days);
  if (days < 30) return l10n.relativeWeeksAgo(days ~/ 7);
  if (days < 365) return l10n.relativeMonthsAgo(days ~/ 30);
  return l10n.relativeYearsAgo(days ~/ 365);
}
